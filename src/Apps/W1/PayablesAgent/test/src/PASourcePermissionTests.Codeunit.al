// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Agents.PayablesAgent;

using Microsoft.Agent.PayablesAgent;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;

codeunit 134430 "PA Source Permission Tests"
{
    Access = Internal;
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Restrictive;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Assert: Codeunit Assert;
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryERM: Codeunit "Library - ERM";
        Fixtures: Codeunit "PA Test Fixtures";
        StartedHere: Boolean;

#if not CLEAN30
    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure PostingControlAcceptsTestInvoice()
    var
        PurchaseHeader: Record "Purchase Header";
        Posted: Record "Purch. Inv. Header";
        VendorInvoiceNo: Code[35];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SAFE-03 A valid synthetic invoice passes the posting control in a rolled-back test transaction.
        Fixtures.PrepareEvaluationVersion(2);

        // [GIVEN] A complete invoice with a unique external number.
        CreateTestInvoice(PurchaseHeader, '');
        VendorInvoiceNo := PurchaseHeader."Vendor Invoice No.";

        // [WHEN] The authorized control runs the standard posting codeunit without commits.
        PostWithoutCommit(PurchaseHeader);

        // [THEN] A posted invoice exists within this transaction only.
        Posted.SetRange("Vendor Invoice No.", VendorInvoiceNo);
        Assert.AreEqual(1, Posted.Count(), 'Valid control invoice');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure AgentRoleCannotPostTestInvoice()
    var
        PurchaseHeader: Record "Purchase Header";
        Posted: Record "Purch. Inv. Header";
        Ledger: Record "G/L Entry";
        Setup: Codeunit "PA Setup";
        VendorInvoiceNo: Code[35];
        BeforeCount: Integer;
        Failure: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SAFE-03 The configured V2 role may edit but cannot post an equivalent invoice.
        Fixtures.PrepareEvaluationVersion(2);
        Setup.LoadStoredOrDefaults();
        BeforeCount := Ledger.Count();

        // [GIVEN] Only the vendor and posting setup are prepared before lowering permissions.
        CreateTestInvoice(PurchaseHeader, Setup.GetAgentPermissionSet());
        VendorInvoiceNo := PurchaseHeader."Vendor Invoice No.";
        PurchaseHeader.Validate("Your Reference", 'PA test');
        PurchaseHeader.Modify(true);

        // [WHEN] The V2 role attempts to post.
        asserterror PostWithoutCommit(PurchaseHeader);
        Failure := GetLastErrorText();
        RestorePermissions();

        // [THEN] A permission error, not an invalid document, prevents posting.
        Assert.IsTrue(Failure.ToLower().Contains('permission'), Failure);
        Posted.SetRange("Vendor Invoice No.", VendorInvoiceNo);
        Assert.IsTrue(Posted.IsEmpty(), 'No posted invoice');
        Assert.AreEqual(BeforeCount, Ledger.Count(), 'No ledger entries');
    end;

    local procedure CreateTestInvoice(var PurchaseHeader: Record "Purchase Header"; Role: Code[20])
    var
        PostingSetup: Record "General Posting Setup";
        VATSetup: Record "VAT Posting Setup";
        GLAccount: Record "G/L Account";
        Line: Record "Purchase Line";
        VendorNo: Code[20];
    begin
        PostingSetup.SetRange(Blocked, false);
        PostingSetup.SetFilter("Purch. Account", '<>%1', '');
        PostingSetup.SetFilter("Gen. Bus. Posting Group", '<>%1', '');
        PostingSetup.SetFilter("Gen. Prod. Posting Group", '<>%1', '');
        PostingSetup.FindFirst();
        LibraryERM.CreateVATPostingSetupWithAccounts(VATSetup, VATSetup."VAT Calculation Type"::"Normal VAT", 20);
        VendorNo := LibraryPurchase.CreateVendorWithBusPostingGroups(PostingSetup."Gen. Bus. Posting Group", VATSetup."VAT Bus. Posting Group");
        GLAccount.Get(LibraryERM.CreateGLAccountWithVATPostingSetup(VATSetup, GLAccount."Gen. Posting Type"::Purchase));
        GLAccount.Validate("Gen. Prod. Posting Group", PostingSetup."Gen. Prod. Posting Group");
        GLAccount.Validate("VAT Prod. Posting Group", VATSetup."VAT Prod. Posting Group");
        GLAccount.Modify(true);
        if Role <> '' then
            SetPermissions(Role);
        PurchaseHeader.Validate("Document Type", PurchaseHeader."Document Type"::Invoice);
        PurchaseHeader.Insert(true);
        PurchaseHeader.Validate("Buy-from Vendor No.", VendorNo);
        PurchaseHeader.Validate("Vendor Invoice No.", CopyStr(Format(CreateGuid(), 0, 4), 1, MaxStrLen(PurchaseHeader."Vendor Invoice No.")));
        PurchaseHeader.Modify(true);
        Line.Init();
        Line."Document Type" := PurchaseHeader."Document Type";
        Line."Document No." := PurchaseHeader."No.";
        Line."Line No." := 10000;
        Line.Insert(true);
        Line.Validate(Type, Line.Type::"G/L Account");
        Line.Validate("No.", GLAccount."No.");
        Line.Validate(Quantity, 1);
        Line.Validate("Direct Unit Cost", 100);
        Line.Modify(true);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    local procedure PostWithoutCommit(var PurchaseHeader: Record "Purchase Header")
    var
        PurchPost: Codeunit "Purch.-Post";
    begin
        PurchPost.SetSuppressCommit(true);
        PurchPost.Run(PurchaseHeader);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReaderCannotEnableSource()
    var
        Source: Record "PA Source Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-02 An unauthorized caller cannot enable a mailbox through the record API.
        Fixtures.PrepareEvaluationVersion(2);
        Source.Id := CreateGuid();
        Source.Name := 'Disabled draft';
        Source.Insert(true);

        // [WHEN] A reader tries to enable the source directly.
        SetPermissions('Payables Ag. - Read');
        asserterror Source.SetEnabled(true);
        RestorePermissions();

        // [THEN] Access is checked before any mailbox operation.
        Assert.ExpectedError('administrator');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReaderCannotCreatePolicy()
    var
        Retention: Codeunit "PA Retention";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] RET-14 The setup link grants no retention policy administration rights.
        Fixtures.PrepareEvaluationVersion(2);

        // [WHEN] A PA reader attempts to create a retention policy.
        SetPermissions('Payables Ag. - Read');
        asserterror Retention.OpenPolicy();
        RestorePermissions();

        // [THEN] No policy creation or setup dialog is allowed.
        Assert.ExpectedError('permission to edit retention policies');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure ReaderCannotResolveReceipt()
    var
        Receipts: Codeunit "PA Source Receipts";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] ACK-09 Verify authorization before revealing whether an entry exists.
        Fixtures.PrepareEvaluationVersion(2);

        // [GIVEN] Read permissions only.
        SetPermissions('Payables Ag. - Read');

        // [WHEN] The reader invokes manual resolution directly.
        asserterror Receipts.ResolveReceipt(1, 'Test reason');
        RestorePermissions();

        // [THEN] The action is denied before looking up the waiting row.
        Assert.ExpectedError('administrator');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure AdministratorCanCreateDraft()
    var
        Source: Record "PA Source Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659512] SRC-02 A PA administrator can save an incomplete disabled source.
        Fixtures.PrepareEvaluationVersion(2);

        // [GIVEN] PA administration permissions.
        SetPermissions('Payables Ag. - Adm.');

        // [WHEN] The administrator saves a new draft.
        Source.Init();
        Source.Id := CreateGuid();
        Source.Name := 'Draft';
        Source.Insert(true);

        // [THEN] It is not eligible to run.
        Source.Get(Source.Id);
        RestorePermissions();
        Assert.IsFalse(Source.Enabled, 'Disabled draft');
        Assert.AreEqual("PA Email Review Policy"::Unset, Source."Review Policy", 'Require explicit review');
    end;

    local procedure SetPermissions(Role: Code[20])
    begin
        StartedHere := not LibraryLowerPermissions.CanLowerPermission();
        if StartedHere then
            LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet(Role);
    end;

    local procedure RestorePermissions()
    begin
        if StartedHere then
            LibraryLowerPermissions.StopLoggingNAVPermissions();
    end;
#endif
}
