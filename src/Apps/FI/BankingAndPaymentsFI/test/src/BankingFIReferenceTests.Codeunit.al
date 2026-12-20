// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Enums;
using Microsoft.Inventory.Item;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Setup;
using Microsoft.Service.Test;

codeunit 148233 "Banking FI Reference Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        ExpectedImportedPayment: Record "Ref. Payment - Imported FI";
        TempGeneralPostingSetup: Record "General Posting Setup" temporary;
        Assert: Codeunit Assert;
        LibraryBanking: Codeunit "Library - Banking FI";
        LibrarySales: Codeunit "Library - Sales";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryService: Codeunit "Library - Service";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryUtility: Codeunit "Library - Utility";
        ServiceInvoiceNo: Code[20];
        ReferenceMustBeNumericErr: Label 'The value string must be numeric';
        MissingReferenceSetupErr: Label 'Reference Nos. must have a value in Sales & Receivables Setup';

    [Test]
    procedure PrepaymentReferenceReachesCustomerLedgerAndMatchesReceipt()
    var
        Header: Record "Sales Header";
        Invoice: Record "Sales Invoice Header";
        Entry: Record "Cust. Ledger Entry";
        Imported: Record "Ref. Payment - Imported FI";
        Journal: Record "Gen. Journal Line";
        JournalTemplate: Record "Gen. Journal Template";
        Batch: Record "Gen. Journal Batch";
        Bank: Record "Bank Account";
        Payments: Codeunit "Ref. Payment Management FI";
        ImportedPaymentNo: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An actual prepayment invoice carries its reference through the customer entry and receipt matching.
        Initialize();

        // [GIVEN] A sales order with a configured prepayment account.
        CreatePrepaymentOrder(Header, 100);

        // [WHEN] The prepayment invoice is posted through the production posting codeunit.
        Invoice.Get(LibrarySales.PostSalesPrepaymentInvoice(Header));
        LibraryERM.FindCustomerLedgerEntry(Entry, Entry."Document Type"::Invoice, Invoice."No.");

        // [THEN] A nonempty reference reaches the real customer ledger entry.
        Assert.AreNotEqual('', Invoice."Payment Reference No.", 'Posting must generate the prepayment reference.');
        Assert.AreEqual(Invoice."Payment Reference No.", Entry."Payment Reference No.", 'The customer entry must receive the posted prepayment reference.');

        // [GIVEN] A bank receipt with that reference and an empty journal.
        Imported.SetRange("Posted to G/L", false);
        Imported.DeleteAll();
        Imported.Reset();
        LibraryERM.CreateBankAccount(Bank);
        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        LibraryERM.CreateGenJournalBatch(Batch, JournalTemplate.Name);
        Batch."No. Series" := LibraryBanking.CreatePostingNoSeries();
        Batch.Modify();
        Imported.LockTable();
        Imported."No." := LibraryUtility.GetNewRecNo(Imported, Imported.FieldNo("No."));
        ImportedPaymentNo := Imported."No.";
        Imported."Record ID" := 3;
        Imported."Reference No." := Invoice."Payment Reference No.";
        Imported."Filing Code" := 'FI-PREPAYMENT';
        Imported."Banks Posting Date" := WorkDate();
        Imported."Bank Account Code" := Bank."No.";
        Entry.CalcFields("Remaining Amount");
        Imported.Amount := Entry."Remaining Amount";
        Imported.Insert();

        // [WHEN] The real matching routine creates a receipt journal line.
        Payments.MatchLines(JournalTemplate.Name, Batch.Name);

        // [THEN] Both the imported payment and journal apply to the prepayment entry.
        Imported.Get(ImportedPaymentNo);
        Assert.IsTrue(Imported.Matched, 'The prepayment must be discoverable by its replacement reference.');
        Assert.AreEqual(Entry."Entry No.", Imported."Entry No.", 'The bank receipt must match the prepayment customer entry.');
        Journal.SetRange("Journal Template Name", JournalTemplate.Name);
        Journal.SetRange("Journal Batch Name", Batch.Name);
        Journal.FindFirst();
        Assert.AreEqual(Invoice."Payment Reference No.", Journal."Payment Reference No.", 'The receipt journal must retain the matching reference.');
        Assert.AreEqual(Invoice."No.", Journal."Applies-to Doc. No.", 'The receipt must apply to the actual posted prepayment invoice.');
    end;

    [Test]
    procedure PrepaymentCreditMemoDoesNotReuseInvoiceReference()
    var
        Header: Record "Sales Header";
        Entry: Record "Cust. Ledger Entry";
        CreditMemoNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Moving the customer-entry subscriber must not copy an invoice reference onto a prepayment credit memo.
        Initialize();
        CreatePrepaymentOrder(Header, 100);
        LibrarySales.PostSalesPrepaymentInvoice(Header);
        Header.Get(Header."Document Type", Header."No.");

        // [WHEN] The prepayment is reversed with a real credit memo.
        CreditMemoNo := LibrarySales.PostSalesPrepaymentCreditMemo(Header);

        // [THEN] The credit memo does not inherit the invoice-only payment reference.
        LibraryERM.FindCustomerLedgerEntry(Entry, Entry."Document Type"::"Credit Memo", CreditMemoNo);
        Assert.AreEqual('', Entry."Payment Reference No.", 'Invoice reference lookup must not annotate credit memos.');
    end;

    [Test]
    [HandlerFunctions('ServiceInvoiceRequestPage')]
    procedure PostedServiceInvoiceReferenceAgreesWithLedgerPageAndPrint()
    var
        Invoice: Record "Service Invoice Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A posted service invoice displays and prints the reference posted to its customer entry.
        Initialize();
        CreateAndPostServiceDocument(Invoice, false);
        Commit();

        // [WHEN] The production service report generates its dataset.
        ServiceInvoiceNo := Invoice."No.";
        Report.Run(Report::"Service - Invoice (FI)", true, false, Invoice);

        // [THEN] Printed, displayed and posted references agree.
        VerifyServiceReference(Invoice, Invoice."Payment Reference No.");
    end;

    [Test]
    [HandlerFunctions('ServiceInvoiceRequestPage')]
    procedure ServiceOrderKeepsPostedReferenceWhenPrintingDisabled()
    var
        Invoice: Record "Service Invoice Header";
        Setup: Record "Sales & Receivables Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Disabling reference printing does not clear a service order's posted reference or its page value.
        Initialize();
        Setup.Get();
        Setup."Print Payment Reference" := false;
        Setup.Modify();
        CreateAndPostServiceDocument(Invoice, true);
        Commit();

        // [WHEN] The service report is generated with reference printing disabled.
        ServiceInvoiceNo := Invoice."No.";
        Report.Run(Report::"Service - Invoice (FI)", true, false, Invoice);

        // [THEN] Only printing is suppressed; stored, ledger and page references remain intact.
        VerifyServiceReference(Invoice, '');
    end;

    [Test]
    procedure InvoiceDigitsGenerateReference()
    var
        Check: Codeunit "Bank Nos Check FI";
        Reference: Code[20];
    begin
        EnableFeature();
        LibraryBanking.SetInvoiceReferenceSetup();
        Reference := Check.CreateSalesInvReference('INV26874', '');
        Assert.AreEqual('268745', Reference, 'Invoice digits and the 7-3-1 check digit must be preserved.');
        Check.InvReferenceCheck(Reference);
        DisableFeature();
    end;

    [Test]
    procedure CustomerDigitsPrependInvoiceDigits()
    var
        SalesSetup: Record "Sales & Receivables Setup";
        Check: Codeunit "Bank Nos Check FI";
        Reference: Code[20];
    begin
        EnableFeature();
        LibraryBanking.SetInvoiceReferenceSetup();
        SalesSetup.Get();
        SalesSetup."Use Customer No. in Reference" := true;
        SalesSetup.Modify();
        Reference := Check.CreateSalesInvReference('INV26874', 'CUST12');
        Assert.AreEqual('1226874', CopyStr(Reference, 1, 7), 'Customer and invoice digits must retain their order.');
        Check.InvReferenceCheck(Reference);
        DisableFeature();
    end;

    [Test]
    procedure CombinedReferenceCannotExceedTwentyCharacters()
    var
        SalesSetup: Record "Sales & Receivables Setup";
        Check: Codeunit "Bank Nos Check FI";
    begin
        EnableFeature();
        LibraryBanking.SetInvoiceReferenceSetup();
        SalesSetup.Get();
        SalesSetup."Use Customer No. in Reference" := true;
        SalesSetup.Modify();
        asserterror Check.CreateSalesInvReference('1234567890', '1234567890');
        Assert.ExpectedError('Reference number cannot be over 20 character long');
        DisableFeature();
    end;

    [Test]
    [HandlerFunctions('ImportedPaymentLookupHandler')]
    procedure DefaultLookupShowsUnpostedImportedPayment()
    begin
        VerifyDefaultImportedPaymentLookup(false);
    end;

    [Test]
    [HandlerFunctions('ImportedPaymentLookupHandler')]
    procedure DefaultLookupShowsPostedImportedHistory()
    begin
        VerifyDefaultImportedPaymentLookup(true);
    end;

    [Test]
    procedure EmptyInvoiceAndCustomerProduceEmptyReference()
    var
        BankNosCheck: Codeunit "Bank Nos Check FI";
        PaymentReference: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original invoice-number policy produces no reference when both inputs are empty.
        Initialize();

        // [GIVEN] The invoice and customer number reference policy with empty inputs.
        SetOriginalCombinedReferenceSetup();

        // [WHEN] The real generator is called without either number.
        PaymentReference := BankNosCheck.CreateSalesInvReference('', '');

        // [THEN] The original empty result is preserved.
        Assert.AreEqual('', PaymentReference, 'No reference must be fabricated from empty invoice and customer numbers.');
        RestoreSetup();
    end;

    [Test]
    procedure CombinedReferencePreservesOriginalDatePrefixAndNumericValidation()
    var
        SalesSetup: Record "Sales & Receivables Setup";
        BankNosCheck: Codeunit "Bank Nos Check FI";
        PaymentReference: Code[20];
        DateAndNumbers: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original combined reference sequence preserves its checksum, date, prefix and numeric validation.
        Initialize();

        // [GIVEN] Customer and invoice number "1010" both contribute to the reference.
        SetOriginalCombinedReferenceSetup();

        // [WHEN] The original combined reference is generated.
        PaymentReference := BankNosCheck.CreateSalesInvReference('1010', '1010');

        // [THEN] Its exact original checksum and reference are retained.
        Assert.AreEqual('101010106', PaymentReference, 'The original combined reference must not change.');
        BankNosCheck.InvReferenceCheck(PaymentReference);

        // [GIVEN] The date is enabled for the same two numbers.
        SalesSetup.Get();
        SalesSetup."Use Date in Reference" := true;
        SalesSetup.Modify();
        DateAndNumbers := Format(WorkDate(), 0, '<day,2><Month,2><year,2>') + '10101010';

        // [WHEN] The reference is generated with the date.
        PaymentReference := BankNosCheck.CreateSalesInvReference('1010', '1010');

        // [THEN] The date precedes the original numbers.
        Assert.AreEqual(
            DelChr(DateAndNumbers, '<', '0'), CopyStr(PaymentReference, 1, StrLen(DelChr(DateAndNumbers, '<', '0'))),
            'The original reference date format and ordering must be retained after removing leading zeros.');

        // [GIVEN] The original numeric default prefix is enabled.
        SalesSetup."Default Reference Number" := '9';
        SalesSetup.Modify();

        // [WHEN] The same reference is generated with that prefix.
        PaymentReference := BankNosCheck.CreateSalesInvReference('1010', '1010');

        // [THEN] The default precedes the date and numbers.
        Assert.AreEqual('9' + DateAndNumbers, CopyStr(PaymentReference, 1, StrLen(DateAndNumbers) + 1), 'The original default prefix must be retained.');

        // [GIVEN] The original invalid alphabetic default replaces the numeric prefix.
        SalesSetup."Default Reference Number" := 'A';
        SalesSetup.Modify();

        // [WHEN] Checksum generation encounters the alphabetic prefix.
        asserterror BankNosCheck.CreateSalesInvReference('1010', '1010');

        // [THEN] The original numeric error is preserved.
        Assert.ExpectedError(ReferenceMustBeNumericErr);
        Assert.ExpectedErrorCode('ALSystemString');
        RestoreSetup();
    end;

    [Test]
    procedure ReferenceGenerationRequiresOriginalNumberSourceSetup()
    var
        SalesSetup: Record "Sales & Receivables Setup";
        BankNosCheck: Codeunit "Bank Nos Check FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original reference generation rejects disabled invoice numbering without a reference number series.
        Initialize();

        // [GIVEN] All original reference sources are disabled.
        SalesSetup.Get();
        SalesSetup."Use Invoice No. in Reference" := false;
        SalesSetup."Use Customer No. in Reference" := false;
        SalesSetup."Use Date in Reference" := false;
        SalesSetup."Payment Reference Nos." := '';
        SalesSetup."Default Reference Number" := '';
        SalesSetup.Modify();

        // [WHEN] Reference generation is requested for the original two numbers.
        asserterror BankNosCheck.CreateSalesInvReference('1010', '1010');

        // [THEN] The missing original number-source setup is reported.
        Assert.ExpectedError(MissingReferenceSetupErr);
        Assert.ExpectedErrorCode('TestField');
        RestoreSetup();
    end;

    [Test]
    [HandlerFunctions('ServiceInvoiceRequestPage')]
    procedure ServiceInvoiceKeepsPostedReferenceWhenPrintingDisabled()
    var
        Invoice: Record "Service Invoice Header";
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original service invoice posts its reference while suppressing it on the printed report.
        Initialize();

        // [GIVEN] Service invoice "SI" is posted with reference printing disabled.
        SalesSetup.Get();
        SalesSetup."Print Payment Reference" := false;
        SalesSetup.Modify();
        CreateAndPostServiceDocument(Invoice, false);
        ServiceInvoiceNo := Invoice."No.";
        Commit();

        // [WHEN] The real service report generates its dataset.
        Report.Run(Report::"Service - Invoice (FI)", true, false, Invoice);

        // [THEN] The original invoice boundary retains the stored reference but prints none.
        VerifyServiceReference(Invoice, '');
        RestoreSetup();
    end;

    [Test]
    [HandlerFunctions('ServiceInvoiceRequestPage')]
    procedure ServiceOrderReferenceAgreesWithPrintedInvoice()
    var
        Invoice: Record "Service Invoice Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original service order posts and prints its generated reference.
        Initialize();

        // [GIVEN] Service order "SO" is posted with reference printing enabled.
        CreateAndPostServiceDocument(Invoice, true);
        ServiceInvoiceNo := Invoice."No.";
        Commit();

        // [WHEN] The actual posted invoice report generates its dataset.
        Report.Run(Report::"Service - Invoice (FI)", true, false, Invoice);

        // [THEN] The original order boundary retains matching header, ledger, page and printed values.
        VerifyServiceReference(Invoice, Invoice."Payment Reference No.");
        RestoreSetup();
    end;

    [Test]
    procedure OrdinarySalesPostingWithPrepaymentPercentagePreservesReference()
    var
        SalesHeader: Record "Sales Header";
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original prepayment-percentage case uses ordinary sales posting, not prepayment invoicing.
        Initialize();

        // [GIVEN] Sales order "SO" has the original prepayment-percentage precondition.
        CreatePrepaymentOrder(SalesHeader, 0);

        // [WHEN] The original ordinary sales-document posting path is executed.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);

        // [THEN] Its invoice and customer ledger retain the same nonempty reference.
        VerifyOrdinaryPostedSalesReference(DocumentNo);
        RestoreSetup();
    end;

    [Test]
    procedure SalesPostingAcceptsCustomerNumberWithLetters()
    var
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        DocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original alphanumeric customer-number case posts through the actual invoice boundary.
        Initialize();

        // [GIVEN] Customer "C" has letters in its number and contributes to the invoice reference.
        SetOriginalCombinedReferenceSetup();
        LibrarySales.CreateCustomer(Customer);
        Customer.Rename(CopyStr(Customer."No.", 1, MaxStrLen(Customer."No.") - 3) + 'ABC');
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, LibraryInventory.CreateItemNo(), 1);

        // [WHEN] The original sales-invoice posting path is executed.
        DocumentNo := LibrarySales.PostSalesDocument(SalesHeader, false, true);

        // [THEN] A valid numeric reference is retained on the actual invoice and customer entry.
        VerifyOrdinaryPostedSalesReference(DocumentNo);
        RestoreSetup();
    end;

    local procedure Initialize()
    var
        GeneralPostingSetup: Record "General Posting Setup";
    begin
        ApplicationArea('');
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        LibrarySetupStorage.SaveServiceMgtSetup();
        TempGeneralPostingSetup.Reset();
        TempGeneralPostingSetup.DeleteAll();
        if GeneralPostingSetup.FindSet() then
            repeat
                TempGeneralPostingSetup := GeneralPostingSetup;
                TempGeneralPostingSetup.Insert();
            until GeneralPostingSetup.Next() = 0;
        LibraryBanking.InitializeCompanySetup();
        InitializePosting();
    end;

    local procedure RestoreSetup()
    var
        GeneralPostingSetup: Record "General Posting Setup";
    begin
        LibrarySetupStorage.Restore();
        TempGeneralPostingSetup.Reset();
        if TempGeneralPostingSetup.FindSet() then
            repeat
                GeneralPostingSetup.Get(TempGeneralPostingSetup."Gen. Bus. Posting Group", TempGeneralPostingSetup."Gen. Prod. Posting Group");
                GeneralPostingSetup.TransferFields(TempGeneralPostingSetup, false);
                GeneralPostingSetup.Modify();
            until TempGeneralPostingSetup.Next() = 0;
    end;

    local procedure SetOriginalCombinedReferenceSetup()
    var
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        SalesSetup.Get();
        SalesSetup."Use Invoice No. in Reference" := true;
        SalesSetup."Use Customer No. in Reference" := true;
        SalesSetup."Use Date in Reference" := false;
        SalesSetup."Payment Reference Nos." := '';
        SalesSetup."Default Reference Number" := '';
        SalesSetup.Modify();
    end;

    local procedure VerifyOrdinaryPostedSalesReference(DocumentNo: Code[20])
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        BankNosCheck: Codeunit "Bank Nos Check FI";
    begin
        SalesInvoiceHeader.Get(DocumentNo);
        Assert.AreNotEqual('', SalesInvoiceHeader."Payment Reference No.", 'The original sales posting boundary must generate a reference.');
        BankNosCheck.InvReferenceCheck(SalesInvoiceHeader."Payment Reference No.");
        LibraryERM.FindCustomerLedgerEntry(CustomerLedgerEntry, CustomerLedgerEntry."Document Type"::Invoice, DocumentNo);
        Assert.AreEqual(SalesInvoiceHeader."Payment Reference No.", CustomerLedgerEntry."Payment Reference No.", 'The ordinary invoice reference must reach its actual customer entry.');
    end;

    local procedure InitializePosting()
    begin
        LibraryBanking.SetCompletedFeatureFixture();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryBanking.SetInvoiceReferenceSetup();
        LibraryReportDataset.Reset();
    end;

    local procedure CreatePrepaymentOrder(var Header: Record "Sales Header"; UnitPrice: Decimal)
    var
        Line: Record "Sales Line";
        LineGLAccount: Record "G/L Account";
        Customer: Record Customer;
        Item: Record Item;
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        SalesSetup.Get();
        SalesSetup."Posted Prepmt. Inv. Nos." := LibraryBanking.CreatePostingNoSeries();
        SalesSetup."Posted Prepmt. Cr. Memo Nos." := LibraryBanking.CreatePostingNoSeries();
        SalesSetup.Modify();
        LibrarySales.CreatePrepaymentVATSetup(LineGLAccount, Enum::"Tax Calculation Type"::"Normal VAT");
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Gen. Bus. Posting Group", LineGLAccount."Gen. Bus. Posting Group");
        Customer.Validate("VAT Bus. Posting Group", LineGLAccount."VAT Bus. Posting Group");
        Customer.Modify(true);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Gen. Prod. Posting Group", LineGLAccount."Gen. Prod. Posting Group");
        Item.Validate("VAT Prod. Posting Group", LineGLAccount."VAT Prod. Posting Group");
        Item.Modify(true);
        LibrarySales.CreateSalesHeader(Header, Header."Document Type"::Order, Customer."No.");
        Header.Validate("Prepayment %", 50);
        Header.Modify(true);
        LibrarySales.CreateSalesLine(Line, Header, Line.Type::Item, Item."No.", 1);
        Line.Validate("Unit Price", UnitPrice);
        Line.Modify(true);
    end;

    local procedure CreateAndPostServiceDocument(var Invoice: Record "Service Invoice Header"; IsOrder: Boolean)
    var
        Header: Record "Service Header";
        Setup: Record "Service Mgt. Setup";
    begin
        Setup.Get();
        Setup."Posted Service Invoice Nos." := LibraryBanking.CreatePostingNoSeries();
        Setup.Modify();
        if IsOrder then
            LibraryService.CreateServiceDocumentWithItemServiceLine(Header, Header."Document Type"::Order)
        else
            LibraryService.CreateServiceDocumentWithItemServiceLine(Header, Header."Document Type"::Invoice);
        LibraryService.PostServiceOrder(Header, true, false, true);
        Invoice.SetRange("Customer No.", Header."Customer No.");
        Invoice.FindFirst();
    end;

    local procedure VerifyServiceReference(Invoice: Record "Service Invoice Header"; PrintedReference: Code[20])
    var
        Entry: Record "Cust. Ledger Entry";
        InvoicePage: TestPage "Posted Service Invoice";
    begin
        ApplicationArea('');
        Assert.AreNotEqual('', Invoice."Payment Reference No.", 'The posted service reference must be generated.');
        LibraryERM.FindCustomerLedgerEntry(Entry, Entry."Document Type"::Invoice, Invoice."No.");
        Assert.AreEqual(Invoice."Payment Reference No.", Entry."Payment Reference No.", 'Service customer entries must retain the replacement reference.');
        InvoicePage.OpenView();
        InvoicePage.GoToRecord(Invoice);
        InvoicePage."Payment Reference No.".AssertEquals(Invoice."Payment Reference No.");
        InvoicePage.Close();
        LibraryReportDataset.LoadDataSetFile();
        Assert.AreNotEqual(0, LibraryReportDataset.RowCount(), 'The real service report must produce a dataset.');
        while LibraryReportDataset.GetNextRow() do
            LibraryReportDataset.AssertCurrentRowValueEquals('RefernceNo_ServInvHeader', PrintedReference);
    end;

    [RequestPageHandler]
    procedure ServiceInvoiceRequestPage(var RequestPage: TestRequestPage "Service - Invoice (FI)")
    begin
        RequestPage."Service Invoice Header".SetFilter("No.", ServiceInvoiceNo);
        RequestPage.SaveAsXml(LibraryReportDataset.GetParametersFileName(), LibraryReportDataset.GetFileName());
    end;

    local procedure VerifyDefaultImportedPaymentLookup(Posted: Boolean)
    var
        ImportedPayment: Record "Ref. Payment - Imported FI";
    begin
        EnableFeature();
        Clear(ExpectedImportedPayment);
        ImportedPayment.LockTable();
        if ImportedPayment.FindLast() then
            ExpectedImportedPayment."No." := ImportedPayment."No." + 1
        else
            ExpectedImportedPayment."No." := 1;
        ExpectedImportedPayment."Record ID" := 3;
        ExpectedImportedPayment."Filing Code" := 'FI-LOOKUP';
        ExpectedImportedPayment."Reference No." := '268745';
        ExpectedImportedPayment."Banks Posting Date" := WorkDate();
        ExpectedImportedPayment.Amount := 123.45;
        ExpectedImportedPayment.Matched := true;
        ExpectedImportedPayment."Posted to G/L" := Posted;
        ExpectedImportedPayment.Insert();

        ImportedPayment := ExpectedImportedPayment;
        ImportedPayment.SetRecFilter();
        Page.RunModal(0, ImportedPayment);
        DisableFeature();
    end;

    [ModalPageHandler]
    procedure ImportedPaymentLookupHandler(var ImportedPayments: TestPage "Ref. Payment - Import FI")
    begin
        ImportedPayments."Filing Code".AssertEquals(ExpectedImportedPayment."Filing Code");
        ImportedPayments."Reference No.".AssertEquals(ExpectedImportedPayment."Reference No.");
        ImportedPayments."Banks Posting Date".AssertEquals(ExpectedImportedPayment."Banks Posting Date");
        ImportedPayments.Amount.AssertEquals(ExpectedImportedPayment.Amount);
    end;

    local procedure EnableFeature()
    begin
#if not CLEAN30
        LibraryBanking.SetFeatureEnabled(true);
        BindSubscription(LibraryBanking);
#endif
    end;

    local procedure DisableFeature()
    begin
#if not CLEAN30
        UnbindSubscription(LibraryBanking);
#endif
    end;
}
