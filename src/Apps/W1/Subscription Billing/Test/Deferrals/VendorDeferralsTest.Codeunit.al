namespace Microsoft.SubscriptionBilling;

using Microsoft.Finance.Currency;
using Microsoft.Finance.Deferral;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.AuditCodes;
using Microsoft.Inventory.Item;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Utilities;
using System.Security.User;

#pragma warning disable AA0210
codeunit 139913 "Vendor Deferrals Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    Access = Internal;

    var
        BillingLine: Record "Billing Line";
        BillingTemplate: Record "Billing Template";
        CurrExchRate: Record "Currency Exchange Rate";
        LineGLAccount: Record "G/L Account";
        GLSetup: Record "General Ledger Setup";
        GeneralPostingSetup: Record "General Posting Setup";
        Item: Record Item;
        ItemServCommitmentPackage: Record "Item Subscription Package";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PurchInvLine: Record "Purch. Inv. Line";
        PurchaseCrMemoHeader: Record "Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ServiceCommPackageLine: Record "Subscription Package Line";
        ServiceCommitmentPackage: Record "Subscription Package";
        ServiceCommitmentTemplate: Record "Sub. Package Line Template";
        ServiceObject: Record "Subscription Header";
        UserSetup: Record "User Setup";
        Vendor: Record Vendor;
        VendorContract: Record "Vendor Subscription Contract";
        PurchaseCrMemoDeferral: Record "Vend. Sub. Contract Deferral";
        PurchaseInvoiceDeferral: Record "Vend. Sub. Contract Deferral";
        VendorContractDeferral: Record "Vend. Sub. Contract Deferral";
        Assert: Codeunit Assert;
        ContractTestLibrary: Codeunit "Contract Test Library";
        CorrectPostedPurchaseInvoice: Codeunit "Correct Posted Purch. Invoice";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryERM: Codeunit "Library - ERM";
        CorrectedDocumentNo: Code[20];
        PostedDocumentNo: Code[20];
        PostingDate: Date;
        DeferralBaseAmount: Decimal;
        FirstMonthDefBaseAmount: Decimal;
        LastMonthDefBaseAmount: Decimal;
        MonthlyDefBaseAmount: Decimal;
        NegativeQtyContractLineNo: Integer;
        PositiveQtyContractLineNo: Integer;
        PrevGLEntry: Integer;
        TotalNumberOfMonths: Integer;
        VendorDeferralsCount: Integer;
        IsInitialized: Boolean;
        ReleasedContractDeferralErr: Label 'Released Contract Deferrals were not reversed properly';
        AmountNotMovedFromDeferralsAccountErr: Label 'Amount was not moved from Deferrals Account to Contract Account';
        CostNotPostedToLineGLAccountErr: Label 'The cost must be posted directly to the G/L account selected on the contract line when no contract deferrals are created.';
        DeferralsMissingLineGLAccountErr: Label 'Every deferral entry must carry the G/L account from the contract line.';
        ReleasedAmountNotPostedToLineGLAccountErr: Label 'Releasing the contract deferrals must post to the G/L account selected on the contract line.';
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
        ContractAccountAmountMismatchErr: Label 'The released deferrals must post the cost of each line with its own sign to the contract account.';
        DeferralAccountNotClearedErr: Label 'The contract deferral account must net to zero once all deferrals are released.';
        DeferralsNotOffsetErr: Label 'The credit memo deferrals must offset the invoice deferrals of the same contract line.';
        NegativeLineDeferralSignErr: Label 'The deferrals of the negative-quantity line must be negative.';
        PositiveLineDeferralSignErr: Label 'The deferrals of the positive line must be positive.';
        UnexpectedDocumentTypeErr: Label 'Unexpected type of the created billing document.';

    #region Tests

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForFullYearFCY()
    var
        i: Integer;
        VendorDeferralCount: Integer;
    begin
        Initialize();
        SetPurchDocumentAndVendorContractDeferrals('<-CY+14D>', '<CY+14D>', false, 11, VendorDeferralCount);
        for i := 1 to VendorDeferralCount do begin
            TestVendorContractDeferralsFields();
            VendorContractDeferral.TestField("Deferral Base Amount", Round(CurrExchRate.ExchangeAmtFCYToLCY(
                                                    PurchaseHeader."Posting Date",
                                                    PurchaseHeader."Currency Code",
                                                    DeferralBaseAmount,
                                                    PurchaseHeader."Currency Factor"), GLSetup."Amount Rounding Precision"));
            case i of
                1:
                    begin
                        VendorContractDeferral.TestField(Amount, FirstMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 17);
                    end;
                VendorDeferralCount:
                    begin
                        VendorContractDeferral.TestField(Amount, LastMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 14);
                    end;
                else begin
                    VendorContractDeferral.TestField(Amount, MonthlyDefBaseAmount);
                    VendorContractDeferral.TestField("Number of Days", CalcDate('<CM>', VendorContractDeferral."Posting Date").Day());
                end;
            end;
            VendorContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForFullYearLCY()
    var
        i: Integer;
        VendorDeferralCount: Integer;
    begin
        Initialize();
        SetPurchDocumentAndVendorContractDeferrals('<-CY+14D>', '<CY+14D>', true, 11, VendorDeferralCount);
        for i := 1 to VendorDeferralCount do begin
            TestVendorContractDeferralsFields();
            VendorContractDeferral.TestField("Deferral Base Amount", DeferralBaseAmount);
            case i of
                1:
                    begin
                        VendorContractDeferral.TestField(Amount, FirstMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 17);
                    end;
                VendorDeferralCount:
                    begin
                        VendorContractDeferral.TestField(Amount, LastMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 14);
                    end;
                else begin
                    VendorContractDeferral.TestField(Amount, MonthlyDefBaseAmount);
                    VendorContractDeferral.TestField("Number of Days", CalcDate('<CM>', VendorContractDeferral."Posting Date").Day());
                end;
            end;
            VendorContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForPartialYearFCY()
    var
        i: Integer;
        VendorDeferralCount: Integer;
    begin
        Initialize();
        SetPurchDocumentAndVendorContractDeferrals('<-CY+14D>', '<CY-1M-9D>', false, 9, VendorDeferralCount);
        for i := 1 to VendorDeferralCount do begin
            TestVendorContractDeferralsFields();
            VendorContractDeferral.TestField("Deferral Base Amount", CurrExchRate.ExchangeAmtFCYToLCY(
                                                    PurchaseHeader."Posting Date",
                                                    PurchaseHeader."Currency Code",
                                                    DeferralBaseAmount,
                                                    PurchaseHeader."Currency Factor"));
            case i of
                1:
                    begin
                        VendorContractDeferral.TestField(Amount, FirstMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 17);
                    end;
                VendorDeferralCount:
                    begin
                        VendorContractDeferral.TestField(Amount, LastMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 21);
                    end;
                else begin
                    VendorContractDeferral.TestField(Amount, MonthlyDefBaseAmount);
                    VendorContractDeferral.TestField("Number of Days", CalcDate('<CM>', VendorContractDeferral."Posting Date").Day());
                end;
            end;
            VendorContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsNotOnFirstDayInMonthCalculatedForPartialYearLCY()
    var
        i: Integer;
        VendorDeferralCount: Integer;
    begin
        Initialize();
        SetPurchDocumentAndVendorContractDeferrals('<-CY+14D>', '<CY-1M-9D>', true, 9, VendorDeferralCount);
        for i := 1 to VendorDeferralCount do begin
            TestVendorContractDeferralsFields();
            VendorContractDeferral.TestField("Deferral Base Amount", DeferralBaseAmount);
            case i of
                1:
                    begin
                        VendorContractDeferral.TestField(Amount, FirstMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 17);
                    end;
                VendorDeferralCount:
                    begin
                        VendorContractDeferral.TestField(Amount, LastMonthDefBaseAmount);
                        VendorContractDeferral.TestField("Number of Days", 21);
                    end;
                else begin
                    VendorContractDeferral.TestField(Amount, MonthlyDefBaseAmount);
                    VendorContractDeferral.TestField("Number of Days", CalcDate('<CM>', VendorContractDeferral."Posting Date").Day());
                end;
            end;
            VendorContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsOnFirstDayInMonthCalculatedForFullYearLCY()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<-CY>', true);
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<CY>');

        PostPurchDocumentAndFetchDeferrals();
        repeat
            TestVendorContractDeferralsFields();
            VendorContractDeferral.TestField(Amount, 10);
            VendorContractDeferral.TestField("Deferral Base Amount", 120);
            VendorContractDeferral.TestField("Number of Days", CalcDate('<CM>', VendorContractDeferral."Posting Date").Day());
        until VendorContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler,ExchangeRateSelectionModalPageHandler')]
    procedure CheckContractDeferralsWhenStartDateIsOnFirstDayInMonthCalculatedForFullYearFCY()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<-CY>', false);
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<CY>');
        DeferralBaseAmount := GetDeferralBaseAmount();
        PostPurchDocumentAndFetchDeferrals();
        repeat
            TestVendorContractDeferralsFields();
            VendorContractDeferral.TestField(Amount, Round(CurrExchRate.ExchangeAmtFCYToLCY(
                                                    PurchaseHeader."Posting Date",
                                                    PurchaseHeader."Currency Code",
                                                    5,
                                                    PurchaseHeader."Currency Factor"), GLSetup."Amount Rounding Precision"));
            VendorContractDeferral.TestField("Deferral Base Amount", Round(CurrExchRate.ExchangeAmtFCYToLCY(
                                                    PurchaseHeader."Posting Date",
                                                    PurchaseHeader."Currency Code",
                                                    60,
                                                    PurchaseHeader."Currency Factor"), GLSetup."Amount Rounding Precision"));
            VendorContractDeferral.TestField("Number of Days", CalcDate('<CM>', VendorContractDeferral."Posting Date").Day());
        until VendorContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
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

        // [GIVEN] A vendor contract with deferrals starting on Jan 1
        CreateVendorContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing from Jan 1 to Jul 23 (partial last month) and document is posted
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+6M+22D>');
        PostPurchDocumentAndFetchDeferrals();

        DeferralCount := VendorContractDeferral.Count;
        TotalDeferralBaseAmount := VendorContractDeferral."Deferral Base Amount";
        LastDayOfBillingPeriod := CalcDate('<-CY+6M+22D>', WorkDate());

        // [THEN] 7 deferral periods are created (Jan through Jul)
        Assert.AreEqual(7, DeferralCount, 'Expected 7 deferral periods for Jan to Jul billing.');

        // Use the first full-month deferral amount as reference; verify all other full months match it
        FullMonthAmount := VendorContractDeferral.Amount;

        // [THEN] The first 6 full-month periods have equal amounts and full month Number of Days
        for i := 1 to DeferralCount - 1 do begin
            Assert.AreEqual(FullMonthAmount, VendorContractDeferral.Amount, 'Full month deferrals should have equal amounts.');
            VendorContractDeferral.TestField("Number of Days", Date2DMY(CalcDate('<CM>', VendorContractDeferral."Posting Date"), 1));
            VendorContractDeferral.Next();
        end;

        // [THEN] Last partial month has a different (day-proportioned) amount and correct Number of Days
        Assert.AreNotEqual(FullMonthAmount, VendorContractDeferral.Amount, 'Partial last month should have a different amount than full months.');
        VendorContractDeferral.TestField("Number of Days", Date2DMY(LastDayOfBillingPeriod, 1));

        // [THEN] Sum of all deferral amounts equals the total deferral base amount
        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", PostedDocumentNo);
        VendorContractDeferral.CalcSums(Amount);
        Assert.AreEqual(TotalDeferralBaseAmount, VendorContractDeferral.Amount, 'Sum of deferral amounts must equal the deferral base amount.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure DeferralsAreCorrectAfterPostingPartialPurchCreditMemo()
    begin
        Initialize();
        // [SCENARIO] Making sure that Credit Memo Deferrals are created only for existing Credit Memo Lines
        // [SCENARIO] Posted Invoice contains two lines connected for a contract.
        // [SCENARIO] Credit Memo is created for Posted Invoice and one of the lines in a credit memo is deleted.
        // [SCENARIO] Deferral Entries releasing a single invoice line should be created and not for all invoice lines

        // [GIVEN] Contract has been created and the billing proposal with non posted contract invoice
        CreateVendorContractWithDeferrals('<2M-CM>', true, 2);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] Post the contract invoice and a credit memo crediting only the first invoice line
        PostPurchDocumentAndGetPurchInvoice();
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader.Modify(false);
        PurchInvLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchInvLine.SetFilter("Subscription Contract Line No.", '<>0');
        PurchInvLine.FindLast();
        PurchaseLine.SetRange("Document No.", PurchaseCrMemoHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.FindLast();
        PurchaseLine.Delete(false);
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        // [THEN] Matching Deferral entries have been created for the first invoice line but not for the second invoice line
        FetchVendorContractDeferrals(CorrectedDocumentNo);
        PurchInvLine.FindFirst();
        VendorContractDeferral.SetRange("Subscription Contract Line No.", PurchInvLine."Subscription Contract Line No.");
        Assert.RecordIsNotEmpty(VendorContractDeferral);
        PurchInvLine.FindLast();
        VendorContractDeferral.SetRange("Subscription Contract Line No.", PurchInvLine."Subscription Contract Line No.");
        Assert.RecordIsEmpty(VendorContractDeferral);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure SecondPartialPurchCreditMemoReversesDeferralsOfItsContractLine()
    var
        FirstContractLineNo: Integer;
        SecondContractLineNo: Integer;
        FirstCreditMemoNo: Code[20];
        SecondCreditMemoNo: Code[20];
    begin
        // [SCENARIO] A vendor contract invoice with deferrals for two contract lines is credited in two steps, each corrective credit memo crediting one contract line.
        // [SCENARIO] Each credit memo reverses the deferrals of exactly the contract line it credits.
        Initialize();

        // [GIVEN] Posted contract invoice with deferrals for two contract lines
        CreateVendorContractWithDeferrals('<2M-CM>', true, 2);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PurchInvLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchInvLine.SetFilter("Subscription Contract Line No.", '<>0');
        PurchInvLine.FindFirst();
        FirstContractLineNo := PurchInvLine."Subscription Contract Line No.";
        PurchInvLine.FindLast();
        SecondContractLineNo := PurchInvLine."Subscription Contract Line No.";
        Assert.AreNotEqual(FirstContractLineNo, SecondContractLineNo, 'The invoice must contain two different contract lines.');

        // [GIVEN] First corrective credit memo crediting only the first contract line has been posted
        FirstCreditMemoNo := PostCorrectivePurchCreditMemoForContractLine(FirstContractLineNo);
        VerifyVendorContractLineDeferralsReversed(FirstContractLineNo, FirstCreditMemoNo);

        // [WHEN] Second corrective credit memo crediting only the second contract line is posted
        SecondCreditMemoNo := PostCorrectivePurchCreditMemoForContractLine(SecondContractLineNo);

        // [THEN] A new credit memo is created
        Assert.AreNotEqual(FirstCreditMemoNo, SecondCreditMemoNo, 'A new credit memo must be posted.');

        // [THEN] The second credit memo reverses and releases the deferrals of the second contract line
        VerifyVendorContractLineDeferralsReversed(SecondContractLineNo, SecondCreditMemoNo);

        // [THEN] The deferrals of the first contract line are not reversed again by the second credit memo
        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", SecondCreditMemoNo);
        VendorContractDeferral.SetRange("Subscription Contract Line No.", FirstContractLineNo);
        Assert.RecordIsEmpty(VendorContractDeferral);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure PurchCreditMemoUsesCorrectionInvoiceOfCurrentLine()
    var
        CrMemoBillingLine: Record "Billing Line";
        ContractLineNo: Integer;
        FirstDocumentLineNo: Integer;
        CreditMemoNo: Code[20];
    begin
        // [GIVEN] A posted invoice with deferrals for two contract lines
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true, 2);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseCrMemoHeader);
        PurchaseCrMemoHeader."Applies-to Doc. Type" := PurchaseCrMemoHeader."Applies-to Doc. Type"::" ";
        PurchaseCrMemoHeader."Applies-to Doc. No." := '';
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader.Modify(false);
        ContractTestLibrary.SetReasonCode(PurchaseCrMemoHeader);

        // [GIVEN] The first credit memo line refers to a different correction invoice
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Vendor);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", PurchaseCrMemoHeader."No.");
        CrMemoBillingLine.FindFirst();
        FirstDocumentLineNo := CrMemoBillingLine."Document Line No.";
        CrMemoBillingLine."Correction Document No." := 'OTHER-INVOICE';
        CrMemoBillingLine.Modify(false);
        CrMemoBillingLine.FindLast();
        ContractLineNo := CrMemoBillingLine."Subscription Contract Line No.";
        Assert.AreNotEqual(FirstDocumentLineNo, CrMemoBillingLine."Document Line No.", 'The credit memo must have two different lines.');
        Assert.AreEqual(PurchaseInvoiceHeader."No.", CrMemoBillingLine."Correction Document No.", 'The last line must refer to the posted invoice.');

        // [WHEN] The credit memo is posted
        CreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        // [THEN] The last line reverses the deferrals of its own invoice
        VerifyVendorContractLineDeferralsReversed(ContractLineNo, CreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure PartialPurchCreditMemosReverseOnlyTheirInvoiceLineOfSharedContractLine()
    var
        FirstInvoiceLineNo: Integer;
        SecondInvoiceLineNo: Integer;
        FirstCreditMemoNo: Code[20];
        SecondCreditMemoNo: Code[20];
    begin
        // [SCENARIO] Two invoice lines for the same contract line are credited separately and each credit memo reverses only the deferrals of its own invoice line.
        Initialize();

        // [GIVEN] A posted invoice with two lines for the same contract line
        PostPurchInvoiceWithSharedContractLine(FirstInvoiceLineNo, SecondInvoiceLineNo);

        // [WHEN] Each invoice line is credited by its own credit memo
        FirstCreditMemoNo := PostCorrectivePurchCreditMemoForInvoiceLine(FirstInvoiceLineNo);
        SecondCreditMemoNo := PostCorrectivePurchCreditMemoForInvoiceLine(SecondInvoiceLineNo);

        // [THEN] Each credit memo reverses the deferrals of its own invoice line only
        VerifyVendorInvoiceLineDeferralsReversed(Format(FirstInvoiceLineNo), FirstCreditMemoNo);
        VerifyVendorInvoiceLineDeferralsReversed(Format(SecondInvoiceLineNo), SecondCreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure FullPurchCreditMemoReversesSharedContractLineDeferralsOnce()
    var
        FirstInvoiceLineNo: Integer;
        SecondInvoiceLineNo: Integer;
        CreditMemoNo: Code[20];
    begin
        // [SCENARIO] Two invoice lines for the same contract line are credited together and all deferrals are reversed exactly once.
        Initialize();

        // [GIVEN] A posted invoice with two lines for the same contract line
        PostPurchInvoiceWithSharedContractLine(FirstInvoiceLineNo, SecondInvoiceLineNo);

        // [WHEN] One credit memo credits both lines
        CreateCorrectivePurchCreditMemo();
        CreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        // [THEN] The deferrals of both invoice lines are reversed once
        VerifyVendorInvoiceLineDeferralsReversed(Format(FirstInvoiceLineNo) + '|' + Format(SecondInvoiceLineNo), CreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure SamePurchInvoiceLineTwiceInCreditMemoReversesDeferralsOnce()
    var
        CrMemoBillingLine: Record "Billing Line";
        FirstInvoiceLineNo: Integer;
        SecondInvoiceLineNo: Integer;
        CreditMemoNo: Code[20];
    begin
        // [SCENARIO] A credit memo with two lines that correct the same invoice line reverses the deferrals of that line only once.
        Initialize();

        // [GIVEN] A posted invoice with two lines for the same contract line
        PostPurchInvoiceWithSharedContractLine(FirstInvoiceLineNo, SecondInvoiceLineNo);

        // [GIVEN] A credit memo where both lines correct the first invoice line
        CreateCorrectivePurchCreditMemo();
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Vendor);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", PurchaseCrMemoHeader."No.");
        CrMemoBillingLine.ModifyAll("Correction Document Line No.", FirstInvoiceLineNo, false);

        // [WHEN] The credit memo is posted
        CreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        // [THEN] Only the deferrals of the first invoice line are reversed, exactly once
        VerifyVendorInvoiceLineDeferralsReversed(Format(FirstInvoiceLineNo), CreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure RemovingCreditedLineFromSecondPurchCreditMemoKeepsNextBillingDate()
    var
        BillingLineArchive: Record "Billing Line Archive";
        SubscriptionLine: Record "Subscription Line";
        FirstContractLineNo: Integer;
        SecondContractLineNo: Integer;
        ExpectedNextBillingDate: Date;
    begin
        // [SCENARIO] Removing an already credited line from a second partial credit memo leaves its billing period open.
        Initialize();

        // [GIVEN] A posted invoice for two contract lines, where the first line has been credited
        CreateVendorContractWithDeferrals('<2M-CM>', true, 2);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PurchInvLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchInvLine.SetFilter("Subscription Contract Line No.", '<>0');
        PurchInvLine.FindFirst();
        FirstContractLineNo := PurchInvLine."Subscription Contract Line No.";
        BillingLineArchive.SetRange(Partner, BillingLineArchive.Partner::Vendor);
        BillingLineArchive.SetRange("Document Type", BillingLineArchive."Document Type"::Invoice);
        BillingLineArchive.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        BillingLineArchive.SetRange("Document Line No.", PurchInvLine."Line No.");
        BillingLineArchive.FindFirst();
        PurchInvLine.FindLast();
        SecondContractLineNo := PurchInvLine."Subscription Contract Line No.";
        PostCorrectivePurchCreditMemoForContractLine(FirstContractLineNo);
        SubscriptionLine.Get(BillingLineArchive."Subscription Line Entry No.");
        ExpectedNextBillingDate := SubscriptionLine."Next Billing Date";
        Assert.IsTrue(ExpectedNextBillingDate <= BillingLineArchive."Billing from", 'The credited period must be open for billing.');

        // [WHEN] The first line is removed from a second credit memo, which is then posted for the second line
        PostCorrectivePurchCreditMemoForContractLine(SecondContractLineNo);

        // [THEN] The next billing date of the first line is unchanged
        SubscriptionLine.Get(SubscriptionLine."Entry No.");
        Assert.AreEqual(ExpectedNextBillingDate, SubscriptionLine."Next Billing Date", 'The credited period must remain open for billing.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure RepeatedPurchCreditMemoForSameContractLineDoesNotReverseDeferralsAgain()
    var
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
        ContractLineNo: Integer;
        ReleaseGLEntryCount: Integer;
        FirstCreditMemoNo: Code[20];
        RepeatedCreditMemoNo: Code[20];
    begin
        // [SCENARIO] Crediting a vendor contract line that has already been credited does not reverse or release its deferrals again.
        Initialize();

        // [GIVEN] Posted contract invoice with deferrals for two contract lines
        CreateVendorContractWithDeferrals('<2M-CM>', true, 2);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PurchInvLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchInvLine.SetFilter("Subscription Contract Line No.", '<>0');
        PurchInvLine.FindFirst();
        ContractLineNo := PurchInvLine."Subscription Contract Line No.";

        // [GIVEN] Corrective credit memo crediting only the first contract line has been posted
        FirstCreditMemoNo := PostCorrectivePurchCreditMemoForContractLine(ContractLineNo);
        VerifyVendorContractLineDeferralsReversed(ContractLineNo, FirstCreditMemoNo);
        ReleaseGLEntryCount := CountDeferralsReleaseGLEntries();

        // [WHEN] Another corrective credit memo crediting the same contract line is posted
        RepeatedCreditMemoNo := PostCorrectivePurchCreditMemoForContractLine(ContractLineNo);

        // [THEN] A new credit memo for the contract line exists
        Assert.AreNotEqual(FirstCreditMemoNo, RepeatedCreditMemoNo, 'A new credit memo must be posted.');
        PurchCrMemoLine.SetRange("Document No.", RepeatedCreditMemoNo);
        PurchCrMemoLine.SetRange("Subscription Contract Line No.", ContractLineNo);
        Assert.RecordIsNotEmpty(PurchCrMemoLine);

        // [THEN] The repeated credit memo creates no deferrals and releases no amounts
        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", RepeatedCreditMemoNo);
        Assert.RecordIsEmpty(VendorContractDeferral);
        Assert.AreEqual(ReleaseGLEntryCount, CountDeferralsReleaseGLEntries(), 'The repeated credit memo must not post deferral release entries.');
        VerifyVendorContractLineDeferralsReversed(ContractLineNo, FirstCreditMemoNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsFollowLineSignOnCreditMemoWithNegativeQuantityLine()
    var
        PurchCrMemoLine: Record "Purch. Cr. Memo Line";
    begin
        // [SCENARIO] A contract credit memo created because the negative-quantity line outweighs the positive line creates deferrals with the sign of each line, and releasing them posts matching G/L entries
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Vendor contract with a positive line and a negative-quantity line with a higher Calculation Base Amount
        CreateVendorContractWithPositiveAndNegativeQuantityLines(2);

        // [WHEN] The contract billing document is created and posted
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        Assert.AreEqual(PurchaseHeader."Document Type"::"Credit Memo", PurchaseHeader."Document Type", UnexpectedDocumentTypeErr);
        ContractTestLibrary.SetReasonCode(PurchaseHeader);
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The positive line has positive deferrals and the negative-quantity line has negative deferrals
        VerifyVendorDeferralSignsPerContractLine(PostedDocumentNo);

        // [WHEN] All deferrals of the credit memo are released
        ReleaseVendorContractDeferralsOfDocument(PostedDocumentNo);

        // [THEN] The deferral account is cleared and the contract account carries the cost of both lines with their sign
        PurchCrMemoLine.SetRange("Document No.", PostedDocumentNo);
        PurchCrMemoLine.CalcSums(Amount);
        VerifyVendorDeferralGLEntries(PostedDocumentNo, -PurchCrMemoLine.Amount);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsFollowLineSignOnInvoiceWithNegativeQuantityLine()
    begin
        // [SCENARIO] A contract invoice with a positive and a negative-quantity line creates deferrals with the sign of each line, and releasing them posts matching G/L entries
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Vendor contract with a positive line and a negative-quantity line with a lower Calculation Base Amount
        CreateVendorContractWithPositiveAndNegativeQuantityLines(0.5);

        // [WHEN] The contract invoice is created and posted
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        Assert.AreEqual(PurchaseHeader."Document Type"::Invoice, PurchaseHeader."Document Type", UnexpectedDocumentTypeErr);
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The positive line has positive deferrals and the negative-quantity line has negative deferrals
        VerifyVendorDeferralSignsPerContractLine(PostedDocumentNo);

        // [WHEN] All deferrals of the invoice are released
        ReleaseVendorContractDeferralsOfDocument(PostedDocumentNo);

        // [THEN] The deferral account is cleared and the contract account carries the cost of both lines with their sign
        PurchInvLine.SetRange("Document No.", PostedDocumentNo);
        PurchInvLine.CalcSums(Amount);
        VerifyVendorDeferralGLEntries(PostedDocumentNo, PurchInvLine.Amount);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsOfCopiedCreditMemoOffsetInvoiceWithNegativeQuantityLine()
    begin
        // [SCENARIO] A credit memo copied from a posted contract invoice with a negative-quantity line, posted without a link to the invoice, creates deferrals that offset the invoice deferrals line by line
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Posted contract invoice for a positive line and a negative-quantity line
        CreateVendorContractWithPositiveAndNegativeQuantityLines(0.5);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostPurchDocumentAndGetPurchInvoice();

        // [WHEN] A credit memo copied from the posted invoice is posted without Applies-to Doc. No.
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader."Applies-to Doc. Type" := PurchaseCrMemoHeader."Applies-to Doc. Type"::" ";
        PurchaseCrMemoHeader."Applies-to Doc. No." := '';
        PurchaseCrMemoHeader.Modify(false);
        ContractTestLibrary.SetReasonCode(PurchaseCrMemoHeader);
        ClearCorrectionDocumentNoFromBillingLines(PurchaseCrMemoHeader."No.");
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        // [THEN] Invoice and credit memo deferrals net to zero for each contract line
        VerifyVendorDeferralsOffsetPerContractLine(PostedDocumentNo, CorrectedDocumentNo);

        // [WHEN] All deferrals of both documents are released
        ReleaseVendorContractDeferralsOfDocument(PostedDocumentNo + '|' + CorrectedDocumentNo);

        // [THEN] Both the deferral account and the contract account net to zero for the two documents
        VerifyVendorDeferralGLEntries(PostedDocumentNo + '|' + CorrectedDocumentNo, 0);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure DeferralsOfCorrectiveCreditMemoOffsetInvoiceWithNegativeQuantityLine()
    begin
        // [SCENARIO] A corrective credit memo for a posted contract invoice with a negative-quantity line reverses the invoice deferrals line by line
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Posted contract invoice for a positive line and a negative-quantity line
        CreateVendorContractWithPositiveAndNegativeQuantityLines(0.5);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostPurchDocumentAndGetPurchInvoice();

        // [WHEN] The corrective credit memo is posted
        ContractTestLibrary.ResetPostingNoSeriesDateUsage();
        PostPurchCreditMemo();

        // [THEN] Invoice and credit memo deferrals net to zero for each contract line
        VerifyVendorDeferralsOffsetPerContractLine(PostedDocumentNo, CorrectedDocumentNo);

        // [THEN] Both the deferral account and the contract account net to zero for the two documents
        VerifyVendorDeferralGLEntries(PostedDocumentNo + '|' + CorrectedDocumentNo, 0);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler,ContractDeferralsReleaseRequestPageHandler')]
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
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");

        // After crediting expect this amount to be on GL Entry
        GetGLEntryAmountFromAccountNo(StartingGLAmount, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");

        // Release only first Vendor Subscription Contract Deferral
        PostPurchDocumentAndFetchDeferrals();
        PostingDate := VendorContractDeferral."Posting Date";
        GetGLEntryAmountFromAccountNo(GLAmountAfterInvoicing, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");

        // Expect Amount on GL Account to be decreased by Released Vendor Deferral
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
        GetGLEntryAmountFromAccountNo(GLAmountAfterRelease, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(GLAmountAfterInvoicing - VendorContractDeferral.Amount, GLAmountAfterRelease, 'Amount was not moved from Deferrals Account to Contract Account');

        PurchaseInvoiceHeader.Get(PostedDocumentNo);
        PostPurchCreditMemo();

        GetGLEntryAmountFromAccountNo(FinalGLAmount, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(StartingGLAmount, FinalGLAmount, 'Released Contract Deferrals where not reversed properly.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler,ContractDeferralsReleaseRequestPageHandler')]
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
        CreateVendorContractWithDeferrals('<2M-CM>', true);

        // use discounts on Subscription Line
        ServiceCommitment.SetRange("Subscription Header No.", ServiceObject."No.");
        ServiceCommitment.FindSet();
        repeat
            ServiceCommitment.Validate("Discount %", 10);
            ServiceCommitment.Modify(false);
        until ServiceCommitment.Next() = 0;

        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        GeneralPostingSetup.TestField("Purch. Line Disc. Account");
        GLEntry.SetRange("G/L Account No.", GeneralPostingSetup."Purch. Line Disc. Account");
        GLEntry.DeleteAll(false);

        // After crediting expect this amount to be on GL Entry
        GetGLEntryAmountFromAccountNo(StartingGLAmount, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");

        // Release only first Vendor Subscription Contract Deferral
        PostPurchDocumentAndFetchDeferrals();
        PostingDate := VendorContractDeferral."Posting Date";
        GetGLEntryAmountFromAccountNo(GLAmountAfterInvoicing, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        GetGLEntryAmountFromAccountNo(GLLineDiscountAmountAfterInvoicing, GeneralPostingSetup."Purch. Line Disc. Account");
        Assert.AreEqual(0, GLLineDiscountAmountAfterInvoicing, 'There should not be amount posted into Purchase Line Discount Account.');

        // Expect Amount on GL Account to be decreased by Released Vendor Deferral
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
        GetGLEntryAmountFromAccountNo(GLAmountAfterRelease, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(GLAmountAfterInvoicing - VendorContractDeferral.Amount, GLAmountAfterRelease, 'Amount was not moved from Deferrals Account to Contract Account');

        PurchaseInvoiceHeader.Get(PostedDocumentNo);
        PostPurchCreditMemo();

        GetGLEntryAmountFromAccountNo(FinalGLAmount, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(StartingGLAmount, FinalGLAmount, 'Released Contract Deferrals where not reversed properly.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure ExpectAmountsToBeNullAfterPostPurchCrMemoOfReleasedDeferrals()
    var
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        SetPostingAllowTo(0D);
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndFetchDeferrals();
        // Release only first Vendor Subscription Contract Deferral
        PostingDate := VendorContractDeferral."Posting Date";
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler

        PurchaseInvoiceHeader.Get(PostedDocumentNo);
        PostPurchCreditMemo();

        VendorContractDeferral.SetFilter("Document No.", '%1|%2', PostedDocumentNo, CorrectedDocumentNo);
        VendorContractDeferral.SetRange(Released, true);
        VendorContractDeferral.CalcSums(Amount, "Discount Amount");
        Assert.AreEqual(0, VendorContractDeferral.Amount, 'Deferrals were not corrected properly.');
        Assert.AreEqual(0, VendorContractDeferral."Discount Amount", 'Deferrals were not corrected properly.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectAmountsToBeNullOnAfterPostPurchCrMemo()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PostPurchCreditMemo();

        PurchaseCrMemoDeferral.SetRange("Document No.", CorrectedDocumentNo);
        PurchaseInvoiceDeferral.SetRange("Document No.", PostedDocumentNo);
        Assert.AreEqual(PurchaseInvoiceDeferral.Count, PurchaseCrMemoDeferral.Count, 'Deferrals were not corrected properly.');

        VendorContractDeferral.SetFilter("Document No.", '%1|%2', PostedDocumentNo, CorrectedDocumentNo);
        VendorContractDeferral.SetRange(Released, true);
        VendorContractDeferral.CalcSums(Amount, "Discount Amount");
        Assert.AreEqual(0, VendorContractDeferral.Amount, 'Deferrals were not corrected properly.');
        Assert.AreEqual(0, VendorContractDeferral."Discount Amount", 'Deferrals were not corrected properly.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectEqualBillingMonthsNumberAndVendContractDeferrals()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        CalculateNumberOfBillingMonths();
        PostPurchDocumentAndGetPurchInvoice();

        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", PostedDocumentNo);
        VendorDeferralsCount := VendorContractDeferral.Count;
        Assert.AreEqual(VendorDeferralsCount, TotalNumberOfMonths, 'Number of Vendor deferrals must be the same as total number of billing months');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectErrorIfDeferralsExistsAfterPostPurchaseDocumentWODeferrals()
    begin
        Initialize();
        CreatePurchaseDocumentsFromVendorContractWODeferrals();
        BillingLine.FindLast();
        asserterror PostPurchDocumentAndFetchDeferrals();
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectErrorOnPostPurchDocumentWithDeferralsWOGeneralPostingSetup()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                ContractTestLibrary.SetGeneralPostingSetup(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group", true, Enum::"Service Partner"::Vendor);
            until PurchaseLine.Next() = 0;
        asserterror LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectErrorOnPreviewPostPurchDocumentWithDeferrals()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        asserterror LibraryPurchase.PreviewPostPurchaseDocument(PurchaseHeader);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure ExpectThatDeferralsForPurchaseCreditMemoAreCreatedOnce()
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PostPurchCreditMemo();
        FetchVendorContractDeferrals(CorrectedDocumentNo);

        PurchaseCrMemoHeader.Init();
        PurchaseCrMemoHeader.Validate("Document Type", PurchaseCrMemoHeader."Document Type"::"Credit Memo");
        PurchaseCrMemoHeader.Validate("Buy-from Vendor No.", PurchaseInvoiceHeader."Buy-from Vendor No.");
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader.Insert(true);

        CopyDocumentMgt.CopyPurchDoc(Enum::"Purchase Document Type From"::"Posted Invoice", PurchaseInvoiceHeader."No.", PurchaseCrMemoHeader);
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);
        asserterror FetchVendorContractDeferrals(CorrectedDocumentNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure GLAccountContractLinePostsToLineGLAccountWithoutDeferrals()
    var
        GLEntry: Record "G/L Entry";
        ExpectedAmount: Decimal;
    begin
        // [SCENARIO] When a contract line of type G/L Account is invoiced without contract deferrals,
        // the cost is posted directly to the G/L account selected on the contract line instead of
        // the Vendor Subscription Contract Account from the General Posting Setup.
        Initialize();

        // [GIVEN] A vendor contract with a G/L Account contract line and contract deferrals disabled
        CreateVendorContractWithGLAccountLine('<2M-CM>');
        ContractTestLibrary.DisableDeferralsForVendorContract(VendorContract, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] The Vendor Subscription Contract Account is not set in the General Posting Setup
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", LineGLAccount."Gen. Prod. Posting Group");
        GeneralPostingSetup."Vend. Sub. Contract Account" := '';
        GeneralPostingSetup.Modify(false);

        // [WHEN] The contract invoice is posted
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        PurchaseLine.CalcSums(Amount);
        ExpectedAmount := PurchaseLine.Amount;
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] No deferrals are created and the cost is posted to the G/L account from the contract line
        VendorContractDeferral.SetRange("Document No.", PostedDocumentNo);
        Assert.RecordIsEmpty(VendorContractDeferral);
        GLEntry.SetRange("Document No.", PostedDocumentNo);
        GLEntry.SetRange("G/L Account No.", LineGLAccount."No.");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(ExpectedAmount, GLEntry.Amount, CostNotPostedToLineGLAccountErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure GLAccountContractLineReleasesDeferralsToLineGLAccount()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        TotalDeferralCount: Integer;
    begin
        // [SCENARIO] When a contract line of type G/L Account is invoiced with contract deferrals,
        // the deferral entries carry the G/L account from the contract line and releasing them posts
        // to that account instead of the Vendor Subscription Contract Account from the General Posting Setup.
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] A vendor contract with a G/L Account contract line and contract deferrals enabled
        CreateVendorContractWithGLAccountLine('<2M-CM>');
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] The Vendor Subscription Contract Account is not set in the General Posting Setup
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", LineGLAccount."Gen. Prod. Posting Group");
        GeneralPostingSetup."Vend. Sub. Contract Account" := '';
        GeneralPostingSetup.Modify(false);

        // [WHEN] The contract invoice is posted
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Every deferral entry carries the G/L account from the contract line
        TotalDeferralCount := VendorContractDeferral.Count();
        VendorContractDeferral.SetRange("G/L Account No.", LineGLAccount."No.");
        Assert.RecordCount(VendorContractDeferral, TotalDeferralCount);
        Assert.AreNotEqual(0, TotalDeferralCount, DeferralsMissingLineGLAccountErr);
        VendorContractDeferral.FindFirst();

        // [THEN] The invoice posting does not post to the G/L account from the contract line
        GLEntry.SetRange("Document No.", PostedDocumentNo);
        GLEntry.SetRange("G/L Account No.", LineGLAccount."No.");
        Assert.RecordIsEmpty(GLEntry);

        // [WHEN] The contract deferrals are released for the first deferral posting date
        PostingDate := VendorContractDeferral."Posting Date";
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler

        // [THEN] The released amount is posted to the G/L account from the contract line
        VendorContractDeferral.SetRange("G/L Account No.");
        VendorContractDeferral.SetRange(Released, true);
        VendorContractDeferral.CalcSums(Amount);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(VendorContractDeferral.Amount, GLEntry.Amount, ReleasedAmountNotPostedToLineGLAccountErr);
        Assert.AreNotEqual(0, GLEntry.Amount, ReleasedAmountNotPostedToLineGLAccountErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestCorrectReleasedPurchaseInvoiceDeferrals()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        // Step 1 Create contract invoice with deferrals
        // Step 2 Release deferrals
        // Step 3 Correct posted purchase invoice
        // Expectation:
        // -Vendor Subscription Contract Deferrals with opposite sign are created
        // -Invoice Contract Deferrals are released
        // -Credit Memo Contract Deferrals are released
        // -GL Entries are posted on the Credit Memo Posting date
        SetPostingAllowTo(0D);
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndFetchDeferrals();

        PostingDate := VendorContractDeferral."Posting Date"; // Used in request page handler
        Commit(); // close transaction before report is called
        ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
        PurchaseInvoiceHeader.Get(PostedDocumentNo);
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader.Modify(false);
        PostingDate := PurchaseCrMemoHeader."Posting Date";
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", CorrectedDocumentNo, PostedDocumentNo);
        VendorContractDeferral.SetRange(Released, false);
        Assert.RecordIsEmpty(VendorContractDeferral);

        GLEntry.Reset();
        GLEntry.SetRange("Document No.", CorrectedDocumentNo);
        if GLEntry.FindSet() then
            repeat
                GLEntry.TestField("Posting Date", PostingDate);
            until GLEntry.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestCreateVendorDeferralsForPaidPurchaseInvoice()
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PurchaseInvoiceHeader.CalcFields("Amount Including VAT");
        // Create payment and apply the invoice only partially
        CreatePaymentAndApplyToInvoice(PurchaseHeader."Buy-from Vendor No.", PostedDocumentNo, PurchaseInvoiceHeader."Amount Including VAT" / 2);

        LibraryPurchase.CreatePurchaseCreditMemoForVendorNo(PurchaseCrMemoHeader, PurchaseInvoiceHeader."Buy-from Vendor No.");
        CopyDocumentMgt.CopyPurchDoc(Enum::"Purchase Document Type From"::"Posted Invoice", PurchaseInvoiceHeader."No.", PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader."Applies-to Doc. Type" := PurchaseCrMemoHeader."Applies-to Doc. Type"::" ";
        PurchaseCrMemoHeader."Applies-to Doc. No." := '';
        PurchaseCrMemoHeader.Modify(false);
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        PurchaseCrMemoDeferral.SetRange("Document No.", CorrectedDocumentNo);
        PurchaseInvoiceDeferral.SetRange("Document No.", PostedDocumentNo);
        Assert.AreEqual(PurchaseInvoiceDeferral.Count, PurchaseCrMemoDeferral.Count, 'Deferrals were not corrected properly.');

        VendorContractDeferral.SetFilter("Document No.", '%1|%2', PostedDocumentNo, CorrectedDocumentNo);
        VendorContractDeferral.CalcSums(Amount);
        Assert.AreEqual(0, VendorContractDeferral.Amount, 'Credit Memo deferrals were not corrected properly.');
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestIfDeferralsExistOnAfterPostPurchCreditMemo()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();
        PostPurchCreditMemo();
        FetchVendorContractDeferrals(CorrectedDocumentNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestIfDeferralsExistOnAfterPostPurchCreditMemoWithoutAppliesToDocNo()
    begin
        Initialize();
        // [GIVEN] Contract has been created and the billing proposal with a posted contract invoice
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndGetPurchInvoice();

        // [WHEN] A credit memo is created from the posted invoice but without any link to the original invoice
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader."Applies-to Doc. Type" := PurchaseCrMemoHeader."Applies-to Doc. Type"::" ";
        PurchaseCrMemoHeader."Applies-to Doc. No." := '';
        PurchaseCrMemoHeader.Modify(false);
        ClearCorrectionDocumentNoFromBillingLines(PurchaseCrMemoHeader."No.");
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);

        // [THEN] Deferral entries are created for the standalone credit memo
        FetchVendorContractDeferrals(CorrectedDocumentNo);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestIfDeferralsExistOnAfterPostPurchDocument()
    begin
        Initialize();
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        PostPurchDocumentAndFetchDeferrals();
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestPurchaseCrMemoDeferralsDocumentsAndDate()
    begin
        Initialize();
        SetPostingAllowTo(WorkDate());
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        PostPurchDocumentAndGetPurchInvoice();
        FetchVendorContractDeferrals(PostedDocumentNo);
        PostPurchCreditMemoAndFetchDeferrals();
        repeat
            PurchaseCrMemoDeferral.TestField("Document Type", Enum::"Rec. Billing Document Type"::"Credit Memo");
            PurchaseCrMemoDeferral.TestField("Document No.", CorrectedDocumentNo);
            PurchaseCrMemoDeferral.TestField("Posting Date", VendorContractDeferral."Posting Date");
            PurchaseCrMemoDeferral.TestField("Release Posting Date", PurchaseCrMemoHeader."Posting Date");
            VendorContractDeferral.Next();
        until PurchaseCrMemoDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestPurchInvoiceDeferralsOnAfterPostPurchCrMemo()
    begin
        Initialize();
        SetPostingAllowTo(WorkDate());
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        PostPurchDocumentAndGetPurchInvoice();
        PostPurchCreditMemoAndFetchDeferrals();

        PurchaseInvoiceDeferral.SetRange("Document No.", PostedDocumentNo); // Fetch updated Purchase Invoice Deferral
        PurchaseInvoiceDeferral.FindFirst();
        TestGLEntryFields(PurchaseInvoiceDeferral."G/L Entry No.", PurchaseInvoiceDeferral);
        repeat
            TestPurchaseInvoiceDeferralsReleasedFields(PurchaseInvoiceDeferral, PurchaseCrMemoHeader."Posting Date");
        until PurchaseInvoiceDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestReleasingVendorContractDeferrals()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        // [SCENARIO] Making sure that Deferrals are properly release and contain Contract No. on GLEntries

        // [GIVEN] Contract has been created and the billing proposal with non posted contract invoice
        SetPostingAllowTo(0D);
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] Post the contract invoice
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Releasing each deferral entry should be correct
        repeat
            PostingDate := VendorContractDeferral."Posting Date";
            Commit(); // close transaction before report is called
            ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
            VendorContractDeferral.Get(VendorContractDeferral."Entry No.");
            GLEntry.Get(VendorContractDeferral."G/L Entry No.");
            GLEntry.TestField("Subscription Contract No.", VendorContractDeferral."Subscription Contract No.");
            FetchAndTestUpdatedVendorContractDeferral();
        until VendorContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestReleasingVendorContractDeferralsForCreditMemoAsDiscount()
    var
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        Initialize();
        // [SCENARIO] Making sure that Deferrals are properly released when Credit Memo is created from a Serv. Comm Package Line marked as Discount

        // [GIVEN] Contract has been created and the billing proposal with non posted contract credit memo
        SetPostingAllowTo(0D);
        CreateVendorContractWithDeferrals('<2M-CM>', true, 1);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] Post the contract credit memo
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Releasing each deferral entry should be correct
        repeat
            PostingDate := VendorContractDeferral."Posting Date";
            Commit(); // close transaction before report is called
            ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
            VendorContractDeferral.Get(VendorContractDeferral."Entry No.");
            GLEntry.Get(VendorContractDeferral."G/L Entry No.");
            GLEntry.TestField("Subscription Contract No.", VendorContractDeferral."Subscription Contract No.");
            FetchAndTestUpdatedVendorContractDeferral();
        until VendorContractDeferral.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure VerifyVendSubContrDefAccountBalancedForCreditMemoWithDiscount()
    var
        SubscriptionLine: Record "Subscription Line";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        ActualAmount: Decimal;
    begin
        // [SCENARIO 623041] Verify that released vendor contract deferral amounts have correct sign and GL accounts balance.
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] Create Vendor Contract with deferral enabled
        CreateVendorContractWithDeferrals('<2M-CM>', true, 1);

        // [GIVEN] Set Discount flag to True on subscription lines 
        SubscriptionLine.SetRange("Subscription Header No.", ServiceObject."No.");
        SubscriptionLine.FindSet();
        repeat
            SubscriptionLine.Validate(Discount, true);
            SubscriptionLine.Modify(false);
        until SubscriptionLine.Next() = 0;

        // [GIVEN] Contract has been created and the billing proposal with non posted contract invoice
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] Post credit memo document
        PostPurchDocumentAndFetchDeferrals();

        // [WHEN] Run Subscription Contract Deferral Release for credit memo
        repeat
            PostingDate := VendorContractDeferral."Posting Date";
            Commit(); // close transaction before report is called
            ContractDeferralsRelease.Run();  // ContractDeferralsReleaseRequestPageHandler
        until VendorContractDeferral.Next() = 0;

        // [THEN] Verify "Vend. Sub. Contr. Def. Account" should be balanced after credit memo reversal, which means that released deferral amount was reversed properly
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        GetGLEntryAmountFromAccountNo(ActualAmount, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(0, ActualAmount, ReleasedContractDeferralErr);
    end;

    [Test]
    procedure UT_CheckFunctionCreateContractDeferralsForPurchaseLine()
    var
        PurchaseLine2: Record "Purchase Line";
        BillingLine2: Record "Billing Line";
        SubscriptionLine: Record "Subscription Line";
        VendorSubscriptionContract: Record "Vendor Subscription Contract";
        FunctionReturnedWrongResultErr: Label 'The function for calculating if contract deferrals should be created for a purchase line returned a wrong result.', Locked = true;
    begin
        // [SCENARIO] Testing that the function CreateContractDeferrals always returns the correct result
        Initialize();

        // [GIVEN] Mock Contract, Sales Line, Subscription Line and Billing Line
        MockSubscriptionContract(VendorSubscriptionContract);
        MockSalesLine(PurchaseLine2);
        MockSubscriptionLineForContract(SubscriptionLine, VendorSubscriptionContract."No.");
        MockBillingLineForPurchaseLineAndSubscriptionLine(BillingLine2, PurchaseLine2, SubscriptionLine);

        // [WHEN] "Create Contract Deferral" is set to true in Contract, "Create Contract Deferral" is set to "Contract-dependent" in Subscription Line
        SubscriptionLine."Create Contract Deferrals" := SubscriptionLine."Create Contract Deferrals"::"Contract-dependent";
        SubscriptionLine.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsTrue(PurchaseLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);

        // [WHEN] "Create Contract Deferral" is set to false in Contract, "Create Contract Deferral" is set to "Contract-dependent" in Subscription Line
        VendorSubscriptionContract."Create Contract Deferrals" := false;
        VendorSubscriptionContract.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsFalse(PurchaseLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);

        // [WHEN] "Create Contract Deferral" is set to false in Contract, "Create Contract Deferral" is set to Yes in Subscription Line
        SubscriptionLine."Create Contract Deferrals" := SubscriptionLine."Create Contract Deferrals"::Yes;
        SubscriptionLine.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsTrue(PurchaseLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);

        // [WHEN] "Create Contract Deferral" is set to true in Contract, "Create Contract Deferral" is set to No in Subscription Line
        VendorSubscriptionContract."Create Contract Deferrals" := true;
        VendorSubscriptionContract.Modify(false);
        SubscriptionLine."Create Contract Deferrals" := SubscriptionLine."Create Contract Deferrals"::Yes;
        SubscriptionLine.Modify(false);

        // [THEN] Function should return correct result
        Assert.IsTrue(PurchaseLine2.CreateContractDeferrals(), FunctionReturnedWrongResultErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure TestPostingGroupsAreFilledOnVendorContractDeferrals()
    var
        TotalDeferralCount: Integer;
    begin
        // [SCENARIO] When posting a purchase invoice with contract deferrals, the Gen. Bus. Posting Group and Gen. Prod. Posting Group fields are populated on the deferral entries.
        Initialize();

        // [GIVEN] A vendor contract with deferrals
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [WHEN] The purchase document is posted
        BillingLine.FindLast();
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Gen. Bus. Posting Group and Gen. Prod. Posting Group are filled on each deferral entry
        PurchInvLine.SetRange("Document No.", PostedDocumentNo);
        PurchInvLine.SetFilter("No.", '<>%1', '');
        PurchInvLine.FindFirst();
        VendorContractDeferral.SetRange("Document No.", PostedDocumentNo);
        TotalDeferralCount := VendorContractDeferral.Count;
        VendorContractDeferral.SetRange("Gen. Bus. Posting Group", PurchInvLine."Gen. Bus. Posting Group");
        VendorContractDeferral.SetRange("Gen. Prod. Posting Group", PurchInvLine."Gen. Prod. Posting Group");
        Assert.RecordIsNotEmpty(VendorContractDeferral);
        Assert.RecordCount(VendorContractDeferral, TotalDeferralCount);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure TestZeroAmountVendorDeferralsReleasedWithoutGLEntries()
    var
        ContractDeferralsRelease: Report "Contract Deferrals Release";
    begin
        // [SCENARIO] Zero-amount vendor contract deferrals should be marked as released without creating GL entries.
        Initialize();
        SetPostingAllowTo(0D);

        // [GIVEN] A vendor contract with deferrals that have been posted
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        BillingLine.FindLast();
        PostPurchDocumentAndFetchDeferrals();

        // [GIVEN] All deferral amounts are set to 0 (simulating zero-amount service commitments)
        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", PostedDocumentNo);
        VendorContractDeferral.ModifyAll(Amount, 0, "Discount Amount", 0, false);
        VendorContractDeferral.FindFirst();

        // [WHEN] Release deferrals is run
        PostingDate := VendorContractDeferral."Posting Date";
        Commit();
        ContractDeferralsRelease.Run(); // ContractDeferralsReleaseRequestPageHandler

        // [THEN] The first deferral is released without creating a GL entry
        VendorContractDeferral.Get(VendorContractDeferral."Entry No.");
        VendorContractDeferral.TestField(Released, true);
        VendorContractDeferral.TestField("G/L Entry No.", 0);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure DeferralCodeNotAllowedWithContractDeferralsOnPurchaseLine()
    var
        DeferralTemplate: Record "Deferral Template";
        DeferralCodeCannotBeUsedWithContractDeferralsErr: Label 'A Deferral Code cannot be used on a line where Subscription Contract Deferrals are active. Either remove the Deferral Code or disable Contract Deferrals on the subscription line or contract.', Locked = true;
    begin
        // [SCENARIO] A standard Deferral Code must not be assigned to a purchase invoice line
        //            that already has subscription contract deferrals enabled.
        Initialize();

        // [GIVEN] A vendor contract with deferrals enabled and a billing document
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] A standard BC deferral template
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, Enum::"Deferral Calculation Method"::"Straight-Line",
            Enum::"Deferral Calculation Start Date"::"Posting Date", 3);

        // [WHEN] Assigning the Deferral Code to the purchase line that has contract deferrals
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetFilter("No.", '<>%1', '');
        PurchaseLine.FindFirst();

        // [THEN] An error is raised preventing double deferrals
        asserterror PurchaseLine.Validate("Deferral Code", DeferralTemplate."Deferral Code");
        Assert.ExpectedError(DeferralCodeCannotBeUsedWithContractDeferralsErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralFullMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [SCENARIO 10097] When billing covers a full calendar month (1st to last day), the single deferral period has Number of Days equal to the calendar days in that month
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting on the 1st of the month
        CreateVendorContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers start of the month to end of the month and the document is posted
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+CM>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Exactly 1 deferral period is created with Number of Days equal to the days in the month and Amount equal to Deferral Base Amount
        FirstDayOfBillingPeriod := CalcDate('<-CY>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+CM>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, VendorContractDeferral.Count(), SingleDeferralFullMonthExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, VendorContractDeferral."Number of Days", NumberOfDaysFullMonthMismatchErr);
        Assert.AreEqual(VendorContractDeferral."Deferral Base Amount", VendorContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralMidToEndOfMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [SCENARIO 10097] When billing starts mid-month and ends at the last day of the month, the single deferral period has Number of Days equal to the remaining days.
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting mid-month.
        CreateVendorContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing covers mid-month to last day of the month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<-CY+CM>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify exactly 1 deferral period is created with Number of Days equal to the remaining days in the month and Amount equal to Deferral Base Amount.
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+CM>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, VendorContractDeferral.Count(), SingleDeferralMidToEndExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, VendorContractDeferral."Number of Days", NumberOfDaysRemainingMismatchErr);
        Assert.AreEqual(VendorContractDeferral."Deferral Base Amount", VendorContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralStartToMidMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [SCENARIO 10097] When billing starts on the 1st and ends mid-month, the single deferral period has Number of Days equal to the actual schedule days, not full calendar month days.
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting on the 1st of the month.
        CreateVendorContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing starts on the 1st and ends mid-month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+14D>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify exactly 1 deferral period is created with Number of Days = 15 and Amount equal to Deferral Base Amount.
        FirstDayOfBillingPeriod := CalcDate('<-CY>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, VendorContractDeferral.Count(), SingleDeferralStartToMidExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, VendorContractDeferral."Number of Days", NumberOfDaysScheduleMismatchErr);
        Assert.AreEqual(VendorContractDeferral."Deferral Base Amount", VendorContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure SinglePeriodDeferralMidToMidMonthHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedNumberOfDays: Integer;
    begin
        // [SCENARIO 10097] When billing starts mid-month and ends mid-month, the single deferral period has Number of Days equal to the date range, not partial month days.
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting mid-month.
        CreateVendorContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing starts mid-month and ends mid-month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<-CY+24D>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify exactly 1 deferral period is created with Number of Days = 11 and Amount equal to Deferral Base Amount
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+24D>', WorkDate());
        ExpectedNumberOfDays := LastDayOfBillingPeriod - FirstDayOfBillingPeriod + 1;
        Assert.AreEqual(1, VendorContractDeferral.Count(), SingleDeferralMidToMidExpectedErr);
        Assert.AreEqual(ExpectedNumberOfDays, VendorContractDeferral."Number of Days", NumberOfDaysDateRangeMismatchErr);
        Assert.AreEqual(VendorContractDeferral."Deferral Base Amount", VendorContractDeferral.Amount, AmountMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodFirstPartialMonthDeferralHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        ExpectedFirstMonthDays: Integer;
    begin
        // [SCENARIO 10097] When billing starts mid-month and spans multiple months, the first deferral period has Number of Days equal to the remaining days in the start month
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting mid-month.
        CreateVendorContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing starts mid-month and spans multiple months and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<CY>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify multiple deferral periods are created and the first one has Number of Days equal to the remaining days in January
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        ExpectedFirstMonthDays := CalcDate('<CM>', FirstDayOfBillingPeriod) - FirstDayOfBillingPeriod + 1;
        Assert.IsTrue(VendorContractDeferral.Count() > 1, MultipleDeferralPeriodsExpectedErr);
        Assert.AreEqual(ExpectedFirstMonthDays, VendorContractDeferral."Number of Days", FirstPartialMonthRemainingDaysMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodLastPartialMonthDeferralHasCorrectDays()
    var
        LastDayOfBillingPeriod: Date;
        ExpectedLastMonthDays: Integer;
    begin
        // [SCENARIO 10097] When billing starts on 1st and ends mid-month in a later month, the last deferral period has Number of Days equal to the day-of-month of the end date.
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting on 1st.
        CreateVendorContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers 1st to mid-month in a later month and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+6M+19D>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify the last deferral period has Number of Days equal to the day-of-month of the billing end date.
        LastDayOfBillingPeriod := CalcDate('<-CY+6M+19D>', WorkDate());
        ExpectedLastMonthDays := Date2DMY(LastDayOfBillingPeriod, 1);
        VendorContractDeferral.FindLast();
        Assert.AreEqual(ExpectedLastMonthDays, VendorContractDeferral."Number of Days", LastPartialMonthDaysOfEndDateMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodFullMonthsDeferralHasCorrectDays()
    var
        DeferralCount: Integer;
        i: Integer;
    begin
        // [SCENARIO 10097] When billing spans multiple full months (1st to last day), every deferral period has Number of Days equal to the calendar days in its respective month.
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting on 1st.
        CreateVendorContractWithDeferrals('<-CY>', true);

        // [WHEN] Billing covers 1st to last day of a later month (full months only) and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY>', '<-CY+5M+CM>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify each deferral period has Number of Days equal to the calendar days in that month.
        DeferralCount := VendorContractDeferral.Count();
        Assert.IsTrue(DeferralCount > 1, MultipleDeferralPeriodsExpectedErr);
        for i := 1 to DeferralCount do begin
            Assert.AreEqual(
                Date2DMY(CalcDate('<CM>', VendorContractDeferral."Posting Date"), 1),
                VendorContractDeferral."Number of Days",
                FullMonthDaysMismatchErr);
            if i < DeferralCount then
                VendorContractDeferral.Next();
        end;
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,MessageHandler')]
    procedure MultiPeriodBothPartialMonthsDeferralHasCorrectDays()
    var
        FirstDayOfBillingPeriod: Date;
        LastDayOfBillingPeriod: Date;
        ExpectedFirstMonthDays: Integer;
        ExpectedLastMonthDays: Integer;
        DeferralCount: Integer;
        i: Integer;
    begin
        // [SCENARIO 10097] When billing starts mid-month and ends mid-month in a later month, the first period uses remaining days, middle periods use full calendar days, and the last period uses day-of-month of end date.
        Initialize();

        // [GIVEN] A vendor contract with deferrals starting mid-month.
        CreateVendorContractWithDeferrals('<-CY+14D>', true);

        // [WHEN] Billing covers partial first and last months and the document is posted.
        CreateBillingProposalAndCreateBillingDocuments('<-CY+14D>', '<-CY+6M+19D>');
        PostPurchDocumentAndFetchDeferrals();

        // [THEN] Verify first partial month has Number of Days equal to remaining days in the month.
        FirstDayOfBillingPeriod := CalcDate('<-CY+14D>', WorkDate());
        LastDayOfBillingPeriod := CalcDate('<-CY+6M+19D>', WorkDate());
        ExpectedFirstMonthDays := CalcDate('<CM>', FirstDayOfBillingPeriod) - FirstDayOfBillingPeriod + 1;
        ExpectedLastMonthDays := Date2DMY(LastDayOfBillingPeriod, 1);
        DeferralCount := VendorContractDeferral.Count();
        Assert.IsTrue(DeferralCount > 2, MultiplePartialDeferralPeriodsExpectedErr);
        Assert.AreEqual(ExpectedFirstMonthDays, VendorContractDeferral."Number of Days", FirstPartialMonthDaysMismatchErr);
        VendorContractDeferral.Next();

        // [THEN] Verify middle full months have Number of Days equal to calendar days in each month.
        for i := 2 to DeferralCount - 1 do begin
            Assert.AreEqual(
                Date2DMY(CalcDate('<CM>', VendorContractDeferral."Posting Date"), 1),
                VendorContractDeferral."Number of Days",
                FullMonthDaysMismatchErr);
            VendorContractDeferral.Next();
        end;

        // [THEN] Verify last partial month has Number of Days equal to day-of-month of the end date.
        Assert.AreEqual(ExpectedLastMonthDays, VendorContractDeferral."Number of Days", LastPartialMonthDaysMismatchErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsReleaseSucceedsWhenGLAccountHasDefaultDeferralTemplateAndJournalTemplMandatory()
    var
        DeferralTemplate: Record "Deferral Template";
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        GLAmountBeforeRelease: Decimal;
        GLAmountAfterRelease: Decimal;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 632489] When "Journal Templ. Name Mandatory" is TRUE and G/L Account has a Default Deferral Template Code,
        // the Contract Deferrals Release report should successfully post without error
        // "Gen. Journal Template does not exist (Name = '')".
        Initialize();

        // [GIVEN] General Ledger Setup has "Journal Templ. Name Mandatory" = TRUE.
        SetPostingAllowTo(0D);
        SetJournalTemplateNameMandatory(true);

        // [GIVEN] Purchases & Payables Setup has "P. Invoice Template Name" set.
        SetupPurchInvoiceTemplateInPurchSetup();

        // [GIVEN] Subscription Contract Setup has "Def. Rel. Jnl. Template Name" and "Def. Rel. Jnl. Batch Name" set.
        SetupDeferralReleaseJournalTemplateAndBatch();

        // [GIVEN] A vendor contract with deferrals enabled.
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] The G/L Account used for Vendor Sub. Contract Deferral has a Default Deferral Template Code set.
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, Enum::"Deferral Calculation Method"::"Straight-Line",
            Enum::"Deferral Calculation Start Date"::"Posting Date", 12);
        GLAccount.Get(GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        GLAccount."Default Deferral Template Code" := DeferralTemplate."Deferral Code";
        GLAccount.Modify(false);

        // [GIVEN] Post the contract invoice
        PostPurchDocumentAndFetchDeferrals();

        // [WHEN] Run Contract Deferrals Release
        GetGLEntryAmountFromAccountNo(GLAmountBeforeRelease, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        PostingDate := VendorContractDeferral."Posting Date";
        Commit();
        ContractDeferralsRelease.Run();

        // [THEN] The deferral is successfully released without error
        VendorContractDeferral.Get(VendorContractDeferral."Entry No.");
        VendorContractDeferral.TestField(Released, true);
        VendorContractDeferral.TestField("G/L Entry No.");

        // [THEN] GL entry is posted with Subscription Contract No. and the amount is released from the deferral account.
        GLEntry.Get(VendorContractDeferral."G/L Entry No.");
        GLEntry.TestField("Subscription Contract No.", VendorContractDeferral."Subscription Contract No.");
        GetGLEntryAmountFromAccountNo(GLAmountAfterRelease, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(GLAmountBeforeRelease - VendorContractDeferral.Amount, GLAmountAfterRelease, AmountNotMovedFromDeferralsAccountErr);
    end;

    [Test]
    [HandlerFunctions('CreateVendorBillingDocsContractPageHandler,ContractDeferralsReleaseRequestPageHandler,MessageHandler')]
    procedure DeferralsReleaseSucceedsWhenGLAccountHasDefaultDeferralTemplateAndJournalTemplNotMandatory()
    var
        DeferralTemplate: Record "Deferral Template";
        GLAccount: Record "G/L Account";
        GLEntry: Record "G/L Entry";
        ContractDeferralsRelease: Report "Contract Deferrals Release";
        GLAmountBeforeRelease: Decimal;
        GLAmountAfterRelease: Decimal;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 632489] When "Journal Templ. Name Mandatory" is FALSE and Subscription Contract Setup has no journal template/batch,
        // and G/L Account has a Default Deferral Template Code, the Contract Deferrals Release report should
        // successfully post without error "Gen. Journal Template does not exist (Name = '')".
        Initialize();

        // [GIVEN] General Ledger Setup has "Journal Templ. Name Mandatory" = FALSE.
        SetPostingAllowTo(0D);
        SetJournalTemplateNameMandatory(false);

        // [GIVEN] Purchases & Payables Setup has "P. Invoice Template Name" set.
        SetupPurchInvoiceTemplateInPurchSetup();

        // [GIVEN] Subscription Contract Setup has empty "Def. Rel. Jnl. Template Name" and "Def. Rel. Jnl. Batch Name".
        ClearDeferralReleaseJournalTemplateAndBatch();

        // [GIVEN] A vendor contract with deferrals enabled.
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        // [GIVEN] The G/L Account used for Vendor Sub. Contract Deferral has a Default Deferral Template Code set.
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        LibraryERM.CreateDeferralTemplate(DeferralTemplate, Enum::"Deferral Calculation Method"::"Straight-Line",
            Enum::"Deferral Calculation Start Date"::"Posting Date", 12);
        GLAccount.Get(GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        GLAccount."Default Deferral Template Code" := DeferralTemplate."Deferral Code";
        GLAccount.Modify(false);

        // [GIVEN] Post the contract invoice.
        PostPurchDocumentAndFetchDeferrals();

        // [WHEN] Run Contract Deferrals Release.
        GetGLEntryAmountFromAccountNo(GLAmountBeforeRelease, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        PostingDate := VendorContractDeferral."Posting Date";
        Commit();
        ContractDeferralsRelease.Run();

        // [THEN] The deferral is successfully released without error.
        VendorContractDeferral.Get(VendorContractDeferral."Entry No.");
        VendorContractDeferral.TestField(Released, true);
        VendorContractDeferral.TestField("G/L Entry No.");

        // [THEN] GL entry is posted with Subscription Contract No. and the amount is released from the deferral account.
        GLEntry.Get(VendorContractDeferral."G/L Entry No.");
        GLEntry.TestField("Subscription Contract No.", VendorContractDeferral."Subscription Contract No.");
        GetGLEntryAmountFromAccountNo(GLAmountAfterRelease, GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        Assert.AreEqual(GLAmountBeforeRelease - VendorContractDeferral.Amount, GLAmountAfterRelease, AmountNotMovedFromDeferralsAccountErr);
    end;

    #endregion Tests

    #region Procedures

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Vendor Deferrals Test");
        ClearAll();
        GLSetup.Get();
        ContractTestLibrary.InitContractsApp();

        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Vendor Deferrals Test");
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Vendor Deferrals Test");

    end;

    local procedure CreatePaymentAndApplyToInvoice(VendorNo: Code[20]; AppliesToDocNo: Code[20]; Amount: Decimal)
    var
        GLAccount: Record "G/L Account";
        GenJournalBatch: Record "Gen. Journal Batch";
        GenJournalLine: Record "Gen. Journal Line";
    begin
        CreateGeneralJournalBatch(GenJournalBatch);
        LibraryERM.CreateGLAccount(GLAccount);
        LibraryERM.CreateGeneralJnlLine(GenJournalLine, GenJournalBatch."Journal Template Name", GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
                                        GenJournalLine."Account Type"::Vendor, VendorNo, Amount);

        // Value of Document No. is not important.
        GenJournalLine.Validate("Document No.", GenJournalLine."Journal Batch Name" + Format(GenJournalLine."Line No."));
        GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);
        GenJournalLine.Validate("Applies-to Doc. No.", AppliesToDocNo);
        GenJournalLine.Validate("Bal. Account No.", GLAccount."No.");
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure CreatePurchaseDocumentsFromVendorContractWODeferrals()
    var
        SubscriptionLine: Record "Subscription Line";
    begin
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        ContractTestLibrary.DisableDeferralsForVendorContract(VendorContract, false);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');

        SubscriptionLine.SetRange(Partner, SubscriptionLine.Partner::Vendor);
        SubscriptionLine.SetRange("Subscription Contract No.", VendorContract."No.");
        SubscriptionLine.ModifyAll("Create Contract Deferrals", Enum::"Create Contract Deferrals"::No);
    end;

    local procedure GetDeferralBaseAmount(): Decimal
    begin
        PurchaseLine.Get(BillingLine.GetPurchaseDocumentTypeFromBillingDocumentType(), BillingLine."Document No.", BillingLine."Document Line No.");
        exit(PurchaseLine.Amount);
    end;

    local procedure CalculateNumberOfBillingMonths()
    var
        StartingDate: Date;
    begin
        BillingLine.FindLast();
        PurchaseLine.SetRange("Document No.", BillingLine."Document No.");
        PurchaseLine.SetFilter("No.", '<>%1', '');
        PurchaseLine.FindSet();
        repeat
            StartingDate := PurchaseLine."Recurring Billing from";
            repeat
                TotalNumberOfMonths += 1;
                StartingDate := CalcDate('<1M>', StartingDate);
            until StartingDate > CalcDate('<CM>', PurchaseLine."Recurring Billing to");
        until PurchaseLine.Next() = 0;
    end;

    local procedure CreateBillingProposalAndCreateBillingDocuments(BillingDateFormula: Text; BillingToDateFormula: Text)
    begin
        ContractTestLibrary.CreateRecurringBillingTemplate(BillingTemplate, BillingDateFormula, BillingToDateFormula, '', Enum::"Service Partner"::Vendor);
        ContractTestLibrary.CreateBillingProposal(BillingTemplate, Enum::"Service Partner"::Vendor);
        BillingLine.SetRange("Billing Template Code", BillingTemplate.Code);
        BillingLine.SetRange(Partner, BillingLine.Partner::Vendor);
        Codeunit.Run(Codeunit::"Create Billing Documents", BillingLine); // CreateVendorBillingDocsContractPageHandler, MessageHandler
        BillingLine.FindLast();
        PurchaseHeader.Get(BillingLine.GetPurchaseDocumentTypeFromBillingDocumentType(), BillingLine."Document No.");
        if PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::Invoice then
            PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID())
        else
            PurchaseHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(false);
    end;

    local procedure CreateGeneralJournalBatch(var GenJournalBatch: Record "Gen. Journal Batch")
    var
        GenJournalTemplate: Record "Gen. Journal Template";
    begin
        GenJournalTemplate.SetRange(Recurring, false);
        GenJournalTemplate.SetRange(Type, GenJournalTemplate.Type::General);
        LibraryERM.FindGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
    end;

    local procedure CreateVendorContractWithDeferrals(BillingDateFormula: Text; IsVendorContractLCY: Boolean)
    begin
        CreateVendorContractWithDeferrals(BillingDateFormula, IsVendorContractLCY, 1);
    end;

    local procedure CreateVendorContractWithDeferrals(BillingDateFormula: Text; IsVendorContractLCY: Boolean; ServiceCommitmentCount: Integer)
    var
        i: Integer;
    begin
        if IsVendorContractLCY then
            ContractTestLibrary.CreateVendorInLCY(Vendor)
        else
            ContractTestLibrary.CreateVendor(Vendor);

        ContractTestLibrary.CreateItemWithServiceCommitmentOption(Item, Enum::"Item Service Commitment Type"::"Service Commitment Item");
        Item.Validate("Unit Cost", 1200);
        Item.Modify(false);
        ContractTestLibrary.CreateServiceObjectForItem(ServiceObject, Item."No.");
        ServiceObject.Validate(Quantity, 1);
        ServiceObject.Modify(false);

        ContractTestLibrary.CreateServiceCommitmentTemplate(ServiceCommitmentTemplate, '<1M>', 10, Enum::"Invoicing Via"::Contract, Enum::"Calculation Base Type"::"Item Price", false);
        ContractTestLibrary.CreateServiceCommitmentPackage(ServiceCommitmentPackage);
        for i := 1 to ServiceCommitmentCount do begin
            ContractTestLibrary.CreateServiceCommitmentPackageLine(ServiceCommitmentPackage.Code, ServiceCommitmentTemplate.Code, ServiceCommPackageLine);
            ContractTestLibrary.UpdateServiceCommitmentPackageLine(ServiceCommPackageLine, '<12M>', 10, '12M', '<1M>', Enum::"Service Partner"::Vendor, Item."No.");
        end;

        ContractTestLibrary.AssignItemToServiceCommitmentPackage(Item, ServiceCommitmentPackage.Code);
        ServiceCommitmentPackage.SetFilter(Code, ItemServCommitmentPackage.GetPackageFilterForItem(ServiceObject."Source No."));
        ServiceObject.InsertServiceCommitmentsFromServCommPackage(CalcDate(BillingDateFormula, WorkDate()), ServiceCommitmentPackage);

        ContractTestLibrary.CreateVendorContractAndCreateContractLinesForItems(VendorContract, ServiceObject, Vendor."No.");
    end;

    local procedure CreateVendorContractWithGLAccountLine(BillingDateFormula: Text)
    var
        TempServiceCommitment: Record "Subscription Line" temporary;
    begin
        ContractTestLibrary.CreateVendorInLCY(Vendor);
        LineGLAccount.Get(LibraryERM.CreateGLAccountWithPurchSetup());
        ContractTestLibrary.CreateServiceObjectForGLAccountWithServiceCommitments(ServiceObject, LineGLAccount, 0, 1, '<1M>', '<1M>', CalcDate(BillingDateFormula, WorkDate()), 1200);

        ContractTestLibrary.CreateVendorContract(VendorContract, Vendor."No.");
        ContractTestLibrary.FillTempServiceCommitmentForVendor(TempServiceCommitment, ServiceObject, VendorContract);
        ContractTestLibrary.CreateVendorContractLinesFromServiceCommitments(VendorContract, TempServiceCommitment);
        ContractTestLibrary.SetGeneralPostingSetup(Vendor."Gen. Bus. Posting Group", LineGLAccount."Gen. Prod. Posting Group", false, Enum::"Service Partner"::Vendor);
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", LineGLAccount."Gen. Prod. Posting Group");
        if GeneralPostingSetup."Purch. Line Disc. Account" = '' then begin
            GeneralPostingSetup."Purch. Line Disc. Account" := LibraryERM.CreateGLAccountNo();
            GeneralPostingSetup.Modify(false);
        end;
    end;

    local procedure CreateVendorContractWithPositiveAndNegativeQuantityLines(NegativeLineCalculationBaseFactor: Decimal)
    var
        NegativeQtyServiceObject: Record "Subscription Header";
        SubscriptionLine: Record "Subscription Line";
        TempSubscriptionLine: Record "Subscription Line" temporary;
        CalculationBaseAmount: Decimal;
    begin
        CreateVendorContractWithDeferrals('<2M-CM>', true);
        SubscriptionLine.SetRange("Subscription Header No.", ServiceObject."No.");
        SubscriptionLine.SetRange(Partner, SubscriptionLine.Partner::Vendor);
        SubscriptionLine.FindFirst();
        CalculationBaseAmount := SubscriptionLine."Calculation Base Amount";
        PositiveQtyContractLineNo := SubscriptionLine."Subscription Contract Line No.";

        ContractTestLibrary.CreateServiceObjectForItem(NegativeQtyServiceObject, Item."No.");
        // Quantity validation rejects negative values; such subscriptions exist from contract extensions made before the Extend Contract page enforced it
        NegativeQtyServiceObject.Quantity := -1;
        NegativeQtyServiceObject.Modify(false);
        NegativeQtyServiceObject.InsertServiceCommitmentsFromServCommPackage(CalcDate('<2M-CM>', WorkDate()), ServiceCommitmentPackage);

        SubscriptionLine.SetRange("Subscription Header No.", NegativeQtyServiceObject."No.");
        SubscriptionLine.FindFirst();
        SubscriptionLine.Validate("Calculation Base Amount", Round(CalculationBaseAmount * NegativeLineCalculationBaseFactor, GLSetup."Amount Rounding Precision"));
        SubscriptionLine.Modify(false);

        ContractTestLibrary.FillTempServiceCommitmentForVendor(TempSubscriptionLine, NegativeQtyServiceObject, VendorContract);
        ContractTestLibrary.CreateVendorContractLinesFromServiceCommitments(VendorContract, TempSubscriptionLine);
        SubscriptionLine.Get(SubscriptionLine."Entry No.");
        NegativeQtyContractLineNo := SubscriptionLine."Subscription Contract Line No.";
    end;

    local procedure FetchAndTestUpdatedVendorContractDeferral()
    var
        UpdatedVendorContractDeferral: Record "Vend. Sub. Contract Deferral";
    begin
        UpdatedVendorContractDeferral.Get(VendorContractDeferral."Entry No.");
        Assert.AreNotEqual(PrevGLEntry, UpdatedVendorContractDeferral."G/L Entry No.", 'G/L Entry No. is not properly assigned');
        TestPurchaseInvoiceDeferralsReleasedFields(UpdatedVendorContractDeferral, PostingDate);
        TestGLEntryFields(UpdatedVendorContractDeferral."G/L Entry No.", UpdatedVendorContractDeferral);
        PrevGLEntry := UpdatedVendorContractDeferral."G/L Entry No.";
    end;

    local procedure FetchVendorContractDeferrals(DocumentNo: Code[20])
    begin
        VendorContractDeferral.Reset();
        VendorContractDeferral.SetRange("Document No.", DocumentNo);
        VendorContractDeferral.FindFirst();
    end;

    local procedure ClearCorrectionDocumentNoFromBillingLines(CreditMemoDocumentNo: Code[20])
    var
        CrMemoBillingLine: Record "Billing Line";
    begin
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Vendor);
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
            DailyDefBaseAmount := CurrExchRate.ExchangeAmtFCYToLCY(PurchaseHeader."Posting Date", PurchaseHeader."Currency Code", DailyDefBaseAmount, PurchaseHeader."Currency Factor");
            SourceDeferralBaseAmount := CurrExchRate.ExchangeAmtFCYToLCY(PurchaseHeader."Posting Date", PurchaseHeader."Currency Code", SourceDeferralBaseAmount, PurchaseHeader."Currency Factor");
        end;
        FirstMonthDays := CalcDate('<CM>', FirstDayOfBillingPeriod) - FirstDayOfBillingPeriod + 1;
        FirstMonthDefBaseAmount := Round(FirstMonthDays * DailyDefBaseAmount, GLSetup."Amount Rounding Precision");
        LastMonthDays := Date2DMY(LastDayOfBillingPeriod, 1);
        LastMonthDefBaseAmount := Round(LastMonthDays * DailyDefBaseAmount, GLSetup."Amount Rounding Precision");
        MonthlyDefBaseAmount := Round((SourceDeferralBaseAmount - FirstMonthDefBaseAmount - LastMonthDefBaseAmount) / NumberOfPeriods, GLSetup."Amount Rounding Precision");
        LastMonthDefBaseAmount := SourceDeferralBaseAmount - MonthlyDefBaseAmount * NumberOfPeriods - FirstMonthDefBaseAmount;
    end;

    local procedure GetGLEntryAmountFromAccountNo(var GlEntryAmount: Decimal; GLAccountNo: Code[20])
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.SetRange("G/L Account No.", GLAccountNo);
        GLEntry.CalcSums(Amount);
        GlEntryAmount := GLEntry.Amount;
    end;

    local procedure MockBillingLineForPurchaseLineAndSubscriptionLine(var BillingLine2: Record "Billing Line"; PurchaseLine2: Record "Purchase Line"; SubscriptionLine: Record "Subscription Line")
    begin
        BillingLine2.InitNewBillingLine();
        BillingLine2."Document Type" := BillingLine2.GetBillingDocumentTypeFromSalesDocumentType(PurchaseLine2."Document Type");
        BillingLine2."Document No." := PurchaseLine2."Document No.";
        BillingLine2."Document Line No." := PurchaseLine2."Line No.";
        BillingLine2."Subscription Line Entry No." := SubscriptionLine."Entry No.";
        BillingLine2."Subscription Contract No." := SubscriptionLine."Subscription Contract No.";
        BillingLine2.Insert(false);
    end;

    local procedure MockSalesLine(var PurchaseLine2: Record "Purchase Line")
    var
        PurchaseHeader2: Record "Purchase Header";
    begin
        PurchaseHeader2.Init();
        PurchaseHeader2."Document Type" := PurchaseLine2."Document Type"::Invoice;
        PurchaseHeader2.Insert(true);
        PurchaseLine2.Init();
        PurchaseLine2."Document Type" := PurchaseLine2."Document Type"::Invoice;
        PurchaseLine2."Document No." := PurchaseHeader2."No.";
        PurchaseLine2."Line No." := 10000;
        PurchaseLine2.Insert(false);
    end;

    local procedure MockSubscriptionContract(var VendorSubscriptionContract: Record "Vendor Subscription Contract")
    begin
        VendorSubscriptionContract.Init();
        VendorSubscriptionContract.Insert(true);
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
        SubscriptionLine.Partner := SubscriptionLine.Partner::Vendor;
        SubscriptionLine."Subscription Contract No." := ContractNo;
        SubscriptionLine.Insert(false);
    end;

    local procedure PostPurchCreditMemo()
    begin
        CorrectPostedPurchaseInvoice.CreateCreditMemoCopyDocument(PurchaseInvoiceHeader, PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader.Modify(false);
        ContractTestLibrary.SetReasonCode(PurchaseCrMemoHeader);
        CorrectedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true);
    end;

    local procedure PostPurchCreditMemoAndFetchDeferrals()
    begin
        PostPurchCreditMemo();
        PurchaseCrMemoDeferral.SetRange("Document No.", CorrectedDocumentNo);
        PurchaseCrMemoDeferral.FindFirst();
    end;

    local procedure PostPurchDocumentAndFetchDeferrals()
    begin
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        FetchVendorContractDeferrals(PostedDocumentNo);
    end;

    local procedure PostPurchDocumentAndGetPurchInvoice()
    begin
        PostedDocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchaseInvoiceHeader.Get(PostedDocumentNo);
    end;

    local procedure PostPurchInvoiceWithSharedContractLine(var FirstInvoiceLineNo: Integer; var SecondInvoiceLineNo: Integer)
    var
        InvoiceBillingLine: Record "Billing Line";
        SharedContractLineNo: Integer;
    begin
        CreateVendorContractWithDeferrals('<2M-CM>', true, 2);
        CreateBillingProposalAndCreateBillingDocuments('<2M-CM>', '<8M+CM>');
        InvoiceBillingLine.SetRange(Partner, InvoiceBillingLine.Partner::Vendor);
        InvoiceBillingLine.SetRange("Document Type", InvoiceBillingLine."Document Type"::Invoice);
        InvoiceBillingLine.SetRange("Document No.", PurchaseHeader."No.");
        InvoiceBillingLine.FindFirst();
        SharedContractLineNo := InvoiceBillingLine."Subscription Contract Line No.";
        InvoiceBillingLine.ModifyAll("Subscription Contract Line No.", SharedContractLineNo, false);
        PostPurchDocumentAndGetPurchInvoice();
        PurchInvLine.SetRange("Document No.", PurchaseInvoiceHeader."No.");
        PurchInvLine.SetRange("Subscription Contract Line No.", SharedContractLineNo);
        PurchInvLine.FindFirst();
        FirstInvoiceLineNo := PurchInvLine."Line No.";
        PurchInvLine.FindLast();
        SecondInvoiceLineNo := PurchInvLine."Line No.";
        Assert.AreNotEqual(FirstInvoiceLineNo, SecondInvoiceLineNo, 'The invoice must contain two lines for the same contract line.');
    end;

    local procedure PostCorrectivePurchCreditMemoForInvoiceLine(InvoiceLineNo: Integer): Code[20]
    var
        CrMemoBillingLine: Record "Billing Line";
        CrMemoPurchaseLine: Record "Purchase Line";
        LineNosToDelete: List of [Integer];
        LineNo: Integer;
    begin
        CreateCorrectivePurchCreditMemo();
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Vendor);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", PurchaseCrMemoHeader."No.");
        CrMemoBillingLine.SetRange("Correction Document Line No.", InvoiceLineNo);
        Assert.RecordIsNotEmpty(CrMemoBillingLine);
        CrMemoBillingLine.SetFilter("Correction Document Line No.", '<>%1', InvoiceLineNo);
        if CrMemoBillingLine.FindSet() then
            repeat
                if not LineNosToDelete.Contains(CrMemoBillingLine."Document Line No.") then
                    LineNosToDelete.Add(CrMemoBillingLine."Document Line No.");
            until CrMemoBillingLine.Next() = 0;
        foreach LineNo in LineNosToDelete do
            if CrMemoPurchaseLine.Get(PurchaseCrMemoHeader."Document Type", PurchaseCrMemoHeader."No.", LineNo) then
                CrMemoPurchaseLine.Delete(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true));
    end;

    local procedure VerifyVendorInvoiceLineDeferralsReversed(InvoiceLineNoFilter: Text; CreditMemoNo: Code[20])
    var
        InvoiceDeferral: Record "Vend. Sub. Contract Deferral";
        CreditMemoDeferral: Record "Vend. Sub. Contract Deferral";
    begin
        InvoiceDeferral.SetRange("Document Type", InvoiceDeferral."Document Type"::Invoice);
        InvoiceDeferral.SetRange("Document No.", PurchaseInvoiceHeader."No.");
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

    local procedure CreateCorrectivePurchCreditMemo()
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        // The invoice is no longer fully open after the first partial credit memo, so CreateCreditMemoCopyDocument would not create another one.
        Clear(PurchaseCrMemoHeader);
        PurchaseCrMemoHeader."Document Type" := PurchaseCrMemoHeader."Document Type"::"Credit Memo";
        PurchaseCrMemoHeader.Insert(true);
        CopyDocumentMgt.SetPropertiesForCorrectiveCreditMemo(true);
        CopyDocumentMgt.CopyPurchaseDocForInvoiceCancelling(PurchaseInvoiceHeader."No.", PurchaseCrMemoHeader);
        ContractTestLibrary.SetReasonCode(PurchaseCrMemoHeader);
        PurchaseCrMemoHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        PurchaseCrMemoHeader.Modify(false);
    end;

    local procedure PostCorrectivePurchCreditMemoForContractLine(ContractLineNo: Integer): Code[20]
    var
        CrMemoBillingLine: Record "Billing Line";
        CrMemoPurchaseLine: Record "Purchase Line";
        LineNosToDelete: List of [Integer];
        LineNo: Integer;
    begin
        CreateCorrectivePurchCreditMemo();
        CrMemoBillingLine.SetRange(Partner, CrMemoBillingLine.Partner::Vendor);
        CrMemoBillingLine.SetRange("Document Type", CrMemoBillingLine."Document Type"::"Credit Memo");
        CrMemoBillingLine.SetRange("Document No.", PurchaseCrMemoHeader."No.");
        CrMemoBillingLine.SetRange("Subscription Contract Line No.", ContractLineNo);
        Assert.RecordIsNotEmpty(CrMemoBillingLine);
        CrMemoBillingLine.SetFilter("Subscription Contract Line No.", '<>%1', ContractLineNo);
        if CrMemoBillingLine.FindSet() then
            repeat
                if not LineNosToDelete.Contains(CrMemoBillingLine."Document Line No.") then
                    LineNosToDelete.Add(CrMemoBillingLine."Document Line No.");
            until CrMemoBillingLine.Next() = 0;
        foreach LineNo in LineNosToDelete do
            if CrMemoPurchaseLine.Get(PurchaseCrMemoHeader."Document Type", PurchaseCrMemoHeader."No.", LineNo) then
                CrMemoPurchaseLine.Delete(true);
        exit(LibraryPurchase.PostPurchaseDocument(PurchaseCrMemoHeader, true, true));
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

    local procedure VerifyVendorContractLineDeferralsReversed(ContractLineNo: Integer; CreditMemoNo: Code[20])
    var
        InvoiceDeferral: Record "Vend. Sub. Contract Deferral";
        CreditMemoDeferral: Record "Vend. Sub. Contract Deferral";
    begin
        InvoiceDeferral.SetRange("Document Type", InvoiceDeferral."Document Type"::Invoice);
        InvoiceDeferral.SetRange("Document No.", PurchaseInvoiceHeader."No.");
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

    local procedure ReleaseVendorContractDeferralsOfDocument(DocumentNoFilter: Text)
    var
        DocumentDeferral: Record "Vend. Sub. Contract Deferral";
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
        GLSetup."Allow Posting From" := 0D;
        GLSetup."Allow Posting To" := PostingTo;
        GLSetup.Modify(false);
    end;

    local procedure SetPurchDocumentAndVendorContractDeferrals(BillingDateFormula: Text; BillingToDateFormula: Text; CalculateInLCY: Boolean; NumberOfPeriods: Integer; var VendorDeferralCount: Integer)
    begin
        CreateVendorContractWithDeferrals(BillingDateFormula, CalculateInLCY);
        CreateBillingProposalAndCreateBillingDocuments(BillingDateFormula, BillingToDateFormula);

        BillingLine.FindLast();
        DeferralBaseAmount := GetDeferralBaseAmount();
        PostPurchDocumentAndFetchDeferrals();
        VendorDeferralCount := VendorContractDeferral.Count;
        GetCalculatedMonthAmountsForDeferrals(DeferralBaseAmount, NumberOfPeriods, CalcDate(BillingDateFormula, WorkDate()), CalcDate(BillingToDateFormula, WorkDate()), CalculateInLCY);
    end;

    local procedure TestGLEntryFields(EntryNo: Integer; LocalVendorContractDeferrals: Record "Vend. Sub. Contract Deferral")
    var
        GLEntry: Record "G/L Entry";
    begin
        GLEntry.Get(EntryNo);
        GLEntry.TestField("Document No.", LocalVendorContractDeferrals."Document No.");
        GLEntry.TestField("Dimension Set ID", LocalVendorContractDeferrals."Dimension Set ID");
        GLEntry.TestField("Subscription Contract No.", LocalVendorContractDeferrals."Subscription Contract No.");
    end;

    local procedure TestPurchaseInvoiceDeferralsReleasedFields(DeferralsToTest: Record "Vend. Sub. Contract Deferral"; DocumentPostingDate: Date)
    begin
        DeferralsToTest.TestField("Release Posting Date", DocumentPostingDate);
        DeferralsToTest.TestField(Released, true);
    end;

    local procedure TestVendorContractDeferralsFields()
    begin
        VendorContractDeferral.TestField("Subscription Contract No.", BillingLine."Subscription Contract No.");
        VendorContractDeferral.TestField("Document No.", PostedDocumentNo);
        VendorContractDeferral.TestField("Vendor No.", PurchaseHeader."Buy-from Vendor No.");
        VendorContractDeferral.TestField("Pay-to Vendor No.", PurchaseHeader."Pay-to Vendor No.");
        VendorContractDeferral.TestField("Document Posting Date", PurchaseHeader."Posting Date");
    end;

    local procedure VerifyVendorDeferralGLEntries(DocumentNoFilter: Text; ExpectedContractAccountAmount: Decimal)
    var
        GLEntry: Record "G/L Entry";
    begin
        GeneralPostingSetup.Get(Vendor."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group");
        GLEntry.SetFilter("Document No.", DocumentNoFilter);
        GLEntry.SetRange("G/L Account No.", GeneralPostingSetup."Vend. Sub. Contr. Def. Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, DeferralAccountNotClearedErr);
        GLEntry.SetRange("G/L Account No.", GeneralPostingSetup."Vend. Sub. Contract Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(ExpectedContractAccountAmount, GLEntry.Amount, ContractAccountAmountMismatchErr);
    end;

    local procedure VerifyVendorDeferralSignsPerContractLine(DocumentNo: Code[20])
    var
        DocumentDeferral: Record "Vend. Sub. Contract Deferral";
    begin
        DocumentDeferral.SetRange("Document No.", DocumentNo);
        DocumentDeferral.SetRange("Subscription Contract Line No.", PositiveQtyContractLineNo);
        Assert.RecordIsNotEmpty(DocumentDeferral);
        DocumentDeferral.SetFilter(Amount, '<=0');
        Assert.IsTrue(DocumentDeferral.IsEmpty(), PositiveLineDeferralSignErr);

        DocumentDeferral.SetRange(Amount);
        DocumentDeferral.SetRange("Subscription Contract Line No.", NegativeQtyContractLineNo);
        Assert.RecordIsNotEmpty(DocumentDeferral);
        DocumentDeferral.SetFilter(Amount, '>=0');
        Assert.IsTrue(DocumentDeferral.IsEmpty(), NegativeLineDeferralSignErr);
    end;

    local procedure VerifyVendorDeferralsOffsetForContractLine(InvoiceNo: Code[20]; CreditMemoNo: Code[20]; ContractLineNo: Integer)
    var
        DocumentDeferral: Record "Vend. Sub. Contract Deferral";
    begin
        DocumentDeferral.SetRange("Subscription Contract Line No.", ContractLineNo);
        DocumentDeferral.SetRange("Document No.", CreditMemoNo);
        Assert.RecordIsNotEmpty(DocumentDeferral);
        DocumentDeferral.SetFilter("Document No.", '%1|%2', InvoiceNo, CreditMemoNo);
        DocumentDeferral.CalcSums(Amount);
        Assert.AreEqual(0, DocumentDeferral.Amount, DeferralsNotOffsetErr);
    end;

    local procedure VerifyVendorDeferralsOffsetPerContractLine(InvoiceNo: Code[20]; CreditMemoNo: Code[20])
    begin
        VerifyVendorDeferralsOffsetForContractLine(InvoiceNo, CreditMemoNo, PositiveQtyContractLineNo);
        VerifyVendorDeferralsOffsetForContractLine(InvoiceNo, CreditMemoNo, NegativeQtyContractLineNo);
    end;

    local procedure SetJournalTemplateNameMandatory(NewValue: Boolean)
    begin
        GLSetup.Get();
        GLSetup."Journal Templ. Name Mandatory" := NewValue;
        GLSetup.Modify(false);
    end;

    local procedure SetupDeferralReleaseJournalTemplateAndBatch()
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
        ServiceContractSetup: Record "Subscription Contract Setup";
    begin
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
        ServiceContractSetup.Get();
        ServiceContractSetup."Def. Rel. Jnl. Template Name" := GenJournalBatch."Journal Template Name";
        ServiceContractSetup."Def. Rel. Jnl. Batch Name" := GenJournalBatch.Name;
        ServiceContractSetup.Modify(false);
    end;

    local procedure ClearDeferralReleaseJournalTemplateAndBatch()
    var
        ServiceContractSetup: Record "Subscription Contract Setup";
    begin
        ServiceContractSetup.Get();
        ServiceContractSetup."Def. Rel. Jnl. Template Name" := '';
        ServiceContractSetup."Def. Rel. Jnl. Batch Name" := '';
        ServiceContractSetup.Modify(false);
    end;

    local procedure SetupPurchInvoiceTemplateInPurchSetup()
    var
        GenJournalTemplate: Record "Gen. Journal Template";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
    begin
        PurchasesPayablesSetup.Get();
        if PurchasesPayablesSetup."P. Invoice Template Name" <> '' then
            exit;
        LibraryERM.CreateGenJournalTemplate(GenJournalTemplate);
        GenJournalTemplate.Type := GenJournalTemplate.Type::Purchases;
        GenJournalTemplate."Posting No. Series" := LibraryERM.CreateNoSeriesCode();
        GenJournalTemplate.Modify(false);
        PurchasesPayablesSetup."P. Invoice Template Name" := GenJournalTemplate.Name;
        PurchasesPayablesSetup.Modify(false);
    end;

    #endregion Procedures

    #region Handlers

    [ModalPageHandler]
    procedure CreateVendorBillingDocsContractPageHandler(var CreateVendorBillingDocs: TestPage "Create Vendor Billing Docs")
    begin
        CreateVendorBillingDocs.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure ContractDeferralsReleaseRequestPageHandler(var ContractDeferralsRelease: TestRequestPage "Contract Deferrals Release")
    begin
        ContractDeferralsRelease.PostingDateReq.SetValue(PostingDate);
        ContractDeferralsRelease.PostUntilDateReq.SetValue(PostingDate);
        ContractDeferralsRelease.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure ExchangeRateSelectionModalPageHandler(var ExchangeRateSelectionPage: TestPage "Exchange Rate Selection")
    begin
        ExchangeRateSelectionPage.OK().Invoke();
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    #endregion Handlers
}
#pragma warning restore AA0210
