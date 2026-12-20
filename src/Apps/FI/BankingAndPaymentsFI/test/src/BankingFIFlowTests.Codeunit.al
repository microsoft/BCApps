// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Bank.Payment;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.Reports;
using Microsoft.Bank.Setup;
using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Inventory.Item;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.Receivables;
using Microsoft.Sales.Setup;
using Microsoft.Utilities;
using System.Environment.Configuration;
using System.IO;
using System.TestLibraries.Utilities;

codeunit 148239 "Banking FI Flow Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryBanking: Codeunit "Library - Banking FI";
        LibraryERM: Codeunit "Library - ERM";
        LibraryUtility: Codeunit "Library - Utility";
        LibrarySales: Codeunit "Library - Sales";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryFileMgtHandler: Codeunit "Library - File Mgt Handler";
        FileManagement: Codeunit "File Management";
        Payments: Codeunit "Ref. Payment Management FI";
        MultipleInvoicesErr: Label 'When applying one payment to multiple invoices the system does not support disregarding of payment discount at full payment.';
        ChangeVendorQuestionLbl: Label 'If you change the vendor, the existing link to the vendor ledger entry will be deleted. \Are you sure that you want to change the vendor?';

    [Test]
    [HandlerFunctions('ImportRequestPage')]
    procedure ReferenceFileCreatesMatchedReceipt()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        FileName: Text;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Importing a reference file matches invoice "I" and creates receipt "R".
        Initialize();

        // [GIVEN] Open invoice "I", bank "B" and a reference file for its full amount.
        CreateInvoice(CustomerLedgerEntry, false);
        CreateImportSetup(BankAccount, JournalBatch);
        FileName := CreateReferenceFile(CustomerLedgerEntry."Payment Reference No.");
        Commit();

        // [WHEN] The real FI import report reads the file.
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] FI history retains the payment data and receipt "R" applies to "I".
        VerifyImportedPayment(BankAccount, CustomerLedgerEntry, true, CustomerLedgerEntry."Payment Reference No.");
        VerifyReceipt(JournalBatch, CustomerLedgerEntry, BankAccount."No.");
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage')]
    procedure ReimportDoesNotDuplicateReceiptJournal()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        FileName: Text;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Reimporting payment "P" preserves the original single receipt "R".
        Initialize();

        // [GIVEN] Payment "P" has already produced receipt "R".
        CreateInvoice(CustomerLedgerEntry, false);
        CreateImportSetup(BankAccount, JournalBatch);
        FileName := CreateReferenceFile(CustomerLedgerEntry."Payment Reference No.");
        Commit();
        RunImport(FileName, BankAccount."No.", JournalBatch);
        VerifyReceipt(JournalBatch, CustomerLedgerEntry, BankAccount."No.");

        // [WHEN] The same file is imported again.
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] There is still exactly one receipt with the original amount and application.
        // Legacy TestDomesticImportOfThePaymentFileTheSecondTime guarantees journal, not history, deduplication.
        VerifyReceipt(JournalBatch, CustomerLedgerEntry, BankAccount."No.");
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage,UnmatchedPaymentMessage')]
    procedure UnmatchedReferenceCreatesNoReceipt()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        JournalLine: Record "Gen. Journal Line";
        FileName: Text;
        JournalCount: Integer;
        UnmatchedReference: Code[20];
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Unmatched payment "P" stays unposted and cannot create an unrelated receipt.
        Initialize();

        // [GIVEN] An invoice "I" exists but its reference differs from payment "P".
        CreateInvoice(CustomerLedgerEntry, false);
        CreateImportSetup(BankAccount, JournalBatch);
        UnmatchedReference := CreateUnmatchedOriginalReference();
        FileName := CreateReferenceFile(UnmatchedReference);
        JournalCount := JournalLine.Count();
        Commit();

        // [WHEN] The reference file is imported.
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] Payment "P" is retained unmatched and no journal anywhere has been added.
        VerifyImportedPayment(BankAccount, CustomerLedgerEntry, false, UnmatchedReference);
        VerifyNoReceipt(JournalBatch, JournalCount);
        Assert.AreEqual('Non-applied entries in the system!', LibraryVariableStorage.DequeueText(), 'Unexpected unmatched-payment message.');
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage')]
    procedure ImportedReceiptUsesLegacyBankBatchFallback()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy GenJnlLineBalAccWithBankAccBatchBalAcc uses the batch bank when earlier bank sources are empty.
        Initialize();

        // [GIVEN] Invoice "I" has no balancing bank and file "F" cannot resolve its account.
        CreateImportInvoiceWithoutBank(CustomerLedgerEntry);
        CreateImportSetup(BankAccount, JournalBatch);
        FileName := CreateUnresolvedBankReferenceFile(CustomerLedgerEntry."Payment Reference No.", 2000, '08232588NGP40738');
        Commit();

        // [WHEN] The real import creates receipt "R" in the bank-balanced batch.
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] "R" uses the batch bank rather than a bank resolved from "F" or "I".
        VerifyUnresolvedImportedBank(CustomerLedgerEntry, '08232588NGP40738', 2000);
        VerifyReceipt(JournalBatch, CustomerLedgerEntry, BankAccount."No.");
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage')]
    procedure ImportedReceiptIgnoresLegacyGLBatchAccount()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy GenJnlLineBalAccWithGLAccBatchBalAcc does not use a G/L batch account as a bank.
        Initialize();

        // [GIVEN] Invoice "I" and file "F" have no bank and batch "B" balances to a G/L account.
        CreateImportInvoiceWithoutBank(CustomerLedgerEntry);
        CreateImportSetup(BankAccount, JournalBatch);
        JournalBatch.Validate("Bal. Account Type", JournalBatch."Bal. Account Type"::"G/L Account");
        JournalBatch.Validate("Bal. Account No.", LibraryERM.CreateGLAccountNo());
        JournalBatch.Modify(true);
        FileName := CreateUnresolvedBankReferenceFile(CustomerLedgerEntry."Payment Reference No.", 2000, '08232588NGP40738');
        Commit();

        // [WHEN] The real import creates receipt "R".
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] "R" leaves its bank balancing account empty.
        VerifyUnresolvedImportedBank(CustomerLedgerEntry, '08232588NGP40738', 2000);
        VerifyReceipt(JournalBatch, CustomerLedgerEntry, '');
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure PartialImportedPaymentsRetainSameInvoice()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        FirstPayment: Record "Ref. Payment - Imported FI";
        SecondPayment: Record "Ref. Payment - Imported FI";
        ImportedPayment: Record "Ref. Payment - Imported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy ApplyPartialPaymentsRefPaymentImportedToOneDocument keeps two partial receipts for one invoice.
        Initialize();

        // [GIVEN] Invoice "I" has partial payments "P1" and "P2" with distinct filing identities.
        CreateInvoice(CustomerLedgerEntry, false);
        CreateImportSetup(BankAccount, JournalBatch);
        CreatePartialImportedPayment(FirstPayment, CustomerLedgerEntry, 'FI-PARTIAL-1');
        CreatePartialImportedPayment(SecondPayment, CustomerLedgerEntry, 'FI-PARTIAL-2');
        Payments.GetRefPmtImportTemp(ImportedPayment);

        // [WHEN] The production management code creates the receipt journal.
        Payments.SetLines(ImportedPayment, JournalBatch.Name, JournalBatch."Journal Template Name");

        // [THEN] Two separate receipts retain their amounts, filing identities and application to "I".
        VerifyPartialImportedReceipts(JournalBatch, CustomerLedgerEntry, FirstPayment, SecondPayment);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage')]
    procedure SecondReferenceFileWorksAfterPartialReceiptPosting()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        JournalLine: Record "Gen. Journal Line";
        FirstFileName: Text;
        SecondFileName: Text;
        PaymentDocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy TestDomesticImportOfTwoPaymentFiles retains the second payment after the first receipt is posted.
        Initialize();

        // [GIVEN] The first file created receipt "R1" and a partial amount was genuinely posted.
        CreateImportInvoiceWithoutBank(CustomerLedgerEntry);
        CreateImportSetup(BankAccount, JournalBatch);
        FirstFileName := CreateUnresolvedBankReferenceFile(CustomerLedgerEntry."Payment Reference No.", 2000, '08232588NGP40738');
        Commit();
        RunImport(FirstFileName, BankAccount."No.", JournalBatch);
        VerifyReceipt(JournalBatch, CustomerLedgerEntry, BankAccount."No.");
        PrepareImportedReceiptForPosting(JournalLine, JournalBatch);
        PaymentDocumentNo := JournalLine."Document No.";
        LibraryERM.PostGeneralJnlLine(JournalLine);
        VerifyFirstImportedReceiptPosted(JournalBatch, CustomerLedgerEntry, PaymentDocumentNo);
        SecondFileName := CreateUnresolvedBankReferenceFile(CustomerLedgerEntry."Payment Reference No.", 1500.6, '09232588NGP40738');
        Commit();

        // [WHEN] A distinct second file is imported against the still-open invoice "I".
        RunImport(SecondFileName, BankAccount."No.", JournalBatch);

        // [THEN] Only the new receipt remains, with its own fractional amount and application to "I".
        VerifyUnresolvedImportedBank(CustomerLedgerEntry, '09232588NGP40738', 1500.6);
        VerifyReceiptValues(JournalBatch, CustomerLedgerEntry, BankAccount."No.", 1500.6, '09232588NGP40738');
        LibraryVariableStorage.AssertEmpty();
        Erase(FirstFileName);
        Erase(SecondFileName);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DomesticExportTransfersOnlyEligibleRows()
    var
        BankAccount: Record "Bank Account";
        OtherBankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        EligiblePayment: Record "Ref. Payment - Exported FI";
        ForeignPayment: Record "Ref. Payment - Exported FI";
        CreditMemo: Record "Ref. Payment - Exported FI";
        TransferredPayment: Record "Ref. Payment - Exported FI";
        OtherBankPayment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LMP FI";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] LMP exports only eligible invoice "I" and preserves its financial payload.
        Initialize();

        // [GIVEN] Vendor "V" has invoice "I" and four rows excluded by bank, type or status.
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        CreateExportPayment(EligiblePayment, BankAccount, VendorBankAccount);
        CreateExportPayment(ForeignPayment, BankAccount, VendorBankAccount);
        ForeignPayment."Foreign Payment" := true;
        ForeignPayment.Modify();
        CreateExportPayment(CreditMemo, BankAccount, VendorBankAccount);
        CreditMemo."Document Type" := CreditMemo."Document Type"::"Credit Memo";
        CreditMemo.Modify();
        CreateExportPayment(TransferredPayment, BankAccount, VendorBankAccount);
        TransferredPayment.Transferred := true;
        TransferredPayment."Batch Code" := 'ALREADY SENT';
        TransferredPayment.Modify();
        LibraryERM.CreateBankAccount(OtherBankAccount);
        OtherBankAccount."Country/Region Code" := '';
        OtherBankAccount.Modify();
        CreateExportPayment(OtherBankPayment, OtherBankAccount, VendorBankAccount);
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(true);

        // [WHEN] The production LMP report writes its file.
        ExportPayment.RunModal();

        // [THEN] Only "I" is newly transferred and the file contains its account, amount, date and message.
        VerifyExportedPayment(EligiblePayment);
        VerifyUnchangedExport(ForeignPayment);
        VerifyUnchangedExport(CreditMemo);
        VerifyUnchangedExport(TransferredPayment);
        VerifyUnchangedExport(OtherBankPayment);
        VerifyDomesticPayload(ExportPayment.GetFileName(), EligiblePayment, Vendor);
        Erase(ExportPayment.GetFileName());
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ForeignExportPreservesDomesticSepaAndSentRows()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        DomesticVendor: Record Vendor;
        DomesticVendorBankAccount: Record "Vendor Bank Account";
        DomesticBankAccount: Record "Bank Account";
        EligiblePayment: Record "Ref. Payment - Exported FI";
        DomesticPayment: Record "Ref. Payment - Exported FI";
        SepaPayment: Record "Ref. Payment - Exported FI";
        TransferredPayment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LUM FI";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] LUM writes foreign payment "P" without changing domestic, non-foreign SEPA or previously sent rows.
        Initialize();

        // [GIVEN] Foreign payment "P" and a previously sent foreign payment exist at bank "B".
        CreateForeignExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        CreateExportPayment(EligiblePayment, BankAccount, VendorBankAccount);
        CreateExportPayment(TransferredPayment, BankAccount, VendorBankAccount);
        TransferredPayment.Transferred := true;
        TransferredPayment."Transfer Date" := WorkDate() - 1;
        TransferredPayment."Transfer Time" := 120000T;
        TransferredPayment."Batch Code" := 'ALREADY SENT';
        TransferredPayment.Modify();

        // [GIVEN] Domestic and non-foreign SEPA rows belong to an unrelated bank "B2".
        CreateExportSetup(DomesticBankAccount, DomesticVendor, DomesticVendorBankAccount, true);
        CreateExportPayment(DomesticPayment, DomesticBankAccount, DomesticVendorBankAccount);
        DomesticVendorBankAccount."SEPA Payment Enabled" := true;
        DomesticVendorBankAccount.Modify(true);
        CreateExportPayment(SepaPayment, DomesticBankAccount, DomesticVendorBankAccount);
        VerifyForeignExportFixture(EligiblePayment, DomesticPayment, SepaPayment, TransferredPayment);
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(true);

        // [WHEN] The real LUM report exports "P" with transaction-level due-date handling.
        ExportPayment.RunModal();

        // [THEN] The captured file contains only "P"; unrelated and already-sent rows remain unchanged.
        // LUM's broad OnPostReport foreign-row update prevents claiming other-bank/applied foreign-row isolation.
        VerifyForeignExportedPayment(EligiblePayment);
        VerifyUnchangedExport(DomesticPayment);
        VerifyUnchangedExport(SepaPayment);
        VerifyUnchangedExport(TransferredPayment);
        VerifyForeignPayload(ExportPayment.GetFileName(), EligiblePayment, Vendor, VendorBankAccount);
        Erase(ExportPayment.GetFileName());
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DomesticExportPreservesLegacyShortVendorName()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LMP FI";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy TestDomesticPaymentFileShortVendorName retains the short vendor name in LMP.
        Initialize();

        // [GIVEN] Posted invoice "I" for vendor "V" with a short name is suggested for bank payment.
        ConfigureDomesticExportCompanyName();
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Name := 'Domestic Vendor less than 30';
        Vendor.Modify(true);
        CreateSuggestedExportPayment(Payment, BankAccount, Vendor, VendorBankAccount);
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(true);

        // [WHEN] The real LMP report exports the suggested payment.
        ExportPayment.RunModal();

        // [THEN] The complete short name survives in the transaction and the payment is transferred.
        FileName := ExportPayment.GetFileName();
        VerifyShortVendorPayload(FileName, Vendor.Name, 21, 30, 300);
        VerifyDomesticCompanyNameInHeader(FileName);
        VerifyExportedPayment(Payment);
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ForeignExportPreservesLegacyShortVendorName()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LUM FI";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy TestForeignPaymentFileShortVendorName retains the short vendor name in LUM.
        Initialize();

        // [GIVEN] Posted foreign invoice "I" for vendor "V" with a short name is suggested for bank payment.
        CreateForeignExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Name := 'Foreign Vendor name less than 35';
        Vendor.Modify(true);
        CreateSuggestedExportPayment(Payment, BankAccount, Vendor, VendorBankAccount);
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(true);

        // [WHEN] The real LUM report exports the suggested payment.
        ExportPayment.RunModal();

        // [THEN] The complete short name survives in the transaction and the payment is transferred.
        FileName := ExportPayment.GetFileName();
        VerifyShortVendorPayload(FileName, Vendor.Name, 7, 35, 600);
        VerifyForeignExportedPayment(Payment);
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ExportedPaymentPreservesLegacyCurrencyValidation()
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy Ref. Payment - Exported Test.UnitTest preserves the currency validation round trips.
        Initialize();

        // [GIVEN] Payment "P" uses local currency and today's exchange-rate date.
        Payment."Posting Date" := WorkDate();

        // [WHEN] The original amount is validated without a currency code.
        Payment.Validate(Amount, 1000);

        // [THEN] The LCY amount equals the original amount.
        Assert.AreEqual(1000, Payment."Amount (LCY)", 'An LCY payment must retain the validated amount.');

        // [WHEN] The LCY amount is validated without a currency code.
        Payment.Validate("Amount (LCY)", 1000);

        // [THEN] The original amount remains equal to the LCY amount.
        Assert.AreEqual(1000, Payment.Amount, 'LCY validation must preserve the original amount.');

        // [GIVEN] Payment "P" uses the legacy fixture's non-unit exchange rate.
        Payment.Validate("Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5));

        // [WHEN] The foreign-currency amount is validated.
        Payment.Validate(Amount, 1000);

        // [THEN] The LCY amount uses the exchange rate rather than copying the foreign amount.
        Assert.AreEqual(2000, Payment."Amount (LCY)", 'The foreign payment must use the legacy exchange-rate conversion.');

        // [WHEN] The LCY amount is validated back to the original currency.
        Payment.Validate("Amount (LCY)", 2000);

        // [THEN] The original amount is preserved.
        Assert.AreEqual(1000, Payment.Amount, 'The LCY validation must retain the original foreign amount.');
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DomesticCombinationPreservesTotalAndAffiliation()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        AlternateVendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Combining payments "P1" and "P2" preserves totals, bank and affiliation.
        Initialize();

        // [GIVEN] Bank "B" permits combination of two domestic payments for vendor "V".
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        CreateAlternateForeignVendorBank(AlternateVendorBankAccount, VendorBankAccount);
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5);
        CreateExportPayment(FirstPayment, BankAccount, AlternateVendorBankAccount);
        SetPaymentCurrency(FirstPayment, CurrencyCode);
        SetOriginalCombinationFields(FirstPayment);
        CreateExportPayment(SecondPayment, BankAccount, VendorBankAccount);
        SetPaymentCurrency(SecondPayment, CurrencyCode);
        SetOriginalCombinationFields(SecondPayment);

        // [WHEN] Production payment management combines domestic payments.
        Payments.CombineVendPmt(0);

        // [THEN] The combined row totals "P1" and "P2", which remain affiliated source rows.
        VerifyCombinedPayments(FirstPayment, SecondPayment);
        VerifyCombinedDocumentNumberCleared();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DomesticCombinationRequiresBankPermission()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        ReferenceFileSetup: Record "Reference File Setup FI";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Bank "B" disallows combination, so payments "P1" and "P2" remain unchanged.
        Initialize();

        // [GIVEN] Two domestic payments exist for a bank without combination permission.
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, false);
        CreateExportPayment(FirstPayment, BankAccount, VendorBankAccount);
        CreateExportPayment(SecondPayment, BankAccount, VendorBankAccount);
        Commit();

        // [WHEN] Combination is requested.
        asserterror Payments.CombineVendPmt(0);

        // [THEN] Bank permission is required and neither source row is combined.
        Assert.ExpectedError(ReferenceFileSetup.FieldCaption("Allow Comb. Domestic Pmts."));
        Assert.ExpectedErrorCode('TestField');
        VerifyUnchangedExport(FirstPayment);
        VerifyUnchangedExport(SecondPayment);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ForeignCombinationPreservesTotalAndAffiliation()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        AlternateVendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy ValidateCombineLineForeign preserves currency totals and the first vendor bank.
        Initialize();

        // [GIVEN] Foreign payments "P1" and "P2" share a currency but use different banks for vendor "V".
        CreateForeignExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        CreateAlternateForeignVendorBank(AlternateVendorBankAccount, VendorBankAccount);
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5);
        CreateExportPayment(FirstPayment, BankAccount, AlternateVendorBankAccount);
        SetPaymentCurrency(FirstPayment, CurrencyCode);
        SetOriginalCombinationFields(FirstPayment);
        CreateExportPayment(SecondPayment, BankAccount, VendorBankAccount);
        SetPaymentCurrency(SecondPayment, CurrencyCode);
        SetOriginalCombinationFields(SecondPayment);

        // [WHEN] Production payment management combines foreign payments.
        Payments.CombineVendPmt(1);

        // [THEN] The combined foreign row retains both amounts and the source group.
        VerifyCombinedPayments(FirstPayment, SecondPayment);
        VerifyCombinedDocumentNumberCleared();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure SEPACombinationPreservesLegacyGrouping()
    var
        SourcePayments: array[11] of Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy ValidateMultipleCombinedLines keeps bank, vendor, date and currency groups separate.
        Initialize();

        // [GIVEN] Five payment pairs and a singleton vary bank "B", vendor "V", date and currency.
        CreateLegacySEPACombinationFixture(SourcePayments);

        // [WHEN] Production payment management combines SEPA payments.
        Payments.CombineVendPmt(2);

        // [THEN] Each pair keeps its own totals and affiliation; the singleton remains available.
        VerifyCombinedPaymentGroup(SourcePayments[1], SourcePayments[2]);
        VerifyCombinedPaymentGroup(SourcePayments[3], SourcePayments[4]);
        VerifyCombinedPaymentGroup(SourcePayments[5], SourcePayments[6]);
        VerifyCombinedPaymentGroup(SourcePayments[7], SourcePayments[8]);
        VerifyCombinedPaymentGroup(SourcePayments[9], SourcePayments[10]);
        VerifyUnchangedExport(SourcePayments[11]);
        VerifyAvailablePaymentCount(6);
        VerifyExportRowCount(16);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ForeignCombinationRequiresBankPermission()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        ReferenceFileSetup: Record "Reference File Setup FI";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Bank "B" can disallow foreign combination independently of domestic permission.
        Initialize();

        // [GIVEN] Domestic combination is allowed but foreign combination is disabled for bank "B".
        CreateForeignExportSetup(BankAccount, Vendor, VendorBankAccount, false);
        CreateExportPayment(FirstPayment, BankAccount, VendorBankAccount);
        CreateExportPayment(SecondPayment, BankAccount, VendorBankAccount);
        Commit();

        // [WHEN] Foreign combination is requested.
        asserterror Payments.CombineVendPmt(1);

        // [THEN] The foreign permission is required and neither source payment is changed.
        Assert.ExpectedError(ReferenceFileSetup.FieldCaption("Allow Comb. Foreign Pmts."));
        Assert.ExpectedErrorCode('TestField');
        VerifyUnchangedExport(FirstPayment);
        VerifyUnchangedExport(SecondPayment);
        VerifyExportRowCount(2);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure FullPaymentClearsDiscountWhenNewFieldEnabled()
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        PaymentJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] Posting full payment "P" closes invoice "I" without taking discount using the new FI field.
        Initialize();

        // [GIVEN] Posted invoice "I" has discount and the new disregard field enabled.
        CreateInvoice(CustomerLedgerEntry, true);
        CreateFullPaymentJournal(PaymentJournalLine, CustomerLedgerEntry);

        // [WHEN] Payment "P" is posted and applied through the real journal posting pipeline.
        LibraryERM.PostGeneralJnlLine(PaymentJournalLine);

        // [THEN] Both entries close with zero remaining amount and no discount taken.
        VerifyPostedFullPayment(CustomerLedgerEntry, PaymentJournalLine."Document No.");
        ReleaseSubscriptions();
    end;

    [Test]
    procedure FullPaymentRetainsDiscountWhenNewFieldDisabled()
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        PaymentJournalLine: Record "Gen. Journal Line";
        ExpectedDiscount: Decimal;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] A full payment of invoice "I" retains discount when the new FI field is disabled.
        Initialize();

        // [GIVEN] Posted invoice "I" has discount but does not disregard it at full payment.
        CreateInvoice(CustomerLedgerEntry, false);
        ExpectedDiscount := CustomerLedgerEntry."Remaining Pmt. Disc. Possible";
        PrepareFullPayment(PaymentJournalLine, CustomerLedgerEntry);

        // [WHEN] The public FI full-payment check processes its application.
        Payments.CheckIfPaidInFull(PaymentJournalLine);

        // [THEN] The discount and balance remain unchanged.
        VerifyDiscount(CustomerLedgerEntry, ExpectedDiscount);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure FullPaymentAfterToleranceRetainsDiscount()
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        PaymentJournalLine: Record "Gen. Journal Line";
        ExpectedDiscount: Decimal;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] A payment after invoice "I" discount tolerance date does not clear its discount.
        Initialize();

        // [GIVEN] Invoice "I" disregards full-payment discount, but payment "P" is too late.
        CreateInvoice(CustomerLedgerEntry, true);
        ExpectedDiscount := CustomerLedgerEntry."Remaining Pmt. Disc. Possible";
        PrepareFullPayment(PaymentJournalLine, CustomerLedgerEntry);
        PaymentJournalLine."Posting Date" := CustomerLedgerEntry."Pmt. Disc. Tolerance Date" + 1;

        // [WHEN] The public FI full-payment check processes its application.
        Payments.CheckIfPaidInFull(PaymentJournalLine);

        // [THEN] The expired discount is not rewritten by the full-payment check.
        VerifyDiscount(CustomerLedgerEntry, ExpectedDiscount);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure PartialPaymentRetainsUnpaidDiscount()
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        PaymentJournalLine: Record "Gen. Journal Line";
        ExpectedDiscount: Decimal;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO] An on-time near-full payment of invoice "I" leaves the unpaid eligible discount instead of clearing it.
        Initialize();

        // [GIVEN] Invoice "I" disregards full-payment discount, but payment "P" leaves part of its discount unpaid.
        CreateInvoice(CustomerLedgerEntry, true);
        ExpectedDiscount := PreparePartialPayment(PaymentJournalLine, CustomerLedgerEntry);

        // [WHEN] The public FI full-payment check processes the partial application.
        Payments.CheckIfPaidInFull(PaymentJournalLine);

        // [THEN] Only the unpaid discount remains possible and no balance is posted or closed.
        VerifyDiscount(CustomerLedgerEntry, ExpectedDiscount);
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ConfirmResendYes')]
    procedure AcceptResendCreatesNewUntransferredPayment()
    var
        OriginalPayment: Record "Ref. Payment - Exported FI";
        NewPayment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Accepting resend for posted invoice "I" creates a new unsent payment without rewriting transferred payment "P".
        Initialize();

        // [GIVEN] Invoice "I" has transferred payment "P" and a new payment line is prepared for the same vendor.
        CreateResendFixture(OriginalPayment, NewPayment);

        // [WHEN] The real ledger-entry validation asks to resend "I" and the user accepts.
        NewPayment.Validate("Entry No.", OriginalPayment."Entry No.");
        NewPayment.Insert(true);

        // [THEN] The new payment retains "I" while "P" and its transfer history remain unchanged.
        VerifyAcceptedResend(OriginalPayment, NewPayment);
        VerifyResendConfirmation(OriginalPayment);
        ReleaseSubscriptions();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmResendNo')]
    procedure DeclineResendPreservesOriginalPayment()
    var
        OriginalPayment: Record "Ref. Payment - Exported FI";
        NewPayment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Declining resend for posted invoice "I" clears its new selection without changing transferred payment "P".
        Initialize();

        // [GIVEN] Invoice "I" has transferred payment "P" and a new payment line is prepared for the same vendor.
        CreateResendFixture(OriginalPayment, NewPayment);

        // [WHEN] The real ledger-entry validation asks to resend "I" and the user declines.
        NewPayment.Validate("Entry No.", OriginalPayment."Entry No.");

        // [THEN] No resend is stored and "P" keeps its identity, values and transfer history.
        VerifyDeclinedResend(OriginalPayment, NewPayment);
        VerifyResendConfirmation(OriginalPayment);
        ReleaseSubscriptions();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsPickedByDueDate()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy payment suggestion selects invoice "I" only after its due date.
        Initialize();

        // [GIVEN] Vendor "V" has a posted purchase invoice "I" due on its posting date.
        CreateSuggestionSetup(BankAccount, Vendor, '');
        PostSuggestionPurchaseInvoice(VendorLedgerEntry, Vendor, true);
        Commit();

        // [WHEN] The last payment date precedes the invoice by thirty days.
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', VendorLedgerEntry."Posting Date" - 30, false, false);

        // [THEN] No invoice is suggested.
        VerifyExportRowCount(0);
        Commit();

        // [WHEN] The last payment date follows the invoice by thirty days.
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', VendorLedgerEntry."Posting Date" + 30, false, false);

        // [THEN] "I" is selected with the original amount, message and due date.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry."Remaining Amount", BankAccount."No.", VendorLedgerEntry."Posting Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsPickedIncludeDiscount()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        InvoiceEntry: Record "Vendor Ledger Entry";
        CreditMemoEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion applies the discount to invoice "I" and credit memo "C".
        Initialize();

        // [GIVEN] Vendor "V" has a 1000 invoice and a 100 credit memo with ten percent discount.
        CreateSuggestionSetup(BankAccount, Vendor, '');
        ConfigureSuggestionDiscounts(Vendor);
        PostSuggestionJournal(InvoiceEntry, BankAccount, Vendor, InvoiceEntry."Document Type"::Invoice, -1000);
        PostSuggestionJournal(CreditMemoEntry, BankAccount, Vendor, CreditMemoEntry."Document Type"::"Credit Memo", 100);
        VerifySuggestionDiscountFixture(InvoiceEntry, -1000, -100);
        VerifySuggestionDiscountFixture(CreditMemoEntry, 100, 10);
        Commit();

        // [WHEN] The production local report includes payment discounts.
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', WorkDate() + 300, true, false);

        // [THEN] The two actual ledger entries produce the original 900 and -90 suggestions.
        VerifyExportRowCount(2);
        VerifySuggestedPayment(InvoiceEntry, 900, BankAccount."No.", InvoiceEntry."Planned Payment Date");
        VerifySuggestedPayment(CreditMemoEntry, -90, '', 0D);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifySuggestReportIgnoresBlockedVendor()
    var
        BlockedBankAccount: Record "Bank Account";
        BankAccount: Record "Bank Account";
        BlockedVendor: Record Vendor;
        Vendor: Record Vendor;
        BlockedInvoice: Record "Vendor Ledger Entry";
        InvoiceEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion ignores payment-blocked vendor "B" and includes vendor "V".
        Initialize();

        // [GIVEN] Both "B" and "V" have posted purchase invoices, and "B" is payment-blocked.
        CreateSuggestionSetup(BlockedBankAccount, BlockedVendor, '');
        BlockedVendor.Validate(Blocked, BlockedVendor.Blocked::Payment);
        BlockedVendor.Modify(true);
        PostSuggestionPurchaseInvoice(BlockedInvoice, BlockedVendor, true);
        CreateSuggestionSetup(BankAccount, Vendor, '');
        PostSuggestionPurchaseInvoice(InvoiceEntry, Vendor, true);
        Commit();

        // [WHEN] The production local report is filtered to both vendors.
        RunLegacyPaymentSuggestion('', BlockedVendor."No." + '|' + Vendor."No.", '', WorkDate() + 30, false, false);

        // [THEN] Only the unblocked invoice is suggested.
        VerifyNoSuggestionForVendor(BlockedVendor."No.");
        VerifyExportRowCount(1);
        VerifySuggestedPayment(InvoiceEntry, -InvoiceEntry."Remaining Amount", '', InvoiceEntry."Posting Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsIncludePmtDiscountBeforeGracePeriod()
    var
        BankAccount: Record "Bank Account";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion includes the discount before the grace period.
        Initialize();

        // [GIVEN] Invoice "I" has its discount date today and tolerance date tomorrow.
        CreateSuggestionDiscountFixture(BankAccount, VendorLedgerEntry, WorkDate() + 1);
        Commit();

        // [WHEN] Discounts are included without discount tolerance.
        RunLegacyPaymentSuggestion(BankAccount."No.", VendorLedgerEntry."Vendor No.", '', WorkDate() + 300, true, false);

        // [THEN] "I" is suggested net of its nonzero original discount.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry.Amount + VendorLedgerEntry."Original Pmt. Disc. Possible",
            BankAccount."No.", VendorLedgerEntry."Planned Payment Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsDoNotIncludePmtDiscountWithinGracePeriod()
    var
        BankAccount: Record "Bank Account";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion ignores an expired discount within grace when tolerance is disabled.
        Initialize();

        // [GIVEN] Invoice "I" has yesterday's discount date and today's tolerance date.
        CreateSuggestionDiscountFixture(BankAccount, VendorLedgerEntry, WorkDate());
        Commit();

        // [WHEN] Discounts are included but discount tolerance is disabled.
        RunLegacyPaymentSuggestion(BankAccount."No.", VendorLedgerEntry."Vendor No.", '', WorkDate() + 300, true, false);

        // [THEN] "I" is suggested for its full amount.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry.Amount, BankAccount."No.", VendorLedgerEntry."Planned Payment Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsIncludePmtDiscToleranceWithinGracePeriod()
    var
        BankAccount: Record "Bank Account";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion includes an expired discount within grace when tolerance is enabled.
        Initialize();

        // [GIVEN] Invoice "I" has yesterday's discount date and today's tolerance date.
        CreateSuggestionDiscountFixture(BankAccount, VendorLedgerEntry, WorkDate());
        Commit();

        // [WHEN] Both discounts and discount tolerance are included.
        RunLegacyPaymentSuggestion(BankAccount."No.", VendorLedgerEntry."Vendor No.", '', WorkDate() + 300, true, true);

        // [THEN] "I" is suggested net of its nonzero original discount.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry.Amount + VendorLedgerEntry."Original Pmt. Disc. Possible",
            BankAccount."No.", VendorLedgerEntry."Planned Payment Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsDoNotIncludePmtDiscountAfterGracePeriod()
    var
        BankAccount: Record "Bank Account";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion ignores a discount after grace when tolerance is disabled.
        Initialize();

        // [GIVEN] Invoice "I" has both discount and tolerance dates before today.
        CreateSuggestionDiscountFixture(BankAccount, VendorLedgerEntry, WorkDate() - 1);
        Commit();

        // [WHEN] Discounts are included without discount tolerance.
        RunLegacyPaymentSuggestion(BankAccount."No.", VendorLedgerEntry."Vendor No.", '', WorkDate() + 300, true, false);

        // [THEN] "I" is suggested for its full amount.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry.Amount, BankAccount."No.", VendorLedgerEntry."Planned Payment Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure VerifyPaymentsDoNotIncludePmtDiscToleranceAfterGracePeriod()
    var
        BankAccount: Record "Bank Account";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Legacy suggestion ignores a discount after grace even when tolerance is enabled.
        Initialize();

        // [GIVEN] Invoice "I" has both discount and tolerance dates before today.
        CreateSuggestionDiscountFixture(BankAccount, VendorLedgerEntry, WorkDate() - 1);
        Commit();

        // [WHEN] Both discounts and discount tolerance are included.
        RunLegacyPaymentSuggestion(BankAccount."No.", VendorLedgerEntry."Vendor No.", '', WorkDate() + 300, true, true);

        // [THEN] "I" is suggested for its full amount.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry.Amount, BankAccount."No.", VendorLedgerEntry."Planned Payment Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure CurrencyFilterShouldApplyOnBankPaymentToSendWhenSuggestVendorPayment()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original currency-filter case selects the posted FCY invoice through local suggestion.
        Initialize();

        // [GIVEN] Vendor "V" has a real posted invoice in a nonblank currency.
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5);
        CreateSuggestionSetup(BankAccount, Vendor, CurrencyCode);
        PostSuggestionPurchaseInvoice(VendorLedgerEntry, Vendor, false);
        Assert.AreEqual(CurrencyCode, VendorLedgerEntry."Currency Code", 'Posting must preserve the original nonblank-currency precondition.');
        Commit();

        // [WHEN] The local report uses the vendor currency flow filter.
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", CurrencyCode, VendorLedgerEntry."Posting Date" + 30, true, false);

        // [THEN] Exactly the matching posted invoice is suggested in its original currency.
        VerifyExportRowCount(1);
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry."Remaining Amount", BankAccount."No.", VendorLedgerEntry."Posting Date");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DisregardDiscountAtFullPaymentBeforeDiscountDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original FCY payment "P" closes invoice "I" on its discount date when discount is disregarded.
        Initialize();

        // [GIVEN] Invoice "I" and full payment "P" are posted separately in FCY.
        CreatePostedDiscountInvoice(InvoiceEntry, true);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 1, InvoiceEntry."Pmt. Discount Date");
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The real posted-ledger application applies "P" to "I".
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] Both entries close without a remaining payment balance.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, false);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DisregardDiscountAtFullPaymentBeforeDiscountToleranceDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original FCY application disregards the discount within the grace period.
        Initialize();

        // [GIVEN] Full payment "P" is posted one day after invoice "I" discount date.
        CreatePostedDiscountInvoice(InvoiceEntry, true);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 1, InvoiceEntry."Pmt. Discount Date" + 1);
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The separately posted FCY entries are applied.
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] Both "I" and "P" close without a remaining payment balance.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, false);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DisregardDiscountAtFullPaymentAfterDiscountToleranceDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original full FCY application after tolerance closes both entries with disregard enabled.
        Initialize();

        // [GIVEN] Full payment "P" is posted on invoice "I" due date, after discount tolerance.
        CreatePostedDiscountInvoice(InvoiceEntry, true);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 1, InvoiceEntry."Due Date");
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The separately posted FCY entries are applied.
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] Both "I" and "P" close without a remaining payment balance.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, false);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DisregardDiscountAtFullMultipleInvoicesBeforeDiscountDate()
    var
        FirstInvoiceEntry: Record "Cust. Ledger Entry";
        SecondInvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original FCY application rejects disregarding the discount for one payment and two invoices.
        Initialize();

        // [GIVEN] Two posted invoices "I1"/"I2" are selected against their full combined FCY payment "P".
        CreatePostedDiscountInvoice(FirstInvoiceEntry, true);
        PostDiscountCustomerEntry(
            SecondInvoiceEntry, FirstInvoiceEntry."Customer No.", FirstInvoiceEntry."Currency Code",
            SecondInvoiceEntry."Document Type"::Invoice, FirstInvoiceEntry.Amount, FirstInvoiceEntry."Posting Date");
        PostDiscountPayment(PaymentEntry, FirstInvoiceEntry, 2, FirstInvoiceEntry."Pmt. Discount Date");
        PreparePostedDiscountApplication(PaymentEntry, FirstInvoiceEntry);
        AddPostedDiscountApplication(SecondInvoiceEntry);
        Commit();

        // [WHEN] The real posted-ledger application tries to apply "P" to both invoices.
        asserterror LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] The original business error is raised without applying the posted balances.
        Assert.ExpectedError(MultipleInvoicesErr);
        Assert.ExpectedErrorCode('Dialog');
        VerifyUnappliedDiscountEntry(FirstInvoiceEntry);
        VerifyUnappliedDiscountEntry(SecondInvoiceEntry);
        VerifyUnappliedDiscountEntry(PaymentEntry);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DisregardDiscountAtFullMultiplePaymentsBeforeDiscountDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        FirstPaymentEntry: Record "Cust. Ledger Entry";
        SecondPaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original two separately posted FCY half-payments close one invoice with disregard enabled.
        Initialize();

        // [GIVEN] Invoice "I" and two half-payments "P1"/"P2" are posted separately in FCY.
        CreatePostedDiscountInvoice(InvoiceEntry, true);
        PostDiscountPayment(FirstPaymentEntry, InvoiceEntry, 0.5, InvoiceEntry."Pmt. Discount Date");
        PostDiscountPayment(SecondPaymentEntry, InvoiceEntry, 0.5, InvoiceEntry."Pmt. Discount Date");
        PreparePostedDiscountApplication(FirstPaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] "P1" and then "P2" are applied to the same original invoice.
        LibraryERM.PostCustLedgerApplication(FirstPaymentEntry);
        PreparePostedDiscountApplication(SecondPaymentEntry, InvoiceEntry);
        Commit();
        LibraryERM.PostCustLedgerApplication(SecondPaymentEntry);

        // [THEN] "I" and both payments close with their original applied-amount relationships.
        VerifyClosedDiscountInvoice(InvoiceEntry);
        VerifyAppliedDiscountPayment(FirstPaymentEntry, FirstPaymentEntry.Amount, false);
        VerifyAppliedDiscountPayment(SecondPaymentEntry, SecondPaymentEntry.Amount, false);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DisregardDiscountWhenPaymentIsLargerThatInvoiceAmountBeforeDiscountDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original FCY overpayment closes the invoice but retains the unapplied payment balance.
        Initialize();

        // [GIVEN] Payment "P" is twice invoice "I" amount with disregard enabled.
        CreatePostedDiscountInvoice(InvoiceEntry, true);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 2, InvoiceEntry."Pmt. Discount Date");
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The separately posted FCY payment is applied to "I".
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] "I" closes while "P" retains the original overpayment residual.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, true);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure FullPaymentBeforeDiscountDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original full FCY application on the discount date retains a residual when disregard is disabled.
        Initialize();

        // [GIVEN] Invoice "I" and full payment "P" are posted with disregard disabled.
        CreatePostedDiscountInvoice(InvoiceEntry, false);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 1, InvoiceEntry."Pmt. Discount Date");
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The real posted-ledger application applies "P" to "I".
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] "I" closes but the original discount-related payment residual remains open.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, true);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure FullPaymentBeforeDiscountToleranceDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original full FCY application within grace retains a residual with disregard disabled.
        Initialize();

        // [GIVEN] Full payment "P" is posted one day after invoice "I" discount date.
        CreatePostedDiscountInvoice(InvoiceEntry, false);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 1, InvoiceEntry."Pmt. Discount Date" + 1);
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The separately posted FCY entries are applied within tolerance.
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] "I" closes but the original discount-related payment residual remains open.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, true);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure FullPaymentAfterDiscountToleranceDate()
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original full FCY application after tolerance closes both entries with disregard disabled.
        Initialize();

        // [GIVEN] Full payment "P" is posted on invoice "I" due date, after tolerance.
        CreatePostedDiscountInvoice(InvoiceEntry, false);
        PostDiscountPayment(PaymentEntry, InvoiceEntry, 1, InvoiceEntry."Due Date");
        PreparePostedDiscountApplication(PaymentEntry, InvoiceEntry);
        Commit();

        // [WHEN] The separately posted FCY entries are applied.
        LibraryERM.PostCustLedgerApplication(PaymentEntry);

        // [THEN] Both "I" and "P" close without a remaining payment balance.
        VerifyPostedDiscountApplication(InvoiceEntry, PaymentEntry, false);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure SuggestVendorPaymentsWithInvoiceMessage()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Both nonempty messages on invoice "I" survive posting and local payment suggestion.
        Initialize();

        // [GIVEN] Vendor "V" has a real posted invoice "I" with two message parts.
        CreateSuggestionSetup(BankAccount, Vendor, '');
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, Vendor."No.");
        SetSuggestionDocumentMessages(PurchaseHeader);
        FindSuggestionLedgerEntry(
            VendorLedgerEntry, Vendor."No.", LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true),
            VendorLedgerEntry."Document Type"::Invoice);
        Commit();

        // [WHEN] The local report suggests payment for "I".
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', WorkDate() + 30, false, false);

        // [THEN] The suggested payment retains "I", its message type and both original message parts.
        VerifySuggestionDocumentMessages(PurchaseHeader, VendorLedgerEntry, BankAccount."No.");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure SuggestVendorPaymentsWithMessageTypeAndInvoiceMessage()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A purchase prepayment invoice "P" retains its message type and both messages in suggestion.
        Initialize();

        // [GIVEN] A real purchase order for "V" is partially invoiced through purchase prepayment posting.
        CreateSuggestionSetup(BankAccount, Vendor, '');
        PostSuggestionPurchasePrepayment(PurchaseHeader, VendorLedgerEntry, Vendor);
        Commit();

        // [WHEN] The local report suggests payment for posted prepayment invoice "P".
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', WorkDate() + 30, false, false);

        // [THEN] The actual posted entry and payment retain the original order messages.
        VerifySuggestionDocumentMessages(PurchaseHeader, VendorLedgerEntry, BankAccount."No.");
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage,SentToBankSuggestionRequestPage')]
    procedure SentToBankSuggestionPreservesInvoiceDates()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        FirstInvoiceEntry: Record "Vendor Ledger Entry";
        SecondInvoiceEntry: Record "Vendor Ledger Entry";
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
        BalancingAccountNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Standard sent-to-bank suggestion uses each invoice's local payment date, not the request date.
        Initialize();

        // [GIVEN] Two posted invoices for "V" are locally suggested and marked sent on different payment dates.
        CreateSuggestionSetup(BankAccount, Vendor, '');
        PostSuggestionPurchaseInvoice(FirstInvoiceEntry, Vendor, false);
        PostSuggestionPurchaseInvoice(SecondInvoiceEntry, Vendor, false);
        CreateJournalBatch(JournalBatch, BankAccount."No.", false);
        JournalLine."Journal Template Name" := JournalBatch."Journal Template Name";
        JournalLine."Journal Batch Name" := JournalBatch.Name;
        BalancingAccountNo := LibraryERM.CreateGLAccountNo();
        Commit();
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', WorkDate() + 3, false, false);
        MarkSuggestedPaymentSent(FirstInvoiceEntry, WorkDate() + 1);
        MarkSuggestedPaymentSent(SecondInvoiceEntry, WorkDate() + 2);
        Commit();

        // [WHEN] The standard report suggests payments with Sent to Bank and a later request posting date.
        RunSentToBankSuggestion(JournalLine, Vendor, BalancingAccountNo);

        // [THEN] Each actual journal line uses its own invoice's payment date, without summarization.
        VerifySentToBankInvoiceDates(JournalBatch, FirstInvoiceEntry, SecondInvoiceEntry);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('SuggestionRequestPage')]
    procedure SuggestPaymentsPreservesMaximumVendorName()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        Payment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Local suggestion copies a maximum-length vendor name within the destination field capacity.
        Initialize();

        // [GIVEN] Vendor "V" has the longest supported name and a genuinely posted purchase invoice.
        CreateSuggestionSetup(BankAccount, Vendor, '');
        Vendor.Validate(Name, CopyStr(LibraryUtility.GenerateRandomText(MaxStrLen(Vendor.Name)), 1, MaxStrLen(Vendor.Name)));
        Vendor.Modify(true);
        PostSuggestionPurchaseInvoice(VendorLedgerEntry, Vendor, false);
        Commit();

        // [WHEN] The local report suggests payment for "V".
        RunLegacyPaymentSuggestion(BankAccount."No.", Vendor."No.", '', WorkDate() + 30, false, false);

        // [THEN] The selected invoice's description follows the original capacity-aware name-copy rule.
        VerifySuggestedPayment(VendorLedgerEntry, -VendorLedgerEntry."Remaining Amount", BankAccount."No.", WorkDate());
        Payment.SetRange("Entry No.", VendorLedgerEntry."Entry No.");
        Payment.FindFirst();
        Assert.AreEqual(MaxStrLen(Vendor.Name), StrLen(Vendor.Name), 'The source name must fill the vendor field.');
        Assert.AreEqual(
            CopyStr(Vendor.Name, 1, MaxStrLen(Payment."Description 2")), Payment."Description 2",
            'Suggestion must retain as much of the original vendor name as the replacement field supports.');
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure DomesticExportPreservesLegacyLongVendorName()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LMP FI";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original long vendor name is retained by posting/suggestion and truncated to 30 characters in LMP.
        Initialize();

        // [GIVEN] Posted invoice "I" for vendor "V" with the original long name is locally suggested.
        ConfigureDomesticExportCompanyName();
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Validate(Name, 'Domestic Vendor name longer than 30');
        Vendor.Modify(true);
        CreateSuggestedExportPayment(Payment, BankAccount, Vendor, VendorBankAccount);
        Assert.AreEqual(Vendor.Name, Payment."Description 2", 'Real suggestion must retain the full name until the file-format boundary.');
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(true);

        // [WHEN] The real LMP report exports the payment selected from "I".
        ExportPayment.RunModal();

        // [THEN] The name slot is truncated, the company appears in the header and the real payment is transferred.
        FileName := ExportPayment.GetFileName();
        VerifyLongVendorPayload(FileName, Vendor.Name, 21, 30, 300);
        VerifyDomesticCompanyNameInHeader(FileName);
        VerifyExportedPayment(Payment);
        Erase(FileName);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ForeignExportPreservesLegacyLongVendorName()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        ExportPayment: Report "Export Ref. Payment -  LUM FI";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original long vendor name is retained by posting/suggestion and truncated to 35 characters in LUM.
        Initialize();

        // [GIVEN] Posted foreign invoice "I" for vendor "V" with the original long name is locally suggested.
        CreateForeignExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Validate(Name, 'Vendor with Name longer than 35 characters');
        Vendor.Modify(true);
        CreateSuggestedExportPayment(Payment, BankAccount, Vendor, VendorBankAccount);
        Assert.AreEqual(Vendor.Name, Payment."Description 2", 'Real suggestion must retain the full name until the file-format boundary.');
        BankAccount.SetRecFilter();
        ExportPayment.SetTableView(BankAccount);
        ExportPayment.InitializeRequest(true);

        // [WHEN] The real LUM report exports the payment selected from "I".
        ExportPayment.RunModal();

        // [THEN] The actual beneficiary-name slot is truncated and the payment is transferred.
        FileName := ExportPayment.GetFileName();
        VerifyLongVendorPayload(FileName, Vendor.Name, 7, 35, 600);
        VerifyForeignExportedPayment(Payment);
        Erase(FileName);
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    procedure SEPACombinationPreservesOriginalAlternateBankAndClearedFields()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        AlternateVendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original SEPA combination retains the alternate first bank and clears transaction-specific fields.
        Initialize();

        // [GIVEN] Payments "P1" and "P2" share a nonblank currency but have different vendor banks.
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        EnableSEPACombination(BankAccount, VendorBankAccount);
        CreateAlternateForeignVendorBank(AlternateVendorBankAccount, VendorBankAccount);
        EnableSEPACombination(BankAccount, AlternateVendorBankAccount);
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5);
        CreateSEPACombinationPayment(FirstPayment, BankAccount, AlternateVendorBankAccount, CurrencyCode, WorkDate());
        SetOriginalCombinationFields(FirstPayment);
        CreateSEPACombinationPayment(SecondPayment, BankAccount, VendorBankAccount, CurrencyCode, WorkDate());
        SetOriginalCombinationFields(SecondPayment);

        // [WHEN] The original SEPA combination entry point executes.
        Payments.CombineVendPmt(2);

        // [THEN] Real nonzero source rows retain totals, first-bank ownership and original cleared fields.
        VerifyCombinedPayments(FirstPayment, SecondPayment);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure SEPACombinationRequiresOriginalBankPermission()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        FirstPayment: Record "Ref. Payment - Exported FI";
        SecondPayment: Record "Ref. Payment - Exported FI";
        ReferenceFileSetup: Record "Reference File Setup FI";
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original SEPA-specific combination flag rejects combination without altering its source rows.
        Initialize();

        // [GIVEN] SEPA payments "P1" and "P2" exist without the bank's SEPA combination permission.
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        VendorBankAccount."SEPA Payment Enabled" := true;
        VendorBankAccount.Modify(true);
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5);
        CreateSEPACombinationPayment(FirstPayment, BankAccount, VendorBankAccount, CurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SecondPayment, BankAccount, VendorBankAccount, CurrencyCode, WorkDate());
        Commit();

        // [WHEN] The actual SEPA combination entry point is called.
        asserterror Payments.CombineVendPmt(2);

        // [THEN] The original SEPA flag, not a domestic or foreign flag, prevents mutation.
        Assert.ExpectedError(ReferenceFileSetup.FieldCaption("Allow Comb. SEPA Pmts."));
        Assert.ExpectedErrorCode('TestField');
        VerifyUnchangedExport(FirstPayment);
        VerifyUnchangedExport(SecondPayment);
        VerifyExportRowCount(2);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure NewPaymentAcceptsOriginalVendorSelection()
    var
        Vendor: Record Vendor;
        Payment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original vendor validation accepts a vendor on a new payment without a ledger link.
        Initialize();

        // [GIVEN] Vendor "V" has a real bank and payment "P" has no vendor.
        CreateVendorForChange(Vendor);
        Payment."No." := 1;
        Payment.Insert(true);

        // [WHEN] The actual vendor field is validated and persisted.
        ChangePaymentVendor(Payment, Vendor."No.");

        // [THEN] The original empty-vendor boundary accepts the selection without confirmation.
        VerifyPaymentVendorWithoutEntry(Payment."No.", Vendor."No.");
        ReleaseSubscriptions();
    end;

    [Test]
    procedure PartlyFilledPaymentAcceptsOriginalVendorChange()
    var
        FirstVendor: Record Vendor;
        SecondVendor: Record Vendor;
        Payment: Record "Ref. Payment - Exported FI";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Original vendor validation permits changing a vendor while the payment has no ledger entry.
        Initialize();

        // [GIVEN] Payment "P" has vendor "V1" but no ledger link.
        CreateVendorForChange(FirstVendor);
        CreateVendorForChange(SecondVendor);
        Payment."No." := 1;
        Payment.Insert(true);
        ChangePaymentVendor(Payment, FirstVendor."No.");

        // [WHEN] Its actual vendor field is changed to "V2".
        ChangePaymentVendor(Payment, SecondVendor."No.");

        // [THEN] The original partly-filled boundary accepts the change without confirmation.
        VerifyPaymentVendorWithoutEntry(Payment."No.", SecondVendor."No.");
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ConfirmVendorChangeYes')]
    procedure ConfirmedVendorChangeClearsOriginalLinkedPaymentFields()
    var
        Payment: Record "Ref. Payment - Exported FI";
        NewVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Accepting the original vendor-change question clears the linked invoice's transaction fields.
        Initialize();

        // [GIVEN] Payment "P" links to a genuinely posted invoice for "V1"; "V2" has no preferred bank.
        CreateLinkedVendorChangePayment(Payment);
        CreateVendorForChange(NewVendor);

        // [WHEN] The actual vendor is changed and its specific question is accepted.
        ChangePaymentVendor(Payment, NewVendor."No.");

        // [THEN] All original ledger-related fields are reset and the new vendor remains selected.
        VerifyClearedVendorChangePayment(Payment."No.", NewVendor."No.");
        VerifyVendorChangeQuestion();
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ConfirmVendorChangeNo')]
    procedure DeclinedVendorChangePreservesOriginalLinkedPayment()
    var
        Payment: Record "Ref. Payment - Exported FI";
        OriginalPayment: Record "Ref. Payment - Exported FI";
        NewVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Declining the original vendor-change question preserves the actual linked invoice payment.
        Initialize();

        // [GIVEN] Payment "P" links to a real posted invoice for "V1".
        CreateLinkedVendorChangePayment(Payment);
        OriginalPayment := Payment;
        CreateVendorForChange(NewVendor);
        Commit();

        // [WHEN] Changing its vendor to "V2" is declined.
        asserterror ChangePaymentVendor(Payment, NewVendor."No.");

        // [THEN] The original silent cancellation and persisted linked payment are preserved.
        Assert.ExpectedError('');
        Assert.ExpectedErrorCode('Dialog');
        Assert.AreEqual('', GetLastErrorText(), 'Declining the vendor change must retain its original silent cancellation.');
        VerifyUnchangedExport(OriginalPayment);
        VerifyVendorChangeQuestion();
        LibraryVariableStorage.AssertEmpty();
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage')]
    procedure OriginalFourPaymentFileCreatesFourFractionalInvoiceApplications()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        InvoiceEntries: array[4] of Record "Cust. Ledger Entry";
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original single-file import matches four distinct invoices and preserves each fractional payment.
        Initialize();

        // [GIVEN] One file contains four payments of 240.06 for four actual invoices of 244.96.
        CreateOriginalFourImportInvoices(InvoiceEntries);
        CreateImportSetup(BankAccount, JournalBatch);
        FileName := CreateOriginalMultiPaymentFile(InvoiceEntries, true, '');
        Commit();

        // [WHEN] The real import report processes the complete file once.
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] Four distinct journal applications retain their own invoice, amount and posting series.
        VerifyOriginalFourImportApplications(InvoiceEntries, JournalBatch);
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    [HandlerFunctions('ImportRequestPage,UnmatchedPaymentMessage')]
    procedure OriginalTwoUnmatchedPaymentsRemainAsThreeImportedRows()
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        UnusedInvoiceEntries: array[4] of Record "Cust. Ledger Entry";
        UnmatchedReference: Code[20];
        FileName: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The original unmatched file retains its header and two distinct payments without journal applications.
        Initialize();

        // [GIVEN] Both original payments use one numeric reference absent from existing invoices.
        UnmatchedReference := CreateUnmatchedOriginalReference();
        CreateImportSetup(BankAccount, JournalBatch);
        FileName := CreateOriginalMultiPaymentFile(UnusedInvoiceEntries, false, UnmatchedReference);
        Commit();

        // [WHEN] The real report imports the two-payment file.
        RunImport(FileName, BankAccount."No.", JournalBatch);

        // [THEN] Its three stored rows retain the original amounts, dates and payer without receipts.
        VerifyOriginalTwoUnmatchedPayments(JournalBatch, UnmatchedReference);
        Assert.AreEqual('Non-applied entries in the system!', LibraryVariableStorage.DequeueText(), 'The real unmatched-payment warning must be retained.');
        LibraryVariableStorage.AssertEmpty();
        Erase(FileName);
        ReleaseSubscriptions();
    end;

    [Test]
    procedure ExportedPaymentPreservesOriginalPublicAPISequence()
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        Payment: Record "Ref. Payment - Exported FI";
        InvoiceEntry: Record "Vendor Ledger Entry";
        CreditMemoEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The remaining original exported-payment smoke sequence uses real invoice and credit-memo entries.
        Initialize();

        // [GIVEN] Vendor "V" has a real bank and an uninserted payment with the original field validations.
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Validate("Currency Code", '');
        Vendor.Validate("Payment Terms Code", '');
        Vendor.Validate("Payment Method Code", '');
        Vendor.Validate("Application Method", Vendor."Application Method"::Manual);
        Vendor.Modify(true);
        Payment.Validate("Payment Date", WorkDate());
        Payment.Validate("Document No.", '1');
        Payment.Validate("Vendor No.", Vendor."No.");
        Payment."Posting Date" := WorkDate();
        Payment.Validate("Currency Code", LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5));
        Payment.Validate(Amount, 1);
        Payment.Validate("Currency Factor", 2);
        Payment.Validate("Vendor Account", VendorBankAccount.Code);
        ValidateOriginalPaymentMessageModes(Payment);
        CreateOriginalAPIPurchaseEntry(InvoiceEntry, Vendor, "Purchase Document Type"::Invoice);
        CreateOriginalAPIPurchaseEntry(CreditMemoEntry, Vendor, "Purchase Document Type"::"Credit Memo");

        // [WHEN] Original invoice/credit-memo field validation and public helper calls execute without inserting a payment.
        Payment.Validate("Entry No.", InvoiceEntry."Entry No.");
        Payment.Validate("Entry No.", CreditMemoEntry."Entry No.");
        Payment.UpdateLines();
        Payment.SetUsePaymentDisc(true);
        Payment.MarkAffiliatedAsTransferred();

        // [THEN] The original no-stored-line API assertions remain true.
        VerifyOriginalPaymentAPIBaseline(Payment, CreditMemoEntry);
        ReleaseSubscriptions();
    end;

    local procedure Initialize()
    var
        ImportedPayment: Record "Ref. Payment - Imported FI";
        ExportedPayment: Record "Ref. Payment - Exported FI";
#if not CLEAN30
        FeatureManagementFacade: Codeunit "Feature Management Facade";
        BankingFeature: Codeunit "Banking Payments Feature FI";
#endif
    begin
        UnbindSubscription(LibraryFileMgtHandler);
        LibrarySetupStorage.Restore();
        // Functional cutover fixture only: no DataTransfer/migration coverage is claimed.
        // Do not bind the manual feature override: raw BaseApp and app gates must agree.
        LibraryBanking.SetCompletedFeatureFixture();
#if not CLEAN30
        Assert.IsTrue(
            FeatureManagementFacade.IsEnabled('BankingAndPaymentsFI'),
            'The platform-provisioned feature must be enabled for both BaseApp and app financial paths.');
        BankingFeature.EnsureEnabled();
#endif
        Clear(Payments);
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SavePurchasesSetup();
        LibrarySetupStorage.SaveSalesSetup();
        LibrarySetupStorage.SaveServiceMgtSetup();
        LibrarySetupStorage.SaveCompanyInformation();
        LibraryBanking.InitializeCompanySetup();
        LibraryVariableStorage.Clear();
        ImportedPayment.DeleteAll(true);
        ExportedPayment.DeleteAll(true);
        LibraryFileMgtHandler.SetDownloadSubscriberActivated(true);
        BindSubscription(LibraryFileMgtHandler);
    end;

    local procedure SetOriginalCombinationFields(var Payment: Record "Ref. Payment - Exported FI")
    begin
        EnsureForeignPaymentType('A', 0);
        EnsureForeignPaymentType('B', 1);
        Payment."Due Date" := WorkDate() + 1;
        Payment."Document Type" := Payment."Document Type"::"Credit Memo";
        Payment."Document No." := 'FI-COMB-' + Format(Payment."No.");
        Payment."External Document No." := 'FI-EXTERNAL-' + Format(Payment."No.");
        Payment.Validate("Message Type", Payment."Message Type"::"Reference No.");
        Payment."Invoice Message" := 'Original transaction message';
        Payment.Validate("Foreign Payment Method", 'A');
        Payment.Validate("Foreign Banks Service Fee", 'B');
        Payment.Modify(true);
    end;

    local procedure VerifyCombinedDocumentNumberCleared()
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Payment.SetRange("Applied Payments", false);
        Payment.FindFirst();
        Assert.AreEqual('', Payment."Document No.", 'Original domestic and foreign combination must clear the transaction document number.');
    end;

    local procedure CreateVendorForChange(var Vendor: Record Vendor)
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreateVendorBankAccount(VendorBankAccount, Vendor."No.");
        Vendor."Preferred Bank Account Code" := '';
        Vendor.Modify(true);
    end;

    local procedure ChangePaymentVendor(var Payment: Record "Ref. Payment - Exported FI"; VendorNo: Code[20])
    begin
        Payment.Validate("Vendor No.", VendorNo);
        Payment.Modify(true);
    end;

    local procedure VerifyPaymentVendorWithoutEntry(PaymentNo: Integer; VendorNo: Code[20])
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Payment.Get(PaymentNo);
        Assert.AreEqual(VendorNo, Payment."Vendor No.", 'The original vendor selection must be persisted.');
        Assert.AreEqual(0, Payment."Entry No.", 'A partly-filled payment must remain unlinked.');
    end;

    local procedure CreateLinkedVendorChangePayment(var Payment: Record "Ref. Payment - Exported FI")
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        CreateSuggestedExportPayment(Payment, BankAccount, Vendor, VendorBankAccount);
        Assert.AreNotEqual(0, Payment."Entry No.", 'The original confirmation fixture requires a genuinely posted invoice link.');
    end;

    local procedure VerifyClearedVendorChangePayment(PaymentNo: Integer; VendorNo: Code[20])
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Payment.Get(PaymentNo);
        Assert.AreEqual(VendorNo, Payment."Vendor No.", 'The confirmed replacement vendor must remain selected.');
        Assert.AreEqual(0, Payment."Entry No.", 'The old vendor ledger link must be cleared.');
        Assert.AreEqual('', Payment."Payment Account", 'The old payment account must be cleared.');
        Assert.AreEqual(0D, Payment."Due Date", 'The old due date must be cleared.');
        Assert.AreEqual(0D, Payment."Payment Date", 'The old payment date must be cleared.');
        Assert.AreEqual('', Payment."Document No.", 'The old document must be cleared.');
        Assert.AreEqual(Payment."Document Type"::" ", Payment."Document Type", 'The old document type must be cleared.');
        Assert.AreEqual('', Payment."Currency Code", 'The old currency must be cleared.');
        Assert.AreEqual(0, Payment.Amount, 'The old amount must be cleared.');
        Assert.AreEqual(0, Payment."Amount (LCY)", 'The old LCY amount must be cleared.');
        Assert.AreEqual('', Payment."Vendor Account", 'The old vendor bank must be cleared.');
        Assert.AreEqual(Payment."Message Type"::"Reference No.", Payment."Message Type", 'The original default message mode must be restored.');
        Assert.AreEqual('', Payment."Invoice Message", 'The old message must be cleared.');
        Assert.AreEqual('', Payment."Invoice Message 2", 'The old second message must be cleared.');
        Assert.AreEqual('', Payment."Applies-to ID", 'The old application identity must be cleared.');
        Assert.AreEqual('', Payment."External Document No.", 'The old external document must be cleared.');
        Assert.AreEqual(0D, Payment."Posting Date", 'The old posting date must be cleared.');
        Assert.AreEqual('', Payment."Foreign Payment Method", 'The old foreign payment method must be cleared.');
        Assert.AreEqual('', Payment."Foreign Banks Service Fee", 'The old service fee must be cleared.');
    end;

    local procedure VerifyVendorChangeQuestion()
    begin
        Assert.AreEqual(ChangeVendorQuestionLbl, LibraryVariableStorage.DequeueText(), 'The vendor-change question must not be confused with a resend confirmation.');
    end;

    local procedure CreateOriginalFourImportInvoices(var InvoiceEntries: array[4] of Record "Cust. Ledger Entry")
    var
        Customer: Record Customer;
        GLAccount: Record "G/L Account";
        VATPostingSetup: Record "VAT Posting Setup";
        PaymentTerms: Record "Payment Terms";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceBase: Text;
        InvoiceNo: Code[20];
        Index: Integer;
    begin
        LibrarySetupStorage.SaveSalesSetup();
        LibraryBanking.SetInvoiceReferenceSetup();
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 0);
        GLAccount.Get(LibraryERM.CreateGLAccountWithVATPostingSetup(VATPostingSetup, GLAccount."Gen. Posting Type"::Sale));
        LibraryERM.CreatePaymentTerms(PaymentTerms);
        Evaluate(PaymentTerms."Discount Date Calculation", '<5D>');
        PaymentTerms."Discount %" := 2;
        PaymentTerms.Modify(true);
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Currency Code", '');
        Customer.Validate("Payment Method Code", '');
        Customer.Validate("Payment Terms Code", PaymentTerms.Code);
        Customer.Validate("Gen. Bus. Posting Group", GLAccount."Gen. Bus. Posting Group");
        Customer.Validate("VAT Bus. Posting Group", GLAccount."VAT Bus. Posting Group");
        Customer.Modify(true);
        InvoiceBase := '8' + LibraryUtility.GenerateRandomNumericText(10);
        for Index := 1 to ArrayLen(InvoiceEntries) do begin
            LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
            SalesHeader."Posting No." := CopyStr(InvoiceBase + Format(Index), 1, MaxStrLen(SalesHeader."Posting No."));
            SalesHeader.Modify(true);
            LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
            SalesLine.Validate("Unit Price", 244.96);
            SalesLine.Modify(true);
            InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
            LibraryERM.FindCustomerLedgerEntry(InvoiceEntries[Index], InvoiceEntries[Index]."Document Type"::Invoice, InvoiceNo);
            InvoiceEntries[Index].CalcFields("Original Amount");
            Assert.AreEqual(244.96, InvoiceEntries[Index]."Original Amount", 'Each original invoice must retain its fractional no-VAT amount.');
            Assert.AreNotEqual('', InvoiceEntries[Index]."Payment Reference No.", 'Every actual invoice must have its own replacement reference.');
        end;
    end;

    local procedure WriteOriginalReferencePayment(var PaymentFile: File; ReferenceNo: Code[20]; Amount: Decimal; FilingCode: Text; BankAccountNo: Text[14])
    var
        AmountInCents: Text;
    begin
        AmountInCents := Format(Round(Amount * 100, 1), 0, '<Integer>');
        PaymentFile.Write(
            '3' + BankAccountNo +
            Format(WorkDate(), 0, '<Year,2><Month,2><Day,2>') +
            Format(WorkDate(), 0, '<Year,2><Month,2><Day,2>') +
            FilingCode + PadStr('', 20 - StrLen(ReferenceNo), '0') + ReferenceNo +
            'TESTIAS1    1J' + PadStr('', 10 - StrLen(AmountInCents), '0') + AmountInCents + 'A0');
    end;

    local procedure CreateOriginalMultiPaymentFile(InvoiceEntries: array[4] of Record "Cust. Ledger Entry"; Matched: Boolean; UnmatchedReference: Code[20]): Text
    var
        PaymentFile: File;
        FileName: Text;
        Index: Integer;
    begin
        FileName := FileManagement.ServerTempFileName('txt');
        PaymentFile.TextMode := true;
        PaymentFile.Create(FileName);
        PaymentFile.Write('006082323592 08948590810654467340000000000000000000000000000000000000000000000000000000000');
        if Matched then begin
            for Index := 1 to ArrayLen(InvoiceEntries) do
                WriteOriginalReferencePayment(PaymentFile, InvoiceEntries[Index]."Payment Reference No.", 240.06, PadStr('FI-FOUR-' + Format(Index), 16, '0'), '22290100087205');
            PaymentFile.Write('900000400000096024000000000000000000000000000000000000000000000000000000000000000000000000');
        end else begin
            WriteOriginalReferencePayment(PaymentFile, UnmatchedReference, 1500.6, '08232588NGP40738', '00000001455678');
            WriteOriginalReferencePayment(PaymentFile, UnmatchedReference, 2000, '09232588NGP40738', '00000001455678');
        end;
        PaymentFile.Close();
        exit(FileName);
    end;

    local procedure VerifyOriginalFourImportApplications(InvoiceEntries: array[4] of Record "Cust. Ledger Entry"; JournalBatch: Record "Gen. Journal Batch")
    var
        JournalLine: Record "Gen. Journal Line";
        ImportedPayment: Record "Ref. Payment - Imported FI";
        Index: Integer;
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.AreEqual(4, JournalLine.Count(), 'The original single file must create four receipt applications.');
        for Index := 1 to ArrayLen(InvoiceEntries) do begin
            JournalLine.SetRange("Applies-to Doc. No.", InvoiceEntries[Index]."Document No.");
            Assert.AreEqual(1, JournalLine.Count(), 'Every original invoice must have exactly one distinct payment.');
            JournalLine.FindFirst();
            Assert.AreEqual(-240.06, JournalLine.Amount, 'Each original fractional payment must survive import.');
            Assert.AreEqual(WorkDate(), JournalLine."Posting Date", 'Each original bank posting date must survive import.');
            Assert.AreEqual(JournalBatch."Posting No. Series", JournalLine."Posting No. Series", 'Each receipt must retain its posting series.');
            Assert.AreEqual(JournalLine."Applies-to Doc. Type"::Invoice, JournalLine."Applies-to Doc. Type", 'Each receipt must apply to an invoice.');
            Assert.AreEqual(InvoiceEntries[Index]."Customer No.", JournalLine."Account No.", 'Each receipt must retain its invoice customer.');
            Assert.AreEqual(InvoiceEntries[Index]."Payment Reference No.", JournalLine."Payment Reference No.", 'Distinct references must not be combined or cross-applied.');
            ImportedPayment.SetRange("Record ID", 3);
            ImportedPayment.SetRange("Entry No.", InvoiceEntries[Index]."Entry No.");
            Assert.AreEqual(1, ImportedPayment.Count(), 'Each reference must match its actual posted invoice entry.');
        end;
    end;

    local procedure CreateUnmatchedOriginalReference() ReferenceNo: Code[20]
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
        ReferenceBase: Text[15];
    begin
        repeat
            ReferenceBase := '9' + LibraryUtility.GenerateRandomNumericText(14);
            ReferenceNo := ReferenceBase + Format(StrCheckSum(ReferenceBase, CopyStr('7137137137137137137', 20 - StrLen(ReferenceBase))));
            CustomerLedgerEntry.SetRange("Payment Reference No.", ReferenceNo);
        until CustomerLedgerEntry.IsEmpty();
    end;

    local procedure VerifyOriginalTwoUnmatchedPayments(JournalBatch: Record "Gen. Journal Batch"; UnmatchedReference: Code[20])
    var
        ImportedPayment: Record "Ref. Payment - Imported FI";
        JournalLine: Record "Gen. Journal Line";
    begin
        Assert.AreEqual(3, ImportedPayment.Count(), 'The original unmatched file must store its header and two payments.');
        ImportedPayment.SetRange("Record ID", 3);
        ImportedPayment.SetRange("Banks Posting Date", WorkDate());
        ImportedPayment.SetRange("Banks Payment Date", WorkDate());
        Assert.AreEqual(2, ImportedPayment.Count(), 'Both original unmatched payments must retain their reference, payer and dates.');
        ImportedPayment.FindSet();
        ImportedPayment.TestField("Reference No.", UnmatchedReference);
        Assert.AreEqual('TESTIAS1', DelChr(ImportedPayment."Payers Name", '>', ' '), 'The original first payment must preserve its payer.');
        Assert.AreEqual(1500.6, ImportedPayment.Amount, 'The original first payment must preserve its fractional amount.');
        Assert.IsFalse(ImportedPayment.Matched, 'The original first payment must remain unmatched.');
        Assert.AreEqual(0, ImportedPayment."Entry No.", 'An unmatched payment must not acquire an invoice link.');
        ImportedPayment.Next();
        ImportedPayment.TestField("Reference No.", UnmatchedReference);
        Assert.AreEqual('TESTIAS1', DelChr(ImportedPayment."Payers Name", '>', ' '), 'The original second payment must preserve its payer.');
        Assert.AreEqual(2000, ImportedPayment.Amount, 'The original second payment must remain a separate row.');
        Assert.IsFalse(ImportedPayment.Matched, 'The original second payment must remain unmatched.');
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.IsTrue(JournalLine.IsEmpty(), 'The original unmatched file must not create receipt applications.');
    end;

    local procedure ValidateOriginalPaymentMessageModes(var Payment: Record "Ref. Payment - Exported FI")
    begin
        Payment.Validate("Message Type", Payment."Message Type"::"Reference No.");
        Payment.Validate("Message Type", Payment."Message Type"::"Invoice Information");
        Payment.Validate("Message Type", Payment."Message Type"::Message);
        Payment.Validate("Message Type", Payment."Message Type"::"Long Message");
        Payment.Validate("Message Type", Payment."Message Type"::"Tax Message");
    end;

    local procedure CreateOriginalAPIPurchaseEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; Vendor: Record Vendor; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        DocumentNo: Code[20];
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocumentType, Vendor."No.");
        PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::Message);
        PurchaseHeader.Validate("Payment Message", 'Original API posting');
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        DocumentNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        VendorLedgerEntry.SetRange("Vendor No.", Vendor."No.");
        VendorLedgerEntry.SetRange("Document No.", DocumentNo);
        VendorLedgerEntry.FindFirst();
        Assert.IsTrue(VendorLedgerEntry.Open, 'The original API fixture requires a real open vendor ledger entry.');
    end;

    local procedure VerifyOriginalPaymentAPIBaseline(Payment: Record "Ref. Payment - Exported FI"; CreditMemoEntry: Record "Vendor Ledger Entry")
    begin
        Assert.AreEqual(CreditMemoEntry."Entry No.", Payment."Entry No.", 'The original credit-memo field validation must select the actual posted entry.');
        Assert.IsFalse(Payment.ExistsNotTransferred(), 'The original in-memory API sequence must not insert an untransferred payment.');
        Assert.AreEqual(0, Payment.GetLastLineNo(), 'The original in-memory API sequence must leave the stored payment table empty.');
    end;

    local procedure CreateJournalBatch(var JournalBatch: Record "Gen. Journal Batch"; BankAccountNo: Code[20]; CashReceipts: Boolean)
    var
        JournalTemplate: Record "Gen. Journal Template";
    begin
        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        if CashReceipts then begin
            JournalTemplate.Validate(Type, JournalTemplate.Type::"Cash Receipts");
            JournalTemplate.Modify(true);
        end;
        LibraryERM.CreateGenJournalBatch(JournalBatch, JournalTemplate.Name);
        JournalBatch.Validate("Bal. Account Type", JournalBatch."Bal. Account Type"::"Bank Account");
        JournalBatch.Validate("Bal. Account No.", BankAccountNo);
        JournalBatch."No. Series" := LibraryBanking.CreatePostingNoSeries();
        JournalBatch.Modify(true);
    end;

    local procedure CreateInvoice(var CustomerLedgerEntry: Record "Cust. Ledger Entry"; DisregardDiscount: Boolean)
    var
        Customer: Record Customer;
        PaymentTerms: Record "Payment Terms";
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
    begin
        LibraryERM.CreatePaymentTerms(PaymentTerms);
        Evaluate(PaymentTerms."Due Date Calculation", '<30D>');
        Evaluate(PaymentTerms."Discount Date Calculation", '<5D>');
        PaymentTerms."Discount %" := 2;
        PaymentTerms."Disreg. Full Payment Discount" := DisregardDiscount;
        PaymentTerms.Modify(true);
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Currency Code", '');
        Customer.Validate("Payment Terms Code", PaymentTerms.Code);
        Customer."Block Payment Tolerance" := false;
        Customer.Modify(true);
        LibraryERM.CreateBankAccount(BankAccount);
        CreateJournalBatch(JournalBatch, BankAccount."No.", false);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalBatch."Journal Template Name", JournalBatch.Name,
            JournalLine."Document Type"::Invoice, JournalLine."Account Type"::Customer, Customer."No.", 2000);
        JournalLine."Document No." := CopyStr(DelChr(Format(CreateGuid()), '=', '{}-'), 1, MaxStrLen(JournalLine."Document No."));
        JournalLine."Payment Reference No." := CreateUnmatchedOriginalReference();
        JournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(JournalLine);
        CustomerLedgerEntry.SetRange("Customer No.", Customer."No.");
        CustomerLedgerEntry.SetRange("Document Type", CustomerLedgerEntry."Document Type"::Invoice);
        CustomerLedgerEntry.FindFirst();
        VerifyInvoiceFixture(CustomerLedgerEntry, DisregardDiscount, JournalLine."Payment Reference No.");
    end;

    local procedure VerifyInvoiceFixture(CustomerLedgerEntry: Record "Cust. Ledger Entry"; DisregardDiscount: Boolean; ExpectedReference: Code[20])
    begin
        Assert.AreEqual(ExpectedReference, CustomerLedgerEntry."Payment Reference No.", 'Posting must copy the new reference field.');
        Assert.AreEqual(DisregardDiscount, CustomerLedgerEntry."Disreg. Full Payment Discount", 'Posting must copy the new payment-terms field.');
        Assert.AreEqual(40, CustomerLedgerEntry."Remaining Pmt. Disc. Possible", 'The posted invoice must have a nonzero discount.');
        Assert.IsTrue(CustomerLedgerEntry."Pmt. Disc. Tolerance Date" >= CustomerLedgerEntry."Posting Date", 'The invoice must qualify for an on-time full-payment discount check.');
    end;

    local procedure CreatePostedDiscountInvoice(var InvoiceEntry: Record "Cust. Ledger Entry"; DisregardDiscount: Boolean)
    var
        Customer: Record Customer;
        Currency: Record Currency;
        PaymentTerms: Record "Payment Terms";
        CustomerPostingGroup: Record "Customer Posting Group";
        GeneralLedgerSetup: Record "General Ledger Setup";
        SalesSetup: Record "Sales & Receivables Setup";
    begin
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        LibrarySetupStorage.SaveSalesSetup();
        Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5));
        // The original tolerance report declined rewriting existing open entries; only setup is required here.
        Currency.Validate("Payment Tolerance %", 1);
        Currency.Validate("Max. Payment Tolerance Amount", 1);
        Currency.Modify(true);
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Payment Tolerance %", 1);
        GeneralLedgerSetup.Validate("Max. Payment Tolerance Amount", 1);
        GeneralLedgerSetup.Validate("Payment Tolerance Posting", GeneralLedgerSetup."Payment Tolerance Posting"::"Payment Tolerance Accounts");
        GeneralLedgerSetup.Validate("Pmt. Disc. Tolerance Posting", GeneralLedgerSetup."Pmt. Disc. Tolerance Posting"::"Payment Tolerance Accounts");
        GeneralLedgerSetup.Validate("Payment Tolerance Warning", true);
        GeneralLedgerSetup.Validate("Pmt. Disc. Tolerance Warning", false);
        Evaluate(GeneralLedgerSetup."Payment Discount Grace Period", '<5D>');
        GeneralLedgerSetup.Validate("Allow Posting From", 0D);
        GeneralLedgerSetup.Validate("Allow Posting To", 0D);
        GeneralLedgerSetup.Validate("Journal Templ. Name Mandatory", false);
        GeneralLedgerSetup."Additional Reporting Currency" := Currency.Code;
        GeneralLedgerSetup.Modify(true);
        SalesSetup.Get();
        SalesSetup.Validate("Appln. between Currencies", SalesSetup."Appln. between Currencies"::All);
        SalesSetup.Validate("Credit Warnings", SalesSetup."Credit Warnings"::"No Warning");
        SalesSetup.Modify(true);
        LibraryERM.CreatePaymentTerms(PaymentTerms);
        Evaluate(PaymentTerms."Due Date Calculation", '<1M>');
        PaymentTerms.Validate("Due Date Calculation");
        Evaluate(PaymentTerms."Discount Date Calculation", '<5D>');
        PaymentTerms.Validate("Discount Date Calculation");
        PaymentTerms.Validate("Discount %", 2);
        PaymentTerms.Validate("Calc. Pmt. Disc. on Cr. Memos", true);
        PaymentTerms.Validate("Disreg. Full Payment Discount", DisregardDiscount);
        PaymentTerms.Modify(true);
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateCustomerPostingGroup(CustomerPostingGroup);
        Customer.Validate("Customer Posting Group", CustomerPostingGroup.Code);
        Customer.Validate("Currency Code", '');
        Customer.Validate("Payment Terms Code", PaymentTerms.Code);
        Customer.Validate("Payment Method Code", '');
        Customer.Validate("Application Method", Customer."Application Method"::Manual);
        Customer.Validate("Block Payment Tolerance", false);
        Customer.Modify(true);
        PostDiscountCustomerEntry(
            InvoiceEntry, Customer."No.", Currency.Code, InvoiceEntry."Document Type"::Invoice, 1000, WorkDate());
        VerifyPostedDiscountFixture(InvoiceEntry, DisregardDiscount);
    end;

    local procedure PostDiscountCustomerEntry(var CustomerLedgerEntry: Record "Cust. Ledger Entry"; CustomerNo: Code[20]; CurrencyCode: Code[10]; DocumentType: Enum "Gen. Journal Document Type"; Amount: Decimal; PostingDate: Date)
    var
        JournalTemplate: Record "Gen. Journal Template";
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
        MyNotifications: Record "My Notifications";
        InstructionMgt: Codeunit "Instruction Mgt.";
        DocumentNo: Code[20];
        PostingAfterWorkDateNotificationEnabled: Boolean;
    begin
        LibraryERM.CreateGenJournalTemplate(JournalTemplate);
        LibraryERM.CreateGenJournalBatch(JournalBatch, JournalTemplate.Name);
        JournalBatch.Validate("No. Series", LibraryBanking.CreatePostingNoSeries());
        JournalBatch.Modify(true);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalTemplate.Name, JournalBatch.Name,
            DocumentType, JournalLine."Account Type"::Customer, CustomerNo, Amount);
        JournalLine.Validate("Currency Code", CurrencyCode);
        JournalLine.Validate("Posting Date", PostingDate);
        JournalLine.Validate("Bal. Account Type", JournalLine."Bal. Account Type"::"G/L Account");
        JournalLine.Validate("Bal. Account No.", LibraryERM.CreateGLAccountNo());
        JournalLine.Modify(true);
        DocumentNo := JournalLine."Document No.";
        PostingAfterWorkDateNotificationEnabled :=
            InstructionMgt.IsMyNotificationEnabled(InstructionMgt.GetPostingAfterWorkingDateNotificationId());
        if PostingAfterWorkDateNotificationEnabled then
            MyNotifications.Disable(InstructionMgt.GetPostingAfterWorkingDateNotificationId());
        LibraryERM.PostGeneralJnlLine(JournalLine);
        if PostingAfterWorkDateNotificationEnabled then
            MyNotifications.SetStatus(InstructionMgt.GetPostingAfterWorkingDateNotificationId(), true);
        CustomerLedgerEntry.SetRange("Customer No.", CustomerNo);
        CustomerLedgerEntry.SetRange("Document Type", DocumentType);
        CustomerLedgerEntry.SetRange("Document No.", DocumentNo);
        Assert.AreEqual(1, CustomerLedgerEntry.Count(), 'Real posting must create exactly one original customer entry.');
        CustomerLedgerEntry.FindFirst();
        VerifyPostedDiscountEntry(CustomerLedgerEntry, CurrencyCode, Amount, PostingDate);
        CustomerLedgerEntry.CalcFields(Amount, "Remaining Amount");
    end;

    local procedure PostDiscountPayment(var PaymentEntry: Record "Cust. Ledger Entry"; InvoiceEntry: Record "Cust. Ledger Entry"; InvoiceMultiple: Decimal; PostingDate: Date)
    begin
        PostDiscountCustomerEntry(
            PaymentEntry, InvoiceEntry."Customer No.", InvoiceEntry."Currency Code",
            PaymentEntry."Document Type"::Payment, -InvoiceEntry.Amount * InvoiceMultiple, PostingDate);
    end;

    local procedure VerifyPostedDiscountEntry(CustomerLedgerEntry: Record "Cust. Ledger Entry"; CurrencyCode: Code[10]; ExpectedAmount: Decimal; PostingDate: Date)
    begin
        CustomerLedgerEntry.CalcFields(Amount, "Remaining Amount");
        Assert.AreNotEqual('', CurrencyCode, 'The original posted-ledger cases must exercise FCY, not the existing LCY fixture.');
        Assert.AreEqual(CurrencyCode, CustomerLedgerEntry."Currency Code", 'Posting must preserve the original FCY.');
        Assert.AreEqual(ExpectedAmount, CustomerLedgerEntry.Amount, 'Posting must preserve the original journal amount.');
        Assert.AreEqual(ExpectedAmount, CustomerLedgerEntry."Remaining Amount", 'Invoice and payment must remain unapplied after their separate postings.');
        Assert.AreEqual(PostingDate, CustomerLedgerEntry."Posting Date", 'Posting must preserve the original discount/tolerance boundary date.');
        Assert.IsTrue(CustomerLedgerEntry.Open, 'Application must start from a genuinely open posted entry.');
    end;

    local procedure VerifyPostedDiscountFixture(InvoiceEntry: Record "Cust. Ledger Entry"; DisregardDiscount: Boolean)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
    begin
        GeneralLedgerSetup.Get();
        Assert.AreEqual(InvoiceEntry."Currency Code", GeneralLedgerSetup."Additional Reporting Currency", 'The original additional-reporting currency precondition must be retained.');
        Assert.AreEqual(DisregardDiscount, InvoiceEntry."Disreg. Full Payment Discount", 'Actual posting must copy the selected replacement payment-terms flag.');
        Assert.AreEqual(20, InvoiceEntry."Original Pmt. Disc. Possible", 'The original scenario must start from a nonzero posted discount.');
        Assert.AreEqual(20, InvoiceEntry."Remaining Pmt. Disc. Possible", 'The discount must remain available before the separately posted application.');
        Assert.AreEqual(WorkDate() + 5, InvoiceEntry."Pmt. Discount Date", 'The original discount boundary must be nonzero and later than the invoice.');
        Assert.AreEqual(WorkDate() + 10, InvoiceEntry."Pmt. Disc. Tolerance Date", 'The within-grace payment must be inside the actual posted tolerance date.');
        Assert.IsTrue(InvoiceEntry."Due Date" > InvoiceEntry."Pmt. Disc. Tolerance Date", 'The original due-date case must be strictly after tolerance.');
    end;

    local procedure PreparePostedDiscountApplication(var PaymentEntry: Record "Cust. Ledger Entry"; InvoiceEntry: Record "Cust. Ledger Entry")
    begin
        PaymentEntry.Get(PaymentEntry."Entry No.");
        PaymentEntry.CalcFields(Amount, "Remaining Amount");
        LibraryERM.SetApplyCustomerEntry(PaymentEntry, PaymentEntry."Remaining Amount");
        AddPostedDiscountApplication(InvoiceEntry);
    end;

    local procedure AddPostedDiscountApplication(InvoiceEntry: Record "Cust. Ledger Entry")
    begin
        InvoiceEntry.Get(InvoiceEntry."Entry No.");
        InvoiceEntry.SetRecFilter();
        InvoiceEntry.CalcFields("Remaining Amount");
        InvoiceEntry.Validate("Amount to Apply", InvoiceEntry."Remaining Amount");
        InvoiceEntry.Modify(true);
        LibraryERM.SetAppliestoIdCustomer(InvoiceEntry);
    end;

    local procedure VerifyPostedDiscountApplication(InvoiceEntry: Record "Cust. Ledger Entry"; PaymentEntry: Record "Cust. Ledger Entry"; PaymentRemainsOpen: Boolean)
    begin
        VerifyClosedDiscountInvoice(InvoiceEntry);
        VerifyAppliedDiscountPayment(PaymentEntry, -InvoiceEntry.Amount, PaymentRemainsOpen);
    end;

    local procedure VerifyClosedDiscountInvoice(OriginalInvoice: Record "Cust. Ledger Entry")
    var
        InvoiceEntry: Record "Cust. Ledger Entry";
    begin
        InvoiceEntry.Get(OriginalInvoice."Entry No.");
        InvoiceEntry.CalcFields("Remaining Amount");
        Assert.AreEqual(OriginalInvoice."Currency Code", InvoiceEntry."Currency Code", 'Application must preserve the original invoice currency.');
        Assert.AreEqual(OriginalInvoice."Original Pmt. Disc. Possible", InvoiceEntry."Original Pmt. Disc. Possible", 'Application must retain the original nonzero discount history.');
        Assert.AreNotEqual(0, InvoiceEntry."Original Pmt. Disc. Possible", 'The old nonzero original-discount assertion must not become vacuous.');
        Assert.IsFalse(InvoiceEntry.Open, 'The original FCY application must close the invoice.');
        Assert.AreEqual(0, InvoiceEntry."Remaining Amount", 'The closed invoice must not retain an unpaid balance.');
    end;

    local procedure VerifyAppliedDiscountPayment(OriginalPayment: Record "Cust. Ledger Entry"; OriginalAppliedAmount: Decimal; PaymentRemainsOpen: Boolean)
    var
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        PaymentEntry.Get(OriginalPayment."Entry No.");
        PaymentEntry.CalcFields(Amount, "Remaining Amount");
        Assert.AreEqual(OriginalPayment."Currency Code", PaymentEntry."Currency Code", 'Application must preserve the original payment currency.');
        Assert.AreEqual(0, PaymentEntry."Remaining Pmt. Disc. Possible", 'The applied payment must not retain a possible discount.');
        Assert.AreEqual(PaymentRemainsOpen, PaymentEntry.Open, 'The payment open state must match the original policy/date scenario.');
        Assert.AreEqual(PaymentEntry.Amount - OriginalAppliedAmount, PaymentEntry."Remaining Amount", 'Preserve the original posted-ledger amount relationship, including discount entries.');
        Assert.AreNotEqual(PaymentEntry.Amount, PaymentEntry."Remaining Amount", 'The separately posted payment must actually have been applied.');
        if PaymentRemainsOpen then
            Assert.AreNotEqual(0, PaymentEntry."Remaining Amount", 'The original residual payment must remain nonzero.')
        else
            Assert.AreEqual(0, PaymentEntry."Remaining Amount", 'The original closed payment must have no residual balance.');
    end;

    local procedure VerifyUnappliedDiscountEntry(OriginalEntry: Record "Cust. Ledger Entry")
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustomerLedgerEntry.Get(OriginalEntry."Entry No.");
        CustomerLedgerEntry.CalcFields(Amount, "Remaining Amount");
        Assert.IsTrue(CustomerLedgerEntry.Open, 'Rejected multi-invoice application must not close a source entry.');
        Assert.AreEqual(OriginalEntry.Amount, CustomerLedgerEntry.Amount, 'Rejected application must not change the original posted amount.');
        Assert.AreEqual(OriginalEntry.Amount, CustomerLedgerEntry."Remaining Amount", 'Rejected application must not apply any original balance.');
        Assert.AreEqual(OriginalEntry."Original Pmt. Disc. Possible", CustomerLedgerEntry."Original Pmt. Disc. Possible", 'Rejected application must preserve the original discount.');
    end;

    local procedure CreateImportInvoiceWithoutBank(var CustomerLedgerEntry: Record "Cust. Ledger Entry")
    var
        Customer: Record Customer;
        GLAccount: Record "G/L Account";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        InvoiceNo: Code[20];
    begin
        LibrarySetupStorage.SaveSalesSetup();
        LibraryBanking.SetInvoiceReferenceSetup();
        GLAccount.Get(LibraryERM.CreateGLAccountWithSalesSetup());
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Currency Code", '');
        Customer.Validate("Payment Terms Code", '');
        Customer.Validate("Payment Method Code", '');
        Customer.Validate("Gen. Bus. Posting Group", GLAccount."Gen. Bus. Posting Group");
        Customer.Validate("VAT Bus. Posting Group", GLAccount."VAT Bus. Posting Group");
        Customer.Modify(true);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");
        SalesHeader.SetHideValidationDialog(true);
        SalesHeader.Validate("Payment Discount %", 0);
        SalesHeader.Modify(true);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::"G/L Account", GLAccount."No.", 1);
        SalesLine.Validate("Unit Price", 2000);
        SalesLine.Validate("Line Discount %", 0);
        SalesLine.Modify(true);
        InvoiceNo := LibrarySales.PostSalesDocument(SalesHeader, true, true);
        LibraryERM.FindCustomerLedgerEntry(CustomerLedgerEntry, CustomerLedgerEntry."Document Type"::Invoice, InvoiceNo);
        Assert.AreNotEqual('', CustomerLedgerEntry."Payment Reference No.", 'The posted invoice must have a replacement payment reference.');
        Assert.IsFalse(
            (CustomerLedgerEntry."Bal. Account Type" = CustomerLedgerEntry."Bal. Account Type"::"Bank Account") and
            (CustomerLedgerEntry."Bal. Account No." <> ''), 'The invoice must not bypass batch-bank fallback.');
    end;

    local procedure CreateImportSetup(var BankAccount: Record "Bank Account"; var JournalBatch: Record "Gen. Journal Batch")
    var
        ReferenceFileSetup: Record "Reference File Setup FI";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount."Bank Account No." := '2229018-7205';
        BankAccount.Modify(true);
        ReferenceFileSetup."No." := BankAccount."No.";
        ReferenceFileSetup.Insert(true);
        CreateJournalBatch(JournalBatch, BankAccount."No.", true);
    end;

    local procedure CreateReferenceFile(ReferenceNo: Code[20]): Text
    begin
        exit(CreateReferenceFileValues(ReferenceNo, '22290100087205', 2000, '08232588NGP40738'));
    end;

    local procedure CreateUnresolvedBankReferenceFile(ReferenceNo: Code[20]; Amount: Decimal; FilingCode: Text[16]): Text
    var
        ImportPayment: Report "Import Ref. Payment FI";
    begin
        Assert.AreEqual('', ImportPayment.SelectBankAccount('00000001455678'), 'The legacy file account must not resolve to an existing bank.');
        exit(CreateReferenceFileValues(ReferenceNo, '00000001455678', Amount, FilingCode));
    end;

    local procedure CreateReferenceFileValues(ReferenceNo: Code[20]; BankAccountNo: Text[14]; Amount: Decimal; FilingCode: Text[16]): Text
    var
        PaymentFile: File;
        FileName: Text;
        AmountInCents: Text;
    begin
        // Same fixed-width layout as legacy import sample 4; use the current posting date.
        AmountInCents := Format(Round(Amount * 100, 1), 0, '<Integer>');
        FileName := FileManagement.ServerTempFileName('txt');
        PaymentFile.TextMode := true;
        PaymentFile.Create(FileName);
        PaymentFile.Write('006082323592 08948590810654467340000000000000000000000000000000000000000000000000000000000');
        PaymentFile.Write(
            '3' + BankAccountNo +
            Format(WorkDate(), 0, '<Year,2><Month,2><Day,2>') +
            Format(WorkDate(), 0, '<Year,2><Month,2><Day,2>') +
            FilingCode +
            PadStr('', 20 - StrLen(ReferenceNo), '0') + ReferenceNo +
            'TESTIAS1    1J' + PadStr('', 10 - StrLen(AmountInCents), '0') + AmountInCents + 'A0');
        PaymentFile.Close();
        exit(FileName);
    end;

    local procedure RunImport(FileName: Text; BankAccountNo: Code[20]; JournalBatch: Record "Gen. Journal Batch")
    var
        ImportPayment: Report "Import Ref. Payment FI";
    begin
        LibraryVariableStorage.Enqueue(BankAccountNo);
        ImportPayment.InitializeRequest(FileName);
        ImportPayment.SetLedgerNames(JournalBatch.Name, JournalBatch."Journal Template Name");
        ImportPayment.UseRequestPage(true);
        ImportPayment.RunModal();
    end;

    local procedure VerifyImportedPayment(BankAccount: Record "Bank Account"; CustomerLedgerEntry: Record "Cust. Ledger Entry"; ExpectedMatched: Boolean; ExpectedReference: Code[20])
    var
        ImportedPayment: Record "Ref. Payment - Imported FI";
    begin
        Assert.AreEqual(2, ImportedPayment.Count(), 'The file must create a header and one payment.');
        ImportedPayment.SetRange("Record ID", 3);
        Assert.AreEqual(1, ImportedPayment.Count(), 'Exactly one transaction must be imported.');
        ImportedPayment.FindFirst();
        Assert.AreEqual(ExpectedReference, ImportedPayment."Reference No.", 'Leading reference zeros must be removed.');
        Assert.AreEqual('22290100087205', ImportedPayment."Account No.", 'The bank account must survive parsing.');
        Assert.AreEqual(BankAccount."No.", ImportedPayment."Bank Account Code", 'The payment must resolve to the configured bank.');
        Assert.AreEqual(WorkDate(), ImportedPayment."Banks Posting Date", 'The posting date must survive parsing.');
        Assert.AreEqual(WorkDate(), ImportedPayment."Banks Payment Date", 'The payment date must survive parsing.');
        Assert.AreEqual('08232588NGP40738', ImportedPayment."Filing Code", 'The filing identity must survive parsing.');
        Assert.AreEqual('TESTIAS1', DelChr(ImportedPayment."Payers Name", '>', ' '), 'The payer must survive parsing.');
        Assert.AreEqual(2000, ImportedPayment.Amount, 'The amount must be converted from cents.');
        Assert.AreEqual(ExpectedMatched, ImportedPayment.Matched, 'Unexpected match state.');
        Assert.IsFalse(ImportedPayment."Posted to G/L", 'Import must not post the receipt.');
        if ExpectedMatched then begin
            Assert.AreEqual(CustomerLedgerEntry."Entry No.", ImportedPayment."Entry No.", 'The payment must match the invoice entry.');
            Assert.AreEqual(CustomerLedgerEntry."Document No.", ImportedPayment."Document No.", 'The payment must match the invoice document.');
            Assert.AreEqual(CustomerLedgerEntry."Customer No.", ImportedPayment."Customer No.", 'The payment must match the customer.');
        end else begin
            Assert.AreEqual(0, ImportedPayment."Entry No.", 'An unmatched reference must not link to an invoice.');
            Assert.AreEqual('', ImportedPayment."Customer No.", 'An unmatched reference must not link to a customer.');
        end;
    end;

    local procedure VerifyReceipt(JournalBatch: Record "Gen. Journal Batch"; CustomerLedgerEntry: Record "Cust. Ledger Entry"; BankAccountNo: Code[20])
    begin
        VerifyReceiptValues(JournalBatch, CustomerLedgerEntry, BankAccountNo, 2000, '08232588NGP40738');
    end;

    local procedure VerifyReceiptValues(JournalBatch: Record "Gen. Journal Batch"; CustomerLedgerEntry: Record "Cust. Ledger Entry"; BankAccountNo: Code[20]; Amount: Decimal; FilingCode: Text[16])
    var
        JournalLine: Record "Gen. Journal Line";
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.AreEqual(1, JournalLine.Count(), 'Reimport must not duplicate the receipt journal.');
        JournalLine.FindFirst();
        Assert.AreEqual(-Amount, JournalLine.Amount, 'The receipt must reverse the imported amount sign.');
        Assert.AreEqual(JournalLine."Account Type"::Customer, JournalLine."Account Type", 'The receipt must use a customer account.');
        Assert.AreEqual(CustomerLedgerEntry."Customer No.", JournalLine."Account No.", 'Unexpected receipt customer.');
        Assert.AreEqual(JournalLine."Document Type"::Payment, JournalLine."Document Type", 'The receipt must be a payment.');
        Assert.AreEqual(JournalLine."Applies-to Doc. Type"::Invoice, JournalLine."Applies-to Doc. Type", 'The receipt must apply to an invoice.');
        Assert.AreEqual(CustomerLedgerEntry."Document No.", JournalLine."Applies-to Doc. No.", 'Unexpected receipt application.');
        Assert.AreEqual(CustomerLedgerEntry."Payment Reference No.", JournalLine."Payment Reference No.", 'The receipt must retain its reference.');
        Assert.AreEqual(FilingCode, JournalLine.Comment, 'The receipt must retain its filing identity for deduplication.');
        Assert.AreEqual(JournalLine."Bal. Account Type"::"Bank Account", JournalLine."Bal. Account Type", 'The receipt must balance to a bank.');
        Assert.AreEqual(BankAccountNo, JournalLine."Bal. Account No.", 'Unexpected receipt bank.');
        Assert.AreEqual(WorkDate(), JournalLine."Posting Date", 'Unexpected receipt date.');
        Assert.AreEqual(JournalBatch."Posting No. Series", JournalLine."Posting No. Series", 'The receipt must use its batch posting series.');
    end;

    local procedure VerifyUnresolvedImportedBank(CustomerLedgerEntry: Record "Cust. Ledger Entry"; FilingCode: Text[16]; Amount: Decimal)
    var
        ImportedPayment: Record "Ref. Payment - Imported FI";
    begin
        ImportedPayment.SetRange("Record ID", 3);
        ImportedPayment.SetRange("Filing Code", FilingCode);
        Assert.AreEqual(1, ImportedPayment.Count(), 'The file must retain exactly one matching payment.');
        ImportedPayment.FindFirst();
        ImportedPayment.TestField("Reference No.", CustomerLedgerEntry."Payment Reference No.");
        Assert.AreEqual('', ImportedPayment."Bank Account Code", 'No file bank may bypass the batch fallback.');
        Assert.AreEqual('00000001455678', ImportedPayment."Account No.", 'The unresolved file account must be preserved.');
        Assert.AreEqual(Amount, ImportedPayment.Amount, 'The imported amount must retain its cents.');
        Assert.IsTrue(ImportedPayment.Matched, 'The payment must still match its invoice.');
        Assert.AreEqual(CustomerLedgerEntry."Entry No.", ImportedPayment."Entry No.", 'The import must retain the invoice entry.');
        Assert.AreEqual(CustomerLedgerEntry."Customer No.", ImportedPayment."Customer No.", 'The import must retain the customer.');
        Assert.IsFalse(ImportedPayment."Posted to G/L", 'The new import must not post its own receipt.');
    end;

    local procedure CreatePartialImportedPayment(var ImportedPayment: Record "Ref. Payment - Imported FI"; CustomerLedgerEntry: Record "Cust. Ledger Entry"; FilingCode: Text[16])
    begin
        ImportedPayment.Init();
        ImportedPayment."No." := LibraryUtility.GetNewRecNo(ImportedPayment, ImportedPayment.FieldNo("No."));
        ImportedPayment."Record ID" := 3;
        ImportedPayment.Validate("Customer No.", CustomerLedgerEntry."Customer No.");
        ImportedPayment.Validate("Entry No.", CustomerLedgerEntry."Entry No.");
        ImportedPayment."Account No." := CopyStr(CustomerLedgerEntry."Bal. Account No.", 1, MaxStrLen(ImportedPayment."Account No."));
        ImportedPayment."Reference No." := CustomerLedgerEntry."Payment Reference No.";
        ImportedPayment."Filing Code" := FilingCode;
        ImportedPayment."Banks Posting Date" := WorkDate();
        ImportedPayment.Amount := 1000;
        ImportedPayment.Matched := true;
        ImportedPayment.Insert(true);
    end;

    local procedure VerifyPartialImportedReceipts(JournalBatch: Record "Gen. Journal Batch"; CustomerLedgerEntry: Record "Cust. Ledger Entry"; FirstPayment: Record "Ref. Payment - Imported FI"; SecondPayment: Record "Ref. Payment - Imported FI")
    var
        JournalLine: Record "Gen. Journal Line";
        FoundFirst: Boolean;
        FoundSecond: Boolean;
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.AreEqual(2, JournalLine.Count(), 'Both partial payments must create separate receipt lines.');
        JournalLine.SetRange("Applies-to Doc. Type", JournalLine."Applies-to Doc. Type"::Invoice);
        JournalLine.SetRange("Applies-to Doc. No.", CustomerLedgerEntry."Document No.");
        JournalLine.SetRange("Payment Reference No.", CustomerLedgerEntry."Payment Reference No.");
        JournalLine.SetRange("Account Type", JournalLine."Account Type"::Customer);
        JournalLine.SetRange("Account No.", CustomerLedgerEntry."Customer No.");
        Assert.AreEqual(2, JournalLine.Count(), 'Both receipts must apply to the same customer invoice and reference.');
        JournalLine.CalcSums(Amount);
        Assert.AreEqual(-(FirstPayment.Amount + SecondPayment.Amount), JournalLine.Amount, 'Both partial amounts must be preserved.');
        if JournalLine.FindSet() then
            repeat
                JournalLine.TestField("Document Type", JournalLine."Document Type"::Payment);
                if JournalLine.Comment = FirstPayment."Filing Code" then begin
                    Assert.IsFalse(FoundFirst, 'The first filing identity must be unique.');
                    FoundFirst := true;
                    Assert.AreEqual(-FirstPayment.Amount, JournalLine.Amount, 'The first partial payment must keep its own amount.');
                end else begin
                    JournalLine.TestField(Comment, SecondPayment."Filing Code");
                    Assert.IsFalse(FoundSecond, 'The second filing identity must be unique.');
                    FoundSecond := true;
                    Assert.AreEqual(-SecondPayment.Amount, JournalLine.Amount, 'The second partial payment must keep its own amount.');
                end;
            until JournalLine.Next() = 0;
        Assert.IsTrue(FoundFirst, 'The first filing identity must be unique.');
        Assert.IsTrue(FoundSecond, 'The second filing identity must be unique.');
    end;

    local procedure PrepareImportedReceiptForPosting(var JournalLine: Record "Gen. Journal Line"; JournalBatch: Record "Gen. Journal Batch")
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        JournalLine.FindFirst();
        JournalLine.Validate(Amount, -10);
        JournalLine.Modify(true);
    end;

    local procedure VerifyFirstImportedReceiptPosted(JournalBatch: Record "Gen. Journal Batch"; CustomerLedgerEntry: Record "Cust. Ledger Entry"; PaymentDocumentNo: Code[20])
    var
        JournalLine: Record "Gen. Journal Line";
        PaymentEntry: Record "Cust. Ledger Entry";
        ImportedPayment: Record "Ref. Payment - Imported FI";
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.IsTrue(JournalLine.IsEmpty(), 'The first receipt must have left the journal through real posting.');
        PaymentEntry.SetRange("Customer No.", CustomerLedgerEntry."Customer No.");
        LibraryERM.FindCustomerLedgerEntry(PaymentEntry, PaymentEntry."Document Type"::Payment, PaymentDocumentNo);
        PaymentEntry.CalcFields(Amount);
        Assert.AreEqual(-10, PaymentEntry.Amount, 'The first receipt must post the original legacy partial amount.');
        CustomerLedgerEntry.Get(CustomerLedgerEntry."Entry No.");
        Assert.IsTrue(CustomerLedgerEntry.Open, 'The invoice must stay open for the second file.');
        ImportedPayment.SetRange("Filing Code", '08232588NGP40738');
        Assert.AreEqual(1, ImportedPayment.Count(), 'The first imported payment must remain in history.');
        ImportedPayment.FindFirst();
        ImportedPayment.TestField("Reference No.", CustomerLedgerEntry."Payment Reference No.");
        Assert.IsTrue(ImportedPayment."Posted to G/L", 'Real receipt posting must mark the first import posted.');
    end;

    local procedure VerifyNoReceipt(JournalBatch: Record "Gen. Journal Batch"; ExpectedJournalCount: Integer)
    var
        JournalLine: Record "Gen. Journal Line";
    begin
        Assert.AreEqual(ExpectedJournalCount, JournalLine.Count(), 'An unmatched reference must not add journals in another batch.');
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.IsTrue(JournalLine.IsEmpty(), 'An unmatched reference must not create a receipt.');
    end;

    local procedure ConfigureDomesticExportCompanyName()
    var
        CompanyInformation: Record "Company Information";
    begin
        CompanyInformation.Get();
        CompanyInformation.Validate(Name, 'FI BANKING EXPORT COMPANY');
        CompanyInformation.Modify(true);
    end;

    local procedure CreateExportSetup(var BankAccount: Record "Bank Account"; var Vendor: Record Vendor; var VendorBankAccount: Record "Vendor Bank Account"; AllowCombination: Boolean)
    var
        ReferenceFileSetup: Record "Reference File Setup FI";
        PurchasesSetup: Record "Purchases & Payables Setup";
    begin
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount."Country/Region Code" := '';
        BankAccount."Bank Account No." := '2229018-7205';
        BankAccount.Modify(true);
        ReferenceFileSetup."No." := BankAccount."No.";
        ReferenceFileSetup."Allow Comb. Domestic Pmts." := AllowCombination;
        ReferenceFileSetup.Insert(true);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Name := 'Financial flow regression vendor with long name';
        Vendor.Modify(true);
        LibraryPurchase.CreateVendorBankAccount(VendorBankAccount, Vendor."No.");
        VendorBankAccount."Country/Region Code" := '';
        VendorBankAccount."Bank Account No." := '2229018-7206';
        VendorBankAccount.Modify(true);
        PurchasesSetup.Get();
        PurchasesSetup."Payment Batch Nos." := LibraryERM.CreateNoSeriesCode();
        PurchasesSetup.Modify(true);
    end;

    local procedure CreateForeignExportSetup(var BankAccount: Record "Bank Account"; var Vendor: Record Vendor; var VendorBankAccount: Record "Vendor Bank Account"; AllowForeignCombination: Boolean)
    var
        CompanyInformation: Record "Company Information";
        ReferenceFileSetup: Record "Reference File Setup FI";
        CountryCode: Code[2];
    begin
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        CompanyInformation.Get();
        CompanyInformation."Business Identity Code" := '1234567-1';
        CompanyInformation.Modify(true);
        CountryCode := 'GB';
        if CompanyInformation."Country/Region Code" = CountryCode then
            CountryCode := 'DE';
        EnsureForeignCountry(CountryCode);
        Vendor.Validate("Country/Region Code", CountryCode);
        Vendor.Modify(true);
        VendorBankAccount.Validate("Country/Region Code", CountryCode);
        VendorBankAccount."SEPA Payment Enabled" := false;
        if CountryCode = 'GB' then
            VendorBankAccount.Validate(IBAN, 'GB82WEST12345698765432')
        else
            VendorBankAccount.Validate(IBAN, 'DE89370400440532013000');
        VendorBankAccount.Modify(true);

        EnsureForeignPaymentType('A', 0);
        EnsureForeignPaymentType('B', 1);
        ReferenceFileSetup.Get(BankAccount."No.");
        ReferenceFileSetup.Validate("Default Payment Method", 'A');
        ReferenceFileSetup.Validate("Default Service Fee Code", 'B');
        ReferenceFileSetup."Allow Comb. Foreign Pmts." := AllowForeignCombination;
        // The real transaction-level option avoids the batch-date modal dialog; no page is intercepted.
        ReferenceFileSetup."Due Date Handling" := ReferenceFileSetup."Due Date Handling"::Transaction;
        ReferenceFileSetup."Exchange Rate Contract No." := 'FX-CONTRACT';
        ReferenceFileSetup.Modify(true);
    end;

    local procedure EnsureForeignCountry(CountryCode: Code[2])
    var
        CountryRegion: Record "Country/Region";
    begin
        // LUM uses the actual country key in a two-character slot, not the table's ISO-code field.
        if CountryRegion.Get(CountryCode) then
            exit;
        CountryRegion.Init();
        CountryRegion.Code := CountryCode;
        CountryRegion.Name := 'Foreign payment test country';
        CountryRegion.Insert(true);
    end;

    local procedure EnsureForeignPaymentType(PaymentCode: Code[1]; CodeType: Option "Payment Method","Service Fee")
    var
        ForeignPaymentType: Record "Foreign Payment Types FI";
    begin
        if ForeignPaymentType.Get(PaymentCode, CodeType) then
            exit;
        ForeignPaymentType.Init();
        ForeignPaymentType.Code := PaymentCode;
        ForeignPaymentType."Code Type" := CodeType;
        ForeignPaymentType.Insert(true);
    end;

    local procedure CreateExportPayment(var ExportedPayment: Record "Ref. Payment - Exported FI"; BankAccount: Record "Bank Account"; VendorBankAccount: Record "Vendor Bank Account")
    begin
        ExportedPayment.Init();
        ExportedPayment."No." := ExportedPayment.GetLastLineNo() + 1;
        ExportedPayment.Validate("Vendor No.", VendorBankAccount."Vendor No.");
        ExportedPayment.Validate("Payment Account", BankAccount."No.");
        ExportedPayment.Validate("Vendor Account", VendorBankAccount.Code);
        ExportedPayment.Validate("Payment Date", WorkDate());
        ExportedPayment."Document Type" := ExportedPayment."Document Type"::Invoice;
        ExportedPayment.Validate(Amount, 1000);
        ExportedPayment.Validate("Message Type", ExportedPayment."Message Type"::Message);
        ExportedPayment."Invoice Message" := 'Invoice settlement';
        ExportedPayment.Insert(true);
    end;

    local procedure CreateSuggestedExportPayment(var Payment: Record "Ref. Payment - Exported FI"; BankAccount: Record "Bank Account"; var Vendor: Record Vendor; VendorBankAccount: Record "Vendor Bank Account")
    var
        PurchaseHeader: Record "Purchase Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        SuggestPayments: Report "Suggest Bank Payments FI";
        PostedInvoiceNo: Code[20];
    begin
        Vendor.Validate("Currency Code", '');
        Vendor.Validate("Preferred Bank Account Code", VendorBankAccount.Code);
        Vendor.Modify(true);
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, Vendor."No.");
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Currency Code", '');
        PurchaseHeader.Validate("Payment Discount %", 0);
        PurchaseHeader.Validate("Due Date", WorkDate());
        PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::Message);
        PurchaseHeader.Validate("Payment Message", Vendor.Name);
        PurchaseHeader.Modify(true);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        Vendor.SetRecFilter();
        SuggestPayments.SetTableView(Vendor);
        SuggestPayments.InitializeRequest(CalcDate('<1M>', WorkDate()), false, 0);
        SuggestPayments.UseRequestPage(false);
        SuggestPayments.RunModal();
        Payment.SetRange("Vendor No.", Vendor."No.");
        Assert.AreEqual(1, Payment.Count(), 'The posted invoice must produce exactly one suggested payment.');
        Payment.FindFirst();
        VendorLedgerEntry.Get(Payment."Entry No.");
        Assert.AreEqual(PostedInvoiceNo, VendorLedgerEntry."Document No.", 'The suggested payment must select the posted invoice.');
        Payment.Validate("Payment Account", BankAccount."No.");
        Payment.Modify(true);
    end;

    local procedure CreateSuggestionSetup(var BankAccount: Record "Bank Account"; var Vendor: Record Vendor; CurrencyCode: Code[10])
    var
        CompanyInformation: Record "Company Information";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        CompanyInformation.Get();
        CompanyInformation.Validate("Country/Region Code", 'FI');
        CompanyInformation.Modify(true);
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Validate("Currency Code", CurrencyCode);
        Vendor.Validate("Payment Terms Code", '');
        Vendor.Validate("Payment Method Code", '');
        Vendor.Validate("Application Method", Vendor."Application Method"::Manual);
        Vendor.Validate("Preferred Bank Account Code", VendorBankAccount.Code);
        Vendor.Modify(true);
    end;

    local procedure PostSuggestionPurchaseInvoice(var VendorLedgerEntry: Record "Vendor Ledger Entry"; Vendor: Record Vendor; ReferenceMessage: Boolean)
    var
        PurchaseHeader: Record "Purchase Header";
        PostedInvoiceNo: Code[20];
    begin
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, Vendor."No.");
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Currency Code", Vendor."Currency Code");
        PurchaseHeader.Validate("Payment Discount %", 0);
        PurchaseHeader.Validate("Due Date", WorkDate());
        if ReferenceMessage then
            PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::"Reference No.")
        else
            PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::Message);
        PurchaseHeader.Validate("Payment Message", '268745');
        PurchaseHeader.Modify(true);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        FindSuggestionLedgerEntry(VendorLedgerEntry, Vendor."No.", PostedInvoiceNo, VendorLedgerEntry."Document Type"::Invoice);
        Assert.AreEqual(WorkDate(), VendorLedgerEntry."Planned Payment Date", 'Posting must carry the invoice due date into the replacement planned date.');
        Assert.AreEqual(0, VendorLedgerEntry."Original Pmt. Disc. Possible", 'The ordinary suggestion fixture must not introduce a payment discount.');
    end;

    local procedure SetSuggestionDocumentMessages(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Payment Discount %", 0);
        PurchaseHeader.Validate("Due Date", WorkDate());
        PurchaseHeader.Validate("Bank Message Type", PurchaseHeader."Bank Message Type"::Message);
        PurchaseHeader.Validate("Payment Message", CopyStr(LibraryUtility.GenerateRandomText(6), 1, 6));
        PurchaseHeader.Validate("Payment Message 2", CopyStr(LibraryUtility.GenerateRandomText(6), 1, 6));
        PurchaseHeader.Modify(true);
        Assert.AreNotEqual('', PurchaseHeader."Payment Message", 'The original first-message fixture must be nonempty.');
        Assert.AreNotEqual('', PurchaseHeader."Payment Message 2", 'The original continuation-message fixture must be nonempty.');
    end;

    local procedure PostSuggestionPurchasePrepayment(var PurchaseHeader: Record "Purchase Header"; var VendorLedgerEntry: Record "Vendor Ledger Entry"; Vendor: Record Vendor)
    var
        PurchasesSetup: Record "Purchases & Payables Setup";
        LineGLAccount: Record "G/L Account";
        Item: Record Item;
        PurchaseLine: Record "Purchase Line";
        PurchaseInvoiceHeader: Record "Purch. Inv. Header";
        PostedInvoiceNo: Code[20];
    begin
        PurchasesSetup.Get();
        PurchasesSetup."Posted Prepmt. Inv. Nos." := LibraryBanking.CreatePostingNoSeries();
        PurchasesSetup.Modify();
        LibraryPurchase.CreatePrepaymentVATSetup(LineGLAccount, Enum::"Tax Calculation Type"::"Normal VAT");
        Vendor.Validate("Gen. Bus. Posting Group", LineGLAccount."Gen. Bus. Posting Group");
        Vendor.Validate("VAT Bus. Posting Group", LineGLAccount."VAT Bus. Posting Group");
        Vendor.Modify(true);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Gen. Prod. Posting Group", LineGLAccount."Gen. Prod. Posting Group");
        Item.Validate("VAT Prod. Posting Group", LineGLAccount."VAT Prod. Posting Group");
        Item.Modify(true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        SetSuggestionDocumentMessages(PurchaseHeader);
        PurchaseHeader.Validate("Prepayment %", 50);
        PurchaseHeader.Validate("Prepayment Due Date", WorkDate());
        PurchaseHeader.Validate("Prepayment No. Series", PurchasesSetup."Posted Prepmt. Inv. Nos.");
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 1000);
        PurchaseLine.Modify(true);
        PostedInvoiceNo := LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);
        PurchaseInvoiceHeader.Get(PostedInvoiceNo);
        Assert.IsTrue(PurchaseInvoiceHeader."Prepayment Invoice", 'The fixture must post a real purchase prepayment invoice.');
        FindSuggestionLedgerEntry(VendorLedgerEntry, Vendor."No.", PostedInvoiceNo, VendorLedgerEntry."Document Type"::Invoice);
    end;

    local procedure VerifySuggestionDocumentMessages(PurchaseHeader: Record "Purchase Header"; VendorLedgerEntry: Record "Vendor Ledger Entry"; BankAccountNo: Code[20])
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Assert.AreEqual(PurchaseHeader."Bank Message Type", VendorLedgerEntry."Bank Message Type", 'Posting must retain the source message type.');
        Assert.AreEqual(PurchaseHeader."Payment Message", VendorLedgerEntry."Payment Message", 'Posting must retain the first source message.');
        Assert.AreEqual(PurchaseHeader."Payment Message 2", VendorLedgerEntry."Payment Message 2", 'Posting must retain the source continuation.');
        Payment.SetRange("Entry No.", VendorLedgerEntry."Entry No.");
        Assert.AreEqual(1, Payment.Count(), 'Suggestion must select exactly the actual posted invoice.');
        Payment.FindFirst();
        Assert.AreEqual(VendorLedgerEntry."Vendor No.", Payment."Vendor No.", 'Suggestion must retain the posted vendor.');
        Assert.AreEqual(VendorLedgerEntry."Document No.", Payment."Document No.", 'Suggestion must retain the actual posted invoice number.');
        Assert.AreEqual(-VendorLedgerEntry."Remaining Amount", Payment.Amount, 'Suggestion must select the real unpaid invoice amount.');
        Assert.AreEqual(BankAccountNo, Payment."Payment Account", 'Suggestion must retain the selected bank.');
        Assert.AreEqual(PurchaseHeader."Bank Message Type", Payment."Message Type", 'Suggestion must retain the source message type.');
        Assert.AreEqual(PurchaseHeader."Payment Message", Payment."Invoice Message", 'Suggestion must retain the first source message.');
        Assert.AreEqual(PurchaseHeader."Payment Message 2", Payment."Invoice Message 2", 'Suggestion must retain the source continuation.');
        Assert.IsFalse(Payment.Transferred, 'Suggestion alone must not export the invoice.');
    end;

    local procedure MarkSuggestedPaymentSent(VendorLedgerEntry: Record "Vendor Ledger Entry"; PaymentDate: Date)
    var
        Payment: Record "Ref. Payment - Exported FI";
        BankAccount: Record "Bank Account";
    begin
        Payment.SetRange("Entry No.", VendorLedgerEntry."Entry No.");
        Assert.AreEqual(1, Payment.Count(), 'The real local report must select each posted invoice exactly once.');
        Payment.FindFirst();
        Assert.IsFalse(Payment.Transferred, 'The fixture must start with an unsent local suggestion.');
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.Validate("Country/Region Code", '');
        BankAccount.Modify(true);
        BankAccount.Rename(
            CopyStr(DelChr(LibraryUtility.GenerateGUID(), '=', '{}-'), 1, MaxStrLen(BankAccount."No.")));
        Payment.Validate("Payment Date", PaymentDate);
        Payment."Payment Account" := BankAccount."No.";
        Payment.Transferred := true;
        Payment.Modify(true);
    end;

    local procedure RunSentToBankSuggestion(JournalLine: Record "Gen. Journal Line"; Vendor: Record Vendor; BalancingAccountNo: Code[20])
    var
        Suggestion: Report "Suggest Vendor Payments";
    begin
        LibraryVariableStorage.Enqueue(BalancingAccountNo);
        Suggestion.SetGenJnlLine(JournalLine);
        Vendor.SetRecFilter();
        Suggestion.SetTableView(Vendor);
        Suggestion.InitializeRequest(
            WorkDate() + 3, false, 0, false, WorkDate() + 3, 'FI-LEGACY-1', false,
            "Gen. Journal Account Type"::"G/L Account", BalancingAccountNo, "Bank Payment Type"::" ");
        Suggestion.UseRequestPage(true);
        Suggestion.RunModal();
    end;

    local procedure VerifySentToBankInvoiceDates(JournalBatch: Record "Gen. Journal Batch"; FirstInvoiceEntry: Record "Vendor Ledger Entry"; SecondInvoiceEntry: Record "Vendor Ledger Entry")
    var
        JournalLine: Record "Gen. Journal Line";
    begin
        JournalLine.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        JournalLine.SetRange("Journal Batch Name", JournalBatch.Name);
        JournalLine.SetRange("Account Type", JournalLine."Account Type"::Vendor);
        JournalLine.SetRange("Account No.", FirstInvoiceEntry."Vendor No.");
        Assert.AreEqual(2, JournalLine.Count(), 'The standard report must create two nonsummarized vendor payments.');
        JournalLine.SetRange("Applies-to Doc. No.", FirstInvoiceEntry."Document No.");
        Assert.AreEqual(1, JournalLine.Count(), 'The first journal line must apply to the first actual invoice.');
        JournalLine.FindFirst();
        Assert.AreEqual(WorkDate() + 1, JournalLine."Posting Date", 'The first invoice must retain its own sent payment date.');
        JournalLine.SetRange("Applies-to Doc. No.", SecondInvoiceEntry."Document No.");
        Assert.AreEqual(1, JournalLine.Count(), 'The second journal line must apply to the second actual invoice.');
        JournalLine.FindFirst();
        Assert.AreEqual(WorkDate() + 2, JournalLine."Posting Date", 'The second invoice must retain its distinct sent payment date.');
    end;

    local procedure ConfigureSuggestionDiscounts(var Vendor: Record Vendor)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PaymentTerms: Record "Payment Terms";
    begin
        LibrarySetupStorage.SaveGeneralLedgerSetup();
        GeneralLedgerSetup.Get();
        GeneralLedgerSetup.Validate("Pmt. Disc. Tolerance Warning", true);
        Evaluate(GeneralLedgerSetup."Payment Discount Grace Period", '<5D>');
        GeneralLedgerSetup.Modify(true);
        LibraryERM.CreatePaymentTerms(PaymentTerms);
        PaymentTerms.Validate("Calc. Pmt. Disc. on Cr. Memos", true);
        PaymentTerms.Validate("Disreg. Full Payment Discount", true);
        Evaluate(PaymentTerms."Due Date Calculation", '<1M>');
        PaymentTerms.Validate("Due Date Calculation");
        Evaluate(PaymentTerms."Discount Date Calculation", '<5D>');
        PaymentTerms.Validate("Discount Date Calculation");
        PaymentTerms.Validate("Discount %", 10);
        PaymentTerms.Modify(true);
        Vendor.Validate("Payment Terms Code", PaymentTerms.Code);
        Vendor."Block Payment Tolerance" := false;
        Vendor.Modify(true);
    end;

    local procedure PostSuggestionJournal(var VendorLedgerEntry: Record "Vendor Ledger Entry"; BankAccount: Record "Bank Account"; Vendor: Record Vendor; DocumentType: Enum "Gen. Journal Document Type"; Amount: Decimal)
    var
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
        DocumentNo: Code[20];
    begin
        CreateJournalBatch(JournalBatch, BankAccount."No.", false);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalBatch."Journal Template Name", JournalBatch.Name,
            DocumentType, JournalLine."Account Type"::Vendor, Vendor."No.", Amount);
        JournalLine.Validate("Currency Code", Vendor."Currency Code");
        JournalLine.Validate("Bank Message Type", JournalLine."Bank Message Type"::"Reference No");
        JournalLine.Validate("Payment Message", '268745');
        JournalLine.Modify(true);
        DocumentNo := JournalLine."Document No.";
        LibraryERM.PostGeneralJnlLine(JournalLine);
        FindSuggestionLedgerEntry(VendorLedgerEntry, Vendor."No.", DocumentNo, DocumentType);
    end;

    local procedure FindSuggestionLedgerEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; VendorNo: Code[20]; DocumentNo: Code[20]; DocumentType: Enum "Gen. Journal Document Type")
    begin
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetRange("Document Type", DocumentType);
        VendorLedgerEntry.SetRange("Document No.", DocumentNo);
        Assert.AreEqual(1, VendorLedgerEntry.Count(), 'The real posting must create exactly one matching vendor entry.');
        VendorLedgerEntry.FindFirst();
        VendorLedgerEntry.CalcFields(Amount, "Remaining Amount", "Remaining Amt. (LCY)");
        Assert.IsTrue(VendorLedgerEntry.Open, 'Suggestion must start from a genuinely open posted invoice or credit memo.');
        Assert.AreNotEqual(0, VendorLedgerEntry."Remaining Amount", 'Suggestion must not rely on an empty posted invoice.');
    end;

    local procedure CreateSuggestionDiscountFixture(var BankAccount: Record "Bank Account"; var VendorLedgerEntry: Record "Vendor Ledger Entry"; ToleranceDate: Date)
    var
        Vendor: Record Vendor;
    begin
        CreateSuggestionSetup(BankAccount, Vendor, '');
        ConfigureSuggestionDiscounts(Vendor);
        PostSuggestionJournal(VendorLedgerEntry, BankAccount, Vendor, VendorLedgerEntry."Document Type"::Invoice, -1000);
        VendorLedgerEntry.Validate("Pmt. Disc. Tolerance Date", ToleranceDate);
        VendorLedgerEntry.Validate("Pmt. Discount Date", ToleranceDate - 1);
        VendorLedgerEntry.Modify(true);
        VerifySuggestionDiscountFixture(VendorLedgerEntry, -1000, -100);
    end;

    local procedure VerifySuggestionDiscountFixture(VendorLedgerEntry: Record "Vendor Ledger Entry"; ExpectedAmount: Decimal; ExpectedDiscount: Decimal)
    begin
        VendorLedgerEntry.CalcFields(Amount, "Remaining Amount");
        Assert.AreEqual(ExpectedAmount, VendorLedgerEntry.Amount, 'The fixture must preserve the original posted journal amount.');
        Assert.AreEqual(ExpectedAmount, VendorLedgerEntry."Remaining Amount", 'The invoice and credit memo must not be automatically applied.');
        Assert.AreEqual(ExpectedDiscount, VendorLedgerEntry."Original Pmt. Disc. Possible", 'The original nonzero ten-percent discount must survive posting.');
        Assert.AreEqual(ExpectedDiscount, VendorLedgerEntry."Remaining Pmt. Disc. Possible", 'The remaining discount must equal the original before suggestion.');
        Assert.AreEqual('', VendorLedgerEntry."Currency Code", 'The original discount-suggestion cases use LCY.');
    end;

    local procedure RunLegacyPaymentSuggestion(BankAccountNo: Code[20]; VendorFilter: Text; CurrencyFilter: Code[10]; LastPaymentDate: Date; FindDiscount: Boolean; FindDiscountTolerance: Boolean)
    var
        SuggestPayments: Report "Suggest Bank Payments FI";
    begin
        LibraryVariableStorage.Enqueue(FindDiscount);
        LibraryVariableStorage.Enqueue(FindDiscountTolerance);
        LibraryVariableStorage.Enqueue(BankAccountNo);
        LibraryVariableStorage.Enqueue(VendorFilter);
        LibraryVariableStorage.Enqueue(CurrencyFilter);
        SuggestPayments.InitializeRequest(LastPaymentDate, FindDiscount, 0);
        SuggestPayments.UseRequestPage(true);
        SuggestPayments.RunModal();
    end;

    local procedure VerifySuggestedPayment(VendorLedgerEntry: Record "Vendor Ledger Entry"; ExpectedAmount: Decimal; ExpectedBankAccountNo: Code[20]; ExpectedDueDate: Date)
    var
        ExportedPayment: Record "Ref. Payment - Exported FI";
    begin
        ExportedPayment.SetRange("Entry No.", VendorLedgerEntry."Entry No.");
        Assert.AreEqual(1, ExportedPayment.Count(), 'Exactly one suggestion must select the original posted entry.');
        ExportedPayment.FindFirst();
        Assert.AreEqual(VendorLedgerEntry."Vendor No.", ExportedPayment."Vendor No.", 'Suggestion must preserve the posted vendor.');
        Assert.AreEqual(VendorLedgerEntry."Document No.", ExportedPayment."Document No.", 'Suggestion must preserve the posted document.');
        Assert.AreEqual(VendorLedgerEntry."Currency Code", ExportedPayment."Currency Code", 'Suggestion must preserve the posted currency.');
        Assert.AreEqual(ExpectedAmount, ExportedPayment.Amount, 'Suggestion must preserve the original discount policy.');
        Assert.AreEqual(ExpectedBankAccountNo, ExportedPayment."Payment Account", 'Suggestion must preserve the selected bank or credit-memo blank bank.');
        Assert.AreEqual(ExpectedDueDate, ExportedPayment."Due Date", 'Suggestion must preserve the original due-date behavior.');
        Assert.IsFalse(ExportedPayment.Transferred, 'Suggestion must not transfer the payment.');
        if VendorLedgerEntry."Document Type" = VendorLedgerEntry."Document Type"::Invoice then begin
            Assert.AreEqual('268745', VendorLedgerEntry."Payment Message", 'Actual invoice posting must retain the nonempty source message.');
            Assert.AreEqual(VendorLedgerEntry."Bank Message Type", ExportedPayment."Message Type", 'Local suggestion must preserve the posted message type.');
            Assert.AreEqual(VendorLedgerEntry."Payment Message", ExportedPayment."Invoice Message", 'Local suggestion must preserve the posted first message.');
            Assert.AreEqual(VendorLedgerEntry."Payment Message 2", ExportedPayment."Invoice Message 2", 'Local suggestion must preserve the posted continuation.');
        end else
            Assert.AreEqual(VendorLedgerEntry."External Document No.", ExportedPayment."Invoice Message", 'Credit-memo suggestion must retain its external document message.');
    end;

    local procedure VerifyNoSuggestionForVendor(VendorNo: Code[20])
    var
        ExportedPayment: Record "Ref. Payment - Exported FI";
    begin
        ExportedPayment.SetRange("Vendor No.", VendorNo);
        Assert.IsTrue(ExportedPayment.IsEmpty(), 'The payment-blocked vendor must not have a suggestion.');
    end;

    local procedure CreateAlternateForeignVendorBank(var AlternateVendorBankAccount: Record "Vendor Bank Account"; VendorBankAccount: Record "Vendor Bank Account")
    begin
        LibraryPurchase.CreateVendorBankAccount(AlternateVendorBankAccount, VendorBankAccount."Vendor No.");
        AlternateVendorBankAccount."Country/Region Code" := VendorBankAccount."Country/Region Code";
        AlternateVendorBankAccount."Bank Account No." := VendorBankAccount."Bank Account No.";
        AlternateVendorBankAccount.IBAN := VendorBankAccount.IBAN;
        AlternateVendorBankAccount."SEPA Payment Enabled" := false;
        AlternateVendorBankAccount.Modify(true);
    end;

    local procedure SetPaymentCurrency(var Payment: Record "Ref. Payment - Exported FI"; CurrencyCode: Code[10])
    begin
        Payment."Posting Date" := WorkDate();
        Payment.Validate("Currency Code", CurrencyCode);
        Payment.Modify(true);
    end;

    local procedure CreateLegacySEPACombinationFixture(var SourcePayments: array[11] of Record "Ref. Payment - Exported FI")
    var
        FirstBankAccount: Record "Bank Account";
        SecondBankAccount: Record "Bank Account";
        FirstVendor: Record Vendor;
        SecondVendor: Record Vendor;
        FirstVendorBankAccount: Record "Vendor Bank Account";
        SecondVendorBankAccount: Record "Vendor Bank Account";
        FirstCurrencyCode: Code[10];
        SecondCurrencyCode: Code[10];
    begin
        CreateExportSetup(FirstBankAccount, FirstVendor, FirstVendorBankAccount, true);
        CreateExportSetup(SecondBankAccount, SecondVendor, SecondVendorBankAccount, true);
        EnableSEPACombination(FirstBankAccount, FirstVendorBankAccount);
        EnableSEPACombination(SecondBankAccount, SecondVendorBankAccount);
        FirstCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.5, 0.5);
        SecondCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 2, 2);

        CreateSEPACombinationPayment(SourcePayments[1], FirstBankAccount, FirstVendorBankAccount, FirstCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[2], FirstBankAccount, FirstVendorBankAccount, FirstCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[3], SecondBankAccount, FirstVendorBankAccount, FirstCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[4], SecondBankAccount, FirstVendorBankAccount, FirstCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[5], FirstBankAccount, SecondVendorBankAccount, FirstCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[6], FirstBankAccount, SecondVendorBankAccount, FirstCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[7], FirstBankAccount, FirstVendorBankAccount, FirstCurrencyCode, WorkDate() + 1);
        CreateSEPACombinationPayment(SourcePayments[8], FirstBankAccount, FirstVendorBankAccount, FirstCurrencyCode, WorkDate() + 1);
        CreateSEPACombinationPayment(SourcePayments[9], FirstBankAccount, FirstVendorBankAccount, SecondCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[10], FirstBankAccount, FirstVendorBankAccount, SecondCurrencyCode, WorkDate());
        CreateSEPACombinationPayment(SourcePayments[11], SecondBankAccount, SecondVendorBankAccount, SecondCurrencyCode, WorkDate() + 1);
    end;

    local procedure EnableSEPACombination(BankAccount: Record "Bank Account"; var VendorBankAccount: Record "Vendor Bank Account")
    var
        ReferenceFileSetup: Record "Reference File Setup FI";
    begin
        ReferenceFileSetup.Get(BankAccount."No.");
        ReferenceFileSetup."Allow Comb. SEPA Pmts." := true;
        ReferenceFileSetup.Modify(true);
        VendorBankAccount."SEPA Payment Enabled" := true;
        VendorBankAccount.Modify(true);
    end;

    local procedure CreateSEPACombinationPayment(var Payment: Record "Ref. Payment - Exported FI"; BankAccount: Record "Bank Account"; VendorBankAccount: Record "Vendor Bank Account"; CurrencyCode: Code[10]; PaymentDate: Date)
    begin
        CreateExportPayment(Payment, BankAccount, VendorBankAccount);
        Payment.Validate("Payment Date", PaymentDate);
        SetPaymentCurrency(Payment, CurrencyCode);
    end;

    local procedure CreateResendFixture(var OriginalPayment: Record "Ref. Payment - Exported FI"; var NewPayment: Record "Ref. Payment - Exported FI")
    var
        BankAccount: Record "Bank Account";
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        JournalBatch: Record "Gen. Journal Batch";
        JournalLine: Record "Gen. Journal Line";
    begin
        CreateExportSetup(BankAccount, Vendor, VendorBankAccount, true);
        Vendor.Validate("Currency Code", '');
        Vendor.Validate("Preferred Bank Account Code", VendorBankAccount.Code);
        Vendor.Modify(true);
        CreateJournalBatch(JournalBatch, BankAccount."No.", false);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalBatch."Journal Template Name", JournalBatch.Name,
            JournalLine."Document Type"::Invoice, JournalLine."Account Type"::Vendor, Vendor."No.", -1000);
        JournalLine."External Document No." := JournalLine."Document No.";
        JournalLine."Bank Message Type" := JournalLine."Bank Message Type"::Message;
        JournalLine."Payment Message" := 'Resend invoice';
        JournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(JournalLine);
        VendorLedgerEntry.SetRange("Vendor No.", Vendor."No.");
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::Invoice);
        VendorLedgerEntry.SetRange("Document No.", JournalLine."Document No.");
        VendorLedgerEntry.FindFirst();

        CreateExportPayment(OriginalPayment, BankAccount, VendorBankAccount);
        OriginalPayment.Validate("Entry No.", VendorLedgerEntry."Entry No.");
        OriginalPayment.Transferred := true;
        OriginalPayment."Transfer Date" := Today();
        OriginalPayment."Transfer Time" := Time();
        OriginalPayment."Batch Code" := 'ORIGINAL-BATCH';
        OriginalPayment."Payment Execution Date" := OriginalPayment."Payment Date";
        OriginalPayment."File Name" := 'original-payment.xml';
        OriginalPayment.Modify(true);
        OriginalPayment.Get(OriginalPayment."No.");

        NewPayment.Init();
        NewPayment."No." := NewPayment.GetLastLineNo() + 1;
        NewPayment.Validate("Vendor No.", Vendor."No.");
        NewPayment.Validate("Payment Account", BankAccount."No.");
    end;

    local procedure VerifyAcceptedResend(OriginalPayment: Record "Ref. Payment - Exported FI"; NewPayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        VerifyOriginalResendPayment(OriginalPayment);
        VerifyExportRowCount(2);
        Payment.Get(NewPayment."No.");
        Assert.AreNotEqual(OriginalPayment.SystemId, Payment.SystemId, 'Resend must create a distinct payment identity.');
        Assert.AreEqual(OriginalPayment."Entry No.", Payment."Entry No.", 'Resend must select the original posted invoice.');
        Assert.AreEqual(OriginalPayment."Document No.", Payment."Document No.", 'Resend must preserve the invoice document number.');
        Assert.IsFalse(Payment.Transferred, 'The resend must remain unsent until another actual export.');
        Assert.IsFalse(Payment."Applied Payments", 'Selecting a resend must not combine the new payment.');
        Assert.AreEqual('', Payment."Batch Code", 'The resend must not reuse the original export batch.');
        Assert.AreEqual(0D, Payment."Transfer Date", 'The resend must not inherit the original transfer date.');
        Assert.AreEqual(0T, Payment."Transfer Time", 'The resend must not inherit the original transfer time.');
        Assert.AreEqual('', Payment."File Name", 'The resend must not inherit the original file name.');
        VerifyPaymentData(OriginalPayment, Payment);
    end;

    local procedure VerifyDeclinedResend(OriginalPayment: Record "Ref. Payment - Exported FI"; NewPayment: Record "Ref. Payment - Exported FI")
    begin
        VerifyOriginalResendPayment(OriginalPayment);
        VerifyExportRowCount(1);
        Assert.AreEqual(0, NewPayment."Entry No.", 'Declining resend must clear the ledger-entry selection.');
        Assert.AreEqual('', NewPayment."Document No.", 'Declining resend must clear the invoice document number.');
        Assert.AreEqual(0, NewPayment.Amount, 'Declining resend must clear the invoice amount.');
        Assert.AreEqual(OriginalPayment."Vendor No.", NewPayment."Vendor No.", 'Declining resend must retain the selected vendor.');
        Assert.AreEqual(OriginalPayment."Payment Account", NewPayment."Payment Account", 'Declining resend must retain the selected paying bank.');
        Assert.IsFalse(NewPayment.Transferred, 'Declining resend must not mark the pending line as sent.');
    end;

    local procedure VerifyOriginalResendPayment(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        Payment: Record "Ref. Payment - Exported FI";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        VerifyUnchangedExport(OriginalPayment);
        Payment.Get(OriginalPayment."No.");
        Assert.AreEqual(OriginalPayment.SystemId, Payment.SystemId, 'The original transfer identity must be preserved.');
        Assert.AreEqual(OriginalPayment.SystemModifiedAt, Payment.SystemModifiedAt, 'Resend confirmation must not write the original payment.');
        Assert.AreEqual(OriginalPayment."Entry No.", Payment."Entry No.", 'The original transfer must retain its invoice link.');
        Assert.AreEqual(OriginalPayment."Document No.", Payment."Document No.", 'The original transfer must retain its document number.');
        Assert.AreEqual(OriginalPayment."File Name", Payment."File Name", 'The original transfer must retain its file name.');
        Assert.AreEqual(OriginalPayment."Payment Execution Date", Payment."Payment Execution Date", 'The original transfer must retain its execution date.');
        VendorLedgerEntry.Get(OriginalPayment."Entry No.");
        VendorLedgerEntry.CalcFields("Remaining Amount");
        Assert.IsTrue(VendorLedgerEntry.Open, 'Selecting a resend must not close the posted invoice.');
        Assert.AreEqual(-OriginalPayment.Amount, VendorLedgerEntry."Remaining Amount", 'Selecting a resend must not post or apply the invoice.');
    end;

    local procedure VerifyResendConfirmation(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        Question: Text;
    begin
        Question := StrSubstNo(LibraryVariableStorage.DequeueText(), OriginalPayment."Vendor No.", OriginalPayment."Document No.");
        Assert.IsTrue(Question.Contains(OriginalPayment."Vendor No."), 'The confirmation must identify the vendor.');
        Assert.IsTrue(Question.Contains(OriginalPayment."Document No."), 'The confirmation must identify the invoice.');
    end;

    local procedure VerifyExportedPayment(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        ExportedPayment: Record "Ref. Payment - Exported FI";
    begin
        ExportedPayment.Get(OriginalPayment."No.");
        Assert.IsTrue(ExportedPayment.Transferred, 'The eligible invoice must be marked transferred.');
        Assert.AreEqual(Today(), ExportedPayment."Transfer Date", 'The transfer date must be recorded.');
        Assert.AreNotEqual('', ExportedPayment."Batch Code", 'The export batch identity must be recorded.');
        VerifyPaymentData(OriginalPayment, ExportedPayment);
    end;

    local procedure VerifyUnchangedExport(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        ExportedPayment: Record "Ref. Payment - Exported FI";
    begin
        ExportedPayment.Get(OriginalPayment."No.");
        Assert.AreEqual(OriginalPayment.Transferred, ExportedPayment.Transferred, 'An excluded row must keep its transfer status.');
        Assert.AreEqual(OriginalPayment."Transfer Date", ExportedPayment."Transfer Date", 'An excluded row must keep its transfer date.');
        Assert.AreEqual(OriginalPayment."Transfer Time", ExportedPayment."Transfer Time", 'An excluded row must keep its transfer time.');
        Assert.AreEqual(OriginalPayment."Batch Code", ExportedPayment."Batch Code", 'An excluded row must keep its batch identity.');
        Assert.AreEqual(OriginalPayment."Applied Payments", ExportedPayment."Applied Payments", 'A rejected combination must not apply source rows.');
        Assert.AreEqual(OriginalPayment."Affiliated to Line", ExportedPayment."Affiliated to Line", 'A rejected combination must not affiliate source rows.');
        VerifyPaymentData(OriginalPayment, ExportedPayment);
    end;

    local procedure VerifyForeignExportFixture(EligiblePayment: Record "Ref. Payment - Exported FI"; DomesticPayment: Record "Ref. Payment - Exported FI"; SepaPayment: Record "Ref. Payment - Exported FI"; TransferredPayment: Record "Ref. Payment - Exported FI")
    begin
        Assert.IsTrue(EligiblePayment."Foreign Payment", 'The export fixture must contain a foreign payment.');
        Assert.IsFalse(EligiblePayment.Transferred, 'The export fixture must contain an unsent payment.');
        Assert.IsFalse(DomesticPayment."Foreign Payment", 'The unrelated domestic payment must not be foreign.');
        Assert.IsFalse(SepaPayment."Foreign Payment", 'This preservation case covers non-foreign SEPA, not foreign SEPA selected by LUM.');
        Assert.IsTrue(SepaPayment."SEPA Payment", 'The unrelated SEPA payment must have the SEPA flag.');
        Assert.IsTrue(TransferredPayment."Foreign Payment", 'The previously sent payment must exercise the foreign status exclusion.');
        Assert.IsTrue(TransferredPayment.Transferred, 'The status-excluded payment must already be transferred.');
    end;

    local procedure VerifyForeignExportedPayment(OriginalPayment: Record "Ref. Payment - Exported FI")
    var
        ExportedPayment: Record "Ref. Payment - Exported FI";
    begin
        ExportedPayment.Get(OriginalPayment."No.");
        Assert.IsTrue(OriginalPayment."Foreign Payment", 'The fixture must exercise the foreign selection path.');
        Assert.IsFalse(OriginalPayment.Transferred, 'The fixture must contain an unsent foreign payment.');
        Assert.IsTrue(ExportedPayment.Transferred, 'LUM must transfer the eligible foreign payment.');
        Assert.IsFalse(ExportedPayment."Applied Payments", 'The exported payment must remain an unapplied source row.');
        // Unlike LMP, LUM does not populate transfer timestamps or a batch code.
        VerifyPaymentData(OriginalPayment, ExportedPayment);
    end;

    local procedure VerifyExportRowCount(ExpectedCount: Integer)
    var
        ExportedPayment: Record "Ref. Payment - Exported FI";
    begin
        Assert.AreEqual(ExpectedCount, ExportedPayment.Count(), 'Unexpected number of payment rows after combination.');
    end;

    local procedure VerifyPaymentData(OriginalPayment: Record "Ref. Payment - Exported FI"; ExportedPayment: Record "Ref. Payment - Exported FI")
    begin
        Assert.AreEqual(OriginalPayment.Amount, ExportedPayment.Amount, 'The amount must be preserved.');
        Assert.AreEqual(OriginalPayment."Amount (LCY)", ExportedPayment."Amount (LCY)", 'The LCY amount must be preserved.');
        Assert.AreEqual(OriginalPayment."Currency Code", ExportedPayment."Currency Code", 'The currency must be preserved.');
        Assert.AreEqual(OriginalPayment."Payment Account", ExportedPayment."Payment Account", 'The payment bank must be preserved.');
        Assert.AreEqual(OriginalPayment."Vendor No.", ExportedPayment."Vendor No.", 'The vendor must be preserved.');
        Assert.AreEqual(OriginalPayment."Vendor Account", ExportedPayment."Vendor Account", 'The vendor bank must be preserved.');
        Assert.AreEqual(OriginalPayment."Payment Date", ExportedPayment."Payment Date", 'The payment date must be preserved.');
        Assert.AreEqual(OriginalPayment."Message Type", ExportedPayment."Message Type", 'The message type must be preserved.');
        Assert.AreEqual(OriginalPayment."Invoice Message", ExportedPayment."Invoice Message", 'The message must be preserved.');
        Assert.AreEqual(OriginalPayment."Document Type", ExportedPayment."Document Type", 'The document type must be preserved.');
        Assert.AreEqual(OriginalPayment."Foreign Payment", ExportedPayment."Foreign Payment", 'The foreign classification must be preserved.');
        Assert.AreEqual(OriginalPayment."SEPA Payment", ExportedPayment."SEPA Payment", 'The SEPA classification must be preserved.');
        Assert.AreEqual(OriginalPayment."Foreign Payment Method", ExportedPayment."Foreign Payment Method", 'The foreign payment method must be preserved.');
        Assert.AreEqual(OriginalPayment."Foreign Banks Service Fee", ExportedPayment."Foreign Banks Service Fee", 'The foreign service-fee instruction must be preserved.');
    end;

    local procedure VerifyForeignPayload(FileName: Text; ExportedPayment: Record "Ref. Payment - Exported FI"; Vendor: Record Vendor; VendorBankAccount: Record "Vendor Bank Account")
    var
        PaymentFile: File;
        FileLine: Text;
    begin
        PaymentFile.TextMode := true;
        PaymentFile.Open(FileName);
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LUM header must exist.');
        Assert.AreEqual(600, StrLen(FileLine), 'The LUM header must be 600 characters.');
        Assert.AreEqual('LUM200', CopyStr(FileLine, 1, 6), 'Unexpected LUM header.');
        Assert.AreEqual(Format(ExportedPayment."Payment Date", 0, '<Year4><Month,2><Day,2>'), CopyStr(FileLine, 51, 8), 'The header must retain the payment date.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LUM transaction must exist.');
        Assert.AreEqual(600, StrLen(FileLine), 'The LUM transaction must be 600 characters.');
        Assert.AreEqual('LUM21', CopyStr(FileLine, 1, 5), 'Unexpected LUM transaction.');
        Assert.AreEqual(CopyStr(Vendor.Name, 1, 35), CopyStr(FileLine, 7, 35), 'The vendor name must be truncated to 35 characters.');
        Assert.AreEqual(Vendor."Country/Region Code", CopyStr(FileLine, 147, 2), 'The beneficiary country must survive export.');
        Assert.AreEqual(VendorBankAccount.IBAN, DelChr(CopyStr(FileLine, 300, 34), '>', ' '), 'The beneficiary IBAN must survive export.');
        Assert.AreEqual(ExportedPayment."Invoice Message", DelChr(CopyStr(FileLine, 334, 70), '>', ' '), 'The payment message must survive export.');
        Assert.AreEqual('000000000100000', CopyStr(FileLine, 474, 15), 'The transaction must express the amount in cents.');
        Assert.AreEqual('EUR', CopyStr(FileLine, 489, 3), 'Blank payment currency must use the LUM EUR fallback.');
        Assert.AreEqual('FX-CONTRACT', DelChr(CopyStr(FileLine, 495, 14), '>', ' '), 'The exchange-rate contract must survive export.');
        Assert.AreEqual(ExportedPayment."Foreign Payment Method", CopyStr(FileLine, 509, 1), 'The payment method must survive export.');
        Assert.AreEqual(ExportedPayment."Foreign Banks Service Fee", CopyStr(FileLine, 510, 1), 'The service-fee instruction must survive export.');
        Assert.AreEqual(Format(ExportedPayment."Payment Date", 0, '<Day,2><Month,2><Year4>'), CopyStr(FileLine, 511, 8), 'Transaction-level handling must retain the payment date.');
        Assert.AreEqual('22290100087205', CopyStr(FileLine, 545, 14), 'The paying bank account must survive export.');
        Assert.AreEqual('EUR', CopyStr(FileLine, 559, 3), 'Blank paying-bank currency must use the LUM EUR fallback.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LUM footer must exist.');
        Assert.AreEqual(600, StrLen(FileLine), 'The LUM footer must be 600 characters.');
        Assert.AreEqual('LUM290', CopyStr(FileLine, 1, 6), 'Unexpected LUM footer.');
        Assert.AreEqual('00001', CopyStr(FileLine, 27, 5), 'Only one unsent foreign payment must be counted.');
        Assert.AreEqual('000000000100000', CopyStr(FileLine, 37, 15), 'The footer must total only the exported amount in cents.');
        Assert.IsTrue(PaymentFile.Read(FileLine) = 0, 'Domestic, non-foreign SEPA and previously sent rows must not create transactions.');
        PaymentFile.Close();
    end;

    local procedure VerifyDomesticCompanyNameInHeader(FileName: Text)
    var
        CompanyInformation: Record "Company Information";
        PaymentFile: File;
        FileLine: Text;
    begin
        CompanyInformation.Get();
        PaymentFile.TextMode := true;
        PaymentFile.Open(FileName);
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LMP header must exist.');
        Assert.AreEqual(300, StrLen(FileLine), 'The LMP header must retain its fixed record length.');
        Assert.IsTrue(StrPos(FileLine, CompanyInformation.Name) > 0, 'The LMP header must contain the original company name.');
        PaymentFile.Close();
    end;

    local procedure VerifyLongVendorPayload(FileName: Text; VendorName: Text; NamePosition: Integer; NameLength: Integer; LineLength: Integer)
    var
        PaymentFile: File;
        FileLine: Text;
    begin
        Assert.IsTrue(StrLen(VendorName) > NameLength, 'The original long name must exceed the file-format name capacity.');
        PaymentFile.TextMode := true;
        PaymentFile.Open(FileName);
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The payment file header must exist.');
        Assert.AreEqual(LineLength, StrLen(FileLine), 'The header must retain its fixed record length.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The payment transaction must exist.');
        Assert.AreEqual(LineLength, StrLen(FileLine), 'The transaction must retain its fixed record length.');
        Assert.AreEqual(
            CopyStr(VendorName, 1, NameLength), CopyStr(FileLine, NamePosition, NameLength),
            'The beneficiary-name slot must contain exactly the original name truncated to the file-format capacity.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The payment file footer must exist.');
        Assert.AreEqual(LineLength, StrLen(FileLine), 'The footer must retain its fixed record length.');
        Assert.AreEqual(0, PaymentFile.Read(FileLine), 'The file must contain only one suggested payment.');
        PaymentFile.Close();
    end;

    local procedure VerifyShortVendorPayload(FileName: Text; VendorName: Text; NamePosition: Integer; NameLength: Integer; LineLength: Integer)
    var
        PaymentFile: File;
        FileLine: Text;
    begin
        PaymentFile.TextMode := true;
        PaymentFile.Open(FileName);
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The payment file header must exist.');
        Assert.AreEqual(LineLength, StrLen(FileLine), 'The header must retain its fixed record length.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The payment transaction must exist.');
        Assert.AreEqual(LineLength, StrLen(FileLine), 'The transaction must retain its fixed record length.');
        Assert.AreEqual(PadStr(VendorName, NameLength), CopyStr(FileLine, NamePosition, NameLength), 'The full short vendor name must be preserved and padded, not truncated.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The payment file footer must exist.');
        Assert.AreEqual(LineLength, StrLen(FileLine), 'The footer must retain its fixed record length.');
        Assert.AreEqual(0, PaymentFile.Read(FileLine), 'The file must contain only one suggested payment.');
        PaymentFile.Close();
    end;

    local procedure VerifyDomesticPayload(FileName: Text; ExportedPayment: Record "Ref. Payment - Exported FI"; Vendor: Record Vendor)
    var
        PaymentFile: File;
        FileLine: Text;
    begin
        PaymentFile.TextMode := true;
        PaymentFile.Open(FileName);
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LMP header must exist.');
        Assert.AreEqual(300, StrLen(FileLine), 'The LMP header must be 300 characters.');
        Assert.AreEqual('LM0300', CopyStr(FileLine, 1, 6), 'Unexpected LMP header.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LMP transaction must exist.');
        Assert.AreEqual(300, StrLen(FileLine), 'The LMP transaction must be 300 characters.');
        Assert.AreEqual('LM0310', CopyStr(FileLine, 1, 6), 'Unexpected LMP transaction.');
        Assert.AreEqual('22290100087205', CopyStr(FileLine, 7, 14), 'The payload must contain the paying bank account.');
        Assert.AreEqual(CopyStr(Vendor.Name, 1, 30), CopyStr(FileLine, 21, 30), 'The payload must truncate the vendor name to 30 characters.');
        Assert.AreEqual('22290100087206', CopyStr(FileLine, 91, 14), 'The payload must contain the vendor bank account.');
        Assert.AreEqual('5', CopyStr(FileLine, 108, 1), 'The payload must use the message code.');
        Assert.AreEqual(ExportedPayment."Invoice Message", DelChr(CopyStr(FileLine, 109, 70), '>', ' '), 'The payload must retain the invoice message.');
        Assert.AreEqual(Format(ExportedPayment."Payment Date", 0, '<Year,2><Month,2><Day,2>'), CopyStr(FileLine, 181, 6), 'The payload must retain the due date.');
        Assert.AreEqual('000000100000', CopyStr(FileLine, 187, 12), 'The payload must express the amount in cents.');
        Assert.IsTrue(PaymentFile.Read(FileLine) > 0, 'The LMP footer must exist.');
        Assert.AreEqual(300, StrLen(FileLine), 'The LMP footer must be 300 characters.');
        Assert.AreEqual('LM0390', CopyStr(FileLine, 1, 6), 'Unexpected LMP footer.');
        Assert.AreEqual('000001', CopyStr(FileLine, 36, 6), 'The footer must count only the eligible transaction.');
        Assert.AreEqual('0000000100000', CopyStr(FileLine, 42, 13), 'The footer must total only the eligible amount in cents.');
        Assert.IsTrue(PaymentFile.Read(FileLine) = 0, 'Excluded rows must not add transactions to the file.');
        PaymentFile.Close();
    end;

    local procedure VerifyCombinedPayments(FirstPayment: Record "Ref. Payment - Exported FI"; SecondPayment: Record "Ref. Payment - Exported FI")
    begin
        VerifyCombinedPaymentGroup(FirstPayment, SecondPayment);
        VerifyAvailablePaymentCount(1);
        VerifyExportRowCount(3);
    end;

    local procedure VerifyCombinedPaymentGroup(FirstPayment: Record "Ref. Payment - Exported FI"; SecondPayment: Record "Ref. Payment - Exported FI")
    var
        CombinedPayment: Record "Ref. Payment - Exported FI";
        MatchingPayment: Record "Ref. Payment - Exported FI";
        MatchCount: Integer;
    begin
        CombinedPayment.SetRange("Applied Payments", false);
        CombinedPayment.SetRange("Payment Account", FirstPayment."Payment Account");
        CombinedPayment.SetRange("Vendor No.", FirstPayment."Vendor No.");
        CombinedPayment.SetRange("Payment Date", FirstPayment."Payment Date");
        if CombinedPayment.FindSet() then
            repeat
                if CombinedPayment."Currency Code" = FirstPayment."Currency Code" then begin
                    MatchCount += 1;
                    MatchingPayment := CombinedPayment;
                end;
            until CombinedPayment.Next() = 0;
        Assert.AreEqual(1, MatchCount, 'Only one combined row must remain available in each group.');
        CombinedPayment := MatchingPayment;
        Assert.AreEqual(FirstPayment."Foreign Payment", CombinedPayment."Foreign Payment", 'Combination must preserve the foreign classification.');
        Assert.AreEqual(FirstPayment."SEPA Payment", CombinedPayment."SEPA Payment", 'Combination must preserve the SEPA classification.');
        Assert.AreEqual(FirstPayment.Amount + SecondPayment.Amount, CombinedPayment.Amount, 'Combination must preserve the total.');
        Assert.AreEqual(FirstPayment."Amount (LCY)" + SecondPayment."Amount (LCY)", CombinedPayment."Amount (LCY)", 'Combination must preserve the LCY total.');
        Assert.AreEqual(FirstPayment."Vendor No.", CombinedPayment."Vendor No.", 'Combination must preserve the vendor.');
        Assert.AreEqual(FirstPayment."Vendor Account", CombinedPayment."Vendor Account", 'Combination must preserve the vendor bank.');
        Assert.AreEqual(FirstPayment."Payment Account", CombinedPayment."Payment Account", 'Combination must preserve the paying bank.');
        Assert.AreEqual(FirstPayment."Payment Date", CombinedPayment."Payment Date", 'Combination must preserve the date.');
        Assert.AreEqual(FirstPayment."Currency Code", CombinedPayment."Currency Code", 'Combination must preserve the currency.');
        Assert.AreEqual(FirstPayment."No.", CombinedPayment."Affiliated to Line", 'The combined row must affiliate to the first nonzero source identity.');
        Assert.IsFalse(CombinedPayment.Transferred, 'Combination must not transfer a payment.');
        Assert.AreEqual(0D, CombinedPayment."Due Date", 'Original combination must clear the individual due date.');
        Assert.AreEqual('', CombinedPayment."External Document No.", 'Original combination must clear the individual external document number.');
        Assert.AreEqual(CombinedPayment."Message Type"::Message, CombinedPayment."Message Type", 'Original combination must select unstructured message mode.');
        Assert.AreEqual('', CombinedPayment."Invoice Message", 'Original combination must clear the individual invoice message.');
        Assert.AreEqual('', CombinedPayment."Foreign Payment Method", 'Original combination must clear the individual foreign payment method.');
        Assert.AreEqual('', CombinedPayment."Foreign Banks Service Fee", 'Original combination must clear the individual foreign service fee.');
        VerifyAffiliatedSource(FirstPayment, CombinedPayment."Affiliated to Line");
        VerifyAffiliatedSource(SecondPayment, CombinedPayment."Affiliated to Line");
    end;

    local procedure VerifyAvailablePaymentCount(ExpectedCount: Integer)
    var
        Payment: Record "Ref. Payment - Exported FI";
    begin
        Payment.SetRange("Applied Payments", false);
        Assert.AreEqual(ExpectedCount, Payment.Count(), 'Unexpected number of payment groups available for export.');
    end;

    local procedure VerifyAffiliatedSource(OriginalPayment: Record "Ref. Payment - Exported FI"; AffiliatedLineNo: Integer)
    var
        SourcePayment: Record "Ref. Payment - Exported FI";
    begin
        SourcePayment.Get(OriginalPayment."No.");
        Assert.IsTrue(SourcePayment."Applied Payments", 'The source payment must be marked combined.');
        Assert.AreEqual(AffiliatedLineNo, SourcePayment."Affiliated to Line", 'The source must retain its group affiliation.');
        VerifyPaymentData(OriginalPayment, SourcePayment);
    end;

    local procedure PrepareFullPayment(var JournalLine: Record "Gen. Journal Line"; CustomerLedgerEntry: Record "Cust. Ledger Entry")
    begin
        // Boundary tests use a genuinely posted invoice and its detailed ledger balance.
        CustomerLedgerEntry.CalcFields("Remaining Amount");
        JournalLine."Account Type" := JournalLine."Account Type"::Customer;
        JournalLine."Account No." := CustomerLedgerEntry."Customer No.";
        JournalLine."Document Type" := JournalLine."Document Type"::Payment;
        JournalLine."Applies-to Doc. Type" := JournalLine."Applies-to Doc. Type"::Invoice;
        JournalLine."Applies-to Doc. No." := CustomerLedgerEntry."Document No.";
        JournalLine."Posting Date" := CustomerLedgerEntry."Posting Date";
        JournalLine.Amount := -CustomerLedgerEntry."Remaining Amount";
    end;

    local procedure PreparePartialPayment(var JournalLine: Record "Gen. Journal Line"; CustomerLedgerEntry: Record "Cust. Ledger Entry") ExpectedDiscount: Decimal
    begin
        PrepareFullPayment(JournalLine, CustomerLedgerEntry);
        Assert.AreEqual(0, CustomerLedgerEntry."Accepted Payment Tolerance", 'The partial-discount branch requires no accepted tolerance.');
        ExpectedDiscount := CustomerLedgerEntry."Remaining Pmt. Disc. Possible" / 2;
        Assert.IsTrue(ExpectedDiscount > 0, 'The partial payment must leave a nonzero eligible discount.');
        // Pay more than the net discounted amount, but less than the gross invoice amount.
        JournalLine.Amount += ExpectedDiscount;
    end;

    local procedure CreateFullPaymentJournal(var JournalLine: Record "Gen. Journal Line"; CustomerLedgerEntry: Record "Cust. Ledger Entry")
    var
        BankAccount: Record "Bank Account";
        JournalBatch: Record "Gen. Journal Batch";
    begin
        CustomerLedgerEntry.CalcFields("Remaining Amount");
        LibraryERM.CreateBankAccount(BankAccount);
        CreateJournalBatch(JournalBatch, BankAccount."No.", true);
        LibraryERM.CreateGeneralJnlLine(
            JournalLine, JournalBatch."Journal Template Name", JournalBatch.Name,
            JournalLine."Document Type"::Payment, JournalLine."Account Type"::Customer,
            CustomerLedgerEntry."Customer No.", -CustomerLedgerEntry."Remaining Amount");
        JournalLine.Validate("Applies-to Doc. Type", JournalLine."Applies-to Doc. Type"::Invoice);
        JournalLine.Validate("Applies-to Doc. No.", CustomerLedgerEntry."Document No.");
        JournalLine.Modify(true);
    end;

    local procedure VerifyPostedFullPayment(CustomerLedgerEntry: Record "Cust. Ledger Entry"; PaymentDocumentNo: Code[20])
    var
        PaymentEntry: Record "Cust. Ledger Entry";
    begin
        CustomerLedgerEntry.Get(CustomerLedgerEntry."Entry No.");
        CustomerLedgerEntry.CalcFields("Remaining Amount");
        Assert.IsFalse(CustomerLedgerEntry.Open, 'The full payment must close the invoice.');
        Assert.AreEqual(0, CustomerLedgerEntry."Remaining Amount", 'The invoice must have no residual balance.');
        Assert.AreEqual(0, CustomerLedgerEntry."Remaining Pmt. Disc. Possible", 'The new FI field must clear the full-payment discount.');
        Assert.AreEqual(0, CustomerLedgerEntry."Pmt. Disc. Given (LCY)", 'No payment discount may be taken on the invoice.');
        PaymentEntry.SetRange("Customer No.", CustomerLedgerEntry."Customer No.");
        PaymentEntry.SetRange("Document Type", PaymentEntry."Document Type"::Payment);
        PaymentEntry.SetRange("Document No.", PaymentDocumentNo);
        Assert.AreEqual(1, PaymentEntry.Count(), 'Exactly one payment must have been posted.');
        PaymentEntry.FindFirst();
        PaymentEntry.CalcFields("Remaining Amount");
        Assert.IsFalse(PaymentEntry.Open, 'The full payment must also close.');
        Assert.AreEqual(0, PaymentEntry."Remaining Amount", 'The payment must not retain an unapplied discount balance.');
    end;

    local procedure VerifyDiscount(OriginalEntry: Record "Cust. Ledger Entry"; ExpectedDiscount: Decimal)
    var
        CustomerLedgerEntry: Record "Cust. Ledger Entry";
    begin
        CustomerLedgerEntry.Get(OriginalEntry."Entry No.");
        CustomerLedgerEntry.CalcFields("Remaining Amount", "Original Amount");
        Assert.AreEqual(ExpectedDiscount, CustomerLedgerEntry."Remaining Pmt. Disc. Possible", 'Unexpected remaining discount after the FI full-payment check.');
        Assert.AreEqual(CustomerLedgerEntry."Original Amount", CustomerLedgerEntry."Remaining Amount", 'Checking discount must not post or change the original unpaid balance.');
        Assert.IsTrue(CustomerLedgerEntry.Open, 'Checking discount must not close the invoice.');
    end;

    local procedure ReleaseSubscriptions()
    begin
        LibrarySetupStorage.Restore();
        UnbindSubscription(LibraryFileMgtHandler);
    end;

    [RequestPageHandler]
    procedure SuggestionRequestPage(var RequestPage: TestRequestPage "Suggest Bank Payments FI")
    begin
        RequestPage."Find Payment Discounts".SetValue(LibraryVariableStorage.DequeueBoolean());
        RequestPage.UsePmtDiscTolerance.SetValue(LibraryVariableStorage.DequeueBoolean());
        RequestPage."Payment Account".SetValue(LibraryVariableStorage.DequeueText());
        RequestPage.Vendor.SetFilter("No.", LibraryVariableStorage.DequeueText());
        RequestPage.Vendor.SetFilter("Currency Filter", LibraryVariableStorage.DequeueText());
        RequestPage.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure SentToBankSuggestionRequestPage(var RequestPage: TestRequestPage "Suggest Vendor Payments")
    begin
        RequestPage.LastPaymentDate.SetValue(WorkDate() + 3);
        RequestPage.PostingDate.SetValue(WorkDate() + 3);
        RequestPage.StartingDocumentNo.SetValue('FI-LEGACY-1');
        RequestPage.FindPaymentDiscounts.SetValue(false);
        RequestPage.UseVendorPriority.SetValue(false);
        RequestPage."Available Amount (LCY)".SetValue(0);
        RequestPage.SkipExportedPayments.SetValue(false);
        RequestPage.CheckOtherJournalBatches.SetValue(false);
        RequestPage.UseDueDateAsPostingDate.SetValue(false);
        RequestPage.SummarizePerVendor.SetValue(false);
        RequestPage.BalAccountType.SetValue("Gen. Journal Account Type"::"G/L Account");
        RequestPage.BalAccountNo.SetValue(LibraryVariableStorage.DequeueText());
        RequestPage.BankPaymentType.SetValue("Bank Payment Type"::" ");
        RequestPage.SentToBankFI.SetValue(true);
        RequestPage.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure ImportRequestPage(var RequestPage: TestRequestPage "Import Ref. Payment FI")
    begin
        RequestPage.BankAccCode.SetValue(LibraryVariableStorage.DequeueText());
        RequestPage.OK().Invoke();
    end;

    [MessageHandler]
    procedure UnmatchedPaymentMessage(Message: Text[1024])
    begin
        LibraryVariableStorage.Enqueue(Message);
    end;

    [ConfirmHandler]
    procedure ConfirmVendorChangeYes(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmVendorChangeNo(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := false;
    end;

    [ConfirmHandler]
    procedure ConfirmResendYes(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmResendNo(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := false;
    end;
}
