// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Test;

using Microsoft.Bank.BankAccount;
using Microsoft.Bank.DirectDebit;
using Microsoft.Bank.Setup;
using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Foundation.PaymentTerms;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Remittance;
using Microsoft.Purchases.Reports;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Upgrade;
using Microsoft.Utilities;
using System.Environment;
using System.Environment.Configuration;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Upgrade;
using System.Utilities;

codeunit 134656 "ERM Vendor Bank Acc Purch Doc"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
#if not CLEAN30
        LibraryVendorBankAccFeat: Codeunit "Library - Vendor Bank Acc Feat";

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure FeatureSwitchOnAndOff()
    var
        VendorBankAccount: Codeunit "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The feature check follows the same bound switch from enabled to disabled.
        Initialize();

        // [GIVEN] The bound switch enables the feature.
        Assert.IsTrue(VendorBankAccount.IsInvoiceSpecificVendorBankAccountEnabled(), '');

        // [WHEN] The switch is turned off without rebinding.
        LibraryVendorBankAccFeat.SetEnabled(false);

        // [THEN] The feature is disabled.
        Assert.IsFalse(VendorBankAccount.IsInvoiceSpecificVendorBankAccountEnabled(), '');
        UnbindSubscription(LibraryVendorBankAccFeat);
    end;

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure NewCompanyDoesNotInheritSourceCompanyMigration()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
        CompanyTags: List of [Code[250]];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An enabled company must not mark a new company's data update complete.
        Initialize();

        UpgradeTag.GetPerCompanyUpgradeTags(CompanyTags);

        Assert.IsFalse(CompanyTags.Contains(UpgradeTagDefinitions.GetInvoiceSpecificVendorBankAccountUpgradeTag()), 'The new company still needs its own migration.');
    end;

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure KeyOffNoFill()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The preferred account is not filled when the feature is disabled.
        Initialize();

        // [GIVEN] Vendor V prefers BANK1 and the feature is disabled.
        LibraryVendorBankAccFeat.SetEnabled(false);
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        VendorNo := CreateVendorWithBankAccounts();

        // [WHEN] Create an invoice for V.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);

        // [THEN] The invoice has no vendor bank account.
        Assert.AreEqual('', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure InvoicePageHidesFieldWhenKeyOff()
    var
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A purchase invoice hides the vendor bank account when the feature is disabled.
        Initialize();

        // [GIVEN] The feature is disabled.
        LibraryVendorBankAccFeat.SetEnabled(false);

        // [WHEN] Open a new purchase invoice.
        PurchaseInvoice.OpenNew();

        // [THEN] The vendor bank account is hidden.
        Assert.IsFalse(PurchaseInvoice."Vendor Bank Account Code".Visible(), '');
        PurchaseInvoice.Close();
    end;

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure PostInvoiceKeyOffIgnoresField()
    var
        PurchaseHeader: Record "Purchase Header";
        PostedInvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Posting ignores a stored invoice account when the feature is disabled.
        Initialize();

        // [GIVEN] An invoice with BANK2 stored directly while the feature is disabled.
        LibraryVendorBankAccFeat.SetEnabled(false);
        LibraryPurchase.CreatePurchaseInvoice(PurchaseHeader);
        CreateVendorBankAccount(PurchaseHeader."Pay-to Vendor No.", 'BANK2');
        PurchaseHeader."Vendor Bank Account Code" := 'BANK2';
        PurchaseHeader.Modify();

        // [WHEN] Post the invoice.
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] The vendor ledger entry has no recipient bank account.
        VerifyRecipientBankAccount(PurchaseHeader."Pay-to Vendor No.", "Gen. Journal Document Type"::Invoice, PostedInvoiceNo, '');
    end;

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure KeyOffSummarizedOneLine()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Without the feature, even an existing BANK2 entry is paid to BANK1.
        Initialize();
        VendorNo := PostSplitInvoices('');
        FindPaymentEntry(VendorLedgerEntry, VendorNo, 'INV1');
        VendorLedgerEntry.TestField("Recipient Bank Account", 'BANK2');
        LibraryVendorBankAccFeat.SetEnabled(false);

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK1', 1500);
    end;
#endif

    [Test]
    procedure InvoicePageShowsFieldWhenKeyOn()
    var
        PurchaseInvoice: TestPage "Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A purchase invoice shows the vendor bank account when the feature is enabled.
        Initialize();

        // [WHEN] Open a new purchase invoice.
        PurchaseInvoice.OpenNew();

        // [THEN] The vendor bank account is visible.
        Assert.IsTrue(PurchaseInvoice."Vendor Bank Account Code".Visible(), '');
        PurchaseInvoice.Close();
    end;

    [Test]
    procedure SetupPageShowsOptionWhenKeyOn()
    var
        PurchasesPayablesSetup: TestPage "Purchases & Payables Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Purchases & Payables Setup shows the default vendor bank account option when the feature is enabled.
        Initialize();

        // [WHEN] Open Purchases & Payables Setup.
        PurchasesPayablesSetup.OpenEdit();

        // [THEN] The default vendor bank account option is visible.
        Assert.IsTrue(PurchasesPayablesSetup."Default Vendor Bank Account".Visible(), '');
        PurchasesPayablesSetup.Close();
    end;

    [Test]
    procedure DefaultBlankLeavesFieldEmpty()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The blank option leaves the account empty even when a preferred account exists.
        Initialize();

        // [GIVEN] Vendor V prefers BANK1 and the default option is blank.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::Blank);
        VendorNo := CreateVendorWithBankAccounts();

        // [WHEN] Create an invoice for V.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);

        // [THEN] The invoice has no vendor bank account.
        Assert.AreEqual('', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure DefaultPreferredAccount()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A new invoice uses the preferred account of its pay-to vendor.
        Initialize();

        // [GIVEN] Vendor V prefers BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        VendorNo := CreateVendorWithBankAccounts();

        // [WHEN] Create an invoice for V.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);

        // [THEN] The invoice uses BANK1.
        Assert.AreEqual('BANK1', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure DefaultPreferredOrFirstWithoutPreferred()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Without a preferred account the fallback is the first account by code.
        Initialize();

        // [GIVEN] Vendor V has BANK2 and BANK1, neither preferred.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred or First Account");
        VendorNo := LibraryPurchase.CreateVendorNo();
        CreateVendorBankAccount(VendorNo, 'BANK2');
        CreateVendorBankAccount(VendorNo, 'BANK1');

        // [WHEN] Create an invoice for V.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);

        // [THEN] The invoice uses BANK1.
        Assert.AreEqual('BANK1', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure DefaultPreferredOrFirstNoAccountsLeavesBlank()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The first-account fallback succeeds when the pay-to vendor has no accounts.
        Initialize();

        // [GIVEN] Vendor V has no bank accounts.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred or First Account");
        VendorNo := LibraryPurchase.CreateVendorNo();

        // [WHEN] Create an invoice for V.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendorNo);

        // [THEN] The invoice has no vendor bank account.
        Assert.AreEqual('', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure ChangePayToVendorReplacesAccount()
    var
        PurchaseHeader: Record "Purchase Header";
        PayToVendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Changing the pay-to vendor replaces a selected account with the new vendor's preferred account.
        Initialize();

        // [GIVEN] An invoice uses BANK2 of V. W prefers WBANK over its first account BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred or First Account");
        CreateInvoiceWithSelectedAccount(PurchaseHeader);
        PayToVendorNo := CreateVendorWithPreferredAccount('WBANK');
        CreateVendorBankAccount(PayToVendorNo, 'BANK1');

        // [WHEN] Change the pay-to vendor to W.
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Pay-to Vendor No.", PayToVendorNo);

        // [THEN] The invoice uses WBANK.
        Assert.AreEqual('WBANK', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure ChangePayToVendorClearsAccount()
    var
        PurchaseHeader: Record "Purchase Header";
        PayToVendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Changing to a vendor without a preferred account removes the previous vendor's account.
        Initialize();

        // [GIVEN] An invoice uses BANK2 of V. W has an account but no preferred account.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        CreateInvoiceWithSelectedAccount(PurchaseHeader);
        PayToVendorNo := LibraryPurchase.CreateVendorNo();
        CreateVendorBankAccount(PayToVendorNo, 'WBANK');

        // [WHEN] Change the pay-to vendor to W.
        PurchaseHeader.SetHideValidationDialog(true);
        PurchaseHeader.Validate("Pay-to Vendor No.", PayToVendorNo);

        // [THEN] The invoice has no vendor bank account.
        Assert.AreEqual('', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure RevalidatePayToVendorKeepsAccount()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Revalidating the same pay-to vendor does not replace a selected account.
        Initialize();

        // [GIVEN] An invoice uses BANK2 instead of the preferred BANK1 of V.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        CreateInvoiceWithSelectedAccount(PurchaseHeader);

        // [WHEN] Revalidate V as the pay-to vendor.
        PurchaseHeader.Validate("Pay-to Vendor No.");

        // [THEN] The invoice still uses BANK2.
        Assert.AreEqual('BANK2', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure CreditMemoGetsVendorAccount()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The default also applies to purchase credit memos.
        Initialize();

        // [GIVEN] Vendor V prefers BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        VendorNo := CreateVendorWithBankAccounts();

        // [WHEN] Create a credit memo for V.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::"Credit Memo", VendorNo);

        // [THEN] The credit memo uses BANK1.
        Assert.AreEqual('BANK1', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure ChangeOnReleasedDocumentFails()
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Changing the vendor bank account requires an open document.
        Initialize();

        // [GIVEN] A released purchase invoice for V with preferred BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, CreateVendorWithBankAccounts());
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [WHEN] Select BANK2 on the released invoice.
        asserterror PurchaseHeader.Validate("Vendor Bank Account Code", 'BANK2');

        // [THEN] The status check rejects the change.
        Assert.ExpectedError(PurchaseHeader.FieldCaption(Status));
        Assert.ExpectedErrorCode('TestField');
    end;

    [Test]
    procedure PostedDocumentsAndArchiveCarryField()
    var
        PurchaseOrder: Record "Purchase Header";
        CreditMemo: Record "Purchase Header";
        ArchiveManagement: Codeunit ArchiveManagement;
        VendorNo: Code[20];
        PostedInvoiceNo: Code[20];
        PostedCreditMemoNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Archiving and posting preserve the selected account, not the preferred account.
        Initialize();

        // [GIVEN] An order and a credit memo use BANK2 instead of the preferred BANK1 of V.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        VendorNo := CreateVendorWithBankAccounts();
        LibraryPurchase.CreatePurchaseOrderForVendorNo(PurchaseOrder, VendorNo);
        SelectBankAccount(PurchaseOrder, 'BANK2');
        LibraryPurchase.CreatePurchaseCreditMemoForVendorNo(CreditMemo, VendorNo);
        SelectBankAccount(CreditMemo, 'BANK2');

        // [WHEN] Archive the order, receive and invoice it, and post the credit memo.
        ArchiveManagement.StorePurchDocument(PurchaseOrder, false);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseOrder, true, true);
        PostedCreditMemoNo := LibraryPurchase.PostPurchaseDocument(CreditMemo, false, true);

        // [THEN] The archive, receipt, posted invoice and posted credit memo all have BANK2.
        VerifyPostedAndArchivedAccounts(PurchaseOrder."No.", PostedInvoiceNo, PostedCreditMemoNo, 'BANK2');
    end;

    [Test]
    procedure CopyDocumentCopiesField()
    var
        SourceInvoice: Record "Purchase Header";
        TargetInvoice: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Copy Document copies the selected bank account from an open purchase invoice.
        Initialize();

        // [GIVEN] The source invoice uses BANK2 and the new invoice defaults to BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        CreateInvoiceWithSelectedAccount(SourceInvoice);
        LibraryPurchase.CreatePurchHeader(TargetInvoice, TargetInvoice."Document Type"::Invoice, SourceInvoice."Buy-from Vendor No.");

        // [WHEN] Copy the invoice including its header.
        LibraryPurchase.CopyPurchaseDocument(TargetInvoice, "Purchase Document Type From"::Invoice, SourceInvoice."No.", true, false);

        // [THEN] The saved copy uses BANK2.
        TargetInvoice.Find();
        Assert.AreEqual('BANK2', TargetInvoice."Vendor Bank Account Code", TargetInvoice.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure CopyPostedInvoiceCopiesField()
    var
        SourceInvoice: Record "Purchase Header";
        TargetInvoice: Record "Purchase Header";
        PostedInvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Copying a posted invoice keeps the selected account after vendor validation.
        Initialize();

        // [GIVEN] The posted invoice uses BANK2 and the target has no vendor yet.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(SourceInvoice, CreateVendorWithBankAccounts());
        SelectBankAccount(SourceInvoice, 'BANK2');
        TargetInvoice.Validate("Document Type", TargetInvoice."Document Type"::Invoice);
        TargetInvoice.Insert(true);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(SourceInvoice, false, true);

        // [WHEN] Copy the posted invoice including its header.
        LibraryPurchase.CopyPurchaseDocument(TargetInvoice, "Purchase Document Type From"::"Posted Invoice", PostedInvoiceNo, true, false);

        // [THEN] The saved copy uses BANK2.
        TargetInvoice.Find();
        TargetInvoice.TestField("Pay-to Vendor No.", SourceInvoice."Pay-to Vendor No.");
        Assert.AreEqual('BANK2', TargetInvoice."Vendor Bank Account Code", TargetInvoice.FieldCaption("Vendor Bank Account Code"));
    end;

    [Test]
    procedure PostInvoiceNonPreferredAccountReachesVLE()
    var
        PurchaseHeader: Record "Purchase Header";
        PostedInvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Posting an invoice uses the selected account, not the vendor's preferred account.
        Initialize();

        // [GIVEN] An invoice uses BANK2 instead of the preferred BANK1.
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, CreateVendorWithBankAccounts());
        SelectBankAccount(PurchaseHeader, 'BANK2');

        // [WHEN] Post the invoice.
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] The invoice ledger entry uses BANK2.
        VerifyRecipientBankAccount(PurchaseHeader."Pay-to Vendor No.", "Gen. Journal Document Type"::Invoice, PostedInvoiceNo, 'BANK2');
    end;

    [Test]
    procedure PostCreditMemoAccountReachesVLE()
    var
        PurchaseHeader: Record "Purchase Header";
        PostedCreditMemoNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Posting a credit memo carries the selected account to the vendor ledger entry.
        Initialize();

        // [GIVEN] A credit memo uses BANK2 instead of the preferred BANK1.
        LibraryPurchase.CreatePurchaseCreditMemoForVendorNo(PurchaseHeader, CreateVendorWithBankAccounts());
        SelectBankAccount(PurchaseHeader, 'BANK2');

        // [WHEN] Post the credit memo.
        PostedCreditMemoNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] The credit memo ledger entry uses BANK2.
        VerifyRecipientBankAccount(PurchaseHeader."Pay-to Vendor No.", "Gen. Journal Document Type"::"Credit Memo", PostedCreditMemoNo, 'BANK2');
    end;

    [Test]
    procedure PostPrepaymentAccountReachesVLE()
    var
        PurchaseHeader: Record "Purchase Header";
        PrepaymentInvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A prepayment invoice carries the order's selected account to the vendor ledger entry.
        Initialize();

        // [GIVEN] An order requires 100% prepayment to BANK2.
        CreatePrepaymentOrder(PurchaseHeader);
        SelectBankAccount(PurchaseHeader, 'BANK2');

        // [WHEN] Post the prepayment invoice.
        PrepaymentInvoiceNo := LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);

        // [THEN] The prepayment invoice ledger entry uses BANK2.
        VerifyRecipientBankAccount(PurchaseHeader."Pay-to Vendor No.", "Gen. Journal Document Type"::Invoice, PrepaymentInvoiceNo, 'BANK2');
    end;

    [Test]
    procedure PostInvoiceBlankFieldLeavesVLEBlank()
    var
        PurchaseHeader: Record "Purchase Header";
        PostedInvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Posting an invoice without a selected account does not fall back to the preferred account.
        Initialize();

        // [GIVEN] An invoice has no account even though the vendor prefers BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::Blank);
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, CreateVendorWithBankAccounts());

        // [WHEN] Post the invoice.
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] The invoice ledger entry has no recipient bank account.
        VerifyRecipientBankAccount(PurchaseHeader."Pay-to Vendor No.", "Gen. Journal Document Type"::Invoice, PostedInvoiceNo, '');
    end;

    [Test]
    procedure SummarizedSplitsPerAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
        FirstDocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Each actual account gets its own document and application even without New Doc. No. per Line.
        Initialize();
        VendorNo := PostSplitInvoices('');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyApplication(GenJournalLine, 'INV1');
        FirstDocumentNo := GenJournalLine."Document No.";
        VerifyPayment(GenJournalLine, 'BANK1', 500);
        VerifyApplication(GenJournalLine, 'INV2');
        Assert.AreNotEqual(FirstDocumentNo, GenJournalLine."Document No.", GenJournalLine.FieldCaption("Document No."));
    end;

    [Test]
    procedure SummarizedBlankAndPreferredMerge()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A blank account and the explicit preferred account are the same payee.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 300, '', '');
        PostVendorEntry(VendorNo, 'INV2', 200, 'BANK1', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK1', 500);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyApplication(GenJournalLine, 'INV2');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure NotSummarizedUsesEntryAccount()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Single-invoice payments with a balancing bank use separate accounts and documents.
        Initialize();
        VerifyNotSummarizedPayments(LibraryERM.CreateBankAccountNo());
    end;

    [Test]
    procedure NotSummarizedNoBalAccountSeparatesDocuments()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An empty balancing account must not combine different recipients under one document.
        Initialize();
        VerifyNotSummarizedPayments('');
    end;

    [Test]
    procedure NotSummarizedNoBalAccountKeepsNumberForSamePayee()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
        FirstDocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Without a balancing account, changing currency alone does not start a new document.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1000, 'BANK2', LibraryERM.GetCurrencyCode('EUR'));
        PostVendorEntry(VendorNo, 'INV2', 500, 'BANK2', LibraryERM.GetCurrencyCode('USD'));

        SuggestPayments(GenJournalLine, VendorNo, false, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        FirstDocumentNo := GenJournalLine."Document No.";
        VerifyPayment(GenJournalLine, 'BANK2', 500);
        GenJournalLine.TestField("Document No.", FirstDocumentNo);
    end;

    [Test]
    procedure SummarizedCreditMemoNetsInGroup()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The credit to BANK1 reduces only the invoice paid to BANK1.
        Initialize();
        VendorNo := PostSplitInvoices('');
        PostVendorEntry(VendorNo, 'CM1', -300, '', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyPayment(GenJournalLine, 'BANK1', 200);
        VerifyApplication(GenJournalLine, 'INV2');
        VerifyApplication(GenJournalLine, 'CM1');
    end;

    [Test]
    procedure SummarizedNegativeGroupNoLine()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A credit on its own stays open instead of reducing the payment to BANK2.
        Initialize();
        VerifyCreditOnOtherAccount(-300);
    end;

    [Test]
    procedure SummarizedNonPositiveVendorPaysPositiveAccount()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A larger credit on BANK1 must not hide a payable BANK2 invoice.
        Initialize();
        VerifyCreditOnOtherAccount(-1200);
    end;

    [Test]
    procedure SummarizedZeroGroupStaysUnapplied()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Neither entry in an offsetting group is marked for application.
        Initialize();
        VendorNo := PostSplitInvoices('');
        PostVendorEntry(VendorNo, 'CM1', -500, 'BANK1', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyUnapplied(VendorNo, 'INV2');
        VerifyUnapplied(VendorNo, 'CM1');
    end;

    [Test]
    procedure SummarizedSkippedSubgroupsStayUnapplied()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        RemitAddress: Record "Remit Address";
        SelectedDimension: Record "Selected Dimension";
        DimensionValue: Record "Dimension Value";
        LibraryDimension: Codeunit "Library - Dimension";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A zero dimension group and a negative remit-to group are not applied to a positive payment.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1000, 'BANK2', '');
        PostVendorEntry(VendorNo, 'INV2', 300, 'BANK2', '');
        PostVendorEntry(VendorNo, 'CM1', -300, 'BANK2', '');
        PostVendorEntry(VendorNo, 'CM2', -100, 'BANK2', '');
        LibraryDimension.CreateDimWithDimValue(DimensionValue);
        LibraryDimension.CreateSelectedDimension(SelectedDimension, 3, Report::"Suggest Vendor Payments", '', DimensionValue."Dimension Code");
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetFilter("External Document No.", 'INV2|CM1');
        VendorLedgerEntry.ModifyAll("Dimension Set ID", LibraryDimension.CreateDimSet(0, DimensionValue."Dimension Code", DimensionValue.Code));
        LibraryPurchase.CreateRemitToAddress(RemitAddress, VendorNo);
        VendorLedgerEntry.SetRange("External Document No.", 'CM2');
        VendorLedgerEntry.ModifyAll("Remit-to Code", RemitAddress.Code);

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(VendorNo, 'INV2');
        VerifyUnapplied(VendorNo, 'CM1');
        VerifyUnapplied(VendorNo, 'CM2');
    end;

    [Test]
    procedure SummarizedOtherAccountCreditCannotIncreaseLimit()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Both BANK2 invoices fit separately, but a credit to BANK1 cannot fund the second.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 600, 'BANK2', '');
        PostVendorEntry(VendorNo, 'INV2', 400, 'BANK2', '');
        PostVendorEntry(VendorNo, 'INV3', 500, 'BANK1', '');
        PostVendorEntry(VendorNo, 'CM1', -300, '', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 800, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 600);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(VendorNo, 'INV2');
        VerifyPayment(GenJournalLine, 'BANK1', 200);
        VerifyApplication(GenJournalLine, 'INV3');
        VerifyApplication(GenJournalLine, 'CM1');
    end;

    [Test]
    procedure SummarizedCreditCoversLaterDiscountedInvoice()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Keep today's BANK1 credit until eligible discounted invoices have been collected.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1000, 'BANK2', '');
        PostVendorEntry(VendorNo, 'CM1', -300, '', '');
        PostDiscountedInvoice(VendorNo, 200);

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '', true, 'PAY001');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(VendorNo, 'CM1');
        VerifyUnapplied(VendorNo, 'INV2');
    end;

    [Test]
    procedure SummarizedCreditReducesLaterDiscountedInvoice()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Today's 300 credit and a 5 discount reduce the later BANK1 invoice to 195.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'CM1', -300, '', '');
        PostDiscountedInvoice(VendorNo, 500);

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 195, '', true, 'PAY001');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK1', 195);
        VerifyApplication(GenJournalLine, 'CM1');
        VerifyApplication(GenJournalLine, 'INV2');
    end;

    [Test]
    [HandlerFunctions('DiscountPriorityRequestPageHandler')]
    procedure SummarizedDueBeforeDiscountForEqualPriorityVendors()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Vendor B's due invoice takes the 100 cap before vendor A's discounted future invoice.
        Initialize();
        VerifyDueBeforeDiscountAcrossVendors(1);
    end;

    [Test]
    [HandlerFunctions('DiscountPriorityRequestPageHandler')]
    procedure SummarizedPriorityZeroDueBeforePriorityDiscount()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Even priority-zero vendors' due invoices precede future discounts.
        Initialize();
        VerifyDueBeforeDiscountAcrossVendors(0);
    end;

    [Test]
    procedure SummarizedDueAndDiscountSharePaymentWithinLimit()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Outstanding 40, credit 20 and a discounted 80 share one BANK1 payment.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 40, '', '');
        PostVendorEntry(VendorNo, 'CM1', -20, 'BANK1', '');
        PostDiscountedInvoice(VendorNo, 85);

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 100, '', true, 'PAY001');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK1', 100);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyApplication(GenJournalLine, 'INV2');
        VerifyApplication(GenJournalLine, 'CM1');
    end;

    [Test]
    [HandlerFunctions('PriorityPaymentsRequestPageHandler,SkipLaterPostingsHandler')]
    procedure SummarizedLaterPostingDoesNotExhaustPriorityBudget()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        GenJournalLine: Record "Gen. Journal Line";
        SuggestVendorPayments: Report "Suggest Vendor Payments";
        PriorityVendorNo: Code[20];
        OtherVendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A future posting for a priority vendor cannot consume the 100 available for another vendor.
        Initialize();
        PriorityVendorNo := CreateVendorWithBankAccounts();
        Vendor.Get(PriorityVendorNo);
        Vendor.Validate(Priority, 1);
        Vendor.Modify(true);
        PostVendorEntry(PriorityVendorNo, 'INV1', 100, 'BANK2', '');
        PostVendorEntry(PriorityVendorNo, 'CM1', -100, 'BANK1', '');
        FindPaymentEntry(VendorLedgerEntry, PriorityVendorNo, 'INV1');
        VendorLedgerEntry."Posting Date" := WorkDate() + 1;
        VendorLedgerEntry.Modify();
        OtherVendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(OtherVendorNo, 'INV2', 100, 'BANK1', '');
        CreatePaymentJournal(GenJournalLine);
        Vendor.SetFilter("No.", '%1|%2', PriorityVendorNo, OtherVendorNo);
        SuggestVendorPayments.SetTableView(Vendor);
        SuggestVendorPayments.SetGenJnlLine(GenJournalLine);
        Commit();

        SuggestVendorPayments.RunModal();

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK1', 100);
        GenJournalLine.TestField("Account No.", OtherVendorNo);
        VerifyApplication(GenJournalLine, 'INV2');
        VerifyUnapplied(PriorityVendorNo, 'INV1');
        VerifyUnapplied(PriorityVendorNo, 'CM1');
    end;

    [Test]
    procedure SummarizedVendorsKeepSharedStartingDocumentNo()
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        SuggestVendorPayments: Report "Suggest Vendor Payments";
        FirstVendorNo: Code[20];
        SecondVendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Summarizing two vendors without a balancing account preserves the shared starting number.
        Initialize();

        // [GIVEN] Vendors "V1" and "V2" each have a due invoice and no recipient bank account.
        FirstVendorNo := LibraryPurchase.CreateVendorNo();
        SecondVendorNo := LibraryPurchase.CreateVendorNo();
        PostVendorEntry(FirstVendorNo, 'FIRST', 100, '', '');
        PostVendorEntry(SecondVendorNo, 'SECOND', 200, '', '');
        Vendor.SetFilter("No.", '%1|%2', FirstVendorNo, SecondVendorNo);
        CreatePaymentJournal(GenJournalLine);
        SuggestVendorPayments.SetGenJnlLine(GenJournalLine);
        SuggestVendorPayments.SetTableView(Vendor);
        SuggestVendorPayments.InitializeRequest(
            PaymentDate(), false, 0, true, PaymentDate(), 'PAY001', true,
            "Gen. Journal Account Type"::"Bank Account", '', "Bank Payment Type"::" ");
        SuggestVendorPayments.UseRequestPage(false);

        // [WHEN] Suggest payments with New Doc. No. per Line left off.
        SuggestVendorPayments.RunModal();

        // [THEN] Both vendors can use the same number because applications are scoped by vendor.
        VerifySharedPaymentNumber(GenJournalLine, FirstVendorNo, SecondVendorNo, 'PAY001');
    end;

    [Test]
    [HandlerFunctions('PriorityPaymentsRequestPageHandler')]
    procedure SummarizedUnpaidVendorKeepsAcceptedTolerances()
    var
        Vendor: Record Vendor;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        GenJournalLine: Record "Gen. Journal Line";
        SuggestVendorPayments: Report "Suggest Vendor Payments";
        PriorityVendorNo: Code[20];
        UnpaidVendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Exhausting the budget must not clear accepted tolerances on another vendor's unpaid invoice.
        Initialize();

        // [GIVEN] Vendor "V1" has priority and its invoice consumes the entire available amount.
        PriorityVendorNo := CreateVendorWithBankAccounts();
        Vendor.Get(PriorityVendorNo);
        Vendor.Validate(Priority, 1);
        Vendor.Modify(true);
        PostVendorEntry(PriorityVendorNo, 'FIRST', 100, 'BANK1', '');

        // [GIVEN] Vendor "V2" has a lower priority and accepted tolerances on invoice "I".
        UnpaidVendorNo := CreateVendorWithBankAccounts();
        Vendor.Get(UnpaidVendorNo);
        Vendor.Validate(Priority, 2);
        Vendor.Modify(true);
        PostVendorEntry(UnpaidVendorNo, 'UNPAID', 100, 'BANK1', '');
        FindPaymentEntry(VendorLedgerEntry, UnpaidVendorNo, 'UNPAID');
        VendorLedgerEntry.Validate("Max. Payment Tolerance", -5);
        VendorLedgerEntry.Validate("Accepted Payment Tolerance", -5);
        VendorLedgerEntry.Validate("Accepted Pmt. Disc. Tolerance", true);
        VendorLedgerEntry.Modify(true);
        Vendor.SetFilter("No.", '%1|%2', PriorityVendorNo, UnpaidVendorNo);
        CreatePaymentJournal(GenJournalLine);
        SuggestVendorPayments.SetTableView(Vendor);
        SuggestVendorPayments.SetGenJnlLine(GenJournalLine);
        Commit();

        // [WHEN] Suggest summarized payments by priority with a budget of 100.
        SuggestVendorPayments.RunModal();

        // [THEN] Only "V1" is paid and "I" retains both accepted tolerances.
        VerifyUnpaidEntryTolerances(GenJournalLine, PriorityVendorNo, VendorLedgerEntry);
    end;

    [Test]
    procedure SummarizedPaymentDoesNotUseWithdrawnDiscount()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        GenJournalLine: Record "Gen. Journal Line";
        DiscountChange: Codeunit "ERM Vendor Bank Acc Purch Doc";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A discount withdrawn after selection must not reduce the suggested payment.
        Initialize();

        // [GIVEN] Vendor "V" has a due invoice "I" for 1000 with a discount of 20.
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'DISCOUNT', 1000, 'BANK1', '');
        FindPaymentEntry(VendorLedgerEntry, VendorNo, 'DISCOUNT');
        VendorLedgerEntry.Validate("Pmt. Discount Date", PaymentDate());
        VendorLedgerEntry."Original Pmt. Disc. Possible" := -20;
        VendorLedgerEntry.Validate("Remaining Pmt. Disc. Possible", -20);
        VendorLedgerEntry.Modify(true);
        BindSubscription(DiscountChange);

        // [WHEN] The discount is withdrawn after the report has calculated the payment for "I".
        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '', true, 'PAY001');
        UnbindSubscription(DiscountChange);

        // [THEN] The report must not apply the full invoice against a stale discounted payment.
        VerifyPaymentAfterDiscountWithdrawal(GenJournalLine, VendorLedgerEntry);
    end;

    [Test]
    procedure SummarizedLimitUsesRoundedPaymentAmounts()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
        CurrencyCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Four 0.33 entries would create two rounded LCY payments of 0.67, exceeding 1.33.
        Initialize();
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 3, 3);
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1, 'BANK2', CurrencyCode);
        PostVendorEntry(VendorNo, 'INV2', 1, 'BANK2', CurrencyCode);
        PostVendorEntry(VendorNo, 'INV3', 1, 'BANK1', CurrencyCode);
        PostVendorEntry(VendorNo, 'INV4', 1, 'BANK1', CurrencyCode);

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 1.33, '');

        Assert.RecordCount(GenJournalLine, 2);
        GenJournalLine.CalcSums("Amount (LCY)");
        Assert.AreEqual(1, GenJournalLine."Amount (LCY)", GenJournalLine.FieldCaption("Amount (LCY)"));
        VerifyPayment(GenJournalLine, 'BANK2', 2);
        GenJournalLine.TestField("Amount (LCY)", 0.67);
        VerifyPayment(GenJournalLine, 'BANK1', 1);
        GenJournalLine.TestField("Amount (LCY)", 0.33);
        VerifyApplication(GenJournalLine, 'INV3');
        VerifyUnapplied(VendorNo, 'INV4');
    end;

    [Test]
    procedure SummarizedRejectsNonincrementingStartingNumber()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] InitializeRequest without a request page must not leave the second application ID blank.
        Initialize();
        VendorNo := PostSplitInvoices('');
        Commit();

        asserterror SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '', false, 'PAY');

        Assert.ExpectedError('Starting Document No.');
        VerifyUnapplied(VendorNo, 'INV1');
        VerifyUnapplied(VendorNo, 'INV2');
    end;

    [Test]
    procedure SummarizedRejectsInterveningApplication()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        OtherApplication: Codeunit "ERM Vendor Bank Acc Purch Doc";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An entry claimed between selection and application invalidates the whole payment.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', '');
        PostVendorEntry(VendorNo, 'INV2', 200, 'BANK2', '');
        Commit();
        BindSubscription(OtherApplication);

        asserterror SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        UnbindSubscription(OtherApplication);
        Assert.ExpectedTestFieldError(VendorLedgerEntry.FieldCaption("Applies-to ID"), '');
        VerifyUnapplied(VendorNo, 'INV1');
    end;

    [Test]
    procedure SummarizedRejectsPartialSettlementAfterSelection()
    var
        GenJournalLine: Record "Gen. Journal Line";
        PartialSettlement: Codeunit "ERM Vendor Bank Acc Purch Doc";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The selected amount is stale if another payment settles part of the invoice before grouping.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'PARTIAL', 100, 'BANK2', '');
        Commit();
        BindSubscription(PartialSettlement);

        asserterror SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        UnbindSubscription(PartialSettlement);
        Assert.ExpectedError('Remaining Amount');
        VerifyUnapplied(VendorNo, 'PARTIAL');
    end;

    [Test]
    procedure SummarizedRejectsNewlyHeldEntry()
    var
        GenJournalLine: Record "Gen. Journal Line";
        PutOnHold: Codeunit "ERM Vendor Bank Acc Purch Doc";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An invoice put on hold during suggestion must not be paid.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'HOLD', 100, 'BANK2', '');
        Commit();
        BindSubscription(PutOnHold);

        asserterror SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        UnbindSubscription(PutOnHold);
        Assert.ExpectedError('On Hold');
        VerifyUnapplied(VendorNo, 'HOLD');
    end;

    [Test]
    procedure SummarizedRejectsOccupiedApplicationId()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] PAY001 is already claimed by a payment for the same vendor's other account.
        Initialize();
        VendorNo := PostSplitInvoices('');
        FindPaymentEntry(VendorLedgerEntry, VendorNo, 'INV1');
        VendorLedgerEntry."Applies-to ID" := 'PAY001';
        VendorLedgerEntry.Modify();
        Commit();

        asserterror SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.ExpectedError('PAY001');
        VerifyUnapplied(VendorNo, 'INV2');
    end;

    [Test]
    procedure SummarizedRejectsNegativeAvailableAmount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A negative budget must not be interpreted as unlimited funds.
        Initialize();
        VendorNo := PostSplitInvoices('');
        Commit();

        asserterror SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", -1, '');

        Assert.ExpectedError('Available Amount (LCY)');
        VerifyUnapplied(VendorNo, 'INV1');
        VerifyUnapplied(VendorNo, 'INV2');
    end;

    [Test]
    procedure SummarizedCreditInOtherCurrencyDoesNotHideInvoice()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A larger credit to the same bank account in another currency does not cancel a due invoice.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', LibraryERM.GetCurrencyCode('EUR'));
        PostVendorEntry(VendorNo, 'CM1', -10000, 'BANK2', LibraryERM.GetCurrencyCode('USD'));

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 100);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(VendorNo, 'CM1');
    end;

    [Test]
    procedure SummarizedRefundDoesNotConsumeInvoiceBudget()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An open refund cannot consume the 100 available for an invoice on the same account.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostUnappliedPaymentOrRefund(VendorNo, "Gen. Journal Document Type"::Refund, 'REF1', -20);
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 100, '');

        VerifyOnlyInvoiceIsPaid(GenJournalLine, VendorNo);
    end;

    [Test]
    procedure SummarizedUnappliedPaymentOffsetsInvoice()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An earlier payment of 80 to the same account leaves only 20 to pay.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostUnappliedPaymentOrRefund(VendorNo, "Gen. Journal Document Type"::Payment, 'PMT1', 80);
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        VerifyPaymentOffset(GenJournalLine);
    end;

    [Test]
    procedure SummarizedComputerCheckNoSplit()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A computer check still covers both invoices.
        Initialize();
        VerifySingleCheck("Bank Payment Type"::"Computer Check");
    end;

    [Test]
    procedure SummarizedManualCheckNoSplit()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A manual check still covers both invoices.
        Initialize();
        VerifySingleCheck("Bank Payment Type"::"Manual Check");
    end;

    [Test]
    procedure SummarizedBlankPaymentTypeSplits()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Blank is not a check type and allows separate SEPA payments.
        Initialize();

        SuggestPayments(GenJournalLine, PostSplitInvoices(''), true, "Bank Payment Type"::" ", 0, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyPayment(GenJournalLine, 'BANK1', 500);
    end;

    [Test]
    procedure SummarizedTwoCurrenciesSameAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
        FirstDocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The same recipient still needs separate EUR and USD payments.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1000, 'BANK2', LibraryERM.GetCurrencyCode('EUR'));
        PostVendorEntry(VendorNo, 'INV2', 500, 'BANK2', LibraryERM.GetCurrencyCode('USD'));

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        GenJournalLine.TestField("Currency Code", LibraryERM.GetCurrencyCode('EUR'));
        VerifyApplication(GenJournalLine, 'INV1');
        FirstDocumentNo := GenJournalLine."Document No.";
        VerifyPayment(GenJournalLine, 'BANK2', 500);
        GenJournalLine.TestField("Currency Code", LibraryERM.GetCurrencyCode('USD'));
        VerifyApplication(GenJournalLine, 'INV2');
        Assert.AreNotEqual(FirstDocumentNo, GenJournalLine."Document No.", GenJournalLine.FieldCaption("Document No."));
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure SEPAExportUsesEntryAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        TempBlob: Codeunit "Temp Blob";
        LibraryXPathXMLReader: Codeunit "Library - XPath XML Reader";
        PaymentStream: OutStream;
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The SEPA transfer of 1000 goes to BANK2's IBAN, not the vendor's preferred IBAN.
        Initialize();
        VendorNo := PostSplitInvoices(LibraryERM.GetCurrencyCode('EUR'));
        SetVendorIBAN(VendorNo, 'BANK1', 'DE89370400440532013000');
        SetVendorIBAN(VendorNo, 'BANK2', 'GB82WEST12345698765432');
        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, CreateSEPABankAccount());

        TempBlob.CreateOutStream(PaymentStream);
        XmlPort.Export(XmlPort::"SEPA CT pain.001.001.03", PaymentStream, GenJournalLine);

        LibraryXPathXMLReader.InitializeXml(TempBlob, 'urn:iso:std:iso:20022:tech:xsd:pain.001.001.03');
        LibraryXPathXMLReader.VerifyXmlNodeCountByXPath('//ns:CdtTrfTxInf', 2);
        LibraryXPathXMLReader.VerifyXmlNodeValue('//ns:CdtTrfTxInf[ns:Amt/ns:InstdAmt=1000]/ns:CdtrAcct/ns:Id/ns:IBAN', 'GB82WEST12345698765432');
        LibraryXPathXMLReader.VerifyXmlNodeValue('//ns:CdtTrfTxInf[ns:Amt/ns:InstdAmt=500]/ns:CdtrAcct/ns:Id/ns:IBAN', 'DE89370400440532013000');
    end;

    [Test]
    procedure RemittanceAdviceJournalListsBothLines()
    var
        GenJournalLine: Record "Gen. Journal Line";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Journal remittance advice lists each payment document with its own amount.
        Initialize();
        SuggestPayments(GenJournalLine, PostSplitInvoices(''), true, "Bank Payment Type"::"Electronic Payment", 0, '');

        LibraryReportDataset.RunReportAndLoad(Report::"Remittance Advice - Journal", GenJournalLine, '');

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyRemittanceLine(LibraryReportDataset, GenJournalLine."Document No.", 1000);
        VerifyPayment(GenJournalLine, 'BANK1', 500);
        VerifyRemittanceLine(LibraryReportDataset, GenJournalLine."Document No.", 500);
    end;

    [Test]
    [HandlerFunctions('CreatePaymentHandler')]
    procedure CreatePaymentSplitsPerAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
        FirstDocumentNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Create Payment keeps two payees and their applications separate.
        Initialize();

        // [GIVEN] V has an invoice for BANK2 and an invoice without an explicit account.
        VendorNo := PostSplitInvoices('');

        // [WHEN] Create an electronic payment for both entries.
        CreatePaymentForVendor(GenJournalLine, VendorNo);

        // [THEN] Each invoice is applied to its own payment document.
        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyApplication(GenJournalLine, 'INV1');
        FirstDocumentNo := GenJournalLine."Document No.";
        VerifyPayment(GenJournalLine, 'BANK1', 500);
        VerifyApplication(GenJournalLine, 'INV2');
        Assert.AreNotEqual(FirstDocumentNo, GenJournalLine."Document No.", GenJournalLine.FieldCaption("Document No."));
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreatePaymentHandler')]
    procedure CreatePaymentNetsOnlyPositiveAccountGroups()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Credits net against the same payee, and a zero group remains unapplied.
        Initialize();

        // [GIVEN] V has a credit before an invoice on BANK2 and a fully offset preferred-account invoice.
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'CM1', -200, 'BANK2', '');
        PostVendorEntry(VendorNo, 'INV1', 700, 'BANK2', '');
        PostVendorEntry(VendorNo, 'INV2', 300, '', '');
        PostVendorEntry(VendorNo, 'CM2', -300, 'BANK1', '');

        // [WHEN] Create Payment processes all four entries.
        CreatePaymentForVendor(GenJournalLine, VendorNo);

        // [THEN] Only the two BANK2 entries are applied.
        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 500);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyApplication(GenJournalLine, 'CM1');
        VerifyUnapplied(VendorNo, 'INV2');
        VerifyUnapplied(VendorNo, 'CM2');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreatePaymentHandler')]
    procedure CreatePaymentDoesNotPayOpenRefund()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A refund selected after an invoice must not suppress or increase the payment.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', '');
        PostUnappliedPaymentOrRefund(VendorNo, "Gen. Journal Document Type"::Refund, 'REF1', -20);

        CreatePaymentForVendor(GenJournalLine, VendorNo);

        VerifyOnlyInvoiceIsPaid(GenJournalLine, VendorNo);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CreatePaymentHandler')]
    procedure CreatePaymentNetsSelectedPaymentAgainstInvoice()
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A payment selected after an invoice also reduces the amount to pay.
        Initialize();
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', '');
        PostUnappliedPaymentOrRefund(VendorNo, "Gen. Journal Document Type"::Payment, 'PMT1', 80);

        CreatePaymentForVendor(GenJournalLine, VendorNo);

        VerifyPaymentOffset(GenJournalLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure EmptyApplicationKeepsManualRecipient()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Selecting a document type without applying an entry is not a cleared application.
        Initialize();
        CreatePaymentLine(GenJournalLine, CreateVendorWithBankAccounts());
        GenJournalLine.Validate("Recipient Bank Account", 'BANK2');
        GenJournalLine.Modify(true);

        GenJournalLine.Validate("Applies-to Doc. Type", GenJournalLine."Applies-to Doc. Type"::Invoice);

        GenJournalLine.TestField("Recipient Bank Account", 'BANK2');
    end;

    [Test]
    procedure AppliesToDocNoTakesEntryAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A payment uses the applied invoice's account instead of the preferred account.
        Initialize();

        // [WHEN] Apply a payment for V to the invoice with BANK2.
        ApplyPaymentToInvoice(GenJournalLine);

        // [THEN] The payment goes to BANK2.
        Assert.AreEqual('BANK2', GenJournalLine."Recipient Bank Account", GenJournalLine.FieldCaption("Recipient Bank Account"));
    end;

    [Test]
    procedure AppliesToIdTakesFirstEntryAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Two invoices with the same account need no warning.
        Initialize();

        // [WHEN] Apply a payment to two BANK2 invoices.
        ApplyPaymentById(GenJournalLine, 'BANK2', 'BANK2');

        // [THEN] BANK2 is selected without sending a notification.
        Assert.AreEqual('BANK2', GenJournalLine."Recipient Bank Account", GenJournalLine.FieldCaption("Recipient Bank Account"));
    end;

    [Test]
    [HandlerFunctions('AccountNotificationHandler')]
    procedure AppliesToIdMixedSendsNotification()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The first entry determines the payment account even when a later entry disagrees.
        Initialize();

        // [WHEN] Apply the payment to invoices for BANK2 and BANK3 in entry order.
        ApplyPaymentById(GenJournalLine, 'BANK2', 'BANK3');

        // [THEN] The warning identifies the selected account.
        VerifyAccountNotification(GenJournalLine, 'BANK2', '0f2a12c0-53c4-4e78-9520-31d0643947e6', 'BANK2');
    end;

    [Test]
    [HandlerFunctions('AccountNotificationHandler')]
    procedure AppliesToIdFirstEntryBlankKeepsLineAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A blank first entry does not let a later account override the line.
        Initialize();

        // [WHEN] Apply a payment to a blank-account invoice followed by a BANK2 invoice.
        ApplyPaymentById(GenJournalLine, '', 'BANK2');

        // [THEN] Keep BANK1 and warn about the mismatch.
        VerifyAccountNotification(GenJournalLine, 'BANK1', '0f2a12c0-53c4-4e78-9520-31d0643947e6', 'BANK1');
    end;

    [Test]
    procedure ClearApplicationRestoresPreferred()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Clearing an application restores the vendor's preferred account.
        Initialize();

        // [GIVEN] A payment for V applied to an invoice with BANK2.
        ApplyPaymentToInvoice(GenJournalLine);
        GenJournalLine.Modify(true);

        // [WHEN] Remove the invoice from the payment.
        GenJournalLine.Validate("Applies-to Doc. No.", '');

        // [THEN] V's preferred account is restored.
        Assert.AreEqual('BANK1', GenJournalLine."Recipient Bank Account", GenJournalLine.FieldCaption("Recipient Bank Account"));
    end;

    [Test]
    [HandlerFunctions('AccountNotificationHandler')]
    procedure ChangeAccountOnAppliedLineNotifies()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A different recipient is allowed but the payment warns about the invoice's account.
        Initialize();

        // [GIVEN] A payment applied to the BANK2 invoice.
        ApplyPaymentToInvoice(GenJournalLine);
        GenJournalLine.Modify(true);

        // [WHEN] Choose BANK1 instead.
        GenJournalLine.Validate("Recipient Bank Account", 'BANK1');

        // [THEN] BANK1 is kept and the notification names BANK2.
        VerifyAccountNotification(GenJournalLine, 'BANK1', '92d1ff3d-7f9e-460b-8745-73fbdf21308b', 'BANK2');
    end;

    [Test]
    [HandlerFunctions('AccountNotificationHandler')]
    procedure HiddenValidationSkipsRecipientAccountWarning()
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Only a visible recipient change warns about an applied account mismatch.
        Initialize();

        // [GIVEN] A payment applied to two BANK2 invoices for V.
        ApplyPaymentById(GenJournalLine, 'BANK2', 'BANK2');
        GenJournalLine.Modify(true);

        // [WHEN] Validate BANK1 with validation dialogs hidden.
        GenJournalLine.SetHideValidation(true);
        GenJournalLine.Validate("Recipient Bank Account", 'BANK1');

        // [THEN] No warning was sent.
        LibraryVariableStorage.AssertEmpty();

        // [WHEN] The user selects BANK3 with validation dialogs enabled again.
        GenJournalLine.SetHideValidation(false);
        GenJournalLine.Validate("Recipient Bank Account", 'BANK3');

        // [THEN] The warning identifies the applied account.
        VerifyAccountNotification(GenJournalLine, 'BANK3', '92d1ff3d-7f9e-460b-8745-73fbdf21308b', 'BANK2');
    end;

    [Test]
    procedure MutingMixedAccountWarningKeepsFirstAccount()
    var
        GenJournalLine: Record "Gen. Journal Line";
        MyNotifications: Record "My Notifications";
        VendorBankAccount: Codeunit "Vendor Bank Account";
        AccountNotification: Notification;
        WasEnabled: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Don't show again suppresses the warning without changing account selection.
        Initialize();
        AccountNotification.Id := '0f2a12c0-53c4-4e78-9520-31d0643947e6';
        WasEnabled := MyNotifications.IsEnabled(AccountNotification.Id);
        VendorBankAccount.DisableAccountNotification(AccountNotification);

        ApplyPaymentById(GenJournalLine, 'BANK2', 'BANK3');

        GenJournalLine.TestField("Recipient Bank Account", 'BANK2');
        Assert.IsFalse(MyNotifications.IsEnabled(AccountNotification.Id), 'The warning is still enabled.');
        MyNotifications.SetStatus(AccountNotification.Id, WasEnabled);
    end;

#if not CLEAN30
    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure KeyOffApplicationUnchanged()
    var
        GenJournalLine: Record "Gen. Journal Line";
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] With the feature off, W1 manual application leaves the preferred account unchanged.
        Initialize();
        LibraryVendorBankAccFeat.SetEnabled(false);

        // [WHEN] Apply the payment to an invoice with BANK2.
        ApplyPaymentToInvoice(GenJournalLine);

        // [THEN] Only ES and NL already take the account from the applied entry.
        if EnvironmentInformation.GetApplicationFamily() in ['ES', 'NL'] then
            GenJournalLine.TestField("Recipient Bank Account", 'BANK2')
        else
            GenJournalLine.TestField("Recipient Bank Account", 'BANK1');
    end;
#endif

    [Test]
    [HandlerFunctions('UpdatePostedInvoiceAccountHandler')]
    procedure PostedInvoiceUpdateSyncsVLE()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PostedPurchaseInvoice: TestPage "Posted Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Updating only the bank account on a posted invoice also changes its open entry.
        Initialize();

        // [GIVEN] A posted invoice for BANK1.
        PostInvoiceWithBankAccount(PurchInvHeader, 'BANK1');
        PostedPurchaseInvoice.OpenView();
        PostedPurchaseInvoice.GoToRecord(PurchInvHeader);

        // [WHEN] Choose BANK2 in Update Document.
        PostedPurchaseInvoice."Update Document".Invoke();
        PostedPurchaseInvoice.Close();

        // [THEN] Both records identify BANK2.
        VerifyPostedInvoiceAccount(PurchInvHeader, 'BANK2');
    end;

    [Test]
    procedure VendEntryEditSyncsPostedInvoice()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Changing the recipient on a ledger entry updates its posted invoice.
        Initialize();

        // [GIVEN] The invoice and its open ledger entry use BANK1.
        PostInvoiceWithBankAccount(PurchInvHeader, 'BANK1');
        VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No.");

        // [WHEN] Change the entry to BANK2.
        VendorLedgerEntry.Validate("Recipient Bank Account", 'BANK2');
        Codeunit.Run(Codeunit::"Vend. Entry-Edit", VendorLedgerEntry);

        // [THEN] The posted invoice reflects the ledger change.
        VerifyPostedInvoiceAccount(PurchInvHeader, 'BANK2');
    end;

    [Test]
    procedure UnrelatedPostedEditKeepsEntryAccount()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] An unrelated edit must not replace a pre-existing payment destination.
        Initialize();

        // [GIVEN] An invoice without a selected account whose entry already has BANK2.
        PostInvoiceWithBankAccount(PurchInvHeader, '');
        VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No.");
        VendorLedgerEntry.Validate("Recipient Bank Account", 'BANK2');
        VendorLedgerEntry.Modify();

        // [WHEN] Change only the posting description.
        PurchInvHeader."Posting Description" := 'Updated';
        Codeunit.Run(Codeunit::"Purch. Inv. Header - Edit", PurchInvHeader);

        // [THEN] The entry retains its recipient.
        VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No.");
        Assert.AreEqual('BANK2', VendorLedgerEntry."Recipient Bank Account", VendorLedgerEntry.FieldCaption("Recipient Bank Account"));
    end;

    [Test]
    [HandlerFunctions('EditStalePostedInvoiceHandler')]
    procedure StaleDescriptionEditKeepsNewerRecipient()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PostedPurchaseInvoice: TestPage "Posted Purchase Invoice";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Saving a description must not undo a ledger edit made while the update page was open.
        Initialize();
        PostInvoiceWithBankAccount(PurchInvHeader, 'BANK1');
        PostedPurchaseInvoice.OpenView();
        PostedPurchaseInvoice.GoToRecord(PurchInvHeader);

        PostedPurchaseInvoice."Update Document".Invoke();
        PostedPurchaseInvoice.Close();

        VerifyPostedInvoiceAccount(PurchInvHeader, 'BANK2');
        PurchInvHeader.Find();
        PurchInvHeader.TestField("Posting Description", 'Updated');
    end;

    [Test]
    procedure StaleRecipientEditRejectsConflict()
    var
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchInvHeaderEdit: Codeunit "Purch. Inv. Header - Edit";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Clearing an account from an outdated copy must not silently replace a new choice.
        Initialize();
        PostInvoiceWithBankAccount(PurchInvHeader, 'BANK1');
        PurchInvHeaderEdit.SetOriginalVendorBankAccount(PurchInvHeader."Vendor Bank Account Code");
        ChangePostedEntryAccount(PurchInvHeader);
        Commit();

        PurchInvHeader.Validate("Vendor Bank Account Code", '');
        asserterror PurchInvHeaderEdit.Run(PurchInvHeader);

        Assert.ExpectedError('vendor bank account has changed');
        VerifyPostedInvoiceAccount(PurchInvHeader, 'BANK2');
    end;

    [Test]
    procedure DeleteBankAccountUsedOnOpenDocFails()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A selected bank account cannot be deleted while a purchase document uses it.
        Initialize();

        // [GIVEN] V's BANK2 is selected on an unposted invoice.
        CreateInvoiceWithSelectedAccount(PurchaseHeader);
        VendorBankAccount.Get(PurchaseHeader."Pay-to Vendor No.", 'BANK2');

        // [WHEN] Try deleting that account.
        asserterror VendorBankAccount.Delete(true);

        // [THEN] The open document prevents deletion.
        Assert.ExpectedError('You cannot delete this bank account because it is used on one or more purchase documents.');
        Assert.ExpectedErrorCode('Dialog');
    end;

#if not CLEAN30
    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure DeleteBankAccountKeyOffAllowed()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The hidden W1 account does not block deletion when the feature is disabled.
        Initialize();

        // [GIVEN] An unposted invoice with the W1 field populated but ignored.
        LibraryVendorBankAccFeat.SetEnabled(false);
        CreateInvoiceWithSelectedAccount(PurchaseHeader);
        VendorBankAccount.Get(PurchaseHeader."Pay-to Vendor No.", 'BANK2');

        // [WHEN] Delete BANK2.
        VendorBankAccount.Delete(true);

        // [THEN] The account is gone.
        Assert.IsFalse(VendorBankAccount.Get(PurchaseHeader."Pay-to Vendor No.", 'BANK2'), 'The account was not deleted.');
    end;
#endif

    [Test]
    procedure SetVendorBankAccountSetsField()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorBankAccount: Codeunit "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A caller can select the pay-to vendor's non-preferred account on an open invoice.
        Initialize();

        // [GIVEN] V has a second bank account BANK2.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, CreateVendorWithBankAccounts());

        // [WHEN] Set the invoice account programmatically.
        VendorBankAccount.SetVendorBankAccount(PurchaseHeader, 'BANK2');

        // [THEN] The account is saved without a separate Modify call.
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Assert.AreEqual('BANK2', PurchaseHeader."Vendor Bank Account Code", PurchaseHeader.FieldCaption("Vendor Bank Account Code"));
    end;

#if not CLEAN30
    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure SetVendorBankAccountKeyOffFails()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorBankAccount: Codeunit "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] A caller cannot silently set an account that posting will ignore.
        Initialize();

        // [GIVEN] The feature is disabled.
        LibraryVendorBankAccFeat.SetEnabled(false);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, CreateVendorWithBankAccounts());

        // [WHEN] Try to select BANK2.
        asserterror VendorBankAccount.SetVendorBankAccount(PurchaseHeader, 'BANK2');

        // [THEN] The caller is directed to Feature Management.
        Assert.ExpectedError('Turn on the feature update "Invoice-specific vendor bank accounts" on the Feature Management page to store a vendor bank account on purchase documents.');
        Assert.ExpectedErrorCode('Dialog');
    end;
#endif

    [Test]
    procedure SetVendorBankAccountReleasedFails()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorBankAccount: Codeunit "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The public setter requires an open document.
        Initialize();

        // [GIVEN] V's invoice is released.
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, CreateVendorWithBankAccounts());
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [WHEN] Try to select BANK2.
        asserterror VendorBankAccount.SetVendorBankAccount(PurchaseHeader, 'BANK2');

        // [THEN] The document status prevents the change.
        Assert.ExpectedError(PurchaseHeader.FieldCaption(Status));
        Assert.ExpectedErrorCode('TestField');
    end;

    [Test]
    procedure SetVendorBankAccountOtherVendorsAccountFails()
    var
        PurchaseHeader: Record "Purchase Header";
        VendorBankAccount: Codeunit "Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The bank account must belong to the pay-to vendor.
        Initialize();

        // [GIVEN] The invoice belongs to V, but ONLYW is registered for W.
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, CreateVendorWithBankAccounts());
        CreateVendorBankAccount(LibraryPurchase.CreateVendorNo(), 'ONLYW');

        // [WHEN] Try to select W's account.
        asserterror VendorBankAccount.SetVendorBankAccount(PurchaseHeader, 'ONLYW');

        // [THEN] The pay-to vendor relation rejects the code.
        Assert.ExpectedError('ONLYW');
        Assert.ExpectedErrorCode('DB:RecordNotFound');
    end;

    [Test]
    procedure UpgradeUpdateDataSetsTagNoData()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        EnvironmentInformation: Codeunit "Environment Information";
        VendorBankAccUpgrade: Codeunit "Vendor Bank Acc. Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
        ExpectedDefault: Enum "Default Vendor Bank Account";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The data update sets the country default even without local accounts to migrate.
        Initialize();

        // [GIVEN] The company has not run this update.
        RemoveVendorBankAccountUpgradeTag();
        case EnvironmentInformation.GetApplicationFamily() of
            'CH', 'ES', 'NL':
                ExpectedDefault := ExpectedDefault::"Preferred Account";
            'IT':
                ExpectedDefault := ExpectedDefault::"Preferred or First Account";
            else
                ExpectedDefault := ExpectedDefault::Blank;
        end;

        // [WHEN] Run the data update.
        VendorBankAccUpgrade.UpdateData();

        // [THEN] The company is tagged and the setup has the expected default.
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetInvoiceSpecificVendorBankAccountUpgradeTag()), 'Missing company upgrade tag.');
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.TestField("Default Vendor Bank Account", ExpectedDefault);
    end;

    [Test]
    procedure UpgradeUpdateDataIsIdempotent()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VendorBankAccUpgrade: Codeunit "Vendor Bank Acc. Upgrade";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] Running the update again does not reset a company's later choice.
        Initialize();

        // [GIVEN] Setup has been changed after the first run.
        RemoveVendorBankAccountUpgradeTag();
        VendorBankAccUpgrade.UpdateData();
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");

        // [WHEN] The version upgrade calls the same routine.
        VendorBankAccUpgrade.UpdateData();

        // [THEN] The company's choice is preserved.
        PurchasesPayablesSetup.Get();
        Assert.AreEqual("Default Vendor Bank Account"::"Preferred Account", PurchasesPayablesSetup."Default Vendor Bank Account", PurchasesPayablesSetup.TableCaption());
    end;

    local procedure RemoveVendorBankAccountUpgradeTag()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetInvoiceSpecificVendorBankAccountUpgradeTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(UpgradeTagDefinitions.GetInvoiceSpecificVendorBankAccountUpgradeTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure Initialize()
    begin
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        LibrarySetupStorage.SavePurchasesSetup();
#if not CLEAN30
        Clear(LibraryVendorBankAccFeat);
        LibraryVendorBankAccFeat.SetEnabled(true);
        BindSubscription(LibraryVendorBankAccFeat);
#endif
    end;

    local procedure CreateInvoiceWithSelectedAccount(var PurchaseHeader: Record "Purchase Header")
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, CreateVendorWithBankAccounts());
        SelectBankAccount(PurchaseHeader, 'BANK2');
    end;

    local procedure PostInvoiceWithBankAccount(var PurchInvHeader: Record "Purch. Inv. Header"; AccountCode: Code[20])
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(PurchaseHeader, CreateVendorWithBankAccounts());
        SelectBankAccount(PurchaseHeader, AccountCode);
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true));
    end;

    local procedure VerifyPostedInvoiceAccount(PurchInvHeader: Record "Purch. Inv. Header"; ExpectedAccount: Code[20])
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        PurchInvHeader.Get(PurchInvHeader."No.");
        VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No.");
        Assert.AreEqual(ExpectedAccount, PurchInvHeader."Vendor Bank Account Code", PurchInvHeader.TableCaption());
        Assert.AreEqual(ExpectedAccount, VendorLedgerEntry."Recipient Bank Account", VendorLedgerEntry.TableCaption());
    end;

    local procedure CreatePrepaymentOrder(var PurchaseHeader: Record "Purchase Header")
    var
        GLAccount: Record "G/L Account";
        PurchaseLine: Record "Purchase Line";
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        EnvironmentInformation: Codeunit "Environment Information";
        PurchaseHeaderRef: RecordRef;
        VendorNo: Code[20];
        PrepaymentTotal: Decimal;
    begin
        PurchasesPayablesSetup.Get();
        if PurchasesPayablesSetup."Posted Prepmt. Inv. Nos." = '' then begin
            PurchasesPayablesSetup.Validate("Posted Prepmt. Inv. Nos.", LibraryERM.CreateNoSeriesCode());
            PurchasesPayablesSetup.Modify(true);
        end;
        LibraryPurchase.CreatePrepaymentVATSetup(GLAccount, PurchaseLine."VAT Calculation Type"::"Normal VAT");
        VendorNo := LibraryPurchase.CreateVendorWithBusPostingGroups(GLAccount."Gen. Bus. Posting Group", GLAccount."VAT Bus. Posting Group");
        CreateVendorBankAccount(VendorNo, 'BANK2');
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, VendorNo);
        PurchaseHeader.Validate("Prepayment %", 100);
        PurchaseHeader.Validate("Prepayment Due Date", PurchaseHeader."Posting Date");
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        if EnvironmentInformation.GetApplicationFamily() = 'IT' then begin
            // Italy requires the VAT-inclusive prepayment in the local Check Total field.
            PrepaymentTotal := PurchaseLine."Prepmt. Line Amount";
            if not PurchaseHeader."Prices Including VAT" then
                PrepaymentTotal := Round(PrepaymentTotal * (1 + PurchaseLine."Prepayment VAT %" / 100));
            PurchaseHeaderRef.GetTable(PurchaseHeader);
            PurchaseHeaderRef.Field(12103).Validate(PrepaymentTotal);
            PurchaseHeaderRef.SetTable(PurchaseHeader);
        end;
    end;

    local procedure CreateVendorBankAccount(VendorNo: Code[20]; AccountCode: Code[20])
    var
        VendorBankAccount: Record "Vendor Bank Account";
        EnvironmentInformation: Codeunit "Environment Information";
        VendorBankAccountRef: RecordRef;
    begin
        if EnvironmentInformation.GetApplicationFamily() = 'CH' then begin
            // Match the preferred account's Bank Payment Domestic form; the Swiss ESR default requires a reference.
            VendorBankAccountRef.GetTable(VendorBankAccount);
            VendorBankAccountRef.Field(3010542).Validate(3);
            VendorBankAccountRef.SetTable(VendorBankAccount);
        end;
        VendorBankAccount.Validate("Vendor No.", VendorNo);
        VendorBankAccount.Validate(Code, AccountCode);
        VendorBankAccount.Insert(true);
    end;

    local procedure CreateVendorWithBankAccounts() VendorNo: Code[20]
    begin
        VendorNo := CreateVendorWithPreferredAccount('BANK1');
        CreateVendorBankAccount(VendorNo, 'BANK2');
    end;

    local procedure CreateVendorWithPreferredAccount(AccountCode: Code[20]): Code[20]
    var
        Vendor: Record Vendor;
        VendorBankAccount: Record "Vendor Bank Account";
        LibraryPaymentExport: Codeunit "Library - Payment Export";
    begin
        // The export library also sets the local prerequisites for electronic payments.
        LibraryPaymentExport.CreateVendorWithBankAccount(Vendor);
        VendorBankAccount.Get(Vendor."No.", Vendor."Preferred Bank Account Code");
        VendorBankAccount.Rename(Vendor."No.", AccountCode);
        Vendor.Get(Vendor."No.");
        Vendor.TestField("Preferred Bank Account Code", AccountCode);
        exit(Vendor."No.");
    end;

    local procedure SelectBankAccount(var PurchaseHeader: Record "Purchase Header"; AccountCode: Code[20])
    begin
        PurchaseHeader.Validate("Vendor Bank Account Code", AccountCode);
        PurchaseHeader.Modify(true);
    end;

    local procedure SetDefaultVendorBankAccount(DefaultVendorBankAccount: Enum "Default Vendor Bank Account")
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
    begin
        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Default Vendor Bank Account", DefaultVendorBankAccount);
        PurchasesPayablesSetup.Modify(true);
    end;

    local procedure VerifyRecipientBankAccount(VendorNo: Code[20]; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]; ExpectedAccount: Code[20])
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        LibraryERM.FindVendorLedgerEntry(VendorLedgerEntry, DocumentType, DocumentNo);
        Assert.AreEqual(ExpectedAccount, VendorLedgerEntry."Recipient Bank Account", VendorLedgerEntry.FieldCaption("Recipient Bank Account"));
    end;

    local procedure VerifyPostedAndArchivedAccounts(OrderNo: Code[20]; PostedInvoiceNo: Code[20]; PostedCreditMemoNo: Code[20]; ExpectedAccount: Code[20])
    var
        PurchaseHeaderArchive: Record "Purchase Header Archive";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        PurchInvHeader: Record "Purch. Inv. Header";
        PurchCrMemoHdr: Record "Purch. Cr. Memo Hdr.";
    begin
        PurchaseHeaderArchive.SetRange("Document Type", PurchaseHeaderArchive."Document Type"::Order);
        PurchaseHeaderArchive.SetRange("No.", OrderNo);
        PurchaseHeaderArchive.FindFirst();
        Assert.AreEqual(ExpectedAccount, PurchaseHeaderArchive."Vendor Bank Account Code", PurchaseHeaderArchive.TableCaption());
        PurchRcptHeader.SetRange("Order No.", OrderNo);
        PurchRcptHeader.FindFirst();
        Assert.AreEqual(ExpectedAccount, PurchRcptHeader."Vendor Bank Account Code", PurchRcptHeader.TableCaption());
        PurchInvHeader.Get(PostedInvoiceNo);
        Assert.AreEqual(ExpectedAccount, PurchInvHeader."Vendor Bank Account Code", PurchInvHeader.TableCaption());
        PurchCrMemoHdr.Get(PostedCreditMemoNo);
        Assert.AreEqual(ExpectedAccount, PurchCrMemoHdr."Vendor Bank Account Code", PurchCrMemoHdr.TableCaption());
    end;

    local procedure PostSplitInvoices(CurrencyCode: Code[10]) VendorNo: Code[20]
    begin
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1000, 'BANK2', CurrencyCode);
        PostVendorEntry(VendorNo, 'INV2', 500, '', CurrencyCode);
    end;

    local procedure PostUnappliedPaymentOrRefund(VendorNo: Code[20]; DocumentType: Enum "Gen. Journal Document Type"; ExternalDocumentNo: Code[35]; Amount: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
        LibraryJournals: Codeunit "Library - Journals";
    begin
        LibraryJournals.CreateGenJournalLineWithBatch(GenJournalLine, DocumentType, GenJournalLine."Account Type"::Vendor, VendorNo, Amount);
        GenJournalLine.Validate("External Document No.", ExternalDocumentNo);
        GenJournalLine.Validate("Recipient Bank Account", 'BANK2');
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure VerifyPaymentOffset(var GenJournalLine: Record "Gen. Journal Line")
    begin
        Assert.RecordCount(GenJournalLine, 1);
        GenJournalLine.FindFirst();
        GenJournalLine.TestField(Amount, 20);
        GenJournalLine.TestField("Recipient Bank Account", 'BANK2');
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyApplication(GenJournalLine, 'PMT1');
    end;

    local procedure VerifyOnlyInvoiceIsPaid(var GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20])
    begin
        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 100);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(VendorNo, 'REF1');
    end;

    local procedure PostVendorEntry(VendorNo: Code[20]; ExternalDocumentNo: Code[35]; PaymentAmount: Decimal; AccountCode: Code[20]; CurrencyCode: Code[10])
    var
        GenJournalLine: Record "Gen. Journal Line";
        PaymentTerms: Record "Payment Terms";
        LibraryJournals: Codeunit "Library - Journals";
        DocumentType: Enum "Gen. Journal Document Type";
    begin
        if PaymentAmount < 0 then
            DocumentType := DocumentType::"Credit Memo"
        else
            DocumentType := DocumentType::Invoice;
        LibraryJournals.CreateGenJournalLineWithBatch(GenJournalLine, DocumentType, GenJournalLine."Account Type"::Vendor, VendorNo, -PaymentAmount);
        GenJournalLine.Validate("External Document No.", ExternalDocumentNo);
        LibraryERM.CreatePaymentTerms(PaymentTerms);
        GenJournalLine.Validate("Payment Terms Code", PaymentTerms.Code);
        GenJournalLine.Validate("Due Date", WorkDate());
        GenJournalLine.Validate("Currency Code", CurrencyCode);
        GenJournalLine.Validate("Recipient Bank Account", AccountCode);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
    end;

    local procedure SuggestPayments(var GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20]; Summarize: Boolean; BankPaymentType: Enum "Bank Payment Type"; AvailableAmount: Decimal; BankAccountNo: Code[20])
    begin
        SuggestPayments(GenJournalLine, VendorNo, Summarize, BankPaymentType, AvailableAmount, BankAccountNo, false, 'PAY001');
    end;

    local procedure PostDiscountedInvoice(VendorNo: Code[20]; Amount: Decimal)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        PostVendorEntry(VendorNo, 'INV2', Amount, 'BANK1', '');
        FindPaymentEntry(VendorLedgerEntry, VendorNo, 'INV2');
        VendorLedgerEntry."Due Date" := PaymentDate() + 1;
        VendorLedgerEntry."Pmt. Discount Date" := PaymentDate();
        VendorLedgerEntry."Original Pmt. Disc. Possible" := -5;
        VendorLedgerEntry."Remaining Pmt. Disc. Possible" := -5;
        VendorLedgerEntry.Modify();
    end;

    local procedure VerifyDueBeforeDiscountAcrossVendors(DueVendorPriority: Integer)
    var
        Vendor: Record Vendor;
        GenJournalLine: Record "Gen. Journal Line";
        SuggestVendorPayments: Report "Suggest Vendor Payments";
        DiscountVendorNo: Code[20];
        DueVendorNo: Code[20];
    begin
        Vendor.SetFilter("No.", '%1|%2', CreateVendorWithBankAccounts(), CreateVendorWithBankAccounts());
        Vendor.FindFirst();
        DiscountVendorNo := Vendor."No.";
        Vendor.Validate(Priority, 1);
        Vendor.Modify(true);
        Vendor.FindLast();
        DueVendorNo := Vendor."No.";
        Vendor.Validate(Priority, DueVendorPriority);
        Vendor.Modify(true);
        PostDiscountedInvoice(DiscountVendorNo, 105);
        PostVendorEntry(DueVendorNo, 'INV1', 100, 'BANK2', '');
        CreatePaymentJournal(GenJournalLine);
        SuggestVendorPayments.SetTableView(Vendor);
        SuggestVendorPayments.SetGenJnlLine(GenJournalLine);
        Commit();

        SuggestVendorPayments.RunModal();

        Assert.RecordCount(GenJournalLine, 1);
        GenJournalLine.FindFirst();
        GenJournalLine.TestField("Account No.", DueVendorNo);
        VerifyPayment(GenJournalLine, 'BANK2', 100);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(DiscountVendorNo, 'INV2');
    end;

    local procedure PaymentDate(): Date
    begin
        if WorkDate() < Today() then
            exit(Today());
        exit(WorkDate());
    end;

    local procedure CreatePaymentJournal(var GenJournalLine: Record "Gen. Journal Line")
    var
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, LibraryPurchase.SelectPmtJnlTemplate());
        GenJournalLine.Validate("Journal Template Name", GenJournalBatch."Journal Template Name");
        GenJournalLine.Validate("Journal Batch Name", GenJournalBatch.Name);
        GenJournalLine.SetRange("Journal Template Name", GenJournalBatch."Journal Template Name");
        GenJournalLine.SetRange("Journal Batch Name", GenJournalBatch.Name);
    end;

    local procedure CreatePaymentForVendor(var GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20])
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        CreatePayment: Page "Create Payment";
    begin
        CreatePaymentJournal(GenJournalLine);
        LibraryVariableStorage.Enqueue(GenJournalLine."Journal Template Name");
        LibraryVariableStorage.Enqueue(GenJournalLine."Journal Batch Name");
        LibraryVariableStorage.Enqueue(LibraryERM.CreateBankAccountNo());
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetRange(Open, true);
        Assert.IsTrue(CreatePayment.RunModal() = Action::OK, 'Create Payment was cancelled.');
        CreatePayment.MakeGenJnlLines(VendorLedgerEntry);
    end;

    local procedure CreatePaymentLine(var GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20])
    begin
        CreatePaymentJournal(GenJournalLine);
        LibraryERM.CreateGeneralJnlLine(
            GenJournalLine, GenJournalLine."Journal Template Name", GenJournalLine."Journal Batch Name",
            GenJournalLine."Document Type"::Payment, GenJournalLine."Account Type"::Vendor, VendorNo, 0);
    end;

    local procedure ApplyPaymentToInvoice(var GenJournalLine: Record "Gen. Journal Line")
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorNo: Code[20];
    begin
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 100, 'BANK2', '');
        FindPaymentEntry(VendorLedgerEntry, VendorNo, 'INV1');
        CreatePaymentLine(GenJournalLine, VendorNo);
        GenJournalLine.Validate("Applies-to Doc. Type", VendorLedgerEntry."Document Type");
        GenJournalLine.Validate("Applies-to Doc. No.", VendorLedgerEntry."Document No.");
    end;

    local procedure ApplyPaymentById(var GenJournalLine: Record "Gen. Journal Line"; FirstAccount: Code[20]; SecondAccount: Code[20])
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        VendorNo: Code[20];
    begin
        VendorNo := CreateVendorWithBankAccounts();
        CreateVendorBankAccount(VendorNo, 'BANK3');
        PostVendorEntry(VendorNo, 'INV1', 100, FirstAccount, '');
        PostVendorEntry(VendorNo, 'INV2', 200, SecondAccount, '');
        CreatePaymentLine(GenJournalLine, VendorNo);
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.ModifyAll("Applies-to ID", GenJournalLine."Document No.");
        GenJournalLine.Validate("Applies-to ID", GenJournalLine."Document No.");
    end;

    local procedure VerifyAccountNotification(GenJournalLine: Record "Gen. Journal Line"; ExpectedAccount: Code[20]; NotificationId: Guid; AccountInMessage: Code[20])
    begin
        Assert.AreEqual(ExpectedAccount, GenJournalLine."Recipient Bank Account", GenJournalLine.FieldCaption("Recipient Bank Account"));
        Assert.AreEqual(Format(NotificationId), LibraryVariableStorage.DequeueText(), 'Incorrect notification.');
        Assert.IsTrue(StrPos(LibraryVariableStorage.DequeueText(), AccountInMessage) > 0, 'The notification must identify the bank account.');
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure SuggestPayments(var GenJournalLine: Record "Gen. Journal Line"; VendorNo: Code[20]; Summarize: Boolean; BankPaymentType: Enum "Bank Payment Type"; AvailableAmount: Decimal; BankAccountNo: Code[20]; FindPaymentDiscounts: Boolean; StartingDocumentNo: Code[20])
    var
        Vendor: Record Vendor;
        SuggestVendorPayments: Report "Suggest Vendor Payments";
    begin
        CreatePaymentJournal(GenJournalLine);
        Vendor.SetRange("No.", VendorNo);
        SuggestVendorPayments.SetTableView(Vendor);
        SuggestVendorPayments.SetGenJnlLine(GenJournalLine);
        SuggestVendorPayments.UseRequestPage(false);
        SuggestVendorPayments.InitializeRequest(
            PaymentDate(), FindPaymentDiscounts, AvailableAmount, true, PaymentDate(), StartingDocumentNo, Summarize,
            GenJournalLine."Bal. Account Type"::"Bank Account", BankAccountNo, BankPaymentType);
        SuggestVendorPayments.RunModal();
    end;

    local procedure VerifyPaymentAfterDiscountWithdrawal(var GenJournalLine: Record "Gen. Journal Line"; VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        UnexpectedPaymentErr: Label 'After discount withdrawal, expected 1000 or no application. Suggested %1; amount to apply %2.', Comment = '%1 = suggested payment amount, %2 = amount to apply';
    begin
        VendorLedgerEntry.Get(VendorLedgerEntry."Entry No.");
        Assert.AreEqual(0, VendorLedgerEntry."Remaining Pmt. Disc. Possible", 'The discount was not withdrawn.');
        VendorLedgerEntry.CalcFields("Remaining Amount");
        Assert.AreEqual(-1000, VendorLedgerEntry."Remaining Amount", 'The outstanding invoice amount changed.');
        GenJournalLine.CalcSums(Amount);
        Assert.IsTrue(
            (GenJournalLine.IsEmpty() and (VendorLedgerEntry."Applies-to ID" = '') and (VendorLedgerEntry."Amount to Apply" = 0)) or
            ((GenJournalLine.Count() = 1) and (GenJournalLine.Amount = -VendorLedgerEntry."Remaining Amount")),
            StrSubstNo(UnexpectedPaymentErr, GenJournalLine.Amount, VendorLedgerEntry."Amount to Apply"));
    end;

    local procedure VerifySharedPaymentNumber(var GenJournalLine: Record "Gen. Journal Line"; FirstVendorNo: Code[20]; SecondVendorNo: Code[20]; StartingDocumentNo: Code[20])
    begin
        Assert.RecordCount(GenJournalLine, 2);
        GenJournalLine.SetRange("Account No.", FirstVendorNo);
        GenJournalLine.FindFirst();
        Assert.AreEqual(StartingDocumentNo, GenJournalLine."Document No.", 'Unexpected first vendor payment number.');
        GenJournalLine.SetRange("Account No.", SecondVendorNo);
        GenJournalLine.FindFirst();
        Assert.AreEqual(StartingDocumentNo, GenJournalLine."Document No.", 'Unexpected second vendor payment number.');
    end;

    local procedure VerifyUnpaidEntryTolerances(var GenJournalLine: Record "Gen. Journal Line"; PriorityVendorNo: Code[20]; OriginalEntry: Record "Vendor Ledger Entry")
    var
        UnpaidEntry: Record "Vendor Ledger Entry";
        LostPaymentToleranceErr: Label 'Unpaid invoice lost its payment tolerance. Accepted discount tolerance: %1.', Comment = '%1 = accepted payment discount tolerance';
    begin
        Assert.RecordCount(GenJournalLine, 1);
        GenJournalLine.FindFirst();
        Assert.AreEqual(PriorityVendorNo, GenJournalLine."Account No.", 'The priority vendor should consume the budget.');
        Assert.AreEqual(100, GenJournalLine.Amount, 'The entire budget should have been used.');
        UnpaidEntry.Get(OriginalEntry."Entry No.");
        Assert.AreEqual('', UnpaidEntry."Applies-to ID", 'The second invoice must not be applied.');
        Assert.AreEqual(0, UnpaidEntry."Amount to Apply", 'The second invoice must not be selected.');
        Assert.AreEqual(
            OriginalEntry."Accepted Payment Tolerance", UnpaidEntry."Accepted Payment Tolerance",
            StrSubstNo(LostPaymentToleranceErr, UnpaidEntry."Accepted Pmt. Disc. Tolerance"));
        Assert.AreEqual(
            OriginalEntry."Accepted Pmt. Disc. Tolerance", UnpaidEntry."Accepted Pmt. Disc. Tolerance",
            'Unpaid invoice lost its discount tolerance.');
    end;

    local procedure VerifyPayment(var GenJournalLine: Record "Gen. Journal Line"; AccountCode: Code[20]; Amount: Decimal)
    begin
        GenJournalLine.SetRange(Amount, Amount);
        GenJournalLine.FindFirst();
        GenJournalLine.SetRange(Amount);
        GenJournalLine.TestField("Recipient Bank Account", AccountCode);
        GenJournalLine.TestField("Document No.");
    end;

    local procedure FindPaymentEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; VendorNo: Code[20]; ExternalDocumentNo: Code[35])
    begin
        VendorLedgerEntry.SetRange("Vendor No.", VendorNo);
        VendorLedgerEntry.SetRange("External Document No.", ExternalDocumentNo);
        VendorLedgerEntry.FindFirst();
    end;

    local procedure VerifyApplication(GenJournalLine: Record "Gen. Journal Line"; ExternalDocumentNo: Code[35])
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        GenJournalLine.TestField("Applies-to ID", GenJournalLine."Document No.");
        FindPaymentEntry(VendorLedgerEntry, GenJournalLine."Account No.", ExternalDocumentNo);
        VendorLedgerEntry.TestField("Applies-to ID", GenJournalLine."Applies-to ID");
        VendorLedgerEntry.CalcFields("Remaining Amount");
        VendorLedgerEntry.TestField("Amount to Apply", VendorLedgerEntry."Remaining Amount");
    end;

    local procedure VerifyUnapplied(VendorNo: Code[20]; ExternalDocumentNo: Code[35])
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        FindPaymentEntry(VendorLedgerEntry, VendorNo, ExternalDocumentNo);
        VendorLedgerEntry.TestField(Open);
        VendorLedgerEntry.TestField("Applies-to ID", '');
        VendorLedgerEntry.TestField("Amount to Apply", 0);
    end;

    local procedure VerifyNotSummarizedPayments(BankAccountNo: Code[20])
    var
        GenJournalLine: Record "Gen. Journal Line";
        FirstDocumentNo: Code[20];
    begin
        SuggestPayments(GenJournalLine, PostSplitInvoices(''), false, "Bank Payment Type"::"Electronic Payment", 0, BankAccountNo);

        Assert.RecordCount(GenJournalLine, 2);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        GenJournalLine.TestField("Applies-to Ext. Doc. No.", 'INV1');
        FirstDocumentNo := GenJournalLine."Document No.";
        VerifyPayment(GenJournalLine, 'BANK1', 500);
        GenJournalLine.TestField("Applies-to Ext. Doc. No.", 'INV2');
        Assert.AreNotEqual(FirstDocumentNo, GenJournalLine."Document No.", GenJournalLine.FieldCaption("Document No."));
    end;

    local procedure VerifyCreditOnOtherAccount(CreditAmount: Decimal)
    var
        GenJournalLine: Record "Gen. Journal Line";
        VendorNo: Code[20];
    begin
        VendorNo := CreateVendorWithBankAccounts();
        PostVendorEntry(VendorNo, 'INV1', 1000, 'BANK2', '');
        PostVendorEntry(VendorNo, 'CM1', CreditAmount, '', '');

        SuggestPayments(GenJournalLine, VendorNo, true, "Bank Payment Type"::"Electronic Payment", 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK2', 1000);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyUnapplied(VendorNo, 'CM1');
    end;

    local procedure VerifySingleCheck(BankPaymentType: Enum "Bank Payment Type")
    var
        GenJournalLine: Record "Gen. Journal Line";
    begin
        SuggestPayments(GenJournalLine, PostSplitInvoices(''), true, BankPaymentType, 0, '');

        Assert.RecordCount(GenJournalLine, 1);
        VerifyPayment(GenJournalLine, 'BANK1', 1500);
        VerifyApplication(GenJournalLine, 'INV1');
        VerifyApplication(GenJournalLine, 'INV2');
    end;

    local procedure SetVendorIBAN(VendorNo: Code[20]; AccountCode: Code[20]; IBAN: Code[50])
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
        VendorBankAccount.Get(VendorNo, AccountCode);
        VendorBankAccount.Validate(IBAN, IBAN);
        VendorBankAccount.Modify(true);
    end;

    local procedure CreateSEPABankAccount(): Code[20]
    var
        BankAccount: Record "Bank Account";
        BankExportImportSetup: Record "Bank Export/Import Setup";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        BankExportImportSetup.Code := LibraryUtility.GenerateGUID();
        BankExportImportSetup.Direction := BankExportImportSetup.Direction::Export;
        BankExportImportSetup."Check Export Codeunit" := Codeunit::"SEPA CT-Check Line";
        BankExportImportSetup.Insert();
        LibraryERM.CreateBankAccount(BankAccount);
        BankAccount.Validate(IBAN, 'NL91ABNA0417164300');
        BankAccount."Credit Transfer Msg. Nos." := LibraryERM.CreateNoSeriesCode();
        BankAccount."Payment Export Format" := BankExportImportSetup.Code;
        BankAccount.Modify(true);
        exit(BankAccount."No.");
    end;

    local procedure VerifyRemittanceLine(var LibraryReportDataset: Codeunit "Library - Report Dataset"; DocumentNo: Code[20]; Amount: Decimal)
    var
        RemittanceLineXPathTok: Label 'Column[@name="DocNo_GenJnlLine" and text()="%1"]/..', Locked = true;
    begin
        LibraryReportDataset.SetXmlNodeList(StrSubstNo(RemittanceLineXPathTok, DocumentNo));
        LibraryReportDataset.AssertElementWithValueExists('Amt_GenJournalLine', Amount);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Suggest Vendor Payments", 'OnAfterSaveAmount', '', false, false)]
    local procedure WithdrawSelectedDiscount(VendorLedgerEntry: Record "Vendor Ledger Entry")
    begin
        VendorLedgerEntry.SetRange("Entry No.", VendorLedgerEntry."Entry No.");
        VendorLedgerEntry.SetRange("External Document No.", 'DISCOUNT');
        VendorLedgerEntry.ModifyAll("Remaining Pmt. Disc. Possible", 0);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Suggest Vendor Payments", 'OnAfterSaveAmount', '', false, false)]
    local procedure PartiallySettleSelectedInvoice(VendorLedgerEntry: Record "Vendor Ledger Entry")
    var
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        if VendorLedgerEntry."External Document No." <> 'PARTIAL' then
            exit;
        DetailedVendorLedgEntry."Entry No." := DetailedVendorLedgEntry.GetNextEntryNo();
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := VendorLedgerEntry."Entry No.";
        DetailedVendorLedgEntry."Vendor No." := VendorLedgerEntry."Vendor No.";
        DetailedVendorLedgEntry."Entry Type" := DetailedVendorLedgEntry."Entry Type"::Application;
        DetailedVendorLedgEntry."Posting Date" := WorkDate();
        DetailedVendorLedgEntry.Amount := 40;
        DetailedVendorLedgEntry."Amount (LCY)" := 40;
        DetailedVendorLedgEntry.Insert(true);
    end;

    [EventSubscriber(ObjectType::Report, Report::"Suggest Vendor Payments", 'OnUpdateVendorPaymentBufferFromVendorLedgerEntry', '', false, false)]
    local procedure ApplySecondInvoiceDuringSuggestion(VendorLedgerEntry: Record "Vendor Ledger Entry")
    begin
        if VendorLedgerEntry."External Document No." = 'HOLD' then begin
            VendorLedgerEntry."On Hold" := 'X';
            VendorLedgerEntry.Modify();
        end;
        if VendorLedgerEntry."External Document No." = 'INV2' then begin
            VendorLedgerEntry."Applies-to ID" := 'OTHER';
            VendorLedgerEntry.Modify();
        end;
    end;

    [RequestPageHandler]
    procedure PriorityPaymentsRequestPageHandler(var SuggestVendorPayments: TestRequestPage "Suggest Vendor Payments")
    begin
        SuggestVendorPayments.PostingDate.SetValue(WorkDate());
        SuggestVendorPayments.LastPaymentDate.SetValue(WorkDate());
        SetPriorityPaymentOptions(SuggestVendorPayments);
    end;

    [RequestPageHandler]
    procedure DiscountPriorityRequestPageHandler(var SuggestVendorPayments: TestRequestPage "Suggest Vendor Payments")
    begin
        SuggestVendorPayments.PostingDate.SetValue(PaymentDate());
        SuggestVendorPayments.LastPaymentDate.SetValue(PaymentDate());
        SuggestVendorPayments.FindPaymentDiscounts.SetValue(true);
        SetPriorityPaymentOptions(SuggestVendorPayments);
    end;

    local procedure SetPriorityPaymentOptions(var SuggestVendorPayments: TestRequestPage "Suggest Vendor Payments")
    begin
        SuggestVendorPayments."Available Amount (LCY)".SetValue(100);
        SuggestVendorPayments.SummarizePerVendor.SetValue(true);
        SuggestVendorPayments.StartingDocumentNo.SetValue('PAY001');
        SuggestVendorPayments.BalAccountType.SetValue("Gen. Journal Account Type"::"Bank Account".AsInteger());
        SuggestVendorPayments.BankPaymentType.SetValue("Bank Payment Type"::"Electronic Payment".AsInteger());
        SuggestVendorPayments.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure UpdatePostedInvoiceAccountHandler(var PostedPurchInvoiceUpdate: TestPage "Posted Purch. Invoice - Update")
    begin
        PostedPurchInvoiceUpdate."Vendor Bank Account Code".SetValue('BANK2');
        PostedPurchInvoiceUpdate.OK().Invoke();
    end;

    local procedure ChangePostedEntryAccount(PurchInvHeader: Record "Purch. Inv. Header")
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
    begin
        VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No.");
        VendorLedgerEntry.Validate("Recipient Bank Account", 'BANK2');
        Codeunit.Run(Codeunit::"Vend. Entry-Edit", VendorLedgerEntry);
    end;

    [ModalPageHandler]
    procedure EditStalePostedInvoiceHandler(var PostedPurchInvoiceUpdate: TestPage "Posted Purch. Invoice - Update")
    var
        PurchInvHeader: Record "Purch. Inv. Header";
    begin
        PurchInvHeader.Get(PostedPurchInvoiceUpdate."No.".Value());
        ChangePostedEntryAccount(PurchInvHeader);
        PostedPurchInvoiceUpdate."Posting Description".SetValue('Updated');
        PostedPurchInvoiceUpdate.OK().Invoke();
    end;

    [SendNotificationHandler]
    procedure AccountNotificationHandler(var TheNotification: Notification): Boolean
    var
        SwissReferenceCollisionId: Guid;
    begin
        // CH also notifies about reference numbers when multiple ledger entries are applied.
        SwissReferenceCollisionId := '957D62D7-3D00-4C8F-A3B0-D14DBC9EC4FD';
        if TheNotification.Id = SwissReferenceCollisionId then
            exit(true);
        LibraryVariableStorage.Enqueue(Format(TheNotification.Id));
        LibraryVariableStorage.Enqueue(TheNotification.Message);
        exit(true);
    end;

    [ModalPageHandler]
    procedure CreatePaymentHandler(var CreatePayment: TestPage "Create Payment")
    begin
        CreatePayment."Template Name".SetValue(LibraryVariableStorage.DequeueText());
        CreatePayment."Batch Name".SetValue(LibraryVariableStorage.DequeueText());
        CreatePayment."Bank Account".SetValue(LibraryVariableStorage.DequeueText());
        CreatePayment."Starting Document No.".SetValue('PAY001');
        CreatePayment."Payment Type".SetValue("Bank Payment Type"::"Electronic Payment".AsInteger());
        CreatePayment.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure SkipLaterPostingsHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;
}
