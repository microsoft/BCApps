namespace Microsoft.SubscriptionBilling;

using Microsoft.Finance.Currency;
using Microsoft.Finance.Deferral;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Inventory.Item;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Utilities;
using System.Security.User;

#pragma warning disable AA0210
codeunit 139912 "Customer Deferrals Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        BillingLine: Record "Billing Line";
        BillingTemplate: Record "Billing Template";
        CurrExchRate: Record "Currency Exchange Rate";
        Customer: Record Customer;
        CustomerContract: Record "Customer Subscription Contract";
        CustomerContractDeferral: Record "Cust. Sub. Contract Deferral";
        SalesCrMemoDeferral: Record "Cust. Sub. Contract Deferral";
        SalesInvoiceDeferral: Record "Cust. Sub. Contract Deferral";
        GLAccount: Record "G/L Account";
        GLSetup: Record "General Ledger Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        SalesCrMemoHeader: Record "Sales Header";
        SalesHeader: Record "Sales Header";
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        SalesLine: Record "Sales Line";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        UserSetup: Record "User Setup";
        Assert: Codeunit Assert;
        ContractTestLibrary: Codeunit "Contract Test Library";
        CorrectPostedSalesInvoice: Codeunit "Correct Posted Sales Invoice";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryERM: Codeunit "Library - ERM";
        CorrectedDocumentNo: Code[20];
        PostedDocumentNo: Code[20];
        PostingDate: Date;
        DeferralBaseAmount: Decimal;
        FirstMonthDefBaseAmount: Decimal;
        LastMonthDefBaseAmount: Decimal;
        MonthlyDefBaseAmount: Decimal;
        CustomerDeferralsCount: Integer;
        NegativeQtyContractLineNo: Integer;
        PositiveQtyContractLineNo: Integer;
        PrevGLEntry: Integer;
        TotalNumberOfMonths: Integer;
        IsInitialized: Boolean;
        ConfirmQuestionLbl: Label 'If you change the Quantity, the amount for open subscription lines will be recalculated.\\Do you want to continue?';
        AmountMismatchErr: Label 'Amount should equal Deferral Base Amount.';
        FirstPartialMonthDaysMismatchErr: Label 'First partial month Number of Days mismatch.';
        FirstPartialMonthRemainingDaysMismatchErr: Label 'First partial month Number of Days should equal remaining days in January.';
        FullMonthDaysMismatchErr: Label 'Full month Number of Days should equal calendar days in that month.';
        LastPartialMonthDaysMismatchErr: Label 'Last partial month Number of Days mismatch.';
        LastPartialMonthDaysOfEndDateMismatchErr: Label 'Last partial month Number of Days should equal day-of-month of end date.';
        MultipleDeferralPeriodsExpectedErr: Label 'Expected multiple deferral periods.';
        MultiplePartialDeferralPeriodsExpectedErr: Label 'Expected at least 3 deferral periods for partial-full-partial scenario.';
        SingleDeferralFullMonthExpectedErr: Label 'Expected a single deferral period for full month billing.';
        SingleDeferralMidToEndExpectedErr: Label 'Expected a single deferral period for mid-to-end-of-month billing.';
        SingleDeferralMidToMidExpectedErr: Label 'Expected a single deferral period for mid-to-mid-month billing.';
        SingleDeferralStartToMidExpectedErr: Label 'Expected a single deferral period for start-to-mid-month billing.';
        NumberOfDaysFullMonthMismatchErr: Label 'Number of Days should equal full month days.';
        NumberOfDaysRemainingMismatchErr: Label 'Number of Days should equal remaining days in month.';
        NumberOfDaysScheduleMismatchErr: Label 'Number of Days should equal actual schedule days, not full month.';
        NumberOfDaysDateRangeMismatchErr: Label 'Number of Days should equal actual date range days.';
        DeferralsMissingLineGLAccountErr: Label 'Every deferral entry must carry the G/L account from the contract line.';
        ReleasedAmountNotPostedToLineGLAccountErr: Label 'Releasing the contract deferrals must post to the G/L account selected on the contract line.';
        RevenueNotPostedToLineGLAccountErr: Label 'The revenue must be posted directly to the G/L account selected on the contract line when no contract deferrals are created.';
        ContractAccountAmountMismatchErr: Label 'The released deferrals must post the revenue of each line with its own sign to the contract account.';
        DeferralAccountNotClearedErr: Label 'The contract deferral account must net to zero once all deferrals are released.';
        DeferralsNotOffsetErr: Label 'The credit memo deferrals must offset the invoice deferrals of the same contract line.';
        NegativeLineDeferralSignErr: Label 'The deferrals of the negative-quantity line must be positive.';
        PositiveLineDeferralSignErr: Label 'The deferrals of the positive line must be negative.';
        UnexpectedDocumentTypeErr: Label 'Unexpected type of the created billing document.';
    #region Tests

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForFullYearFCY()
    var
        CustomerDeferralCount: Integer;
        i: Integer;
    begin
        Initialize();
        SetSalesDocumentAndCustomerContractDeferrals('<-CY+14D>', '<CY+14D>', false, 11, CustomerDeferralCount);
        for i := 1 to CustomerDeferralCount do begin
            TestCustomerContractDeferralsFields();
            CustomerContractDeferral.TestField(
                "Deferral Base Amount",
                Round(
                    CurrExchRate.ExchangeAmtFCYToLCY(SalesHeader."Posting Date", SalesHeader."Currency Code", DeferralBaseAmount * -1, SalesHeader."Currency Factor"), GLSetup."Amount Rounding Precision"));
            case i of
                1:
                    begin
                        CustomerContractDeferral.TestField(Amount, FirstMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 17);
                    end;
                CustomerDeferralCount:
                    begin
                        CustomerContractDeferral.TestField(Amount, LastMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 14);
                    end;
                else begin
                    CustomerContractDeferral.TestField(Amount, MonthlyDefBaseAmount * -1);
                    CustomerContractDeferral.TestField("Number of Days", CalcDate('<CM>', CustomerContractDeferral."Posting Date").Day());
                end;
            end;
            CustomerContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForFullYearLCY()
    var
        CustomerDeferralCount: Integer;
        i: Integer;
    begin
        Initialize();
        SetSalesDocumentAndCustomerContractDeferrals('<-CY+14D>', '<CY+14D>', true, 11, CustomerDeferralCount);
        for i := 1 to CustomerDeferralCount do begin
            TestCustomerContractDeferralsFields();
            CustomerContractDeferral.TestField("Deferral Base Amount", DeferralBaseAmount * -1);
            case i of
                1:
                    begin
                        CustomerContractDeferral.TestField(Amount, FirstMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 17);
                    end;
                CustomerDeferralCount:
                    begin
                        CustomerContractDeferral.TestField(Amount, LastMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 14);
                    end;
                else begin
                    CustomerContractDeferral.TestField(Amount, MonthlyDefBaseAmount * -1);
                    CustomerContractDeferral.TestField("Number of Days", CalcDate('<CM>', CustomerContractDeferral."Posting Date").Day());
                end;
            end;
            CustomerContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForPartialYearFCY()
    var
        CustomerDeferralCount: Integer;
        i: Integer;
    begin
        Initialize();
        SetSalesDocumentAndCustomerContractDeferrals('<-CY+14D>', '<CY-1M-9D>', false, 9, CustomerDeferralCount);
        for i := 1 to CustomerDeferralCount do begin
            TestCustomerContractDeferralsFields();
            CustomerContractDeferral.TestField(
                "Deferral Base Amount",
                CurrExchRate.ExchangeAmtFCYToLCY(SalesHeader."Posting Date", SalesHeader."Currency Code", DeferralBaseAmount * -1, SalesHeader."Currency Factor"));
            case i of
                1:
                    begin
                        CustomerContractDeferral.TestField(Amount, FirstMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 17);
                    end;
                CustomerDeferralCount:
                    begin
                        CustomerContractDeferral.TestField(Amount, LastMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 21);
                    end;
                else begin
                    CustomerContractDeferral.TestField(Amount, MonthlyDefBaseAmount * -1);
                    CustomerContractDeferral.TestField("Number of Days", CalcDate('<CM>', CustomerContractDeferral."Posting Date").Day());
                end;
            end;
            CustomerContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForPartialYearLCY()
    var
        CustomerDeferralCount: Integer;
        i: Integer;
    begin
        Initialize();
        SetSalesDocumentAndCustomerContractDeferrals('<-CY+14D>', '<CY-1M-9D>', true, 9, CustomerDeferralCount);
        for i := 1 to CustomerDeferralCount do begin
            TestCustomerContractDeferralsFields();
            CustomerContractDeferral.TestField("Deferral Base Amount", DeferralBaseAmount * -1);
            case i of
                1:
                    begin
                        CustomerContractDeferral.TestField(Amount, FirstMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 17);
                    end;
                CustomerDeferralCount:
                    begin
                        CustomerContractDeferral.TestField(Amount, LastMonthDefBaseAmount * -1);
                        CustomerContractDeferral.TestField("Number of Days", 21);
                    end;
                else begin
                    CustomerContractDeferral.TestField(Amount, MonthlyDefBaseAmount * -1);
                    CustomerContractDeferral.TestField("Number of Days", CalcDate('<CM>', CustomerContractDeferral."Posting Date").Day());
                end;
            end;
            CustomerContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsOnFirstDayInMonthCalculatedForFullYearFCY()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<-CY>', false);
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<CY>');

        DeferralBaseAmount := GetDeferralBaseAmount();
        PostSalesDocumentAndFetchDeferrals();
        repeat
            TestCustomerContractDeferralsFields();
            CustomerContractDeferral.TestField(
                Amount,
                Round(CurrExchRate.ExchangeAmtFCYToLCY(SalesHeader."Posting Date", SalesHeader."Currency Code", -5, SalesHeader."Currency Factor"), GLSetup."Amount Rounding Precision"));
            CustomerContractDeferral.TestField(
                "Deferral Base Amount",
                Round(CurrExchRate.ExchangeAmtFCYToLCY(SalesHeader."Posting Date", SalesHeader."Currency Code", -60, SalesHeader."Currency Factor"), GLSetup."Amount Rounding Precision"));
            CustomerContractDeferral.TestField("Number of Days", CalcDate('<CM>', CustomerContractDeferral."Posting Date").Day());
        until CustomerContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsOnFirstDayInMonthCalculatedForFullYearLCY()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<-CY>', true);
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<CY>');

        PostSalesDocumentAndFetchDeferrals();
        repeat
            TestCustomerContractDeferralsFields();
            CustomerContractDeferral.TestField(Amount, -10);
            CustomerContractDeferral.TestField("Deferral Base Amount", -120);
            CustomerContractDeferral.TestField("Number of Days", CalcDate('<CM>', CustomerContractDeferral."Posting Date").Day());
        until CustomerContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsOnFirstDayInMonthAndEndDateIsMidMonthLCY()
    var
        DeferralCount: Integer;
        FullMonthAmount: Decimal;
        TotalDeferralBaseAmount: Decimal;
        i: Integer;
        LastDayOfBillingPeriod: Date;
    begin
        // [SCENARIO] When billing starts on 1st of month and ends mid-month (partial last month),
        // full months get equal deferral amounts and the partial last month gets a day-proportioned amount.
        Initialize();

        // [GIVEN] A customer contract with deferrals starting on Jan 1
        CreateCustomerContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing from Jan 1 to Jul 23 (partial last month) and document is posted
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+6M+22D>');
        PostSalesDocumentAndFetchDeferrals();

        DeferralCount := CustomerContractDeferral.Count;
        TotalDeferralBaseAmount := CustomerContractDeferral."Deferral Base Amount";
        LastDayOfBillingPeriod := CalcDate('<-CY+6M+22D>', WorkDate());

        // [THEN] 7 deferral periods are created (Jan through Jul)
        Assert.AreEqual(7, DeferralCount, 'Expected 7 deferral periods for Jan to Jul billing.');

        // Use the first full-month deferral amount as reference; verify all other full months match it
        FullMonthAmount := CustomerContractDeferral.Amount;

        // [THEN] The first 6 full-month periods have equal amounts and full month Number of Days
        for i := 1 to DeferralCount - 1 do begin
            Assert.AreEqual(FullMonthAmount, CustomerContractDeferral.Amount, 'Full month deferrals should have equal amounts.');
            CustomerContractDeferral.TestField("Number of Days", Date2DMY(CalcDate('<CM>', CustomerContractDeferral."Posting Date"), 1));
            CustomerContractDeferral.Next();
        end;

        // [THEN] Last partial month has a different (day-proportioned) amount and correct Number of Days
        Assert.AreNotEqual(FullMonthAmount, CustomerContractDeferral.Amount, 'Partial last month should have a different amount than full months.');
        CustomerContractDeferral.TestField("Number of Days", Date2DMY(LastDayOfBillingPeriod, 1));

        // [THEN] Sum of all deferral amounts equals the total deferral base amount
        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", PostedDocumentNo);
        CustomerContractDeferral.CalcSums(Amount);
        Assert.AreEqual(TotalDeferralBaseAmount, CustomerContractDeferral.Amount, 'Sum of deferral amounts must equal the deferral base amount.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure DeferralsAreCorrectAfterPostingPartialSalesCreditMemo()
    begin
        Initialize();
        // [SCENARIO] Making sure that Credit Memo Deferrals are created only for existing Credit Memo Lines
        // [SCENARIO] Posted Invoice contains two lines connected for a contract.
        // [SCENARIO] Credit Memo is created for Posted Invoice and one of the lines in a credit memo is deleted.
        // [SCENARIO] Deferral Entries releasing a single invoice line should be created and not for all invoice lines

        // [GIVEN] Contract has been created and the billing proposal with non posted contract invoice
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 2, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] Post the contract invoice and a credit memo crediting only the first invoice line
        PostSalesDocumentAndGetSalesInvoice();
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetFilter("Subscription Contract Line No.", '<>0');
        SalesInvoiceLine.FindLast();
        SalesLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.FindLast();
        SalesLine.Delete(false);
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] Matching Deferral entries have been created for the first invoice line but not for the second invoice line
        FetchCustomerContractDeferrals(CorrectedDocumentNo);
        SalesInvoiceLine.FindFirst();
        CustomerContractDeferral.SetRange("Subscription Contract Line No.", SalesInvoiceLine."Subscription Contract Line No.");
        Assert.RecordIsNotEmpty(CustomerContractDeferral);
        SalesInvoiceLine.FindLast();
        CustomerContractDeferral.SetRange("Subscription Contract Line No.", SalesInvoiceLine."Subscription Contract Line No.");
        Assert.RecordIsEmpty(CustomerContractDeferral);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SecondPartialSalesCreditMemoReversesDeferralsOfItsContractLine()
    var
        FirstContractLineNo: Integer;
        SecondContractLineNo: Integer;
        FirstCreditMemoNo: Code[20];
        SecondCreditMemoNo: Code[20];
    begin
        // [SCENARIO] A contract invoice with deferrals for two contract lines is credited in two steps, each corrective credit memo crediting one contract line.
        // [SCENARIO] Each credit memo reverses the deferrals of exactly the contract line it credits.
        Initialize();

        // [GIVEN] Posted contract invoice with deferrals for two contract lines
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 2, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetFilter("Subscription Contract Line No.", '<>0');
        SalesInvoiceLine.FindFirst();
        FirstContractLineNo := SalesInvoiceLine."Subscription Contract Line No.";
        SalesInvoiceLine.FindLast();
        SecondContractLineNo := SalesInvoiceLine."Subscription Contract Line No.";
        Assert.AreNotEqual(FirstContractLineNo, SecondContractLineNo, 'The invoice must contain two different contract lines.');

        // [GIVEN] First corrective credit memo crediting only the first contract line has been posted
        FirstCreditMemoNo := PostCorrectiveSalesCreditMemoForContractLine(FirstContractLineNo, true);
        VerifyCustomerContractLineDeferralsReversed(FirstContractLineNo, FirstCreditMemoNo);

        // [WHEN] Second corrective credit memo crediting only the second contract line is posted
        SecondCreditMemoNo := PostCorrectiveSalesCreditMemoForContractLine(SecondContractLineNo, true);

        // [THEN] A new credit memo is created
        Assert.AreNotEqual(FirstCreditMemoNo, SecondCreditMemoNo, 'A new credit memo must be posted.');

        // [THEN] The second credit memo reverses and releases the deferrals of the second contract line
        VerifyCustomerContractLineDeferralsReversed(SecondContractLineNo, SecondCreditMemoNo);

        // [THEN] The deferrals of the first contract line are not reversed again by the second credit memo
        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", SecondCreditMemoNo);
        CustomerContractDeferral.SetRange("Subscription Contract Line No.", FirstContractLineNo);
        Assert.RecordIsEmpty(CustomerContractDeferral);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SalesCreditMemoUsesCorrectionInvoiceOfCurrentLine()
    var
        CrMemoBillingLine: Record "Billing Line";
        ContractLineNo: Integer;
        FirstDocumentLineNo: Integer;
        CreditMemoNo: Code[20];
    begin
        // [GIVEN] A posted invoice with deferrals for two contract lines
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 2, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::" ";
        SalesCrMemoHeader."Applies-to Doc. No." := '';
        SalesCrMemoHeader.Modify(false);
        ContractTestLibrary.SetReasonCode(SalesCrMemoHeader);

        // [GIVEN] The first credit memo line refers to a different correction invoice
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Customer);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        CrMemoBillingLine.FindFirst();
        FirstDocumentLineNo := CrMemoBillingLine."Document Line No.";
        CrMemoBillingLine."Correction Document No." := 'OTHER-INVOICE';
        CrMemoBillingLine.Modify(false);
        CrMemoBillingLine.FindLast();
        ContractLineNo := CrMemoBillingLine."Subscription Contract Line No.";
        Assert.AreNotEqual(FirstDocumentLineNo, CrMemoBillingLine."Document Line No.", 'The credit memo must have two different lines.');
        Assert.AreEqual(SalesInvoiceHeader."No.", CrMemoBillingLine."Correction Document No.", 'The last line must refer to the posted invoice.');

        // [WHEN] The credit memo is posted
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] The last line reverses the deferrals of its own invoice
        VerifyCustomerContractLineDeferralsReversed(ContractLineNo, CreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure PartialSalesCreditMemosReverseOnlyTheirInvoiceLineOfSharedContractLine()
    var
        FirstInvoiceLineNo: Integer;
        SecondInvoiceLineNo: Integer;
        FirstCreditMemoNo: Code[20];
        SecondCreditMemoNo: Code[20];
    begin
        // [SCENARIO] Two invoice lines for the same contract line are credited separately and each credit memo reverses only the deferrals of its own invoice line.
        Initialize();
        LibrarySales.SetExactCostReversingMandatory(false);

        // [GIVEN] A posted invoice with two lines for the same contract line
        PostSalesInvoiceWithSharedContractLine(FirstInvoiceLineNo, SecondInvoiceLineNo);

        // [WHEN] Each invoice line is credited by its own credit memo
        FirstCreditMemoNo := PostCorrectiveSalesCreditMemoForInvoiceLine(FirstInvoiceLineNo);
        SecondCreditMemoNo := PostCorrectiveSalesCreditMemoForInvoiceLine(SecondInvoiceLineNo);

        // [THEN] Each credit memo reverses the deferrals of its own invoice line only
        VerifyCustomerInvoiceLineDeferralsReversed(Format(FirstInvoiceLineNo), FirstCreditMemoNo);
        VerifyCustomerInvoiceLineDeferralsReversed(Format(SecondInvoiceLineNo), SecondCreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure FullSalesCreditMemoReversesSharedContractLineDeferralsOnce()
    var
        FirstInvoiceLineNo: Integer;
        SecondInvoiceLineNo: Integer;
        CreditMemoNo: Code[20];
    begin
        // [SCENARIO] Two invoice lines for the same contract line are credited together and all deferrals are reversed exactly once.
        Initialize();
        LibrarySales.SetExactCostReversingMandatory(false);

        // [GIVEN] A posted invoice with two lines for the same contract line
        PostSalesInvoiceWithSharedContractLine(FirstInvoiceLineNo, SecondInvoiceLineNo);

        // [WHEN] One credit memo credits both lines
        CreateCorrectiveSalesCreditMemo(false);
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] The deferrals of both invoice lines are reversed once
        VerifyCustomerInvoiceLineDeferralsReversed(Format(FirstInvoiceLineNo) + '|' + Format(SecondInvoiceLineNo), CreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SameSalesInvoiceLineTwiceInCreditMemoReversesDeferralsOnce()
    var
        CrMemoBillingLine: Record "Billing Line";
        FirstInvoiceLineNo: Integer;
        SecondInvoiceLineNo: Integer;
        CreditMemoNo: Code[20];
    begin
        // [SCENARIO] A credit memo with two lines that correct the same invoice line reverses the deferrals of that line only once.
        Initialize();
        LibrarySales.SetExactCostReversingMandatory(false);

        // [GIVEN] A posted invoice with two lines for the same contract line
        PostSalesInvoiceWithSharedContractLine(FirstInvoiceLineNo, SecondInvoiceLineNo);

        // [GIVEN] A credit memo where both lines correct the first invoice line
        CreateCorrectiveSalesCreditMemo(false);
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Customer);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        CrMemoBillingLine.ModifyAll("Correction Document Line No.", FirstInvoiceLineNo, false);

        // [WHEN] The credit memo is posted
        CreditMemoNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] Only the deferrals of the first invoice line are reversed, exactly once
        VerifyCustomerInvoiceLineDeferralsReversed(Format(FirstInvoiceLineNo), CreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure RemovingCreditedLineFromSecondSalesCreditMemoKeepsNextBillingDate()
    var
        BillingLineArchive: Record "Billing Line Archive";
        SubscriptionLine: Record "Subscription Line";
        FirstContractLineNo: Integer;
        SecondContractLineNo: Integer;
        ExpectedNextBillingDate: Date;
    begin
        // [SCENARIO] Removing an already credited line from a second partial credit memo leaves its billing period open.
        Initialize();
        LibrarySales.SetExactCostReversingMandatory(false);

        // [GIVEN] A posted invoice for two contract lines, where the first line has been credited
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 2, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetFilter("Subscription Contract Line No.", '<>0');
        SalesInvoiceLine.FindFirst();
        FirstContractLineNo := SalesInvoiceLine."Subscription Contract Line No.";
        BillingLineArchive.SetRange(Partner, BillingLineArchive.Partner::Customer);
        BillingLineArchive.SetRange("Document Type", BillingLineArchive."Document Type"::Invoice);
        BillingLineArchive.SetRange("Document No.", SalesInvoiceHeader."No.");
        BillingLineArchive.SetRange("Document Line No.", SalesInvoiceLine."Line No.");
        BillingLineArchive.FindFirst();
        SalesInvoiceLine.FindLast();
        SecondContractLineNo := SalesInvoiceLine."Subscription Contract Line No.";
        PostCorrectiveSalesCreditMemoForContractLine(FirstContractLineNo, false);
        SubscriptionLine.Get(BillingLineArchive."Subscription Line Entry No.");
        ExpectedNextBillingDate := SubscriptionLine."Next Billing Date";
        Assert.IsTrue(ExpectedNextBillingDate <= BillingLineArchive."Billing from", 'The credited period must be open for billing.');

        // [WHEN] The first line is removed from a second credit memo, which is then posted for the second line
        PostCorrectiveSalesCreditMemoForContractLine(SecondContractLineNo, false);

        // [THEN] The next billing date of the first line is unchanged
        SubscriptionLine.Get(SubscriptionLine."Entry No.");
        Assert.AreEqual(ExpectedNextBillingDate, SubscriptionLine."Next Billing Date", 'The credited period must remain open for billing.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure RepeatedSalesCreditMemoForSameContractLineDoesNotReverseDeferralsAgain()
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
        ContractLineNo: Integer;
        ReleaseGLEntryCount: Integer;
        FirstCreditMemoNo: Code[20];
        RepeatedCreditMemoNo: Code[20];
    begin
        // [SCENARIO] Crediting a customer contract line that has already been credited does not reverse or release its deferrals again.
        Initialize();
        LibrarySales.SetExactCostReversingMandatory(false);

        // [GIVEN] Posted contract invoice with deferrals for two contract lines
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 2, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetFilter("Subscription Contract Line No.", '<>0');
        SalesInvoiceLine.FindFirst();
        ContractLineNo := SalesInvoiceLine."Subscription Contract Line No.";

        // [GIVEN] Corrective credit memo crediting only the first contract line has been posted
        FirstCreditMemoNo := PostCorrectiveSalesCreditMemoForContractLine(ContractLineNo, true);
        VerifyCustomerContractLineDeferralsReversed(ContractLineNo, FirstCreditMemoNo);
        ReleaseGLEntryCount := CountDeferralsReleaseGLEntries();

        // [WHEN] Another corrective credit memo crediting the same contract line is posted
        RepeatedCreditMemoNo := PostCorrectiveSalesCreditMemoForContractLine(ContractLineNo, false);

        // [THEN] A new credit memo for the contract line exists
        Assert.AreNotEqual(FirstCreditMemoNo, RepeatedCreditMemoNo, 'A new credit memo must be posted.');
        SalesCrMemoLine.SetRange("Document No.", RepeatedCreditMemoNo);
        SalesCrMemoLine.SetRange("Subscription Contract Line No.", ContractLineNo);
        Assert.RecordIsNotEmpty(SalesCrMemoLine);

        // [THEN] The repeated credit memo creates no deferrals and releases no amounts
        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", RepeatedCreditMemoNo);
        Assert.RecordIsEmpty(CustomerContractDeferral);
        Assert.AreEqual(ReleaseGLEntryCount, CountDeferralsReleaseGLEntries(), 'The repeated credit memo must not post deferral release entries.');
        VerifyCustomerContractLineDeferralsReversed(ContractLineNo, FirstCreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsFollowLineSignOnCreditMemoWithNegativeQuantityLine()
    var
        SalesCrMemoLine: Record "Sales Cr.Memo Line";
    begin
        // [SCENARIO] A contract credit memo created because the negative-quantity line outweighs the positive line creates deferrals with the sign of each line, and releasing them posts matching G/L entries
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Customer contract with a positive line and a negative-quantity line with a higher Calculation Base Amount
        CreateCustomerContractWithPositiveAndNegativeQuantityLines(2);

        // [WHEN] The contract billing document is created and posted
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        Assert.AreEqual(SalesHeader."Document Type"::"Credit Memo", SalesHeader."Document Type", UnexpectedDocumentTypeErr);
        ContractTestLibrary.SetReasonCode(SalesHeader);
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] The positive line has negative deferrals and the negative-quantity line has positive deferrals
        VerifyCustomerDeferralSignsPerContractLine(PostedDocumentNo);

        // [WHEN] All deferrals of the credit memo are released
        ReleaseCustomerContractDeferralsOfDocument(PostedDocumentNo);

        // [THEN] The deferral account is cleared and the contract account carries the revenue of both lines with their sign
        SalesCrMemoLine.SetRange("Document No.", PostedDocumentNo);
        SalesCrMemoLine.CalcSums(Amount);
        VerifyCustomerDeferralGLEntries(PostedDocumentNo, SalesCrMemoLine.Amount);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsFollowLineSignOnInvoiceWithNegativeQuantityLine()
    begin
        // [SCENARIO] A contract invoice with a positive and a negative-quantity line creates deferrals with the sign of each line, and releasing them posts matching G/L entries
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Customer contract with a positive line and a negative-quantity line with a lower Calculation Base Amount
        CreateCustomerContractWithPositiveAndNegativeQuantityLines(0.5);

        // [WHEN] The contract invoice is created and posted
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        Assert.AreEqual(SalesHeader."Document Type"::Invoice, SalesHeader."Document Type", UnexpectedDocumentTypeErr);
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] The positive line has negative deferrals and the negative-quantity line has positive deferrals
        VerifyCustomerDeferralSignsPerContractLine(PostedDocumentNo);

        // [WHEN] All deferrals of the invoice are released
        ReleaseCustomerContractDeferralsOfDocument(PostedDocumentNo);

        // [THEN] The deferral account is cleared and the contract account carries the revenue of both lines with their sign
        SalesInvoiceLine.SetRange("Document No.", PostedDocumentNo);
        SalesInvoiceLine.CalcSums(Amount);
        VerifyCustomerDeferralGLEntries(PostedDocumentNo, -SalesInvoiceLine.Amount);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsOfCopiedCreditMemoOffsetInvoiceWithNegativeQuantityLine()
    begin
        // [SCENARIO] A credit memo copied from a posted contract invoice with a negative-quantity line, posted without a link to the invoice, creates deferrals that offset the invoice deferrals line by line
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Posted contract invoice for a positive line and a negative-quantity line
        CreateCustomerContractWithPositiveAndNegativeQuantityLines(0.5);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostSalesDocumentAndGetSalesInvoice();

        // [WHEN] A credit memo copied from the posted invoice is posted without Applies-to Doc. No.
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::" ";
        SalesCrMemoHeader."Applies-to Doc. No." := '';
        SalesCrMemoHeader.Modify(false);
        ContractTestLibrary.SetReasonCode(SalesCrMemoHeader);
        ClearCorrectionDocumentNoFromBillingLines(SalesCrMemoHeader."No.");
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] Invoice and credit memo deferrals net to zero for each contract line
        VerifyCustomerDeferralsOffsetPerContractLine(PostedDocumentNo, CorrectedDocumentNo);

        // [WHEN] All deferrals of both documents are released
        ReleaseCustomerContractDeferralsOfDocument(PostedDocumentNo + '|' + CorrectedDocumentNo);

        // [THEN] Both the deferral account and the contract account net to zero for the two documents
        VerifyCustomerDeferralGLEntries(PostedDocumentNo + '|' + CorrectedDocumentNo, 0);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure DeferralsOfCorrectiveCreditMemoOffsetInvoiceWithNegativeQuantityLine()
    begin
        // [SCENARIO] A corrective credit memo for a posted contract invoice with a negative-quantity line reverses the invoice deferrals line by line
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Posted contract invoice for a positive line and a negative-quantity line
        CreateCustomerContractWithPositiveAndNegativeQuantityLines(0.5);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostSalesDocumentAndGetSalesInvoice();

        // [WHEN] The corrective credit memo is posted
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostSalesCreditMemo();

        // [THEN] Invoice and credit memo deferrals net to zero for each contract line
        VerifyCustomerDeferralsOffsetPerContractLine(PostedDocumentNo, CorrectedDocumentNo);

        // [THEN] Both the deferral account and the contract account net to zero for the two documents
        VerifyCustomerDeferralGLEntries(PostedDocumentNo + '|' + CorrectedDocumentNo, 0);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure ExpectAmountOnContractDeferralAccountToBeZero()
    var
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        FinalGLAmount: Decimal;
        GLAmountAfterInvoicing: Decimal;
        GLAmountAfterRelease: Decimal;
        StartingGLAmount: Decimal;
    begin
        Initialize();
        SetPostingAllowTo(0D);
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        GeneralPostingSetup.Get(Customer."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");

        // After crediting expect this amount to be on GL Entry
        GetGLEntryAmountFromAccountNo(StartingGLAmount, GeneralPostingSetup."Cust. Sub. Contr. Def Account");

        // Release only first Customer Subscription Contract Deferral
        PostSalesDocumentAndFetchDeferrals();
        PostingDate := CustomerContractDeferral."Posting Date";
        GetGLEntryAmountFromAccountNo(GLAmountAfterInvoicing, GeneralPostingSetup."Cust. Sub. Contr. Def Account");

        // Expect Amount on GL Account to be decreased by Released Customer Deferral
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
        GetGLEntryAmountFromAccountNo(GLAmountAfterRelease, GeneralPostingSetup."Cust. Sub. Contr. Def Account");
        Assert.AreEqual(GLAmountAfterInvoicing - CustomerContractDeferral.Amount, GLAmountAfterRelease, 'Amount was not moved from Deferrals Account to Contract Account');

        SalesInvoiceHeader.Get(PostedDocumentNo);
        PostSalesCreditMemo();

        GetGLEntryAmountFromAccountNo(FinalGLAmount, GeneralPostingSetup."Cust. Sub. Contr. Def Account");
        Assert.AreEqual(StartingGLAmount, FinalGLAmount, 'Released Contract Deferrals where not reversed properly.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure ExpectAmountOnContractDeferralAccountToBeZeroForContractLinesWithDiscount()
    var
        GLEntry: Record "G/L Entry";
        ServiceCommitment: Record "Subscription Line";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        FinalGLAmount: Decimal;
        GLAmountAfterInvoicing: Decimal;
        GLAmountAfterRelease: Decimal;
        GLLineDiscountAmountAfterInvoicing: Decimal;
        StartingGLAmount: Decimal;
    begin
        Initialize();
        SetPostingAllowTo(0D);
        CreateCustomerContractWithDeferrals('<2M-CM>', true);

        // use discounts on Subscription Line
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.Validate("Discount %", 10);
            ServiceCommitment.Modify(false);
        until ServiceCommitment.Next() = 0;

        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        GeneralPostingSetup.Get(Customer."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        GeneralPostingSetup.TestField("Sales Line Disc. Account");
        GLEntry.SetRange("G/L Account No.", GeneralPostingSetup."Sales Line Disc. Account");
        GLEntry.DeleteAll(false);

        // After crediting expect this amount to be on GL Entry
        GetGLEntryAmountFromAccountNo(StartingGLAmount, GeneralPostingSetup."Cust. Sub. Contr. Def Account");

        // Release only first Customer Subscription Contract Deferral
        PostSalesDocumentAndFetchDeferrals();
        PostingDate := CustomerContractDeferral."Posting Date";
        GetGLEntryAmountFromAccountNo(GLAmountAfterInvoicing, GeneralPostingSetup."Cust. Sub. Contr. Def Account");
        GetGLEntryAmountFromAccountNo(GLLineDiscountAmountAfterInvoicing, GeneralPostingSetup."Sales Line Disc. Account");
        Assert.AreEqual(0, GLLineDiscountAmountAfterInvoicing, 'There should not be amount posted into Sales Line Discount Account.');

        // Expect Amount on GL Account to be decreased by Released Customer Deferral
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler
        GetGLEntryAmountFromAccountNo(GLAmountAfterRelease, GeneralPostingSetup."Cust. Sub. Contr. Def Account");
        Assert.AreEqual(GLAmountAfterInvoicing - CustomerContractDeferral.Amount, GLAmountAfterRelease, 'Amount was not moved from Deferrals Account to Contract Account');

        SalesInvoiceHeader.Get(PostedDocumentNo);
        PostSalesCreditMemo();

        GetGLEntryAmountFromAccountNo(FinalGLAmount, GeneralPostingSetup."Cust. Sub. Contr. Def Account");
        Assert.AreEqual(StartingGLAmount, FinalGLAmount, 'Released Contract Deferrals where not reversed properly.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure ExpectAmountsToBeNullAfterPostSalesCrMemoOfReleasedDeferrals()
    var
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        SetPostingAllowTo(0D);
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // Release only first Customer Subscription Contract Deferral
        PostSalesDocumentAndFetchDeferrals();
        PostingDate := CustomerContractDeferral."Posting Date";
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler

        SalesInvoiceHeader.Get(PostedDocumentNo);
        PostSalesCreditMemo();

        CustomerContractDeferral.SetFilter("Document No.", '%1|%2', PostedDocumentNo, CorrectedDocumentNo);
        CustomerContractDeferral.SetRange(Released, true);
        CustomerContractDeferral.CalcSums(Amount, "Discount Amount");
        Assert.AreEqual(0, CustomerContractDeferral.Amount, 'Deferrals were not corrected properly.');
        Assert.AreEqual(0, CustomerContractDeferral."Discount Amount", 'Deferrals were not corrected properly.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectAmountsToBeNullOnAfterPostSalesCrMemo()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        PostSalesCreditMemo();

        SalesCrMemoDeferral.SetRange("Document No.", CorrectedDocumentNo);
        SalesInvoiceDeferral.SetRange("Document No.", PostedDocumentNo);
        Assert.AreEqual(SalesInvoiceDeferral.Count, SalesCrMemoDeferral.Count, 'Deferrals were not corrected properly.');

        CustomerContractDeferral.SetFilter("Document No.", '%1|%2', PostedDocumentNo, CorrectedDocumentNo);
        CustomerContractDeferral.SetRange(Released, true);
        CustomerContractDeferral.CalcSums(Amount, "Discount Amount");
        Assert.AreEqual(0, CustomerContractDeferral.Amount, 'Deferrals were not corrected properly.');
        Assert.AreEqual(0, CustomerContractDeferral."Discount Amount", 'Deferrals were not corrected properly.');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectEqualBillingMonthsNumberAndCustContractDeferrals()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        CalculateNumberOfBillingMonths();
        PostSalesDocumentAndGetSalesInvoice();

        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", PostedDocumentNo);
        CustomerDeferralsCount := CustomerContractDeferral.Count;
        Assert.AreEqual(CustomerDeferralsCount, TotalNumberOfMonths, 'Number of Customer deferrals must be the same as total number of billing months');
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]

    procedure ExpectErrorIfDeferralsExistOnAfterPostSalesDocumentWODeferrals()
    begin
        Initialize();
        CreateSalesDocumentsFromCustomerContractWODeferrals();
        asserterror PostSalesDocumentAndFetchDeferrals();
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectErrorOnPostSalesDocumentWithDeferralsWOGeneralPostingSetup()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                ContractTestLibrary.SetGeneralPostingSetup(SalesLine."Gen. Bus. Posting Group", SalesLine."Gen. Prod. Posting Group", true, Enum::"Service Partner"::Customer);
            until SalesLine.Next() = 0;
        asserterror LibrarySales.PostSalesDocument(SalesHeader, true, true);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectErrorOnPreviewPostSalesDocumentWithDeferrals()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        asserterror LibrarySales.PreviewPostSalesDocument(SalesHeader);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectThatDeferralsForSalesCreditMemoAreCreatedOnce()
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();

        PostSalesCreditMemo();
        FetchCustomerContractDeferrals(CorrectedDocumentNo);

        SalesCrMemoHeader.Init();
        SalesCrMemoHeader.Validate("Document Type", SalesCrMemoHeader."Document Type"::"Credit Memo");
        SalesCrMemoHeader.Validate("Sell-to Customer No.", SalesInvoiceHeader."Sell-to Customer No.");
        SalesCrMemoHeader.Insert(true);

        CopyDocumentMgt.CopySalesDoc(Enum::"Sales Document Type From"::"Posted Invoice", SalesInvoiceHeader."No.", SalesCrMemoHeader);
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);
        asserterror FetchCustomerContractDeferrals(CorrectedDocumentNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestCorrectReleasedSalesInvoiceDeferrals()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        // Step 1 Create contract invoice with deferrals
        // Step 2 Release deferrals
        // Step 3 Correct posted sales invoice
        // Expectation:
        // -Customer Subscription Contract Deferrals with opposite sign are created
        // -Invoice Contract Deferrals are released
        // -Credit Memo Contract Deferrals are released
        // -GL Entries are posted on the Credit Memo Posting date
        SetPostingAllowTo(0D);
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndFetchDeferrals();

        PostingDate := CustomerContractDeferral."Posting Date"; // Used in request page handler
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler
        SalesInvoiceHeader.Get(PostedDocumentNo);
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        PostingDate := SalesCrMemoHeader."Posting Date";
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", CorrectedDocumentNo, PostedDocumentNo);
        CustomerContractDeferral.SetRange(Released, false);
        asserterror CustomerContractDeferral.FindFirst();

        GLEntry.Reset();
        GLEntry.SetRange("Document No.", CorrectedDocumentNo);
        if GLEntry.FindSet() then
            repeat
                GLEntry.TestField("Posting Date", PostingDate);
            until GLEntry.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure TestIfDeferralsExistOnAfterPostSalesCreditMemo()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        PostSalesCreditMemo();
        FetchCustomerContractDeferrals(CorrectedDocumentNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure TestIfDeferralsExistOnAfterPostSalesCreditMemoWithoutAppliesToDocNo()
    begin
        Initialize();
        // [GIVEN] Contract has been created and the billing proposal with a posted contract invoice
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();

        // [WHEN] A credit memo is created from the posted invoice but without any link to the original invoice
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        SalesCrMemoHeader."Applies-to Doc. Type" := SalesCrMemoHeader."Applies-to Doc. Type"::" ";
        SalesCrMemoHeader."Applies-to Doc. No." := '';
        SalesCrMemoHeader.Modify(false);
        ClearCorrectionDocumentNoFromBillingLines(SalesCrMemoHeader."No.");
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);

        // [THEN] Deferral entries are created for the standalone credit memo
        FetchCustomerContractDeferrals(CorrectedDocumentNo);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure TestIfDeferralsExistOnAfterPostSalesDocument()
    begin
        Initialize();
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndFetchDeferrals();
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestReleasingCustomerContractDeferrals()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        // [SCENARIO] Making sure that Deferrals are properly released and contain Contract No. on GLEntries

        // [GIVEN] Contract has been created and the billing proposal with non posted contract invoice
        SetPostingAllowTo(0D);
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] Post the contract invoice
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Releasing each deferral entry should be correct
        repeat
            PostingDate := CustomerContractDeferral."Posting Date";
            Commit(); // close transaction before report is called
            ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
            CustomerContractDeferral.Get(CustomerContractDeferral."Entry No.");
            GLEntry.Get(CustomerContractDeferral."G/L Entry No.");
            GLEntry.TestField("Subscription Contract No.", CustomerContractDeferral."Subscription Contract No.");
            FetchAndTestUpdatedCustomerContractDeferral(CustomerContractDeferral);
        until CustomerContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestReleasingCustomerContractDeferralsForCreditMemoAsDiscount()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        // [SCENARIO] Making sure that Deferrals are properly released when Credit Memo is created from a Serv. Comm Package Line marked as Discount

        // [GIVEN] Contract has been created and the billing proposal with non posted contract credit memo
        SetPostingAllowTo(0D);
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 1, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] Post the credit memo
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Releasing each deferral entry should be correct
        repeat
            PostingDate := CustomerContractDeferral."Posting Date";
            Commit(); // close transaction before report is called
            ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
            CustomerContractDeferral.Get(CustomerContractDeferral."Entry No.");
            GLEntry.Get(CustomerContractDeferral."G/L Entry No.");
            GLEntry.TestField("Subscription Contract No.", CustomerContractDeferral."Subscription Contract No.");
            FetchAndTestUpdatedCustomerContractDeferral(CustomerContractDeferral);
        until CustomerContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure TestSalesCrMemoDeferralsDocumentsAndDate()
    begin
        Initialize();
        SetPostingAllowTo(WorkDate());
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        FetchCustomerContractDeferrals(PostedDocumentNo);
        PostSalesCreditMemoAndFetchDeferrals();
        repeat
            SalesCrMemoDeferral.TestField("Document Type", Enum::"Rec. Billing Document Type"::"Credit Memo");
            SalesCrMemoDeferral.TestField("Document No.", CorrectedDocumentNo);
            SalesCrMemoDeferral.TestField("Posting Date", CustomerContractDeferral."Posting Date");
            SalesCrMemoDeferral.TestField("Release Posting Date", SalesCrMemoHeader."Posting Date");
            CustomerContractDeferral.Next();
        until SalesCrMemoDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure TestSalesInvoiceDeferralsOnAfterPostSalesCrMemo()
    begin
        Initialize();
        SetPostingAllowTo(WorkDate());
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndGetSalesInvoice();
        PostSalesCreditMemoAndFetchDeferrals();

        SalesInvoiceDeferral.SetRange("Document No.", PostedDocumentNo); // Fetch updated Sales Invoice Deferral
        SalesInvoiceDeferral.FindFirst();
        TestGLEntryFields(SalesInvoiceDeferral."G/L Entry No.", SalesInvoiceDeferral);
        repeat
            TestSalesInvoiceDeferralsReleasedFields(SalesInvoiceDeferral, SalesCrMemoHeader."Posting Date");
        until SalesInvoiceDeferral.Next() = 0;
    end;

    [Test]
    procedure UT_CheckFunctionCreateContractDeferralsForSalesLine()
    var
        SalesLine2: Record "Sales Line";
        BillingLine2: Record "Billing Line";
        SubscriptionLine: Record "Subscription Line";
        CustomerSubscriptionContract: Record "Customer Subscription Contract";
        FunctionReturnedWrongResultErr: Label 'The function for calculating if contract deferrals should be created for a sales line returned a wrong result.', Locked = true;
    begin
        // [SCENARIO] Testing that the function CreateContractDeferrals always returns the correct result
        Initialize();

        // [GIVEN] Mock Contract, Sales Line, Subscription Line and Billing Line
        MockSubscriptionContract(CustomerSubscriptionContract);
        MockSalesLine(SalesLine2);
        MockSubscriptionLineForContract(SubscriptionLine, CustomerSubscriptionContract."No.");
        MockBillingLineForSalesLineAndSubscriptionLine(BillingLine2, SalesLine2, SubscriptionLine);

        // [WHEN] "Create Contract Deferral" is set to true in Contract, "Create Contract Deferral" is set to "Contract-dependent" in Subscription Line
        SubscriptionLine."Create Contract Deferrals" := SubscriptionLine."Create Contract Deferrals"::"Contract-dependent";
        SubscriptionLine.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsTrue(SalesLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);

        // [WHEN] "Create Contract Deferral" is set to false in Contract, "Create Contract Deferral" is set to "Contract-dependent" in Subscription Line
        CustomerSubscriptionContract."Create Contract Deferrals" := false;
        CustomerSubscriptionContract.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsFalse(SalesLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);

        // [WHEN] "Create Contract Deferral" is set to false in Contract, "Create Contract Deferral" is set to Yes in Subscription Line
        SubscriptionLine."Create Contract Deferrals" := SubscriptionLine."Create Contract Deferrals"::Yes;
        SubscriptionLine.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsTrue(SalesLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);

        // [WHEN] "Create Contract Deferral" is set to true in Contract, "Create Contract Deferral" is set to No in Subscription Line
        CustomerSubscriptionContract."Create Contract Deferrals" := true;
        CustomerSubscriptionContract.Modify(false);
        SubscriptionLine."Create Contract Deferrals" := SubscriptionLine."Create Contract Deferrals"::Yes;
        SubscriptionLine.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsTrue(SalesLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure ConfirmQuestionPriceListsServiceQuantityChanged()
    var
        SalesLine2: Record "Sales Line";
        BillingLine2: Record "Billing Line";
        SubscriptionHeader: Record "Subscription Header";
        SubscriptionLine: Record "Subscription Line";
        CustomerSubscriptionContract: Record "Customer Subscription Contract";
    begin
        // [SCENARIO 572340] Confirm Question on Price Lists in Service Objects when Quantity is Changed.
        Initialize();

        // [GIVEN] Mock Subscription Contract.
        MockSubscriptionContract(CustomerSubscriptionContract);

        // [GIVEN] Mock Sales Line.
        MockSalesLine(SalesLine2);

        // [GIVEN] Mock Subscription Line for Contract.
        MockSubscriptionLineForContract(SubscriptionLine, CustomerSubscriptionContract."No.");

        // [GIVEN] Mock Billing Line for Sales and Subscription Line.
        MockBillingLineForSalesLineAndSubscriptionLine(BillingLine2, SalesLine2, SubscriptionLine);

        // [WHEN] Find and Validate Quantity on Subscription Header.
        SubscriptionHeader.Get(SubscriptionLine."Subscription Header No.");
        SubscriptionHeader.Validate(Quantity, SubscriptionHeader.Quantity + LibraryRandom.RandInt(2));
        SubscriptionHeader.Modify(true);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure TestPostingGroupsAreFilledOnCustomerContractDeferrals()
    var
        TotalDeferralCount: Integer;
    begin
        // [SCENARIO] When posting a sales invoice with contract deferrals, the Gen. Bus. Posting Group and Gen. Prod. Posting Group fields are populated on the deferral entries.
        Initialize();

        // [GIVEN] A customer contract with deferrals
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] The sales document is posted
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Gen. Bus. Posting Group and Gen. Prod. Posting Group are filled on each deferral entry
        SalesInvoiceLine.SetRange("Document No.", PostedDocumentNo);
        SalesInvoiceLine.SetFilter("No.", '<>%1', '');
        SalesInvoiceLine.FindFirst();
        CustomerContractDeferral.SetRange("Document No.", PostedDocumentNo);
        TotalDeferralCount := CustomerContractDeferral.Count;
        CustomerContractDeferral.SetRange("Gen. Bus. Posting Group", SalesInvoiceLine."Gen. Bus. Posting Group");
        CustomerContractDeferral.SetRange("Gen. Prod. Posting Group", SalesInvoiceLine."Gen. Prod. Posting Group");
        Assert.RecordIsNotEmpty(CustomerContractDeferral);
        Assert.RecordCount(CustomerContractDeferral, TotalDeferralCount);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestZeroAmountDeferralsReleasedWithoutGLEntries()
    var
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        // [SCENARIO] Zero-amount customer contract deferrals should be marked as released without creating GL entries.
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] A customer contract with deferrals that have been posted
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndFetchDeferrals();

        // [GIVEN] All deferral amounts are set to 0 (simulating zero-amount service commitments)
        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", PostedDocumentNo);
        CustomerContractDeferral.ModifyAll(Amount, 0, "Discount Amount", 0, false);
        CustomerContractDeferral.FindFirst();

        // [WHEN] Release deferrals is run
        PostingDate := CustomerContractDeferral."Posting Date";
        Commit();
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler

        // [THEN] The first deferral is released without creating a GL entry
        CustomerContractDeferral.Get(CustomerContractDeferral."Entry No.");
        CustomerContractDeferral.TestField(Released, true);
        CustomerContractDeferral.TestField("G/L Entry No.", 0);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure DeferralCodeNotAllowedWithContractDeferralsOnSalesLine()
    var
        DeferralTemplate: Record "Deferral Template";
        DeferralCodeCannotBeUsedWithContractDeferralsErr: Label 'A Deferral Code cannot be used on a line where Subscription Contract Deferrals are active. Either remove the Deferral Code or disable Contract Deferrals on the subscription line or contract.', Locked = true;
    begin
        // [SCENARIO] A standard Deferral Code must not be assigned to a sales invoice line
        //            that already has subscription contract deferrals enabled.
        Initialize();

        // [GIVEN] A customer contract with deferrals enabled and a billing document
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] A standard BC deferral template
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, Enum::"Deferral Calculation Method"::"Straight-Line",
            Enum::"Deferral Calculation Start Date"::"Posting Date", 3);

        // [WHEN] Assigning the Deferral Code to the sales line that has contract deferrals
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetFilter("No.", '<>%1', '');
        SalesLine.FindFirst();

        // [THEN] An error is raised preventing double deferrals
        asserterror SalesLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        Assert.ExpectedError(DeferralCodeCannotBeUsedWithContractDeferralsErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralFullMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing covers a full calendar month (1st to last day), the single deferral period has Number of Days equal to the calendar days in that month
        Initialize();

        // [GIVEN] A customer contract with deferrals starting on the 1st of the month
        CreateCustomerContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers start of the month to end of the month and the document is posted
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+CM>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Exactly 1 deferral period is created with Number of Days equal to the days in the month and Amount equal to Deferral Base Amount
        FirstDayOfBillingPeriod := CalcDate('<-CY>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+CM>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, CustomerContractDeferral.Count, SingleDeferralFullMonthExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, CustomerContractDeferral."Number of Days", NumberOfDaysFullMonthMismatchErr);
        Assert.AreEqual(CustomerContractDeferral."Deferral Base Amount", CustomerContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralMidToEndOfMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing starts mid-month and ends at the last day of the month, the single deferral period has Number of Days equal to the remaining days.
        Initialize();

        // [GIVEN] Create customer contract with deferrals starting mid-month.
        CreateCustomerContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing covers mid-month to last day of the month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<-CY+CM>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify exactly 1 deferral period is created with Number of Days equal to the remaining days in the month and Amount equal to Deferral Base Amount.
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+CM>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, CustomerContractDeferral.Count, SingleDeferralMidToEndExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, CustomerContractDeferral."Number of Days", NumberOfDaysRemainingMismatchErr);
        Assert.AreEqual(CustomerContractDeferral."Deferral Base Amount", CustomerContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralStartToMidMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing starts on the 1st and ends mid-month, the single deferral period has Number of Days equal to the actual schedule days, not full calendar month days.
        Initialize();

        // [GIVEN] Create customer contract with deferrals starting on the 1st of the month.
        CreateCustomerContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers starts on the 1st to ends mid-month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+14D>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify exactly 1 deferral period is created with Number of Days = 15 and Amount equal to Deferral Base Amount.
        FirstDayOfBillingPeriod := CalcDate('<-CY>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, CustomerContractDeferral.Count, SingleDeferralStartToMidExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, CustomerContractDeferral."Number of Days", NumberOfDaysScheduleMismatchErr);
        Assert.AreEqual(CustomerContractDeferral."Deferral Base Amount", CustomerContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralMidToMidMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing starts mid-month and ends mid-month, the single deferral period has Number of Days equal to the date range, not partial month days.
        Initialize();

        // [GIVEN] Create customer contract with deferrals starting mid-month.
        CreateCustomerContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing covers starts mid-month to ends mid-month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<-CY+24D>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify exactly 1 deferral period is created with Number of Days = 11 and Amount equal to Deferral Base Amount
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+24D>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, CustomerContractDeferral.Count, SingleDeferralMidToMidExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, CustomerContractDeferral."Number of Days", NumberOfDaysDateRangeMismatchErr);
        Assert.AreEqual(CustomerContractDeferral."Deferral Base Amount", CustomerContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodFirstPartialMonthDeferralHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        ExpectedFirstMonthDays: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing starts mid-month and spans multiple months, the first deferral period has Number of Days equal to the remaining days in the start month
        Initialize();

        // [GIVEN] Create customer contract with deferrals starting mid-month.
        CreateCustomerContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing covers starts mid-month to spans multiple months and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<CY>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify multiple deferral periods are created and the first one has Number of Days equal to the remaining days in January
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        ExpectedFirstMonthDays := CalcDate('<CM>', FirstDayOfBillingPeriod) - FirstDayOfBillingPeriod + 1;
        Assert.IsTrue(CustomerContractDeferral.Count > 1, MultipleDeferralPeriodsExpectedErr);
        Assert.AreEqual(ExpectedFirstMonthDays, CustomerContractDeferral."Number of Days", FirstPartialMonthRemainingDaysMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodLastPartialMonthDeferralHasCorrectDays()
    var
        LastDayOfBillingPeriod: Date;
        ExpectedLastMonthDays: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing starts on 1st and ends mid-month in a later month, the last deferral period has Number of Days equal to the day-of-month of the end date.
        Initialize();

        // [GIVEN] A customer contract with deferrals starting on 1st.
        CreateCustomerContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers 1st to mid-month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+6M+19D>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify the last deferral period has Number of Days equal to the day-of-month of the billing end date.
        LastDayOfBillingPeriod := CalcDate('<-CY+6M+19D>', WorkDate());
        ExpectedLastMonthDays := Date2DMY(LastDayOfBillingPeriod, 1);
        CustomerContractDeferral.FindLast();
        Assert.AreEqual(ExpectedLastMonthDays, CustomerContractDeferral."Number of Days", LastPartialMonthDaysOfEndDateMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodFullMonthsDeferralHasCorrectDays()
    var
        DeferralCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing spans multiple full months (1st to last day), every deferral period has Number of Days equal to the calendar days in its respective month.
        Initialize();

        // [GIVEN] A customer contract with deferrals starting on 1st.
        CreateCustomerContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers 1st to last day of the month (full months only) and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+5M+CM>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify each deferral period has Number of Days equal to the calendar days in that month.
        DeferralCount := CustomerContractDeferral.Count;
        Assert.IsTrue(DeferralCount > 1, MultipleDeferralPeriodsExpectedErr);
        for i := 1 to DeferralCount do begin
            Assert.AreEqual(
                Date2DMY(CalcDate('<CM>', CustomerContractDeferral."Posting Date"), 1),
                CustomerContractDeferral."Number of Days",
                FullMonthDaysMismatchErr);
            if i < DeferralCount then
                CustomerContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodBothPartialMonthsDeferralHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedFirstMonthDays: Integer;
        ExpectedLastMonthDays: Integer;
        DeferralCount: Integer;
        i: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624087] When billing starts mid-month and ends mid-month in a later month, the first period uses remaining days, middle periods use full calendar days, and the last period uses day-of-month of end date.
        Initialize();

        // [GIVEN] A customer contract with deferrals starting on mid-month.
        CreateCustomerContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing covers partial first and last months and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<-CY+6M+19D>');
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Verify first partial month has Number of Days equal to remaining days in the month.
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+6M+19D>', WorkDate());
        ExpectedFirstMonthDays := CalcDate('<CM>', FirstDayOfBillingPeriod) - FirstDayOfBillingPeriod + 1;
        ExpectedLastMonthDays := Date2DMY(LastDayOfBillingPeriod, 1);
        DeferralCount := CustomerContractDeferral.Count;
        Assert.IsTrue(DeferralCount > 2, MultiplePartialDeferralPeriodsExpectedErr);
        Assert.AreEqual(ExpectedFirstMonthDays, CustomerContractDeferral."Number of Days", FirstPartialMonthDaysMismatchErr);
        CustomerContractDeferral.Next();

        // [THEN] Verify middle full months have Number of Days equal to calendar days in each month.
        for i := 2 to DeferralCount - 1 do begin
            Assert.AreEqual(
                Date2DMY(CalcDate('<CM>', CustomerContractDeferral."Posting Date"), 1),
                CustomerContractDeferral."Number of Days",
                FullMonthDaysMismatchErr);
            CustomerContractDeferral.Next();
        end;

        // [THEN] Verify last partial month has Number of Days equal to day-of-month of the end date.
        Assert.AreEqual(ExpectedLastMonthDays, CustomerContractDeferral."Number of Days", LastPartialMonthDaysMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,MessageHandler')]
    procedure GLAccountContractLinePostsToLineGLAccountWithoutDeferrals()
    var
        GLEntry: Record "G/L Entry";
        ExpectedAmount: Decimal;
    begin
        // [SCENARIO] When a contract line of type G/L Account is invoiced without contract deferrals,
        // the revenue is posted directly to the G/L account selected on the contract line instead of
        // the Customer Subscription Contract Account from the General Posting Setup.
        Initialize();

        // [GIVEN] A customer contract with a G/L Account contract line and contract deferrals disabled
        CreateCustomerContractWithGLAccountLine('<2M-CM>');
        ContractTestLibrary.DisableDeferralsForCustomerContract(CustomerContract, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] The Customer Subscription Contract Account is not set in the General Posting Setup
        GeneralPostingSetup.Get(Customer."Gen. Bus. Posting Group", GLAccount."Gen. Prod. Posting Group");
        GeneralPostingSetup."Cust. Sub. Contract Account" := '';
        GeneralPostingSetup.Modify(false);

        // [WHEN] The contract invoice is posted
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.CalcSums(Amount);
        ExpectedAmount := SalesLine.Amount;
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] No deferrals are created and the revenue is posted to the G/L account from the contract line
        CustomerContractDeferral.SetRange("Document No.", PostedDocumentNo);
        Assert.RecordIsEmpty(CustomerContractDeferral);
        GLEntry.SetRange("Document No.", PostedDocumentNo);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(-ExpectedAmount, GLEntry.Amount, RevenueNotPostedToLineGLAccountErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure GLAccountContractLineReleasesDeferralsToLineGLAccount()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        TotalDeferralCount: Integer;
    begin
        // [SCENARIO] When a contract line of type G/L Account is invoiced with contract deferrals,
        // the deferral entries carry the G/L account from the contract line and releasing them posts
        // to that account instead of the Customer Subscription Contract Account from the General Posting Setup.
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] A customer contract with a G/L Account contract line and contract deferrals enabled
        CreateCustomerContractWithGLAccountLine('<2M-CM>');
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] The Customer Subscription Contract Account is not set in the General Posting Setup
        GeneralPostingSetup.Get(Customer."Gen. Bus. Posting Group", GLAccount."Gen. Prod. Posting Group");
        GeneralPostingSetup."Cust. Sub. Contract Account" := '';
        GeneralPostingSetup.Modify(false);

        // [WHEN] The contract invoice is posted
        PostSalesDocumentAndFetchDeferrals();

        // [THEN] Every deferral entry carries the G/L account from the contract line
        TotalDeferralCount := CustomerContractDeferral.Count();
        CustomerContractDeferral.SetRange("G/L Account No.", GLAccount."No.");
        Assert.RecordCount(CustomerContractDeferral, TotalDeferralCount);
        Assert.AreNotEqual(0, TotalDeferralCount, DeferralsMissingLineGLAccountErr);
        CustomerContractDeferral.FindFirst();

        // [THEN] The invoice posting does not post to the G/L account from the contract line
        GLEntry.SetRange("Document No.", PostedDocumentNo);
        GLEntry.SetRange("G/L Account No.", GLAccount."No.");
        Assert.RecordIsEmpty(GLEntry);

        // [WHEN] The contract deferrals are released for the first deferral posting date
        PostingDate := CustomerContractDeferral."Posting Date";
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler

        // [THEN] The released amount is posted to the G/L account from the contract line
        CustomerContractDeferral.SetRange("G/L Account No.");
        CustomerContractDeferral.SetRange(Released, true);
        CustomerContractDeferral.CalcSums(Amount);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(CustomerContractDeferral.Amount, GLEntry.Amount, ReleasedAmountNotPostedToLineGLAccountErr);
        Assert.AreNotEqual(0, GLEntry.Amount, ReleasedAmountNotPostedToLineGLAccountErr);
    end;

    [Test]
    [HandlerFunctions('CreateCustomerBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure TestReleasingCustomerContractDeferralsKeepsSourceCurrency()
    var
        Currency: Record Currency;
        GLEntry: Record "G/L Entry";
        PostedSalesCrMemoHeader: Record "Sales Cr.Memo Header";
        SourceCodeSetup: Record "Source Code Setup";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        ExpectedSourceCurrencyAmount: Decimal;
        TotalSourceCurrencyAmount: Decimal;
    begin
        // [SCENARIO 653146] Customer contract deferral release entries retain the source currency of the originating invoice.
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] A foreign-currency customer contract invoice with contract deferrals.
        CreateCustomerContractWithDeferrals('<2M-CM>', false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostSalesDocumentAndFetchDeferrals();
        SalesInvoiceHeader.Get(PostedDocumentNo);
        Currency.Get(SalesInvoiceHeader."Currency Code");

        // [WHEN] The first customer contract deferral is released.
        PostingDate := CustomerContractDeferral."Posting Date";
        Commit();
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler

        // [THEN] Both release entries contain balanced source amounts based on the invoice currency factor.
        GLEntry.SetRange("Document No.", PostedDocumentNo);
        GLEntry.SetRange("Posting Date", PostingDate);
        GLEntry.SetRange("Subscription Contract No.", CustomerContractDeferral."Subscription Contract No.");
        Assert.RecordCount(GLEntry, 2);
        GLEntry.FindSet();
        repeat
            GLEntry.TestField("Source Currency Code", SalesInvoiceHeader."Currency Code");
            ExpectedSourceCurrencyAmount :=
                Round(
                    CurrExchRate.ExchangeAmtLCYToFCY(
                        SalesInvoiceHeader."Posting Date", SalesInvoiceHeader."Currency Code", GLEntry.Amount, SalesInvoiceHeader."Currency Factor"),
                    Currency."Amount Rounding Precision");
            Assert.AreEqual(ExpectedSourceCurrencyAmount, GLEntry."Source Currency Amount", 'The source currency amount must use the originating invoice currency factor.');
            TotalSourceCurrencyAmount += GLEntry."Source Currency Amount";
        until GLEntry.Next() = 0;
        Assert.AreEqual(0, TotalSourceCurrencyAmount, 'The released source currency amounts must balance.');

        // [WHEN] A foreign-currency credit memo is posted for the invoice.
        PostSalesCreditMemo();
        PostedSalesCrMemoHeader.Get(CorrectedDocumentNo);

        // [THEN] Its deferral release entries contain balanced source amounts based on the credit memo currency factor.
        Clear(TotalSourceCurrencyAmount);
        SourceCodeSetup.Get();
        GLEntry.Reset();
        GLEntry.SetRange("Document No.", CorrectedDocumentNo);
        GLEntry.SetRange("Source Code", SourceCodeSetup."Sub. Contr. Deferrals Release");
        GLEntry.SetRange("Subscription Contract No.", CustomerContractDeferral."Subscription Contract No.");
        Assert.RecordIsNotEmpty(GLEntry);
        GLEntry.FindSet();
        repeat
            GLEntry.TestField("Source Currency Code", PostedSalesCrMemoHeader."Currency Code");
            ExpectedSourceCurrencyAmount :=
                Round(
                    CurrExchRate.ExchangeAmtLCYToFCY(
                        PostedSalesCrMemoHeader."Posting Date", PostedSalesCrMemoHeader."Currency Code", GLEntry.Amount, PostedSalesCrMemoHeader."Currency Factor"),
                    Currency."Amount Rounding Precision");
            Assert.AreEqual(ExpectedSourceCurrencyAmount, GLEntry."Source Currency Amount", 'The source currency amount must use the originating credit memo currency factor.');
            TotalSourceCurrencyAmount += GLEntry."Source Currency Amount";
        until GLEntry.Next() = 0;
        Assert.AreEqual(0, TotalSourceCurrencyAmount, 'The released source currency amounts must balance.');
    end;

    #endregion Tests

    #region Procedures

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Customer Deferrals Test");
        ClearAll();
        GLSetup.Get();
        ContractTestLibrary.InitContractsApp();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Customer Deferrals Test");
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Customer Deferrals Test");
    end;

    local procedure CalculateNumberOfBillingMonths()
    var
        StartingDate: Date;
    begin
        SalesLine.SetRange("Document No.", BillingLine."Document No.");
        SalesLine.SetFilter("No.", '<>%1', '');
        SalesLine.FindSet();
        repeat
            StartingDate := SalesLine."Recurring Billing from";
            repeat
                TotalNumberOfMonths += 1;
                StartingDate := CalcDate('<1M>', StartingDate);
            until StartingDate > CalcDate('<CM>', SalesLine."Recurring Billing to");
        until SalesLine.Next() = 0;
    end;

    local procedure CreateBillingProposalAndCreateBillingDocuments(BillingDateFormula: Text; BillingToDateFormula: Text)
    begin
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, BillingDateFormula, BillingToDateFormula, '', Enum::"Service Partner"::Customer);
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Customer);
        BillingLine.SetRange("Billing Template Code", BillingTemplate.Code);
        BillingLine.SetRange(Partner, BillingLine.Partner::Customer);
        Codeunit.Run(Codeunit::"Create Billing Documents", BillingLine); // CreateCustomerBillingDocsContractPageHandler, MessageHandler
        BillingLine.FindLast();
        SalesHeader.Get(BillingLine.GetSalesDocumentTypeFromBillingDocumentType(), BillingLine."Document No.");
    end;

    local procedure CreateCustomerContractWithDeferrals(BillingDateFormula: Text; IsCustomerContractLCY: Boolean)
    begin
        CreateCustomerContractWithDeferrals(BillingDateFormula, IsCustomerContractLCY, 1, false);
    end;

    local procedure CreateCustomerContractWithDeferrals(BillingDateFormula: Text; IsCustomerContractLCY: Boolean; ServiceCommitmentCount: Integer; UseInvoicingItem: Boolean)
    var
        i: Integer;
    begin
        if IsCustomerContractLCY then
            ContractTestLibrary.CreateCustomerInLCY(Customer)
        else
            ContractTestLibrary.CreateCustomer(Customer);
        if UseInvoicingItem then
            ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Invoicing Item")
        else
            ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        Item.Validate("Unit Price", 1200);
        Item.Modify(false);

        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");

        ServiceObject.Validate(Quantity, 1);
        ServiceObject.SetHideValidationDialog(true);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(false);

        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate, '<1M>', 10, Enum::"Invoicing Via"::Contract, Enum::"Calculation Base Type"::"Item Price", false);
        ContractTestLibrary.CreateServiceCommitmentPackage(ServiceCommitmentPackage);
        for i := 1 to ServiceCommitmentCount do begin
            ContractTestLibrary.CreateServiceCommitmentPackageLine(ServiceCommitmentPackage.Code, ServiceCommitmentTemplate.Code, ServiceCommPackageLine);
            ContractTestLibrary.UpdateServiceCommitmentPackageLine(ServiceCommPackageLine, '<12M>', 10, '12M', '<1M>', Enum::"Service Partner"::Customer, Item."No.");
        end;

        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);
        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(CalcDate(BillingDateFormula, WorkDate()), ServiceCommitmentPackage);

        ContractTestLibrary.CreateCustomerContractAndCreateContractLinesForItems(CustomerContract, ServiceObject, Customer."No.");
    end;

    local procedure CreateCustomerContractWithGLAccountLine(BillingDateFormula: Text)
    var
        TempServiceCommitment: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateCustomerInLCY(Customer);
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        ContractTestLibrary.CreateServiceObjectForGLAccountWithServiceCommitments(ServiceObject, GLAccount, 1, 0, '<1M>', '<1M>', CalcDate(BillingDateFormula, WorkDate()), 1200);
        ServiceObject.SetHideValidationDialog(true);
        ServiceObject.Validate("End-User Customer No.", Customer."No.");
        ServiceObject.Modify(false);

        ContractTestLibrary.CreateCustomerContract(CustomerContract, Customer."No.");
        ContractTestLibrary.FillTempServiceCommitment(TempServiceCommitment, ServiceObject, CustomerContract);
        CustomerContract.CreateCustomerContractLinesFromServiceCommitments(TempServiceCommitment);
        ContractTestLibrary.SetGeneralPostingSetup(Customer."Gen. Bus. Posting Group", GLAccount."Gen. Prod. Posting Group", false, Enum::"Service Partner"::Customer);
        GeneralPostingSetup.Get(Customer."Gen. Bus. Posting Group", GLAccount."Gen. Prod. Posting Group");
        if GeneralPostingSetup."Sales Line Disc. Account" = '' then begin
            GeneralPostingSetup."Sales Line Disc. Account" := LibraryERM.CreateGLAccountNo();
            GeneralPostingSetup.Modify(false);
        end;
    end;

    local procedure CreateCustomerContractWithPositiveAndNegativeQuantityLines(NegativeLineCalculationBaseFactor: Decimal)
    var
        NegativeQtyServiceObject: Record "Subscription Header";
        SubscriptionLine: Record "Subscription Line";
        TempSubscriptionLine: Record "Subscription Line" temporary;
        CalculationBaseAmount: Decimal;
    begin
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        SubscriptionLine.SetRange("Subscription Header No.", ServiceObject."No.");
        SubscriptionLine.SetRange(Partner, SubscriptionLine.Partner::Customer);
        SubscriptionLine.FindFirst();
        CalculationBaseAmount := SubscriptionLine."Calculation Base Amount";
        PositiveQtyContractLineNo := SubscriptionLine."Subscription Contract Line No.";

        ContractTestLibrary.CreateServiceObjectForItem(NegativeQtyServiceObject, Item."No.");
        // Quantity validation rejects negative values; such subscriptions exist from contract extensions made before the Extend Contract page enforced it
        NegativeQtyServiceObject.Quantity := -1;
        NegativeQtyServiceObject.SetHideValidationDialog(true);
        NegativeQtyServiceObject.Validate("End-User Customer No.", Customer."No.");
        NegativeQtyServiceObject.Modify(false);
        NegativeQtyServiceObject.InsertServiceCommitmentsFromServCommPackage(CalcDate('<2M-CM>', WorkDate()), ServiceCommitmentPackage);

        SubscriptionLine.SetRange("Subscription Header No.", NegativeQtyServiceObject."No.");
        SubscriptionLine.FindFirst();
        SubscriptionLine.Validate("Calculation Base Amount", Round(CalculationBaseAmount * NegativeLineCalculationBaseFactor, GLSetup."Amount Rounding Precision"));
        SubscriptionLine.Modify(false);

        ContractTestLibrary.FillTempServiceCommitment(TempSubscriptionLine, NegativeQtyServiceObject, CustomerContract);
        CustomerContract.CreateCustomerContractLinesFromServiceCommitments(TempSubscriptionLine);
        SubscriptionLine.Get(SubscriptionLine."Entry No.");
        NegativeQtyContractLineNo := SubscriptionLine."Subscription Contract Line No.";
    end;

    local procedure CreateSalesDocumentsFromCustomerContractWODeferrals()
    var
        SubscriptionLine: Record "Subscription Line";
    begin
        CreateCustomerContractWithDeferrals('<2M-CM>', true);
        ContractTestLibrary.DisableDeferralsForCustomerContract(CustomerContract, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        SubscriptionLine.SetRange(Partner, SubscriptionLine.Partner::Customer);
        SubscriptionLine.SetRange("Subscription Contract No.", CustomerContract."No.");
        SubscriptionLine.ModifyAll("Create Contract Deferrals", Enum::"Create Contract Deferrals"::No);
    end;

    local procedure FetchAndTestUpdatedCustomerContractDeferral(CustomerDeferrals: Record "Cust. Sub. Contract Deferral")
    var
        UpdatedCustomerContractDeferral: Record "Cust. Sub. Contract Deferral";
    begin
        UpdatedCustomerContractDeferral.Get(CustomerDeferrals."Entry No.");
        Assert.AreNotEqual(PrevGLEntry, UpdatedCustomerContractDeferral."G/L Entry No.", 'G/L Entry No. is not properly assigned');
        TestSalesInvoiceDeferralsReleasedFields(UpdatedCustomerContractDeferral, PostingDate);
        TestGLEntryFields(UpdatedCustomerContractDeferral."G/L Entry No.", UpdatedCustomerContractDeferral);
        PrevGLEntry := UpdatedCustomerContractDeferral."G/L Entry No.";
    end;

    local procedure FetchCustomerContractDeferrals(DocumentNo: Code[20])
    begin
        CustomerContractDeferral.Reset();
        CustomerContractDeferral.SetRange("Document No.", DocumentNo);
        CustomerContractDeferral.FindFirst();
    end;

    local procedure ClearCorrectionDocumentNoFromBillingLines(CreditMemoDocumentNo: Code[20])
    var
        CrMemoBillingLine: Record "Billing Line";
    begin
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Customer);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", CreditMemoDocumentNo);
        CrMemoBillingLine.ModifyAll("Correction Document No.", '', false);
    end;

    local procedure GetCalculatedMonthAmountsForDeferrals(SourceDeferralBaseAmount: Decimal; NumberOfPeriods: Integer; FirstDayOfBillingPeriod: Date; LastDayOfBillingPeriod: Date; CalculateInLCY: Boolean)
    var
        DailyDefBaseAmount: Decimal;
        FirstMonthDays: Integer;
        LastMonthDays: Integer;
    begin
        DailyDefBaseAmount := SourceDeferralBaseAmount / (LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1);
        if not CalculateInLCY then begin
            DailyDefBaseAmount := CurrExchRate.ExchangeAmtFCYToLCY(SalesHeader."Posting Date", SalesHeader."Currency Code", DailyDefBaseAmount, SalesHeader."Currency Factor");
            SourceDeferralBaseAmount := CurrExchRate.ExchangeAmtFCYToLCY(SalesHeader."Posting Date", SalesHeader."Currency Code", SourceDeferralBaseAmount, SalesHeader."Currency Factor");
        end;
        FirstMonthDays := CalcDate('<CM>', FirstDayOfBillingPeriod) - FirstDayOfBillingPeriod + 1;
        FirstMonthDefBaseAmount := Round(FirstMonthDays * DailyDefBaseAmount, GLSetup."Amount Rounding Precision");
        LastMonthDays := Date2DMY(LastDayOfBillingPeriod, 1);
        LastMonthDefBaseAmount := Round(LastMonthDays * DailyDefBaseAmount, GLSetup."Amount Rounding Precision");
        MonthlyDefBaseAmount := Round((SourceDeferralBaseAmount - FirstMonthDefBaseAmount - LastMonthDefBaseAmount) / NumberOfPeriods, GLSetup."Amount Rounding Precision");
        LastMonthDefBaseAmount := SourceDeferralBaseAmount - MonthlyDefBaseAmount * NumberOfPeriods - FirstMonthDefBaseAmount;
    end;

    local procedure GetDeferralBaseAmount(): Decimal
    begin
        SalesLine.Get(BillingLine.GetPurchaseDocumentTypeFromBillingDocumentType(), BillingLine."Document No.", BillingLine."Document Line No.");
        exit(SalesLine.Amount);
    end;

    local procedure GetGLEntryAmountFromAccountNo(var GlEntryAmount: Decimal; GLAccountNo: Code[20])
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.CalcSums(Amount);
        GlEntryAmount := GLEntry.Amount;
    end;

    local procedure MockBillingLineForSalesLineAndSubscriptionLine(var BillingLine2: Record "Billing Line"; SalesLine2: Record "Sales Line"; SubscriptionLine: Record "Subscription Line")
    begin
        BillingLine2.InitNewBillingLine();
        BillingLine2."Document Type" := BillingLine2.GetBillingDocumentTypeFromSalesDocumentType(SalesLine2."Document Type");
        BillingLine2."Document No." := SalesLine2."Document No.";
        BillingLine2."Document Line No." := SalesLine2."Line No.";
        BillingLine2."Subscription Line Entry No." := SubscriptionLine."Entry No.";
        BillingLine2."Subscription Contract No." := SubscriptionLine."Subscription Contract No.";
        BillingLine2.Insert(false);
    end;

    local procedure MockSalesLine(var SalesLine2: Record "Sales Line")
    var
        SalesHeader2: Record "Sales Header";
    begin
        SalesHeader2.Init();
        SalesHeader2."Document Type" := SalesLine2."Document Type"::Invoice;
        SalesHeader2.Insert(true);
        SalesLine2.Init();
        SalesLine2."Document Type" := SalesLine2."Document Type"::Invoice;
        SalesLine2."Document No." := SalesHeader2."No.";
        SalesLine2."Line No." := 10000;
        SalesLine2.Insert(false);
    end;

    local procedure MockSubscriptionContract(var CustomerSubscriptionContract: Record "Customer Subscription Contract")
    begin
        CustomerSubscriptionContract.Init();
        CustomerSubscriptionContract.Insert(true);
    end;

    local procedure MockSubscriptionLineForContract(var SubscriptionLine: Record "Subscription Line"; ContractNo: Code[20])
    var
        ServiceObject2: Record "Subscription Header";
    begin
        ServiceObject2.Init();
        ServiceObject2.Insert(true);
        SubscriptionLine.Init();
        SubscriptionLine."Subscription Header No." := ServiceObject2."No.";
        SubscriptionLine."Entry No." := 0;
        SubscriptionLine.Partner := SubscriptionLine.Partner::Customer;
        SubscriptionLine."Subscription Contract No." := ContractNo;
        SubscriptionLine.Insert(false);
    end;

    local procedure PostSalesCreditMemo()
    var
        ReasonCode: Record "Reason Code";
    begin
        CorrectPostedSalesInvoice.CreateCreditMemoCopyDocument(SalesInvoiceHeader, SalesCrMemoHeader);
        LibraryERM.CreateReasonCode(ReasonCode);
        SalesCrMemoHeader.Validate("Reason Code", ReasonCode.Code);
        SalesCrMemoHeader.Modify(true);
        CorrectedDocumentNo := LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true);
    end;

    local procedure PostSalesCreditMemoAndFetchDeferrals()
    begin
        SalesInvoiceDeferral.SetRange("Document No.", PostedDocumentNo);
        SalesInvoiceDeferral.FindFirst();
        PostSalesCreditMemo();
        SalesCrMemoDeferral.SetRange("Document No.", CorrectedDocumentNo);
        SalesCrMemoDeferral.FindFirst();
    end;

    local procedure PostSalesDocumentAndFetchDeferrals()
    begin
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        FetchCustomerContractDeferrals(PostedDocumentNo);
    end;

    local procedure PostSalesDocumentAndGetSalesInvoice()
    begin
        PostedDocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        SalesInvoiceHeader.Get(PostedDocumentNo);
    end;

    local procedure PostSalesInvoiceWithSharedContractLine(var FirstInvoiceLineNo: Integer; var SecondInvoiceLineNo: Integer)
    var
        InvoiceBillingLine: Record "Billing Line";
        SharedContractLineNo: Integer;
    begin
        CreateCustomerContractWithDeferrals('<2M-CM>', true, 2, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        InvoiceBillingLine.SetRange(Partner, InvoiceBillingLine.Partner::Customer);
        InvoiceBillingLine.SetRange("Document Type", InvoiceBillingLine."Document Type"::Invoice);
        InvoiceBillingLine.SetRange("Document No.", SalesHeader."No.");
        InvoiceBillingLine.FindFirst();
        SharedContractLineNo := InvoiceBillingLine."Subscription Contract Line No.";
        InvoiceBillingLine.ModifyAll("Subscription Contract Line No.", SharedContractLineNo, false);
        PostSalesDocumentAndGetSalesInvoice();
        SalesInvoiceLine.SetRange("Document No.", SalesInvoiceHeader."No.");
        SalesInvoiceLine.SetRange("Subscription Contract Line No.", SharedContractLineNo);
        SalesInvoiceLine.FindFirst();
        FirstInvoiceLineNo := SalesInvoiceLine."Line No.";
        SalesInvoiceLine.FindLast();
        SecondInvoiceLineNo := SalesInvoiceLine."Line No.";
        Assert.AreNotEqual(FirstInvoiceLineNo, SecondInvoiceLineNo, 'The invoice must contain two lines for the same contract line.');
    end;

    local procedure PostCorrectiveSalesCreditMemoForInvoiceLine(InvoiceLineNo: Integer): Code[20]
    var
        CrMemoBillingLine: Record "Billing Line";
        CrMemoSalesLine: Record "Sales Line";
        LineNosToDelete: List of [Integer];
        LineNo: Integer;
    begin
        CreateCorrectiveSalesCreditMemo(false);
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Customer);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        CrMemoBillingLine.SetRange("Correction Document Line No.", InvoiceLineNo);
        Assert.RecordIsNotEmpty(CrMemoBillingLine);
        CrMemoBillingLine.SetFilter("Correction Document Line No.", '<>%1', InvoiceLineNo);
        if CrMemoBillingLine.FindSet() then
            repeat
                if not LineNosToDelete.Contains(CrMemoBillingLine."Document Line No.") then
                    LineNosToDelete.Add(CrMemoBillingLine."Document Line No.");
            until CrMemoBillingLine.Next() = 0;
        foreach LineNo in LineNosToDelete do
            if CrMemoSalesLine.Get(SalesCrMemoHeader."Document Type", SalesCrMemoHeader."No.", LineNo) then
                CrMemoSalesLine.Delete(true);
        exit(LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true));
    end;

    local procedure VerifyCustomerInvoiceLineDeferralsReversed(InvoiceLineNoFilter: Text; CreditMemoNo: Code[20])
    var
        InvoiceDeferral: Record "Cust. Sub. Contract Deferral";
        CreditMemoDeferral: Record "Cust. Sub. Contract Deferral";
    begin
        InvoiceDeferral.SetRange("Document Type", InvoiceDeferral."Document Type"::Invoice);
        InvoiceDeferral.SetRange("Document No.", SalesInvoiceHeader."No.");
        InvoiceDeferral.SetFilter("Document Line No.", InvoiceLineNoFilter);
        Assert.RecordIsNotEmpty(InvoiceDeferral);
        CreditMemoDeferral.SetRange("Document Type", CreditMemoDeferral."Document Type"::"Credit Memo");
        CreditMemoDeferral.SetRange("Document No.", CreditMemoNo);
        Assert.RecordCount(CreditMemoDeferral, InvoiceDeferral.Count());
        InvoiceDeferral.CalcSums(Amount);
        CreditMemoDeferral.CalcSums(Amount);
        Assert.AreEqual(-InvoiceDeferral.Amount, CreditMemoDeferral.Amount, 'The credit memo must reverse the deferrals of its invoice lines once.');
        InvoiceDeferral.SetRange(Released, false);
        Assert.RecordIsEmpty(InvoiceDeferral);
        CreditMemoDeferral.SetRange(Released, false);
        Assert.RecordIsEmpty(CreditMemoDeferral);
    end;

    local procedure CreateCorrectiveSalesCreditMemo(ExactCostReversalMandatory: Boolean)
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        // The invoice is no longer fully open after the first partial credit memo, so CreateCreditMemoCopyDocument would not create another one.
        Clear(SalesCrMemoHeader);
        SalesCrMemoHeader."Document Type" := SalesCrMemoHeader."Document Type"::"Credit Memo";
        SalesCrMemoHeader.Insert(true);
        CopyDocumentMgt.SetPropertiesForCorrectiveCreditMemo(true);
        if not ExactCostReversalMandatory then
            CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        CopyDocumentMgt.CopySalesDocForInvoiceCancelling(SalesInvoiceHeader."No.", SalesCrMemoHeader);
        ContractTestLibrary.SetReasonCode(SalesCrMemoHeader);
    end;

    local procedure PostCorrectiveSalesCreditMemoForContractLine(ContractLineNo: Integer; ExactCostReversalMandatory: Boolean): Code[20]
    var
        CrMemoBillingLine: Record "Billing Line";
        CrMemoSalesLine: Record "Sales Line";
        LineNosToDelete: List of [Integer];
        LineNo: Integer;
    begin
        CreateCorrectiveSalesCreditMemo(ExactCostReversalMandatory);
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Customer);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", SalesCrMemoHeader."No.");
        CrMemoBillingLine.SetRange("Subscription Contract Line No.", ContractLineNo);
        Assert.RecordIsNotEmpty(CrMemoBillingLine);
        CrMemoBillingLine.SetFilter("Subscription Contract Line No.", '<>%1', ContractLineNo);
        if CrMemoBillingLine.FindSet() then
            repeat
                if not LineNosToDelete.Contains(CrMemoBillingLine."Document Line No.") then
                    LineNosToDelete.Add(CrMemoBillingLine."Document Line No.");
            until CrMemoBillingLine.Next() = 0;
        foreach LineNo in LineNosToDelete do
            if CrMemoSalesLine.Get(SalesCrMemoHeader."Document Type", SalesCrMemoHeader."No.", LineNo) then
                CrMemoSalesLine.Delete(true);
        exit(LibrarySales.PostSalesDocument(SalesCrMemoHeader, true, true));
    end;

    local procedure CountDeferralsReleaseGLEntries(): Integer
    var
        GLEntry: Record "G/L Entry";
        SourceCodeSetup: Record "Source Code Setup";
    begin
        SourceCodeSetup.Get();
        GLEntry.SetRange("Source Code", SourceCodeSetup."Sub. Contr. Deferrals Release");
        exit(GLEntry.Count());
    end;

    local procedure VerifyCustomerContractLineDeferralsReversed(ContractLineNo: Integer; CreditMemoNo: Code[20])
    var
        InvoiceDeferral: Record "Cust. Sub. Contract Deferral";
        CreditMemoDeferral: Record "Cust. Sub. Contract Deferral";
    begin
        InvoiceDeferral.SetRange("Document Type", InvoiceDeferral."Document Type"::Invoice);
        InvoiceDeferral.SetRange("Document No.", SalesInvoiceHeader."No.");
        InvoiceDeferral.SetRange("Subscription Contract Line No.", ContractLineNo);
        Assert.RecordIsNotEmpty(InvoiceDeferral);

        CreditMemoDeferral.SetRange("Document Type", CreditMemoDeferral."Document Type"::"Credit Memo");
        CreditMemoDeferral.SetRange("Document No.", CreditMemoNo);
        CreditMemoDeferral.SetRange("Subscription Contract Line No.", ContractLineNo);
        Assert.RecordCount(CreditMemoDeferral, InvoiceDeferral.Count());

        InvoiceDeferral.SetRange(Released, false);
        Assert.RecordIsEmpty(InvoiceDeferral);
        CreditMemoDeferral.SetRange(Released, false);
        Assert.RecordIsEmpty(CreditMemoDeferral);
    end;

    local procedure ReleaseCustomerContractDeferralsOfDocument(DocumentNoFilter: Text)
    var
        DocumentDeferral: Record "Cust. Sub. Contract Deferral";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        DocumentDeferral.SetFilter("Document No.", DocumentNoFilter);
        DocumentDeferral.SetCurrentKey("Posting Date");
        DocumentDeferral.FindLast();
        PostingDate := DocumentDeferral."Posting Date";
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler
    end;

    local procedure SetPostingAllowTo(PostingTo: Date)
    begin
        if UserSetup.Get(UserId) then begin
            UserSetup."Allow Posting From" := 0D;
            UserSetup."Allow Posting To" := PostingTo;
            UserSetup.Modify(false);
        end;
        GLSetup.Get();
        GLSetup."Allow Posting From" := 0D;
        GLSetup."Allow Posting To" := PostingTo;
        GLSetup.Modify(false);
    end;

    local procedure SetSalesDocumentAndCustomerContractDeferrals(BillingDateFormula: Text; BillingToDateFormula: Text; CalculateInLCY: Boolean; NumberOfPeriods: Integer; var CustomerDeferralCount: Integer)
    begin
        CreateCustomerContractWithDeferrals(BillingDateFormula, true);
        CreateBillingProposalAndCreateBillingDocuments(BillingDateFormula, BillingToDateFormula);

        DeferralBaseAmount := GetDeferralBaseAmount();
        PostSalesDocumentAndFetchDeferrals();
        CustomerDeferralCount := CustomerContractDeferral.Count;
        GetCalculatedMonthAmountsForDeferrals(DeferralBaseAmount, NumberOfPeriods, CalcDate(BillingDateFormula, WorkDate()), CalcDate(BillingToDateFormula, WorkDate()), CalculateInLCY);
    end;

    local procedure TestCustomerContractDeferralsFields()
    begin
        CustomerContractDeferral.TestField("Subscription Contract No.", BillingLine."Subscription Contract No.");
        CustomerContractDeferral.TestField("Document No.", PostedDocumentNo);
        CustomerContractDeferral.TestField("Customer No.", SalesHeader."Sell-to Customer No.");
        CustomerContractDeferral.TestField("Bill-to Customer No.", SalesHeader."Bill-to Customer No.");
        CustomerContractDeferral.TestField("Document Posting Date", SalesHeader."Posting Date");
    end;

    local procedure TestGLEntryFields(EntryNo: Integer; UpdatedCustomerContractDeferral: Record "Cust. Sub. Contract Deferral")
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.Get(EntryNo);
        GLEntry.TestField("Document No.", UpdatedCustomerContractDeferral."Document No.");
        GLEntry.TestField("Dimension Set ID", UpdatedCustomerContractDeferral."Dimension Set ID");
        GLEntry.TestField("Subscription Contract No.", UpdatedCustomerContractDeferral."Subscription Contract No.");
    end;

    local procedure TestSalesInvoiceDeferralsReleasedFields(DeferralsToTest: Record "Cust. Sub. Contract Deferral"; DocumentPostingDate: Date)
    begin
        DeferralsToTest.TestField("Release Posting Date", DocumentPostingDate);
        DeferralsToTest.TestField(Released, true);
    end;

    local procedure VerifyCustomerDeferralGLEntries(DocumentNoFilter: Text; ExpectedContractAccountAmount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GeneralPostingSetup.Get(Customer."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        GLEntry.SetFilter("Document No.", DocumentNoFilter);
        GLEntry.SetRange("G/L Account No.", GeneralPostingSetup."Cust. Sub. Contr. Def Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, DeferralAccountNotClearedErr);
        GLEntry.SetRange("G/L Account No.", GeneralPostingSetup."Cust. Sub. Contract Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(ExpectedContractAccountAmount, GLEntry.Amount, ContractAccountAmountMismatchErr);
    end;

    local procedure VerifyCustomerDeferralSignsPerContractLine(DocumentNo: Code[20])
    var
        DocumentDeferral: Record "Cust. Sub. Contract Deferral";
    begin
        DocumentDeferral.SetRange("Document No.", DocumentNo);
        DocumentDeferral.SetRange("Subscription Contract Line No.", PositiveQtyContractLineNo);
        Assert.RecordIsNotEmpty(DocumentDeferral);
        DocumentDeferral.SetFilter(Amount, '>=0');
        Assert.IsTrue(DocumentDeferral.IsEmpty(), PositiveLineDeferralSignErr);

        DocumentDeferral.SetRange(Amount);
        DocumentDeferral.SetRange("Subscription Contract Line No.", NegativeQtyContractLineNo);
        Assert.RecordIsNotEmpty(DocumentDeferral);
        DocumentDeferral.SetFilter(Amount, '<=0');
        Assert.IsTrue(DocumentDeferral.IsEmpty(), NegativeLineDeferralSignErr);
    end;

    local procedure VerifyCustomerDeferralsOffsetForContractLine(InvoiceNo: Code[20]; CreditMemoNo: Code[20]; ContractLineNo: Integer)
    var
        DocumentDeferral: Record "Cust. Sub. Contract Deferral";
    begin
        DocumentDeferral.SetRange("Subscription Contract Line No.", ContractLineNo);
        DocumentDeferral.SetRange("Document No.", CreditMemoNo);
        Assert.RecordIsNotEmpty(DocumentDeferral);
        DocumentDeferral.SetFilter("Document No.", '%1|%2', InvoiceNo, CreditMemoNo);
        DocumentDeferral.CalcSums(Amount);
        Assert.AreEqual(0, DocumentDeferral.Amount, DeferralsNotOffsetErr);
    end;

    local procedure VerifyCustomerDeferralsOffsetPerContractLine(InvoiceNo: Code[20]; CreditMemoNo: Code[20])
    begin
        VerifyCustomerDeferralsOffsetForContractLine(InvoiceNo, CreditMemoNo, PositiveQtyContractLineNo);
        VerifyCustomerDeferralsOffsetForContractLine(InvoiceNo, CreditMemoNo, NegativeQtyContractLineNo);
    end;

    #endregion Procedures

    #region Handlers

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [ModalPageHandler]
    procedure CreateCustomerBillingDocsContractPageHandler(var CreateCustomerBillingDocs: TestPage "Create Customer Billing Docs")
    begin
        CreateCustomerBillingDocs.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure ExchangeRateSelectionModalPageHandler(var ExchangeRateSelectionPage: TestPage "Exchange Rate Selection")
    begin
        ExchangeRateSelectionPage.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure ContractDeferralsReleaseRequestPageHandler(var ContractDeferralsRelease: TestRequestPage "Contract Deferrals Release")
    begin
        ContractDeferralsRelease.PostingDateReq.SetValue(PostingDate);
        ContractDeferralsRelease.PostUntilDateReq.SetValue(PostingDate);
        ContractDeferralsRelease.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedConfirm(ConfirmQuestionLbl, Question);
        Reply := true;
    end;

    #endregion Handlers
}
#pragma warning restore AA0210
