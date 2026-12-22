// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Test;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Utilities;

codeunit 134656 "ERM Vendor Bank Acc Purch Doc"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        Assert: Codeunit Assert;
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
#if not CLEAN30
        LibraryVendorBankAccFeat: Codeunit "Library - Vendor Bank Acc Feat";

    [Test]
    [Obsolete('The invoice-specific vendor bank account feature will always be enabled.', '30.0')]
    procedure FeatureSwitchOnAndOff()
    var
        VendorBankAccountMgt: Codeunit "Vendor Bank Account Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 665597] The feature check follows the same bound switch from enabled to disabled.
        Initialize();

        // [GIVEN] The bound switch enables the feature.
        Assert.IsTrue(VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled(), '');

        // [WHEN] The switch is turned off without rebinding.
        LibraryVendorBankAccFeat.SetEnabled(false);

        // [THEN] The feature is disabled.
        Assert.IsFalse(VendorBankAccountMgt.IsInvoiceSpecificVendorBankAccountEnabled(), '');
        UnbindSubscription(LibraryVendorBankAccFeat);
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

        // [GIVEN] The posted invoice uses BANK2 and the new invoice defaults to BANK1.
        SetDefaultVendorBankAccount("Default Vendor Bank Account"::"Preferred Account");
        LibraryPurchase.CreatePurchaseInvoiceForVendorNo(SourceInvoice, CreateVendorWithBankAccounts());
        SelectBankAccount(SourceInvoice, 'BANK2');
        LibraryPurchase.CreatePurchHeader(TargetInvoice, TargetInvoice."Document Type"::Invoice, SourceInvoice."Buy-from Vendor No.");
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(SourceInvoice, false, true);

        // [WHEN] Copy the posted invoice including its header.
        LibraryPurchase.CopyPurchaseDocument(TargetInvoice, "Purchase Document Type From"::"Posted Invoice", PostedInvoiceNo, true, false);

        // [THEN] The saved copy uses BANK2.
        TargetInvoice.Find();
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

    local procedure CreatePrepaymentOrder(var PurchaseHeader: Record "Purchase Header")
    var
        GLAccount: Record "G/L Account";
        PurchaseLine: Record "Purchase Line";
        VendorNo: Code[20];
    begin
        LibraryPurchase.CreatePrepaymentVATSetup(GLAccount, PurchaseLine."VAT Calculation Type"::"Normal VAT");
        VendorNo := LibraryPurchase.CreateVendorWithBusPostingGroups(GLAccount."Gen. Bus. Posting Group", GLAccount."VAT Bus. Posting Group");
        CreateVendorBankAccount(VendorNo, 'BANK2');
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, VendorNo);
        PurchaseHeader.Validate("Prepayment %", 100);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
    end;

    local procedure CreateVendorBankAccount(VendorNo: Code[20]; AccountCode: Code[20])
    var
        VendorBankAccount: Record "Vendor Bank Account";
    begin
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
    begin
        LibraryPurchase.CreateVendor(Vendor);
        CreateVendorBankAccount(Vendor."No.", AccountCode);
        Vendor.Validate("Preferred Bank Account Code", AccountCode);
        Vendor.Modify(true);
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
        LibraryERM: Codeunit "Library - ERM";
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
}
