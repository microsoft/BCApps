// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.GeneralLedger.Preview;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Calendar;
using Microsoft.Foundation.Navigate;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using Microsoft.Warehouse.Structure;
using System.Security.AccessControl;
using System.TestLibraries.Utilities;
using System.TestLibraries.Security.AccessControl;
using System.Security.AccessControl;

codeunit 139991 "Subc. Purch. Subcont. Test"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        // [FEATURE] Subcontracting Management
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        IsInitialized: Boolean;
        ItemTrackingWasOpened: Boolean;
        UnitCostCalculation: Option Time,Units;
        ComponentExpectedReceiptDateAssertMsg: Label 'Expected Receipt Date must match the component Due Date.';
        PlannedReceiptDateAssertMsg: Label 'Planned Receipt Date must include exactly three days safety lead time and two days inbound handling time with the location calendar.';
        ComponentOrderDateAssertMsg: Label 'Order Date must use the item lead time and configured calendars.';
        WorkDateOrderDateAssertMsg: Label 'Order Date must not be overwritten with Work Date.';
        ServiceLineExpectedReceiptDateAssertMsg: Label 'The service line must retain the routing operation ending date.';
        VendorSuppliedComponentAssertMsg: Label 'Expected to find a vendor-supplied production order component.';
        ComponentPurchaseLineAssertMsg: Label 'Expected to find the purchase line linked to the production order.';
        MultiDaySubcontractedOperationAssertMsg: Label 'The subcontracted operation must span multiple days to reproduce bug 650504.';
        InitialComponentDateSyncAssertMsg: Label 'The first synchronization must align component dates.';
        UnchangedComponentDueDateAssertMsg: Label 'An unchanged component due date must not recalculate the purchase dates.';
        ComponentDateInitializedAssertMsg: Label 'The component date baseline must be initialized.';
        ScheduledComponentRequirementAssertMsg: Label 'The scheduled component requirement must differ from the service completion date.';
        ReturnTransferOrderAlreadyExistsErr: Label 'Return transfer order %1 already exists for subcontracting purchase order %2. Post or delete the existing return transfer order before creating another return.', Locked = true, Comment = '%1=Transfer Order No., %2=Subcontracting Purchase Order No.';
        NothingToReturnErr: Label 'Nothing to create. No components or WIP items to return for the specified subcontracting order.', Locked = true;
        NavigatedReceiptNo: Code[20];
        NavigatedReceiptLineNo: Integer;
        NavigatedPostingDate: Date;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder,ReceiptWIPEntries')]
    procedure FindEntriesNavigatesOriginalReceiptSecurely()
    var
        ProductionOrder: Record "Production Order";
        Header: Record "Purchase Header";
        Line: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
        OtherReceipt: Record "Purch. Rcpt. Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        TenantPermissionSet: Record "Tenant Permission Set";
        TenantPermission: Record "Tenant Permission";
        NavigatePage: TestPage Navigate;
        PermissionsMock: Codeunit "Permissions Mock";
        FilteredRoleID: Code[20];
        EmptyGuid: Guid;
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, Header, Line, 1, true);
        SubcWarehouseLibrary.ReceiveStateWIP(Header, Line, 7, Receipt);
        CreateReceivedStateFixture(ProductionOrder, Header, Line, 1, true);
        SubcWarehouseLibrary.ReceiveStateWIP(Header, Line, 2, OtherReceipt);
        Assert.AreNotEqual(Receipt."Document No.", OtherReceipt."Document No.", 'The unrelated receipt must have distinct actual provenance.');
        NavigatedReceiptNo := Receipt."Document No.";
        NavigatedReceiptLineNo := Receipt."Line No.";
        NavigatedPostingDate := Receipt."Posting Date";
        OpenReceiptNavigate(NavigatePage, NavigatedPostingDate, NavigatedReceiptNo);
        Assert.IsTrue(FindWIPNavigateRow(NavigatePage), 'The original posted receipt must locate its paired state movements.');
        NavigatePage."No. of Records".AssertEquals(2);
        NavigatePage.Show.Invoke();
        NavigatePage.Close();

        OpenReceiptNavigate(NavigatePage, CalcDate('<+1D>', NavigatedPostingDate), NavigatedReceiptNo);
        Assert.IsFalse(FindWIPNavigateRow(NavigatePage), 'Receipt identity cannot bypass the actual posting-date filter.');
        NavigatePage.Close();
        FilteredRoleID := CreateReceiptFilteredRole(NavigatedReceiptNo);
        PermissionsMock.Start();
        PermissionsMock.Set(FilteredRoleID);
        PermissionsMock.Assign('Subc WIP Nav Test');
        Assert.IsTrue(Entry.ReadPermission(), 'The restricted fixture must grant real table read permission.');
        Entry.SecurityFiltering(SecurityFilter::Filtered);
        Entry.SetRange("Purchase Receipt No.", OtherReceipt."Document No.");
        Assert.RecordIsEmpty(Entry);
        OpenReceiptNavigate(NavigatePage, NavigatedPostingDate, NavigatedReceiptNo);
        Assert.IsTrue(FindWIPNavigateRow(NavigatePage), 'A row-security filter must retain the permitted original receipt.');
        NavigatePage."No. of Records".AssertEquals(2);
        NavigatePage.Show.Invoke();
        NavigatePage.Close();
        OpenReceiptNavigate(NavigatePage, OtherReceipt."Posting Date", OtherReceipt."Document No.");
        Assert.IsFalse(FindWIPNavigateRow(NavigatePage), 'A different original receipt must not escape the real row-security filter.');
        NavigatePage.Close();
        OpenReceiptNavigate(NavigatePage, NavigatedPostingDate, '***');
        Assert.IsFalse(FindWIPNavigateRow(NavigatePage), 'Masked preview receipt navigation cannot expose persistent source entries.');
        NavigatePage.Close();
        PermissionsMock.Stop();
        TenantPermission.SetRange("App ID", EmptyGuid);
        TenantPermission.SetRange("Role ID", FilteredRoleID);
        TenantPermission.DeleteAll();
        TenantPermissionSet.Get(EmptyGuid, FilteredRoleID);
        TenantPermissionSet.Delete();
        PermissionsMock.Start();
        PermissionsMock.Set('Subc WIP Nav Test');
        Assert.IsFalse(Entry.ReadPermission(), 'The fixture must really remove WIP read permission, not silently run as SUPER.');
        OpenReceiptNavigate(NavigatePage, NavigatedPostingDate, NavigatedReceiptNo);
        Assert.IsFalse(FindWIPNavigateRow(NavigatePage), 'A no-read user must see neither a count nor a drilldown target.');
        NavigatePage.Close();
        PermissionsMock.Stop();
    end;

    local procedure CreateReceiptFilteredRole(ReceiptNo: Code[20]): Code[20]
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
        TenantPermissionSet: Record "Tenant Permission Set";
        TenantPermission: Record "Tenant Permission";
    begin
        TenantPermissionSet."Role ID" := CopyStr(Format(CreateGuid(), 0, 4), 1, MaxStrLen(TenantPermissionSet."Role ID"));
        TenantPermissionSet.Name := 'Isolated WIP receipt filter';
        TenantPermissionSet.Insert();
        TenantPermission."Role ID" := TenantPermissionSet."Role ID";
        TenantPermission."Object Type" := TenantPermission."Object Type"::"Table Data";
        TenantPermission."Object ID" := Database::"Subcontractor WIP Ledger Entry";
        TenantPermission."Read Permission" := TenantPermission."Read Permission"::Yes;
        Evaluate(TenantPermission."Security Filter",
            StrSubstNo('%1: %2=%3', Entry.TableCaption(), Entry.FieldCaption("Purchase Receipt No."), ReceiptNo));
        TenantPermission.Insert();
        exit(TenantPermissionSet."Role ID");
    end;

    local procedure OpenReceiptNavigate(var NavigatePage: TestPage Navigate; PostingDate: Date; ReceiptNo: Code[20])
    var
        Navigate: Page Navigate;
    begin
        Clear(NavigatePage);
        Navigate.SetDoc(PostingDate, ReceiptNo);
        NavigatePage.Trap();
        Navigate.Run();
    end;

    local procedure FindWIPNavigateRow(var NavigatePage: TestPage Navigate): Boolean
    begin
        if NavigatePage.First() then
            repeat
                if NavigatePage."Table ID".AsInteger() = Database::"Subcontractor WIP Ledger Entry" then
                    exit(true);
            until not NavigatePage.Next();
        exit(false);
    end;

    [PageHandler]
    procedure ReceiptWIPEntries(var Entries: TestPage "Subc. WIP Ledger Entries")
    var
        Count: Integer;
    begin
        Assert.IsTrue(Entries.First(), 'Navigation must show the original receipt pair.');
        repeat
            Entries."Purchase Receipt No.".AssertEquals(NavigatedReceiptNo);
            Entries."Purchase Receipt Line No.".AssertEquals(NavigatedReceiptLineNo);
            Entries."Posting Date".AssertEquals(NavigatedPostingDate);
            Count += 1;
        until not Entries.Next();
        Assert.AreEqual(2, Count, 'Drilldown must reapply the same secure receipt filter as the count.');
        Entries.Close();
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,LifecycleWIPConfirm,HandleTransferOrder')]
    procedure LegacyAndNewEndToEndAfterStatusReplacement()
    var
        Orders: array[2] of Record "Production Order";
        Headers: array[2] of Record "Purchase Header";
        Lines: array[2] of Record "Purchase Line";
        Receipts: array[2] of Record "Purch. Rcpt. Line";
        ReplacementReceipts: array[2] of Record "Purch. Rcpt. Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        Activation: Record "Subc. WIP Activation";
        Application: Record "Subc. WIP Receipt Appl.";
        StatusManagement: Codeunit "Prod. Order Status Management";
        CohortMgt: Codeunit "Subc. WIP Cohort Mgt.";
        Lineages: array[2] of Guid;
        MarkerID: Guid;
        FinishedNo: Code[20];
        I: Integer;
    begin
        Initialize();
        SubcWarehouseLibrary.CreateLegacyWIPPurchaseOrder(Orders[1], Headers[1], Lines[1], 10);
        SubcWarehouseLibrary.CreateStateWIPPurchaseOrder(Orders[2], Headers[2], Lines[2], 10, 1, true);
        Activation.Get('');
        MarkerID := Activation.SystemId;
        for I := 1 to 2 do begin
            Lineages[I] := Orders[I]."Subc. WIP Lineage ID";
            SubcWarehouseLibrary.PostStateWIPSupply(Headers[I]);
            SubcWarehouseLibrary.ReceiveStateWIP(Headers[I], Lines[I], 7, Receipts[I]);
            if I = 2 then
                SubcWarehouseLibrary.AssertStateWIP(Lines[I], 10, 3, 7, 0);
            Receipts[I].SetRecFilter();
            Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", Receipts[I]);
            if I = 2 then
                SubcWarehouseLibrary.AssertStateWIP(Lines[I], 10, 10, 0, 0);
            SubcWarehouseLibrary.ReceiveStateWIP(Headers[I], Lines[I], 7, ReplacementReceipts[I]);
            SubcWarehouseLibrary.CompleteStateWIPProduction(Orders[I]);
            LibraryManufacturing.ChangeProdOrderStatus(Orders[I], Orders[I].Status::Finished, WorkDate(), false);
            Orders[I].Reset();
            Orders[I].SetRange(Status, Orders[I].Status::Finished);
            Orders[I].SetRange("Subc. WIP Lineage ID", Lineages[I]);
            Orders[I].FindFirst();
            FinishedNo := Orders[I]."No.";
            StatusManagement.ReopenFinishedProdOrder(Orders[I]);
            Orders[I].Reset();
            Orders[I].SetRange(Status, Orders[I].Status::Released);
            Orders[I].SetRange("Subc. WIP Lineage ID", Lineages[I]);
            Orders[I].FindFirst();
            Assert.AreEqual(Lineages[I], CohortMgt.GetLineage(Orders[I].Status::Finished, FinishedNo), 'Deleted status keys must remain resolvable through stored lineage.');
        end;
        Assert.AreEqual(Orders[1]."Subc. WIP Cohort"::Legacy, Orders[1]."Subc. WIP Cohort", 'Finishing and reopening cannot promote a legacy root.');
        Assert.AreEqual(Orders[2]."Subc. WIP Cohort"::StateV1, Orders[2]."Subc. WIP Cohort", 'The new root must retain its state model.');
        for I := 1 to 2 do begin
            Orders[I].Get(Orders[I].Status, Orders[I]."No.");
            Assert.AreEqual(Lineages[I], Orders[I]."Subc. WIP Lineage ID", 'An inverse after native header replacement retains original business identity.');
        end;
        Entry.SetRange("Lineage ID", Lineages[1]);
        Entry.SetRange("State Tracked", true);
        Assert.RecordIsEmpty(Entry);
        Application.SetRange("Receipt No.", Receipts[1]."Document No.");
        Assert.RecordIsEmpty(Application);
        Application.SetRange("Receipt No.", Receipts[2]."Document No.");
        Application.FindFirst();
        Assert.IsTrue(Application.Reversed, 'Native status replacement must preserve the stored original inverse application.');
        SubcWarehouseLibrary.AssertStateWIP(Lines[2], 0, 0, 0, 0);
        ReplacementReceipts[2].SetRecFilter();
        asserterror Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReplacementReceipts[2]);
        Assert.ExpectedError('original processed WIP');
        Application.SetRange("Receipt No.", ReplacementReceipts[2]."Document No.");
        Application.FindFirst();
        Assert.IsFalse(Application.Reversed, 'Reopening cannot recreate processed custody already cleared on finish or partially reverse its receipt.');
        Activation.Get('');
        Assert.AreEqual(MarkerID, Activation.SystemId, 'Receipt, finish, reopen and inverse cannot reset activation.');
        Assert.AreEqual(1, Activation.Version, 'Status replacement cannot change the approved cohort version.');
    end;

    [ConfirmHandler]
    procedure LifecycleWIPConfirm(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := not Question.ToLower().Contains('view') and not Question.ToLower().Contains('open');
    end;

    [Test]
    [HandlerFunctions('StateWIPConfirm')]
    procedure LegacyReceiptAndUndoStayNative()
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        Application: Record "Subc. WIP Receipt Appl.";
        Entry: Record "Subcontractor WIP Ledger Entry";
        OriginalLineage: Guid;
    begin
        Initialize();
        SubcWarehouseLibrary.CreateLegacyWIPPurchaseOrder(ProductionOrder, PurchaseHeader, PurchaseLine, 10);
        OriginalLineage := ProductionOrder."Subc. WIP Lineage ID";
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        Assert.AreEqual(7, ReceiptLine."Quantity (Base)", 'Legacy receipt must not acquire the new custody shortfall gate.');
        Application.SetRange("Receipt No.", ReceiptLine."Document No.");
        Assert.RecordIsEmpty(Application);
        ReceiptLine.SetRecFilter();
        Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        Assert.AreEqual(0, PurchaseLine."Quantity Received", 'Native undo must restore the purchase quantity.');
        ProductionOrder.Get(ProductionOrder.Status, ProductionOrder."No.");
        Assert.AreEqual(ProductionOrder."Subc. WIP Cohort"::Legacy, ProductionOrder."Subc. WIP Cohort", 'Correction cannot promote a legacy order.');
        Assert.AreEqual(OriginalLineage, ProductionOrder."Subc. WIP Lineage ID", 'Correction must preserve business identity.');
        Assert.RecordIsEmpty(Application);
        Entry.SetRange("Prod. Order No.", ProductionOrder."No.");
        Entry.SetRange("State Tracked", true);
        Assert.RecordIsEmpty(Entry);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure ReceiptSevenChangesStateNotCustody()
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        ReceivingAtHome: Boolean;
        I: Integer;
    begin
        Initialize();
        for I := 1 to 2 do begin
            ReceivingAtHome := I = 1;
            CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, ReceivingAtHome);
            SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
            SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
            AssertReceiptStatePair(ReceiptLine, PurchaseLine, 7);
        end;
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure ReceiptAlternativeUomUsesActualBase()
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 10, true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 0.7, ReceiptLine);
        Assert.AreEqual(7, ReceiptLine."Quantity (Base)", 'The actual receipt must be seven base units.');
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
        AssertReceiptStatePair(ReceiptLine, PurchaseLine, 7);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure InvoiceAndChargeDoNotRepeatReceipt()
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        InvoiceHeader: Record "Purchase Header";
        ChargeLine: Record "Purchase Line";
        ItemCharge: Record "Item Charge";
        Assignment: Record "Item Charge Assignment (Purch)";
        ReceiptLine: Record "Purch. Rcpt. Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        Application: Record "Subc. WIP Receipt Appl.";
        AssignItemCharge: Codeunit "Item Charge Assgnt. (Purch.)";
        EntryCount: Integer;
        ApplicationCount: Integer;
        NextLineNo: Integer;
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        Entry.SetRange("Prod. Order No.", ProductionOrder."No.");
        EntryCount := Entry.Count();
        Application.SetRange("Receipt No.", ReceiptLine."Document No.");
        ApplicationCount := Application.Count();
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.Validate("Qty. to Invoice", 7);
        PurchaseLine.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);
        Assert.AreEqual(EntryCount, Entry.Count(), 'Invoicing must not repeat a posted receipt state effect.');
        Assert.AreEqual(ApplicationCount, Application.Count(), 'Invoicing must not create another receipt application.');
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);

        LibraryInventory.CreateItemCharge(ItemCharge);
        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, PurchaseHeader."Buy-from Vendor No.");
        LibraryPurchase.CreatePurchaseLine(ChargeLine, InvoiceHeader, ChargeLine.Type::"Charge (Item)", ItemCharge."No.", 7);
        ChargeLine.Validate("Direct Unit Cost", 2);
        ChargeLine.Modify(true);
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(ChargeLine."Gen. Bus. Posting Group", ChargeLine."Gen. Prod. Posting Group");
        Assignment."Document Type" := ChargeLine."Document Type";
        Assignment."Document No." := ChargeLine."Document No.";
        Assignment."Document Line No." := ChargeLine."Line No.";
        Assignment."Item Charge No." := ChargeLine."No.";
        Assignment."Unit Cost" := ChargeLine."Direct Unit Cost";
        NextLineNo := 10000;
        AssignItemCharge.InsertItemChargeAssignmentWithValues(
            Assignment, "Purchase Applies-to Document Type"::Receipt, ReceiptLine."Document No.",
            ReceiptLine."Line No.", ReceiptLine."No.", ReceiptLine.Description, 7, 14, NextLineNo);
        LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);
        Assert.AreEqual(EntryCount, Entry.Count(), 'Item charges must not repeat physical or processing-state movements.');
        Assert.AreEqual(ApplicationCount, Application.Count(), 'Item charges must not create receipt applications.');
        AssertReceiptStatePair(ReceiptLine, PurchaseLine, 7);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);

        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 0.3, true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 1, ReceiptLine);
        Assert.AreEqual(0.3, ReceiptLine."Quantity (Base)", 'Fractional purchase UOM must use native base conversion.');
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 9.7, 0.3, 0);
        AssertReceiptStatePair(ReceiptLine, PurchaseLine, 0.3);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder,StateWIPPostingPreview')]
    procedure ReceiptPreviewShowsPairedStateAndRollsBack()
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        TempEntry: Record "Subcontractor WIP Ledger Entry" temporary;
        Application: Record "Subc. WIP Receipt Appl.";
        GLSetup: Record "General Ledger Setup";
        PreviewHandler: Codeunit "Subc. Pst. Prev. Event Handler";
        PurchPostYesNo: Codeunit "Purch.-Post (Yes/No)";
        EntryCount: Integer;
        ApplicationCount: Integer;
        ReceiptCount: Integer;
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, true);
        Entry.SetRange("Prod. Order No.", ProductionOrder."No.");
        EntryCount := Entry.Count();
        Application.SetRange("Purchase Order No.", PurchaseHeader."No.");
        ApplicationCount := Application.Count();
        ReceiptLine.SetRange("Order No.", PurchaseHeader."No.");
        ReceiptCount := ReceiptLine.Count();
        GLSetup.Get();
        GLSetup."Posting Preview Type" := GLSetup."Posting Preview Type"::Standard;
        GLSetup.Modify();
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.Validate("Qty. to Receive", 7);
        PurchaseLine.Modify(true);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseHeader.Receive := true;
        PurchaseHeader.Invoice := false;
        PurchPostYesNo.Preview(PurchaseHeader);
        PreviewHandler.GetTempSubcontractorWIPLedgerEntry(TempEntry);
        TempEntry.SetRange("Prod. Order No.", ProductionOrder."No.");
        Assert.RecordCount(TempEntry, 2);
        TempEntry.SetRange("WIP State", TempEntry."WIP State"::Unprocessed);
        TempEntry.FindFirst();
        Assert.AreEqual(-7, TempEntry."Quantity (Base)", 'Preview must show the exact unprocessed donor.');
        Assert.AreEqual('***', TempEntry."Document No.", 'Preview document identity must stay masked.');
        Assert.AreEqual('***', TempEntry."Purchase Receipt No.", 'Preview receipt navigation must stay masked.');
        Assert.IsFalse(IsNullGuid(TempEntry."Receipt Application ID"), 'Preview must retain the paired source relation.');
        TempEntry.SetRange("WIP State", TempEntry."WIP State"::Processed);
        TempEntry.FindFirst();
        Assert.AreEqual(7, TempEntry."Quantity (Base)", 'Preview must show the exact processed recipient.');
        Assert.AreEqual(EntryCount, Entry.Count(), 'Preview must roll back durable WIP entries.');
        Assert.AreEqual(ApplicationCount, Application.Count(), 'Preview must roll back durable receipt applications.');
        Assert.AreEqual(ReceiptCount, ReceiptLine.Count(), 'Preview must not leave a posted purchase receipt.');
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 10, 0, 0);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        Assert.AreEqual(EntryCount + 2, Entry.Count(), 'Actual posting after preview must create exactly one pair.');
        AssertReceiptStatePair(ReceiptLine, PurchaseLine, 7);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
    end;

    [PageHandler]
    procedure StateWIPPostingPreview(var Preview: TestPage "G/L Posting Preview")
    begin
        Preview.Close();
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure UndoReceiptUsesOriginalStoredEffect()
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        RoutingLine: Record "Prod. Order Routing Line";
        OriginalEntryNo: Integer;
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 10, true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 0.7, ReceiptLine);
        SubcWarehouseLibrary.FindStateWIPEntry(Entry, PurchaseLine, Entry."WIP State"::Processed);
        OriginalEntryNo := Entry."Entry No.";
        RoutingLine.Get(ProductionOrder.Status, ProductionOrder."No.", PurchaseLine."Routing Reference No.",
            PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        RoutingLine.Validate("Transfer WIP Item", false);
        RoutingLine.Modify(true);

        ReceiptLine.SetRecFilter();
        Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);

        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 10, 0, 0);
        Entry.Reset();
        Entry.SetRange("Reversed Entry No.", OriginalEntryNo);
        Assert.RecordCount(Entry, 1);
        Entry.FindFirst();
        Assert.AreEqual(-7, Entry."Quantity (Base)", 'Inverse must use the original received base, not current flags.');
        Assert.AreEqual(ReceiptLine."Document No.", Entry."Purchase Receipt No.", 'Inverse must retain original receipt.');
        asserterror Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);
        Assert.ExpectedError('already been reversed');
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure ReceiptApplicationsStayDistinctAndAtomic()
    var
        FirstReceipt: Record "Purch. Rcpt. Line";
        SecondReceipt: Record "Purch. Rcpt. Line";
        FirstApplication: Record "Subc. WIP Receipt Appl.";
        SecondApplication: Record "Subc. WIP Receipt Appl.";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 4, FirstReceipt);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 3, SecondReceipt);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
        AssertReceiptStatePair(FirstReceipt, PurchaseLine, 4);
        AssertReceiptStatePair(SecondReceipt, PurchaseLine, 3);
        FirstApplication.SetRange("Receipt No.", FirstReceipt."Document No.");
        FirstApplication.FindFirst();
        SecondApplication.SetRange("Receipt No.", SecondReceipt."Document No.");
        SecondApplication.FindFirst();
        Assert.AreNotEqual(FirstApplication."Application ID", SecondApplication."Application ID", 'Separate actual receipts need separate applications.');
        SecondReceipt.SetRecFilter();
        Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", SecondReceipt);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 6, 4, 0);
        FirstApplication.Get(FirstApplication."Capacity Entry No.");
        Assert.IsFalse(FirstApplication.Reversed, 'Undo of the second receipt must not reverse the first.');
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure TrackedReceiptUsesOwnOperationAndCohort()
    var
        Application: Record "Subc. WIP Receipt Appl.";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, true);
        // A stale purchase flag must not disable the linked operation's receipt transition.
        PurchaseLine.Validate("Transfer WIP Item", false);
        PurchaseLine.Modify(true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        AssertReceiptStatePair(ReceiptLine, PurchaseLine, 7);

        SubcWarehouseLibrary.CreateStateWIPPurchaseOrder(ProductionOrder, PurchaseHeader, PurchaseLine, 10, 1, false);
        RoutingLine.Get(ProductionOrder.Status, ProductionOrder."No.", PurchaseLine."Routing Reference No.",
            PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        Assert.IsFalse(RoutingLine."Transfer WIP Item", 'The ordinary receipt operation must be unflagged.');
        PurchaseLine.Validate("Transfer WIP Item", true);
        PurchaseLine.Modify(true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        Application.SetRange("Receipt No.", ReceiptLine."Document No.");
        Assert.RecordIsEmpty(Application);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure ReceiptShortfallCannotBorrowOtherSource()
    var
        DecoyOrder: Record "Production Order";
        DecoyHeader: Record "Purchase Header";
        DecoyLine: Record "Purchase Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Application: Record "Subc. WIP Receipt Appl.";
    begin
        Initialize();
        CreateReceivedStateFixture(DecoyOrder, DecoyHeader, DecoyLine, 1, true);
        SubcWarehouseLibrary.CreateStateWIPPurchaseOrder(ProductionOrder, PurchaseHeader, PurchaseLine, 10, 1, true);
        SubcWarehouseLibrary.CreateStateWIPSupply(PurchaseHeader, TransferHeader, TransferLine);
        TransferLine.Validate(Quantity, 3);
        TransferLine.Modify(true);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 3, 3, 0, 0);
        PurchaseLine.Validate("Qty. to Receive", 7);
        PurchaseLine.Modify(true);
        asserterror LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        Assert.ExpectedError('insufficient matching unprocessed WIP');
        ReceiptLine.SetRange("Order No.", PurchaseHeader."No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Application.SetRange("Purchase Order No.", PurchaseHeader."No.");
        Assert.RecordIsEmpty(Application);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 3, 3, 0, 0);
        SubcWarehouseLibrary.AssertStateWIP(DecoyLine, 10, 10, 0, 0);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure UndoReceiptProtectsUnshippedClaims()
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        Initialize();
        CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, true);
        SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        SubcWarehouseLibrary.FindStateWIPEntry(Entry, PurchaseLine, Entry."WIP State"::Processed);
        SubcWarehouseLibrary.CreateStateWIPClaim(PurchaseLine, Entry, 2, TransferHeader, TransferLine);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
        ReceiptLine.SetRecFilter();
        asserterror Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);
        Assert.ExpectedError('moved or allocated');
        ReceiptLine.Get(ReceiptLine."Document No.", ReceiptLine."Line No.");
        Assert.IsFalse(ReceiptLine.Correction, 'A rejected inverse must roll back the native correction.');
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.Delete(true);
        Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 10, 0, 0);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure UndoWaitsForDependentMovements()
    begin
        Initialize();
        RunStateWIPDependentUndo(false);
    end;

    [Test]
    [HandlerFunctions('StateWIPRequest,StateWIPProposal,StateWIPMessage,StateWIPConfirm,HandleTransferOrder')]
    procedure IntegratedTenSevenTwoAndUndoWorkflow()
    begin
        Initialize();
        RunStateWIPDependentUndo(true);
    end;

    local procedure RunStateWIPDependentUndo(AlternativeUOM: Boolean)
    var
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ShipmentLine: Record "Transfer Shipment Line";
        Availability: Codeunit "Subc. WIP Availability";
    begin
        if AlternativeUOM then begin
            CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 10, true);
            SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 0.7, ReceiptLine);
        end else begin
            CreateReceivedStateFixture(ProductionOrder, PurchaseHeader, PurchaseLine, 1, true);
            SubcWarehouseLibrary.ReceiveStateWIP(PurchaseHeader, PurchaseLine, 7, ReceiptLine);
        end;
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
        SubcWarehouseLibrary.FindStateWIPEntry(Entry, PurchaseLine, Entry."WIP State"::Processed);
        SubcWarehouseLibrary.CreateStateWIPClaim(PurchaseLine, Entry, 2, TransferHeader, TransferLine);
        Assert.AreEqual(5, Availability.Available(Entry."Source Position No.", Entry."WIP State", Entry."Supply Lot ID", '', 0), 'Creation allocates but does not relieve custody.');
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 8, 3, 5, 2);
        Assert.AreEqual(5, Availability.Available(Entry."Source Position No.", Entry."WIP State", Entry."Supply Lot ID", '', 0), 'Shipped allocation must not be subtracted twice.');
        ReceiptLine.SetRecFilter();
        asserterror Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);
        Assert.ExpectedError('moved or allocated');
        ShipmentLine.SetRange("Transfer Order No.", TransferHeader."No.");
        ShipmentLine.SetRange("Trans. Order Line No.", TransferLine."Line No.");
        ShipmentLine.FindFirst();
        ShipmentLine.SetRecFilter();
        Codeunit.Run(Codeunit::"Undo Transfer Shipment", ShipmentLine);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 3, 7, 0);
        Assert.AreEqual(5, Availability.Available(Entry."Source Position No.", Entry."WIP State", Entry."Supply Lot ID", '', 0), 'Undo shipment restores its unshipped claim.');
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.Delete(true);
        Assert.AreEqual(7, Availability.Available(Entry."Source Position No.", Entry."WIP State", Entry."Supply Lot ID", '', 0), 'Deleting the restored claim releases availability.');
        ReceiptLine.Get(ReceiptLine."Document No.", ReceiptLine."Line No.");
        Codeunit.Run(Codeunit::"Undo Purchase Receipt Line", ReceiptLine);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 10, 0, 0);
    end;

    local procedure CreateReceivedStateFixture(var ProductionOrder: Record "Production Order"; var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; UOMFactor: Decimal; ReceiveAtHome: Boolean)
    var
        Vendor: Record Vendor;
    begin
        SubcWarehouseLibrary.CreateStateWIPPurchaseOrder(ProductionOrder, PurchaseHeader, PurchaseLine, 10, UOMFactor, true);
        SubcWarehouseLibrary.PostStateWIPSupply(PurchaseHeader);
        SubcWarehouseLibrary.AssertStateWIP(PurchaseLine, 10, 10, 0, 0);
        if ReceiveAtHome then
            PurchaseLine.Validate("Location Code", ProductionOrder."Location Code")
        else begin
            Vendor.Get(PurchaseHeader."Buy-from Vendor No.");
            PurchaseLine.Validate("Location Code", Vendor."Subc. Location Code");
        end;
        PurchaseLine.Modify(true);
    end;

    local procedure AssertReceiptStatePair(ReceiptLine: Record "Purch. Rcpt. Line"; PurchaseLine: Record "Purchase Line"; QuantityBase: Decimal)
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
        Application: Record "Subc. WIP Receipt Appl.";
        ApplicationID: Guid;
    begin
        Application.SetRange("Receipt No.", ReceiptLine."Document No.");
        Application.SetRange("Receipt Line No.", ReceiptLine."Line No.");
        Assert.RecordCount(Application, 1);
        Application.FindFirst();
        Assert.IsTrue(Application.Finalized, 'Receipt application must be finalized within native posting.');
        Assert.AreEqual(QuantityBase, Application."Quantity (Base)", 'Application must store actual received base.');
        ApplicationID := Application."Application ID";
        Entry.SetRange("Purchase Receipt No.", ReceiptLine."Document No.");
        Entry.SetRange("Purchase Receipt Line No.", ReceiptLine."Line No.");
        Entry.SetRange("Receipt Application ID", ApplicationID);
        Assert.RecordCount(Entry, 2);
        Entry.CalcSums("Quantity (Base)");
        Assert.AreEqual(0, Entry."Quantity (Base)", 'Receipt pair must not relieve physical custody.');
        Entry.SetRange("WIP State", Entry."WIP State"::Unprocessed);
        Entry.FindFirst();
        Assert.AreEqual(-QuantityBase, Entry."Quantity (Base)", 'Receipt consumes matching unprocessed WIP.');
        Assert.AreEqual(PurchaseLine."Prod. Order Line No.", Entry."Prod. Order Line No.", 'Production line and routing reference must remain separate.');
        Entry.SetRange("WIP State", Entry."WIP State"::Processed);
        Entry.FindFirst();
        Assert.AreEqual(QuantityBase, Entry."Quantity (Base)", 'Receipt creates processed WIP.');
        Assert.AreEqual(ApplicationID, Entry."Supply Lot ID", 'Processed lot must identify its original receipt application.');
    end;

    [RequestPageHandler]
    procedure StateWIPRequest(var Request: TestRequestPage "Subc. Create Transf. Order")
    begin
        Request.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure StateWIPReturnRequest(var Request: TestRequestPage "Subc. Create SubCReturnOrder")
    begin
        Request.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure StateWIPProposal(var Proposal: TestPage "Subc. Transfer Proposal")
    begin
        Proposal.OK().Invoke();
    end;

    [MessageHandler]
    procedure StateWIPMessage(Message: Text[1024])
    begin
        Assert.IsTrue(
            (Message = '1 transfer order(s) with 1 line(s) were created.') or
            Message.StartsWith('No available quantity was found for: '),
            'Unexpected state WIP creation message: ' + Message);
    end;

    [ConfirmHandler]
    procedure StateWIPConfirm(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := Question.Contains('undo');
    end;

    [Test]
    procedure VendorLocationWithBinMandatoryThrowsError()
    var
        Location: Record Location;
        Vendor: Record Vendor;
    begin
        // [SCENARIO] Setting a vendor's subcontracting location to a location with "Bin Mandatory" enabled should throw an error with ErrorInfo

        Initialize();

        // [GIVEN] A location with Bin Mandatory enabled
        LibraryWarehouse.CreateLocation(Location);
        Location."Bin Mandatory" := true;
        Location.Modify();

        // [GIVEN] A vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Try to set the vendor's Subc. Location Code to the location with Bin Mandatory
        // [THEN] An error is thrown with ErrorInfo
        asserterror Vendor.Validate("Subc. Location Code", Location.Code);
        Assert.ExpectedError('Location ' + Location.Code + ' cannot be used as a subcontracting location because Bin Mandatory or warehouse handling is enabled on the location.');
    end;

    [Test]
    procedure VendorLocationWithRequirePickThrowsError()
    var
        Location: Record Location;
        Vendor: Record Vendor;
    begin
        // [SCENARIO] Setting a vendor's subcontracting location to a location with "Require Pick" enabled should throw an error

        Initialize();

        // [GIVEN] A location with Require Pick enabled
        LibraryWarehouse.CreateLocation(Location);
        Location."Require Pick" := true;
        Location.Modify();

        // [GIVEN] A vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Try to set the vendor's Subc. Location Code to the location with Require Pick
        // [THEN] An error is thrown
        asserterror Vendor.Validate("Subc. Location Code", Location.Code);
        Assert.ExpectedError('Location ' + Location.Code + ' cannot be used as a subcontracting location because Bin Mandatory or warehouse handling is enabled on the location.');
    end;

    [Test]
    procedure VendorLocationWithoutWarehouseHandlingSucceeds()
    var
        Location: Record Location;
        Vendor: Record Vendor;
    begin
        // [SCENARIO] Setting a vendor's subcontracting location to a valid location should succeed

        Initialize();

        // [GIVEN] A location without warehouse handling
        LibraryWarehouse.CreateLocation(Location);
        Location."Bin Mandatory" := false;
        Location."Require Pick" := false;
        Location."Require Put-away" := false;
        Location."Require Receive" := false;
        Location."Require Shipment" := false;
        Location.Modify();

        // [GIVEN] A vendor
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Set the vendor's Subc. Location Code to the valid location
        // [THEN] The validation succeeds and the field is updated
        Vendor.Validate("Subc. Location Code", Location.Code);
        Assert.AreEqual(Location.Code, Vendor."Subc. Location Code", 'Subc. Location Code should be set to the valid location');
    end;

    [Test]
    [HandlerFunctions('ItemTrackingLinesSimpleHandler')]
    procedure ItemTrackingLinesCanBeOpenedOnNonSubcontractingPurchaseLine()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
    begin
        // [SCENARIO] Opening item tracking lines on a regular (non-subcontracting) purchase line succeeds
        // [FEATURE] Bug 629884 - The subcontracting extension must not intercept OnBeforeOpenItemTrackingLines for non-subcontracting lines

        Initialize();

        // [GIVEN] An item with lot purchase inbound tracking
        LibraryInventory.CreateItemTrackingCode(ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Purchase Inbound Tracking", true);
        ItemTrackingCode.Modify(true);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Modify(true);

        // [GIVEN] A purchase order with a regular (non-subcontracting) purchase line
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", LibraryRandom.RandIntInRange(1, 10));

        // [VERIFY] The purchase line has no subcontracting link (Subc. Purchase Line Type = None)
        Assert.AreEqual(
            "Subc. Purchase Line Type"::None, PurchaseLine."Subc. Purchase Line Type",
            'Purchase line must have Subc. Purchase Line Type = None for this test');

        // [WHEN] Open item tracking lines on the non-subcontracting purchase line
        // Before fix: the event subscriber always set IsHandled = true, preventing the standard
        // item tracking page from opening even when the purchase line was not a subcontracting line.
        ItemTrackingWasOpened := false;
        PurchaseLine.OpenItemTrackingLines();

        // [THEN] The standard item tracking lines page was opened
        Assert.IsTrue(
            ItemTrackingWasOpened,
            'Item tracking lines page must open for a non-subcontracting purchase line');
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess')]
    procedure PostSubcontPurchOrder_PurchWithService_BackwardFlush()
    var
        ComponentItem: Record Item;
        FinishedItem: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        Location, HomeLocation : Record Location;
        ProdOrderRtngLine: Record "Prod. Order Routing Line";
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionBOMLine: Record "Production BOM Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        RoutingLink: Record "Routing Link";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        ReleasedProdOrderRtng: TestPage "Prod. Order Routing";
        Qty: Decimal;
    begin
        // [SCENARIO] When posting a subcontracting purchase order where the BOM has a component
        // with Component Supply Method = "Purchase with Service" and Flushing Method = Backward,
        // the component is consumed via backward flushing when the output is posted.
        // BOM: 1 component item (Component Supply Method = Purchase with Service, linked to Routing Line 100).
        // Routing: 1 subcontracting line (Operation 100).
        // Purchase order has 2 lines: Finished Good (output) + Component (Purchase with Service).
        // After posting the purchase order:
        // - Finished good gets positive output ILE.
        // - Component gets positive purchase receipt ILE AND negative consumption ILE (backward flushing).
        // - Net component inventory = 0.
        Initialize();

        // [GIVEN] A subcontracting work center with vendor and location
        CreateAndCalculateNeededWorkCenter(WorkCenter, true);
        Vendor.Get(WorkCenter."Subcontractor No.");
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Vendor."Subc. Location Code" := Location.Code;
        Vendor.Modify();

        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(HomeLocation);

        // [GIVEN] A routing with a single subcontracting line (Operation 100)
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLineSetup(
            RoutingLine, RoutingHeader, WorkCenter."No.", '100',
            LibraryRandom.RandInt(5), LibraryRandom.RandInt(5));

        // [GIVEN] A routing link connecting BOM component to routing line
        LibraryManufacturing.CreateRoutingLink(RoutingLink);
        RoutingLine.Validate("Routing Link Code", RoutingLink.Code);
        RoutingLine.Modify(true);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        // [GIVEN] A component item with Flushing Method = Backward
        LibraryManufacturing.CreateItemManufacturing(
            ComponentItem, "Costing Method"::FIFO, LibraryRandom.RandInt(10),
            "Reordering Policy"::"Lot-for-Lot", "Flushing Method"::Backward, '', '');

        // [GIVEN] A production BOM with one component, Component Supply Method = Purchase with Service
        LibraryManufacturing.CreateProductionBOMHeader(ProductionBOMHeader, ComponentItem."Base Unit of Measure");
        LibraryManufacturing.CreateProductionBOMLine(
            ProductionBOMHeader, ProductionBOMLine, '', ProductionBOMLine.Type::Item, ComponentItem."No.", 1);
        ProductionBOMLine.Validate("Routing Link Code", RoutingLink.Code);
        ProductionBOMLine.Validate("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
        ProductionBOMLine.Modify(true);
        ProductionBOMHeader.Validate(Status, ProductionBOMHeader.Status::Certified);
        ProductionBOMHeader.Modify(true);

        // [GIVEN] A finished good item with the routing and production BOM
        LibraryManufacturing.CreateItemManufacturing(
            FinishedItem, "Costing Method"::FIFO, LibraryRandom.RandInt(10),
            "Reordering Policy"::"Lot-for-Lot", "Flushing Method"::"Pick + Manual",
            RoutingHeader."No.", ProductionBOMHeader."No.");

        // [GIVEN] A released production order
        Qty := LibraryRandom.RandInt(10) + 5;
        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, FinishedItem."No.", Qty, HomeLocation.Code);

        // [GIVEN] Requisition worksheet template for subcontracting
        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();

        // [WHEN] Create subcontracting purchase order from Prod. Order Routing
        ProdOrderRtngLine.SetRange("Routing No.", RoutingHeader."No.");
        ProdOrderRtngLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRtngLine.FindFirst();

        ReleasedProdOrderRtng.OpenView();
        ReleasedProdOrderRtng.GoToRecord(ProdOrderRtngLine);
        ReleasedProdOrderRtng.CreateSubcontracting.Invoke();

        // [WHEN] Post the purchase order (receive)
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        if PurchaseLine.FindSet() then
            repeat
                SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
            until PurchaseLine.Next() = 0;

        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] Finished good has a positive output ILE
        ItemLedgerEntry.SetRange("Item No.", FinishedItem."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        Assert.RecordIsNotEmpty(ItemLedgerEntry);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField(Quantity, Qty);

        // [THEN] Component has a positive purchase receipt ILE
        ItemLedgerEntry.Reset();
        ItemLedgerEntry.SetRange("Item No.", ComponentItem."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Purchase);
        Assert.RecordIsNotEmpty(ItemLedgerEntry);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField(Quantity, Qty);

        // [THEN] Component has a negative consumption ILE (backward flushing)
        ItemLedgerEntry.Reset();
        ItemLedgerEntry.SetRange("Item No.", ComponentItem."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Consumption);
        Assert.RecordIsNotEmpty(ItemLedgerEntry);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField(Quantity, -Qty);

        // [THEN] Net inventory of component is zero (received and consumed via backward flushing)
        ComponentItem.CalcFields(Inventory);
        Assert.AreEqual(0, ComponentItem.Inventory, 'Component inventory should be zero after backward flushing.');
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,StateWIPRequest,StateWIPProposal')]
    procedure CannotModifySubcPurchLineWhenTransferOrderExists()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: array[2] of Record "Work Center";
        SubcTransferManagement: Codeunit "Subc. Transfer Management";
    begin
        // [SCENARIO] Modifying key fields on a subcontracting purchase line must be blocked
        // when a transfer order exists for the linked production order.
        Initialize();

        // [GIVEN] A subcontracting purchase order with a linked transfer order
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(1, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);

        // [WHEN] Attempt to modify key fields on the subcontracting purchase line
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");

        // [THEN] CheckSubcPurchLineCanBeModified blocks modification of Quantity
        asserterror SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption(Quantity));
        Assert.ExpectedError('You cannot change Quantity on the subcontracting purchase line');

        // [THEN] CheckSubcPurchLineCanBeModified blocks modification of Location Code
        asserterror SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption("Location Code"));
        Assert.ExpectedError('You cannot change Location Code on the subcontracting purchase line');

        // [THEN] CheckSubcPurchLineCanBeModified blocks modification of Variant Code
        asserterror SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption("Variant Code"));
        Assert.ExpectedError('You cannot change Variant Code on the subcontracting purchase line');
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure ModifySubcPurchLineAllowedAfterFullConsumptionAtSubcLocation()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        WorkCenter: array[2] of Record "Work Center";
        SubcTransferManagement: Codeunit "Subc. Transfer Management";
    begin
        // [SCENARIO] After all component stock transferred to the subcontractor location has been
        // consumed, modifying purchase line fields should be allowed because net stock = 0.
        Initialize();

        // [GIVEN] A subcontracting purchase order with a linked transfer order
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(1, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);

        // [VERIFY] Modification is blocked because transfer order exists
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        asserterror SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption(Quantity));
        Assert.ExpectedError('transfer orders exist');

        // [WHEN] Transfer order is posted to the subcontractor location
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);

        // [VERIFY] Modification is blocked because stock exists at the subcontractor location
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        asserterror SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption(Quantity));
        Assert.ExpectedError('remaining components or WIP items transferred to the subcontractor');

        // [VERIFY] Purchase Order deletion is blocked because stock was transferred to the subcontractor location
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        asserterror PurchaseHeader.Delete(true);

        // [GIVEN] All transferred stock has been consumed at the subcontractor location
        FindTransferProdOrderComponent(ProdOrderComponent, PurchaseLine);
        LibraryMfgManagement.PostConsumptionForAllComponents(ProdOrderComponent);

        // [VERIFY] Modification is blocked because WIP item remains at the subcontractor location
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        asserterror SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption(Quantity));
        Assert.ExpectedError('remaining components or WIP items transferred to the subcontractor');

        // [WHEN] Return transfer order is created and posted to return remaining WIP item from subcontractor location
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        CreateReturnTransferOrderForPurchaseOrder(PurchaseHeader);

        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, true);
        PostDirectTransferOrder(TransferHeader);

        // [WHEN] CheckSubcPurchLineCanBeModified is called after full consumption
        // [THEN] No error is raised because net stock at the subcontractor location is zero
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        SubcTransferManagement.CheckSubcPurchLineCanBeModified(PurchaseLine, PurchaseLine.FieldCaption(Quantity));
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler,StateWIPRequest,StateWIPProposal')]
    procedure SubcTransferPreservesManuallyChangedComponentFlushingMethod()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [SCENARIO 646576] A manually changed component Flushing Method is preserved when the component is transferred to the subcontractor location.
        Initialize();

        // Harden the UI handlers: assert the exact confirm, transfer order page and posting message that must occur, in order.
        LibraryVariableStorage.Enqueue('Do you want to view it?'); // confirm shown after the subcontracting purchase order is created
        LibraryVariableStorage.Enqueue(false); // do not open the created purchase order
        LibraryVariableStorage.Enqueue('A subcontracting transfer order should be surfaced before posting.'); // transfer order page
        LibraryVariableStorage.Enqueue('was successfully posted and is now deleted'); // direct transfer posting message

        // [GIVEN] A subcontracting purchase order with a "Transfer to Vendor" component
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(2, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);

        // [GIVEN] The component item's own Flushing Method is "Pick + Manual"
        FindTransferProdOrderComponent(ProdOrderComponent, PurchaseLine);
        ProdOrderComponent.FindFirst();
        ComponentItem.Get(ProdOrderComponent."Item No.");
        ComponentItem.Validate("Flushing Method", "Flushing Method"::"Pick + Manual");
        ComponentItem.Modify(true);

        // [GIVEN] The user manually changes the released component's Flushing Method to "Backward"
        ProdOrderComponent.Validate("Flushing Method", "Flushing Method"::Backward);
        ProdOrderComponent.Modify(true);

        // [WHEN] The transfer to the subcontractor is created and posted as a direct transfer
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);

        // [THEN] The component has been moved to the subcontractor location
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Assert.AreEqual(Vendor."Subc. Location Code", ProdOrderComponent."Location Code", 'Component should be moved to the subcontractor location.');

        // [THEN] The manually selected "Backward" flushing method is preserved
        Assert.AreEqual("Flushing Method"::Backward, ProdOrderComponent."Flushing Method", 'Manually changed Flushing Method must be preserved after the subcontracting transfer.');

        // [THEN] Exactly the expected confirm, transfer order page and posting message were handled
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure SubcReturnTransferPreservesManuallyChangedComponentFlushingMethod()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReturnTransferHeader: Record "Transfer Header";
        ReturnTransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseOrderPage: TestPage "Purchase Order";
        OriginalLocationCode: Code[10];
        TransferredQty: Decimal;
        ConsumedQty: Decimal;
    begin
        // [SCENARIO 646576] A manually changed component Flushing Method is preserved through the full
        // subcontracting lifecycle, including the return of the remaining stock from the subcontractor
        // (even when consumption has already been posted at the subcontractor location).
        Initialize();

        // Harden the UI handlers: assert the exact confirm, the forward and return transfer order pages and both
        // posting messages that must occur, in order.
        LibraryVariableStorage.Enqueue('Do you want to view it?'); // confirm shown after the subcontracting purchase order is created
        LibraryVariableStorage.Enqueue(false); // do not open the created purchase order
        LibraryVariableStorage.Enqueue('A subcontracting transfer order should be surfaced before posting.'); // forward transfer order page
        LibraryVariableStorage.Enqueue('was successfully posted and is now deleted'); // forward direct transfer posting message
        LibraryVariableStorage.Enqueue('A subcontracting return transfer order should be surfaced before posting.'); // return transfer order page
        LibraryVariableStorage.Enqueue('was successfully posted and is now deleted'); // return direct transfer posting message

        // [GIVEN] A subcontracting purchase order with a "Transfer to Vendor" component
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(2, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);

        // [GIVEN] The component item's own Flushing Method is "Pick + Manual" while the user manually sets the component to "Backward"
        FindTransferProdOrderComponent(ProdOrderComponent, PurchaseLine);
        ProdOrderComponent.FindFirst();
        OriginalLocationCode := ProdOrderComponent."Location Code";
        ComponentItem.Get(ProdOrderComponent."Item No.");
        ComponentItem.Validate("Flushing Method", "Flushing Method"::"Pick + Manual");
        ComponentItem.Modify(true);
        ProdOrderComponent.Validate("Flushing Method", "Flushing Method"::Backward);
        ProdOrderComponent.Modify(true);

        // [GIVEN] The component is transferred to the subcontractor and partially consumed there
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Item No.", ProdOrderComponent."Item No.");
        TransferLine.FindFirst();
        TransferredQty := TransferLine.Quantity;
        ConsumedQty := Round(TransferredQty / 2, 1);
        PostDirectTransferOrder(TransferHeader);

        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
        ProdOrderLine.Get(ProductionOrder.Status, ProductionOrder."No.", ProdOrderComponent."Prod. Order Line No.");
        LibraryMfgManagement.PostConsumptionForComponent(ProdOrderLine, ProdOrderComponent, ComponentItem, ConsumedQty);

        // [WHEN] The remaining stock is returned from the subcontractor and the return transfer is posted
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseOrderPage.OpenView();
        PurchaseOrderPage.GoToRecord(PurchaseHeader);
        PurchaseOrderPage.CreateReturnFromSubcontractor.Invoke();
        PurchaseOrderPage.Close();

        ReturnTransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        ReturnTransferLine.SetRange("Subc. Prod. Ord. Comp Line No.", ProdOrderComponent."Line No.");
        ReturnTransferLine.SetRange("Item No.", ProdOrderComponent."Item No.");
        ReturnTransferLine.SetRange("Derived From Line No.", 0);
        ReturnTransferLine.SetRange("Subc. Return Order", true);
        ReturnTransferLine.FindFirst();
        ReturnTransferHeader.Get(ReturnTransferLine."Document No.");
        PostDirectTransferOrder(ReturnTransferHeader);

        // [THEN] The component has been moved back to its original location
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
        Assert.AreEqual(OriginalLocationCode, ProdOrderComponent."Location Code", 'Component should be moved back to its original location after the return.');

        // [THEN] The manually selected "Backward" flushing method is still preserved
        Assert.AreEqual("Flushing Method"::Backward, ProdOrderComponent."Flushing Method", 'Manually changed Flushing Method must be preserved after the subcontracting return transfer.');

        // [THEN] Exactly the expected confirm, both transfer order pages and both posting messages were handled
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,StateWIPRequest,StateWIPProposal')]
    procedure SubcDirectPostPreservesComponentBinForManualFlushingMethod()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        SubcLocation: Record Location;
        OpenShopFloorBin: Record Bin;
        ToProductionBin: Record Bin;
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        // [SCENARIO 646576] When the subcontracting direct-transfer post revalidates the component against its own
        // (unchanged) location, the manually chosen "Backward" flushing method must keep its Open Shop Floor bin instead
        // of being switched to the item's "Pick + Manual" To-Production bin.
        Initialize();

        // Harden the UI handlers: assert the exact confirm and transfer order page that must occur, in order.
        LibraryVariableStorage.Enqueue('Do you want to view it?'); // confirm shown after the subcontracting purchase order is created
        LibraryVariableStorage.Enqueue(false); // do not open the created purchase order
        LibraryVariableStorage.Enqueue('A subcontracting transfer order should be surfaced.'); // transfer order page

        // [GIVEN] A subcontracting purchase order with a "Transfer to Vendor" component
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(2, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);

        // [GIVEN] The subcontractor location is Bin Mandatory with distinct Open Shop Floor and To-Production bins
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        ConfigureSubcontractorLocationBins(SubcLocation, OpenShopFloorBin, ToProductionBin, Vendor."Subc. Location Code");

        // [GIVEN] The component item's own Flushing Method is "Pick + Manual" (its default bin would be To-Production)
        FindTransferProdOrderComponent(ProdOrderComponent, PurchaseLine);
        ProdOrderComponent.FindFirst();
        ComponentItem.Get(ProdOrderComponent."Item No.");
        ComponentItem.Validate("Flushing Method", "Flushing Method"::"Pick + Manual");
        ComponentItem.Modify(true);

        // [GIVEN] The user manually changes the released component's Flushing Method to "Backward"
        ProdOrderComponent.Validate("Flushing Method", "Flushing Method"::Backward);
        ProdOrderComponent.Modify(true);

        // [GIVEN] The transfer is created, moving the component to the subcontractor location on its Open Shop Floor bin
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
        Assert.AreEqual(SubcLocation.Code, ProdOrderComponent."Location Code", 'Precondition: component is moved to the subcontractor location when the transfer is created.');
        Assert.AreEqual(OpenShopFloorBin.Code, ProdOrderComponent."Bin Code", 'Precondition: component starts on the Open Shop Floor bin (matching the Backward flushing method).');

        // [WHEN] The direct-transfer post revalidates the component against its own (unchanged) location
        // (this is exactly what "Subc. TransOrderPostTrans Ext".OnBeforeInsertDirectTransLine does during posting)
        SubcontractingManagement.ValidateProdOrderCompLocationPreservingFlushingMethod(ProdOrderComponent, ProdOrderComponent."Location Code");
        ProdOrderComponent.Modify();

        // [THEN] The manually selected "Backward" flushing method is preserved
        Assert.AreEqual("Flushing Method"::Backward, ProdOrderComponent."Flushing Method", 'Manually changed Flushing Method must survive the direct-post revalidation.');

        // [THEN] The component keeps its Open Shop Floor bin and is not switched to the item's To-Production bin
        Assert.AreEqual(OpenShopFloorBin.Code, ProdOrderComponent."Bin Code", 'Component Bin Code must stay consistent with the manually selected Backward flushing method (Open Shop Floor Bin).');

        // [THEN] Exactly the expected confirm and transfer order page were handled
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure SubcTransferPartialConsumptionAndReturnFlow()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        HomeLocation: Record Location;
        ItemLedgerEntry: Record "Item Ledger Entry";
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReturnTransferHeader: Record "Transfer Header";
        ReturnTransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseOrderPage: TestPage "Purchase Order";
        TransferredQty: Decimal;
        ConsumedQty: Decimal;
        ReturnQty: Decimal;
    begin
        // [SCENARIO] Full subcontracting transfer lifecycle: create transfer order, post transfer
        // to subcontractor, post partial consumption, create return transfer via purchase order action,
        // adjust return qty to remaining stock, and post the return.
        Initialize();

        // [GIVEN] A subcontracting purchase order with a linked transfer order
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(1, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);

        // [GIVEN] Get transfer order and component for the purchase line
        FindTransferProdOrderComponent(ProdOrderComponent, PurchaseLine);
        ProdOrderComponent.FindFirst();


        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Item No.", ProdOrderComponent."Item No.");
        TransferLine.FindFirst();
        TransferredQty := TransferLine.Quantity;
        ConsumedQty := Round(TransferredQty / 2, 1);
        ReturnQty := TransferredQty - ConsumedQty;

        // [WHEN] Transfer order is posted to the subcontractor location
        PostDirectTransferOrder(TransferHeader);

        // [THEN] Transfer ILE exists at the subcontractor location with correct quantity
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.", ProdOrderComponent."Line No.");
        ProdOrderComponent.CalcFields("Subc. Qty. transf. to Subcontr");
        Assert.AreEqual(TransferredQty, ProdOrderComponent."Subc. Qty. transf. to Subcontr",
            'Transferred qty should equal full quantity after posting transfer order.');

        // [WHEN] Partial consumption is posted at the subcontractor location
        ProdOrderLine.Get(ProductionOrder.Status, ProductionOrder."No.", ProdOrderComponent."Prod. Order Line No.");
        ComponentItem.Get(ProdOrderComponent."Item No.");
        LibraryMfgManagement.PostConsumptionForComponent(ProdOrderLine, ProdOrderComponent, ComponentItem, ConsumedQty);

        // [THEN] Consumption ILE exists with negative quantity
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Consumption);
        ItemLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        ItemLedgerEntry.SetRange("Order Line No.", ProdOrderComponent."Prod. Order Line No.");
        ItemLedgerEntry.SetRange("Prod. Order Comp. Line No.", ProdOrderComponent."Line No.");
        ItemLedgerEntry.SetRange("Location Code", ProdOrderComponent."Location Code");
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(-ConsumedQty, ItemLedgerEntry.Quantity,
            'Consumption ILE quantity should be negative consumed qty.');

        // [WHEN] Return transfer order is created via the purchase order action
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseOrderPage.OpenView();
        PurchaseOrderPage.GoToRecord(PurchaseHeader);
        PurchaseOrderPage.CreateReturnFromSubcontractor.Invoke();
        PurchaseOrderPage.Close();

        // [THEN] Return transfer line is created with correct quantity (only remaining physical stock, not consumed)
        ReturnTransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        ReturnTransferLine.SetRange("Subc. Prod. Ord. Comp Line No.", ProdOrderComponent."Line No.");
        ReturnTransferLine.SetRange("Item No.", ProdOrderComponent."Item No.");
        ReturnTransferLine.SetRange("Derived From Line No.", 0);
        ReturnTransferLine.SetRange("Subc. Return Order", true);
        ReturnTransferLine.FindFirst();
        Assert.AreEqual(ReturnQty, ReturnTransferLine.Quantity,
            'Return transfer line quantity should equal remaining physical stock (transferred - consumed).');
        ReturnTransferHeader.Get(ReturnTransferLine."Document No.");

        // [THEN] Return transfer order is posted
        PostDirectTransferOrder(ReturnTransferHeader);
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure SecondReturnTransferSucceedsAfterPartialReceiptAndReturn()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReturnTransferHeader: Record "Transfer Header";
        ReturnTransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseOrderPage: TestPage "Purchase Order";
        ProductionQty: Decimal;
        FirstReceiptQty: Decimal;
        SecondReceiptQty: Decimal;
    begin
        // [SCENARIO 638694] Creating a second return transfer order after partial receipts must not fail
        // with "Transfer-to Code must have a value" when Subc. Original Location Code was cleared
        // by a previous return cycle.
        Initialize();
        ProductionQty := 10;
        FirstReceiptQty := 4;
        SecondReceiptQty := 3;

        // [GIVEN] A subcontracting purchase order with qty=10 and transfer-to-vendor components
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", ProductionQty);
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);

        // [GIVEN] Outbound transfer order is created and posted (components sent to subcontractor)
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);

        // [GIVEN] First partial purchase receipt (4 of 10)
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        PurchaseLine.Validate("Qty. to Receive", FirstReceiptQty);
        PurchaseLine.Modify(true);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [GIVEN] First return transfer order is created and posted (returns remaining components)
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        CreateReturnTransferOrderForPurchaseOrder(PurchaseHeader);
        ReturnTransferLine.SetRange("Subc. Purch. Order No.", PurchaseLine."Document No.");
        ReturnTransferLine.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        ReturnTransferLine.SetRange("Derived From Line No.", 0);
        ReturnTransferLine.SetRange("Subc. Return Order", true);
        ReturnTransferLine.FindFirst();
        ReturnTransferHeader.Get(ReturnTransferLine."Document No.");
        PostDirectTransferOrder(ReturnTransferHeader);

        // [GIVEN] A new outbound transfer for the remaining outstanding qty is created and posted
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);

        // [GIVEN] Second partial purchase receipt (3 of remaining 6)
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.Validate("Qty. to Receive", SecondReceiptQty);
        PurchaseLine.Modify(true);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [WHEN] Second return transfer order is created
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        PurchaseOrderPage.OpenView();
        PurchaseOrderPage.GoToRecord(PurchaseHeader);
        PurchaseOrderPage.CreateReturnFromSubcontractor.Invoke();
        PurchaseOrderPage.Close();

        // [THEN] No error occurs and a return transfer line is created with correct Transfer-to Code
        ReturnTransferLine.Reset();
        ReturnTransferLine.SetRange("Subc. Purch. Order No.", PurchaseLine."Document No.");
        ReturnTransferLine.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        // ReturnTransferLine.SetRange("Derived From Line No.", 0);
        ReturnTransferLine.SetRange("Subc. Return Order", true);
        ReturnTransferLine.FindLast();
        ReturnTransferHeader.Get(ReturnTransferLine."Document No.");
        Assert.AreNotEqual('', ReturnTransferHeader."Transfer-to Code",
            'Transfer-to Code must be populated on the second return transfer order.');
        Assert.AreEqual(HomeLocation.Code, ReturnTransferHeader."Transfer-to Code",
            'Transfer-to Code should be the original (home) location.');
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,StateWIPRequest,StateWIPProposal')]
    procedure CannotModifyOrDeleteRoutingLineWhenTransferOrderExistsWithTransferToVendor()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: array[2] of Record "Work Center";
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRtng: TestPage "Prod. Order Routing";
    begin
        // [SCENARIO] Modifying key fields or deleting a Prod. Order Routing Line must be blocked
        // when subcontracting transfer orders exist for Transfer to Vendor components.
        Initialize();

        // [GIVEN] A subcontracting purchase order with a linked transfer order
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(1, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);

        // [GIVEN] Find routing line for the subcontracting work center
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        ProdOrderRoutingLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        ProdOrderRoutingLine.FindFirst();

        // [THEN] Changing No. is blocked
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);
        asserterror ProdOrderRtng."No.".SetValue(WorkCenter[1]."No.");
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
        ProdOrderRtng.Close();

        // [THEN] Changing Type is blocked
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);
        asserterror ProdOrderRtng.Type.SetValue(ProdOrderRoutingLine.Type::"Machine Center");
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
        ProdOrderRtng.Close();

        // [THEN] Changing Routing Link Code is blocked
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);
        asserterror ProdOrderRtng."Routing Link Code".SetValue('');
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
        ProdOrderRtng.Close();

        // [THEN] Deleting the routing line is blocked
        asserterror ProdOrderRoutingLine.Delete(true);
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,StateWIPRequest,StateWIPProposal')]
    procedure CannotModifyOrDeleteRoutingLineWhenTransferOrderExistsWithVendorSupplied()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: array[2] of Record "Work Center";
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRtng: TestPage "Prod. Order Routing";
    begin
        // [SCENARIO] Modifying key fields or deleting a Prod. Order Routing Line must be blocked
        // when subcontracting transfer orders exist for Transfer to Vendor components.
        Initialize();

        // [GIVEN] A subcontracting purchase order with a linked transfer order
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Vendor-Supplied", LibraryRandom.RandIntInRange(1, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);

        // [GIVEN] Find routing line for the subcontracting work center
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        ProdOrderRoutingLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        ProdOrderRoutingLine.FindFirst();

        // [THEN] Changing No. is blocked
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);
        asserterror ProdOrderRtng."No.".SetValue(WorkCenter[1]."No.");
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
        ProdOrderRtng.Close();

        // [THEN] Changing Type is blocked
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);
        asserterror ProdOrderRtng.Type.SetValue(ProdOrderRoutingLine.Type::"Machine Center");
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
        ProdOrderRtng.Close();

        // [THEN] Changing Routing Link Code is blocked
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);
        asserterror ProdOrderRtng."Routing Link Code".SetValue('');
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
        ProdOrderRtng.Close();

        // [THEN] Deleting the routing line is blocked
        asserterror ProdOrderRoutingLine.Delete(true);
        Assert.ExpectedError('You cannot change this routing line because transfer orders exist');
    end;

    [Test]
    procedure WorkCenterRoutingLinesExcludedFromMultiSelectionWhenMachineCenterPresent()
    var
        CapacityUnitOfMeasure: Record "Capacity Unit of Measure";
        Item, Item2 : Record Item;
        MachineCenter: Record "Machine Center";
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
        MachineCenterNo: Code[20];
        NoOfCreatedOrders: Integer;
    begin
        // [SCENARIO] When CreateSubcontractingOrdersForRoutingLineSelection is called with a mixed
        // selection containing both Work Center and Machine Center routing lines, only the
        // Work Center lines result in a subcontracting purchase order.
        // This verifies that the Work Center type filter is applied correctly when simulating
        // multi-record selection (CurrPage.SetSelectionFilter cannot be used in test framework).
        Initialize();

        // [GIVEN] A subcontracting Work Center with a vendor
        CreateAndCalculateNeededWorkCenter(WorkCenter, true);

        // [GIVEN] A Machine Center belonging to the subcontracting Work Center
        LibraryMfgManagement.CreateMachineCenter(MachineCenterNo, WorkCenter."No.", "Flushing Method"::"Pick + Manual".AsInteger());
        MachineCenter.Get(MachineCenterNo);
        LibraryManufacturing.CalculateMachCenterCalendar(MachineCenter, CalcDate('<-CY-1Y>', WorkDate()), CalcDate('<CM>', WorkDate()));

        // [GIVEN] A routing with a Work Center line (Op 010) and a Machine Center line (Op 020),
        // both referencing the same subcontracting Work Center
        LibraryManufacturing.CreateCapacityUnitOfMeasure(CapacityUnitOfMeasure, "Capacity Unit of Measure"::Minutes);
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);

        LibraryManufacturing.CreateRoutingLineSetup(RoutingLine, RoutingHeader, WorkCenter."No.", '010', 1, 1);
        RoutingLine.Validate("Run Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Validate("Setup Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Modify(true);

        RoutingLine.Type := RoutingLine.Type::"Machine Center";
        LibraryManufacturing.CreateRoutingLineSetup(RoutingLine, RoutingHeader, MachineCenter."No.", '020', 1, 1);
        RoutingLine.Validate("Run Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Validate("Setup Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Modify(true);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        LibraryInventory.CreateItem(Item2);
        LibraryManufacturing.CreateProductionBOM(Item2, 2);

        // [GIVEN] An item with the routing and a released production order
        LibraryManufacturing.CreateItemManufacturing(
            Item, "Costing Method"::FIFO, LibraryRandom.RandInt(10),
            "Reordering Policy"::"Lot-for-Lot", "Flushing Method"::"Pick + Manual",
            RoutingHeader."No.", Item2."Production BOM No.");

        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 1);

        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();

        // [WHEN] All routing lines (Work Center Op 010 + Machine Center Op 020) are passed to
        // CreateSubcontractingOrdersForRoutingLineSelection, simulating a multi-record selection
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        NoOfCreatedOrders := SubcPurchaseOrderCreator.CreateSubcontractingOrdersForRoutingLineSelection(ProdOrderRoutingLine);

        // [THEN] Exactly one purchase order is created (Work Center line is filtered out)
        Assert.AreEqual(1, NoOfCreatedOrders, 'Exactly one subcontracting purchase order must be created.');

        // [THEN] The purchase order is linked to the Work Center operation (Op 010)
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.SetRange("Operation No.", '010');
        Assert.RecordCount(PurchaseLine, 1);

        // [THEN] No purchase order is created for the Machine Center operation (Op 020)
        PurchaseLine.SetRange("Operation No.", '020');
        Assert.RecordIsEmpty(PurchaseLine);
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess')]
    procedure SubcOrderFlowFieldIsTrueAfterCreatingSubcontractingPurchaseOrder()
    var
        FinishedItem: Record Item;
        Location: Record Location;
        ProdOrderRtngLine: Record "Prod. Order Routing Line";
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        ReleasedProdOrderRtng: TestPage "Prod. Order Routing";
    begin
        // [SCENARIO 640115] After creating a subcontracting purchase order from a Prod. Order Routing Line,
        // the "Subc. Order" FlowField on the Purchase Header must evaluate to true so the order is visible
        // in the "Subcontracting Orders" view of the Purchase Order List.

        Initialize();

        // [GIVEN] A subcontracting work center with vendor and location
        CreateAndCalculateNeededWorkCenter(WorkCenter, true);
        Vendor.Get(WorkCenter."Subcontractor No.");
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Vendor."Subc. Location Code" := Location.Code;
        Vendor.Modify();

        // [GIVEN] A routing with a single subcontracting operation
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLineSetup(
            RoutingLine, RoutingHeader, WorkCenter."No.", '100',
            LibraryRandom.RandInt(5), LibraryRandom.RandInt(5));
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        // [GIVEN] A finished good item with the routing
        LibraryManufacturing.CreateItemManufacturing(
            FinishedItem, "Costing Method"::FIFO, LibraryRandom.RandInt(10),
            "Reordering Policy"::"Lot-for-Lot", "Flushing Method"::"Pick + Manual",
            RoutingHeader."No.", '');
        LibraryManufacturing.CreateProductionBOMHeader(ProductionBOMHeader, FinishedItem."Base Unit of Measure");
        ProductionBOMHeader.Validate(Status, ProductionBOMHeader.Status::Certified);
        ProductionBOMHeader.Modify(true);
        FinishedItem.Validate("Production BOM No.", ProductionBOMHeader."No.");
        FinishedItem.Validate("Routing No.", RoutingHeader."No.");
        FinishedItem.Modify(true);

        // [GIVEN] A released production order
        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, FinishedItem."No.", LibraryRandom.RandInt(10), Location.Code);

        // [GIVEN] Requisition worksheet template for subcontracting
        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();

        // [WHEN] Create subcontracting purchase order from Prod. Order Routing
        ProdOrderRtngLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRtngLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRtngLine.SetRange(Type, ProdOrderRtngLine.Type::"Work Center");
        ProdOrderRtngLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRtngLine.FindFirst();
        ReleasedProdOrderRtng.OpenView();
        ReleasedProdOrderRtng.GoToRecord(ProdOrderRtngLine);
        ReleasedProdOrderRtng.CreateSubcontracting.Invoke();

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        // [THEN] A purchase order was created and the "Subc. Order" FlowField is true
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeader.CalcFields("Subc. Order");
        Assert.IsTrue(PurchaseHeader."Subc. Order",
            'The Subc. Order FlowField must be true for a subcontracting purchase order');
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPProposal')]
    procedure DeleteSeparateInvoiceFromSubcReceiptWithWIPAtSubcontractor()
    var
        InvoiceHeader: Record "Purchase Header";
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        WorkCenter: array[2] of Record "Work Center";
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        WIPQtyBase: Decimal;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] An unposted separate invoice created from a subcontracting receipt can be deleted while WIP remains at the subcontractor
        Initialize();

        // [GIVEN] Create Subcontracting purchase order with Transfer WIP Item for released production order.
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", LibraryRandom.RandIntInRange(2, 10));
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);

        // [GIVEN] Components and WIP item of the production order are transferred to the subcontractor location.
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);
        WIPQtyBase := CalcWIPQtyBaseAtSubcontractor(PurchaseLine);
        Assert.AreNotEqual(0, WIPQtyBase, 'WIP must remain at the subcontractor location.');

        // [GIVEN] Purchase order is posted as Receive only, creating receipt.
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [GIVEN] Separate purchase invoice is populated from the receipt with Get Receipt Lines.
#pragma warning disable AA0210
        PurchRcptLine.SetRange("Order No.", PurchaseLine."Document No.");
        PurchRcptLine.SetRange("Order Line No.", PurchaseLine."Line No.");
#pragma warning restore AA0210
        PurchRcptLine.FindFirst();
        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, PurchaseHeader."Buy-from Vendor No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);

        // [WHEN] Purchase invoice is deleted.
        InvoiceHeader.Get(InvoiceHeader."Document Type", InvoiceHeader."No.");
        InvoiceHeader.Delete(true);

        // [THEN] Purchase invoice is deleted while purchase order, receipt and the WIP at the subcontractor remain unchanged.
        VerifySubcDocumentsAndWIPUnchangedAfterInvoiceDeletion(InvoiceHeader, PurchaseLine, PurchRcptLine, WIPQtyBase);
    end;

    [ModalPageHandler]
    procedure ItemTrackingLinesSimpleHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingWasOpened := true;
        ItemTrackingLines.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure DoConfirmCreateProdOrderForSubcontractingProcess(Question: Text[1024]; var Reply: Boolean)
    begin
        case true of
            Question.Contains('Do you want to create a production order from'):
                Reply := true;
            else
                Reply := false;
        end;
    end;

    [PageHandler]
    procedure HandleTransferOrder(var TransfOrderPage: TestPage "Transfer Order")
    begin
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [ConfirmHandler]
    procedure ConfirmViewCreatedDocumentHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedConfirm(LibraryVariableStorage.DequeueText(), Question);
        Reply := LibraryVariableStorage.DequeueBoolean();
    end;

    [MessageHandler]
    procedure ExpectedPostedTransferMessageHandler(Message: Text[1024])
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Message);
    end;

    [PageHandler]
    procedure HandleExpectedSubcTransferOrder(var TransfOrderPage: TestPage "Transfer Order")
    begin
        Assert.AreNotEqual('', TransfOrderPage."No.".Value(), LibraryVariableStorage.DequeueText());
    end;

    local procedure CreateAndCalculateNeededWorkCenter(var WorkCenter: Record "Work Center"; IsSubcontracting: Boolean)
    var
        CapacityUnitOfMeasure: Record "Capacity Unit of Measure";
        ShopCalendarCode: Code[10];
        WorkCenterNo: Code[20];
    begin
        LibraryManufacturing.CreateCapacityUnitOfMeasure(CapacityUnitOfMeasure, "Capacity Unit of Measure"::Minutes);
        ShopCalendarCode := LibraryManufacturing.UpdateShopCalendarWorkingDays();

        // [GIVEN] Create and Calculate needed Work and Machine Center
        CreateWorkCenter(WorkCenterNo, ShopCalendarCode, "Flushing Method"::"Pick + Manual", IsSubcontracting, UnitCostCalculation, '');
        WorkCenter.Get(WorkCenterNo);
        LibraryManufacturing.CalculateWorkCenterCalendar(WorkCenter, CalcDate('<-CY-1Y>', WorkDate()), CalcDate('<CM>', WorkDate()));
    end;

    local procedure CreateWorkCenter(var WorkCenterNo: Code[20]; ShopCalendarCode: Code[10]; FlushingMethod: Enum "Flushing Method"; IsSubcontracting: Boolean; UnitCostCalc: Option; CurrencyCode: Code[10])
    var
        GenProductPostingGroup: Record "Gen. Product Posting Group";
        VATPostingSetup: Record "VAT Posting Setup";
        WorkCenter: Record "Work Center";
    begin
        // Create Work Center with required fields where random is used, values not important for test.
        LibraryMfgManagement.CreateWorkCenterWithFixedCost(WorkCenter, ShopCalendarCode, 0);

        WorkCenter.Validate("Flushing Method", FlushingMethod);
        WorkCenter.Validate("Direct Unit Cost", LibraryRandom.RandDec(10, 2));
        WorkCenter.Validate("Indirect Cost %", LibraryRandom.RandDec(5, 1));
        WorkCenter.Validate("Overhead Rate", LibraryRandom.RandDec(5, 1));
        WorkCenter.Validate("Unit Cost Calculation", UnitCostCalc);

        if IsSubcontracting then begin
            LibraryERM.FindVATPostingSetup(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT");
            GenProductPostingGroup.FindFirst();
            GenProductPostingGroup.Validate("Def. VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
            GenProductPostingGroup.Modify(true);
            WorkCenter.Validate("Subcontractor No.", LibraryMfgManagement.CreateSubcontractorWithCurrency(CurrencyCode));
        end;
        WorkCenter.Modify(true);
        WorkCenterNo := WorkCenter."No.";
    end;
    
    [Test]
    procedure VendorSuppliedComponentPurchaseLineUsesComponentDates()
    begin
        VerifyVendorSuppliedComponentPurchaseDates(false, false);
    end;

    [Test]
    procedure VendorSuppliedComponentDirectPurchaseUsesComponentDates()
    begin
        VerifyVendorSuppliedComponentPurchaseDates(true, false);
    end;

    [Test]
    procedure MultiDayRoutingWorksheetPurchaseUsesScheduledComponentDates()
    begin
        VerifyVendorSuppliedComponentPurchaseDates(false, true);
    end;

    [Test]
    procedure MultiDayRoutingDirectPurchaseUsesScheduledComponentDates()
    begin
        VerifyVendorSuppliedComponentPurchaseDates(true, true);
    end;

    [Test]
    procedure NonworkingComponentDueDateSurvivesStandardCalendarRoundTrip()
    var
        BaseCalendar: Record "Base Calendar";
        BaseCalendarChange: Record "Base Calendar Change";
        ComponentItem: Record Item;
        Location: Record Location;
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
        ComponentDueDate: Date;
    begin
        // [SCENARIO 650504] Standard scheduling moves a nonworking due date forward; component synchronization restores it.
        Initialize();
        LibraryInventory.CreateItem(ComponentItem);
        Evaluate(ComponentItem."Safety Lead Time", '<0D>');
        ComponentItem.Modify(true);
        LibraryPurchase.CreateVendor(Vendor);
        Evaluate(Vendor."Lead Time Calculation", '<5D>');
        Vendor.Modify(true);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        BaseCalendar.Code := CopyStr(
            LibraryUtility.GenerateRandomCode(BaseCalendar.FieldNo(Code), Database::"Base Calendar"),
            1, MaxStrLen(BaseCalendar.Code));
        BaseCalendar.Insert(true);
        ComponentDueDate := DMY2Date(10, 12, 2026);
        BaseCalendarChange."Base Calendar Code" := BaseCalendar.Code;
        BaseCalendarChange.Validate(Date, ComponentDueDate);
        BaseCalendarChange.Nonworking := true;
        BaseCalendarChange.Insert(true);
        Location."Base Calendar Code" := BaseCalendar.Code;
        Evaluate(Location."Inbound Whse. Handling Time", '<1D>');
        Location.Modify(true);
        LibraryPurchase.CreatePurchaseDocumentWithItem(
            PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order,
            Vendor."No.", ComponentItem."No.", 1, Location.Code, 0D);

        PurchaseLine.Validate("Expected Receipt Date", ComponentDueDate);
        Assert.AreEqual(DMY2Date(9, 12, 2026), PurchaseLine."Planned Receipt Date", 'Standard backward scheduling must use December 9.');
        Assert.AreEqual(DMY2Date(11, 12, 2026), PurchaseLine."Expected Receipt Date", 'The standard calendar round trip must reproduce the drift to December 11.');
        Assert.AreEqual(DMY2Date(4, 12, 2026), PurchaseLine."Order Date", 'Standard scheduling must apply five days of purchase lead time.');

        TempProdOrderComponent."Due Date" := ComponentDueDate;
        Assert.IsTrue(
            SubcPurchaseOrderCreator.SetVendorSuppliedComponentPurchaseDates(PurchaseLine, TempProdOrderComponent),
            InitialComponentDateSyncAssertMsg);
        Assert.AreEqual(ComponentDueDate, PurchaseLine."Expected Receipt Date", ComponentExpectedReceiptDateAssertMsg);
        Assert.AreEqual(DMY2Date(9, 12, 2026), PurchaseLine."Planned Receipt Date", PlannedReceiptDateAssertMsg);
        Assert.AreEqual(DMY2Date(4, 12, 2026), PurchaseLine."Order Date", ComponentOrderDateAssertMsg);
        Assert.AreEqual(PurchaseLine."Planned Receipt Date", PurchaseLine."Requested Receipt Date", 'The requested receipt date must match the planned receipt date.');
        Assert.AreEqual(ComponentDueDate, PurchaseLine."Subc. Last Comp. Due Date", 'The baseline must match the preserved component requirement.');
        Assert.IsTrue(PurchaseLine."Subc. Comp. Date Initialized", ComponentDateInitializedAssertMsg);
        Assert.IsFalse(
            SubcPurchaseOrderCreator.SetVendorSuppliedComponentPurchaseDates(PurchaseLine, TempProdOrderComponent),
            UnchangedComponentDueDateAssertMsg);
        Assert.AreEqual(ComponentDueDate, PurchaseLine."Expected Receipt Date", ComponentExpectedReceiptDateAssertMsg);
    end;

    local procedure VerifyVendorSuppliedComponentPurchaseDates(DirectCreation: Boolean; MultiDayRouting: Boolean)
    var
        CapacityUnitOfMeasure: Record "Capacity Unit of Measure";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        ComponentItem: Record Item;
        BaseCalendar: Record "Base Calendar";
        BaseCalendarChange: Record "Base Calendar Change";
        HomeLocation: Record Location;
        CustomizedCalendarChange: array[2] of Record "Customized Calendar Change";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Item: Record Item;
        WorkCenter: array[2] of Record "Work Center";
        MachineCenter: array[2] of Record "Machine Center";
        Vendor: Record Vendor;
        CalendarManagement: Codeunit "Calendar Management";
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
        ComponentDueDate: Date;
        ExpectedOrderDate: Date;
        ExpectedPlannedReceiptDate: Date;
        FoundRecord: Boolean;
        CapacityIndex: Integer;
    begin
        // [SCENARIO 650504] Vendor-supplied component purchase lines use component requirement dates and standard purchase scheduling.
        Initialize();

        // [GIVEN] A subcontracting production order with a vendor-supplied component and a nonzero purchase lead time
        SetupSubContractingProdOrder(
            Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder,
            "Component Supply Method"::"Vendor-Supplied", LibraryRandom.RandIntInRange(1, 10));
        if MultiDayRouting then begin
            for CapacityIndex := 1 to 2 do begin
                LibraryManufacturing.CalculateWorkCenterCalendar(WorkCenter[CapacityIndex], CalcDate('<-1Y>', WorkDate()), WorkDate());
                LibraryManufacturing.CalculateMachCenterCalendar(MachineCenter[CapacityIndex], CalcDate('<-1Y>', WorkDate()), WorkDate());
            end;
            ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
            ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
            ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
            ProdOrderRoutingLine.FindFirst();
            RoutingHeader.Get(Item."Routing No.");
            RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
            RoutingHeader.Modify(true);
            RoutingLine.SetRange("Routing No.", RoutingHeader."No.");
            RoutingLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
            RoutingLine.FindFirst();
            LibraryManufacturing.CreateCapacityUnitOfMeasure(CapacityUnitOfMeasure, "Capacity Unit of Measure"::Minutes);
            RoutingLine.Validate("Run Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
            RoutingLine.Validate("Run Time", 1440);
            RoutingLine.Modify(true);
            RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
            RoutingHeader.Modify(true);
            LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, true, true, true, false);
            ProdOrderRoutingLine.FindFirst();
            Assert.IsTrue(
                ProdOrderRoutingLine."Ending Date" > ProdOrderRoutingLine."Starting Date",
                MultiDaySubcontractedOperationAssertMsg);
        end;
        BaseCalendar.Code := CopyStr(
            LibraryUtility.GenerateRandomCode(BaseCalendar.FieldNo(Code), Database::"Base Calendar"),
            1, MaxStrLen(BaseCalendar.Code));
        BaseCalendar.Name := 'Component Purchase';
        BaseCalendar.Insert();
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Vendor."Base Calendar Code" := BaseCalendar.Code;
        Evaluate(Vendor."Lead Time Calculation", '<20D>');
        Vendor.Modify(true);
        ProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
        FoundRecord := ProdOrderComponent.FindSet();
        while FoundRecord and
            ((ProdOrderComponent."Component Supply Method" <> "Component Supply Method"::"Vendor-Supplied") or
             (ProdOrderComponent."Location Code" = '')) do
            FoundRecord := ProdOrderComponent.Next() <> 0;
        Assert.IsTrue(FoundRecord, VendorSuppliedComponentAssertMsg);
        HomeLocation.Get(ProdOrderComponent."Location Code");
        HomeLocation."Base Calendar Code" := BaseCalendar.Code;
        Evaluate(HomeLocation."Inbound Whse. Handling Time", '<2D>');
        HomeLocation.Modify(true);
        ComponentItem.Get(ProdOrderComponent."Item No.");
        Evaluate(ComponentItem."Lead Time Calculation", '<10D>');
        Evaluate(ComponentItem."Safety Lead Time", '<3D>');
        ComponentItem.Modify(true);
        if MultiDayRouting then begin
            ComponentDueDate := ProdOrderComponent."Due Date";
            ProdOrderComponent.TestField("Routing Link Code", ProdOrderRoutingLine."Routing Link Code");
            Assert.AreNotEqual(
                ProdOrderRoutingLine."Ending Date", ComponentDueDate,
                ScheduledComponentRequirementAssertMsg);
        end else
            ComponentDueDate := CalcDate('<30D>', WorkDate());
        BaseCalendarChange."Base Calendar Code" := BaseCalendar.Code;
        BaseCalendarChange.Validate(Date, CalcDate('<-2D>', ComponentDueDate));
        BaseCalendarChange.Description := 'Handling calendar test';
        BaseCalendarChange.Nonworking := true;
        BaseCalendarChange.Insert(true);
        BaseCalendarChange.Validate(Date, ComponentDueDate);
        BaseCalendarChange.Description := 'Nonworking component due date';
        BaseCalendarChange.Insert(true);
        CustomizedCalendarChange[1].SetSource(
            CustomizedCalendarChange[1]."Source Type"::Location, HomeLocation.Code, '', BaseCalendar.Code);
        ExpectedPlannedReceiptDate := CalendarManagement.CalcDateBOC2('<5D>', ComponentDueDate, CustomizedCalendarChange, false);
        CustomizedCalendarChange[1].SetSource(
            CustomizedCalendarChange[1]."Source Type"::Vendor, Vendor."No.", '', BaseCalendar.Code);
        CustomizedCalendarChange[2].SetSource(
            CustomizedCalendarChange[2]."Source Type"::Location, HomeLocation.Code, '', BaseCalendar.Code);
        ProdOrderComponent."Due Date" := ComponentDueDate;
        ProdOrderComponent.Modify(true);

        // [WHEN] A subcontracting purchase order is created directly or by carrying out the requisition worksheet
        if DirectCreation then begin
            SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
            ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
            ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
            ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
            ProdOrderRoutingLine.FindFirst();
            Assert.AreEqual(
                1, SubcPurchaseOrderCreator.CreateSubcontractingPurchaseOrderFromRoutingLine(ProdOrderRoutingLine),
                'Direct routing creation must create one subcontracting purchase order.');
        end else begin
            SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
            SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
            SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);
        end;

        // [THEN] The component purchase line uses the component due date and its calculated order schedule
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.SetRange("No.", ProdOrderComponent."Item No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning restore AA0210
        Assert.IsTrue(PurchaseLine.FindFirst(), ComponentPurchaseLineAssertMsg);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        Assert.AreEqual(ProdOrderComponent."Due Date", PurchaseLine."Expected Receipt Date", ComponentExpectedReceiptDateAssertMsg);
        Assert.AreEqual(ExpectedPlannedReceiptDate, PurchaseLine."Planned Receipt Date", PlannedReceiptDateAssertMsg);
        ExpectedOrderDate := CalendarManagement.CalcDateBOC2('<10D>', ExpectedPlannedReceiptDate, CustomizedCalendarChange, true);
        Assert.AreEqual(ExpectedOrderDate, PurchaseLine."Order Date", ComponentOrderDateAssertMsg);
        Assert.IsTrue(PurchaseLine."Order Date" <> WorkDate(), WorkDateOrderDateAssertMsg);

        // [THEN] The subcontracting service line retains the routing operation ending date
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
        PurchaseLine.FindFirst();
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date", PurchaseLine."Expected Receipt Date", ServiceLineExpectedReceiptDateAssertMsg);
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure OpenReturnWithDeletedComponentExplainsExistingReturnOrder()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        OtherProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReturnTransferHeader: Record "Transfer Header";
        ReturnTransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseOrderPage: TestPage "Purchase Order";
        DeletedComponentItemNo: Code[20];
    begin
        // [SCENARIO 660833] An open return with a deleted component line reports the existing return, not missing returnable stock.
        Initialize();

        // [GIVEN] Two transfer-to-vendor components linked to the same subcontracting purchase line
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", 2);
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        ProdOrderRoutingLine.Get(
            ProductionOrder.Status, ProductionOrder."No.", PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        ProdOrderRoutingLine."Transfer WIP Item" := false;
        ProdOrderRoutingLine.Modify(true);
        PurchaseLine."Transfer WIP Item" := false;
        PurchaseLine.Modify(true);

        FindTransferProdOrderComponent(ProdOrderComponent, PurchaseLine);
        ProdOrderComponent.FindFirst();
        OtherProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        OtherProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
        OtherProdOrderComponent.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        OtherProdOrderComponent.SetFilter("Line No.", '<>%1', ProdOrderComponent."Line No.");
        OtherProdOrderComponent.FindFirst();
        OtherProdOrderComponent.Validate("Routing Link Code", ProdOrderComponent."Routing Link Code");
        OtherProdOrderComponent.Validate("Component Supply Method", "Component Supply Method"::"Transfer to Vendor");
        OtherProdOrderComponent.Modify(true);
        DeletedComponentItemNo := OtherProdOrderComponent."Item No.";

        // [GIVEN] Both components are transferred to the subcontractor and included in the first open return
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);
        CreateReturnTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(ReturnTransferHeader, PurchaseLine, true);
        ReturnTransferHeader.TestField(Status, ReturnTransferHeader.Status::Open);
        ReturnTransferLine.SetRange("Document No.", ReturnTransferHeader."No.");
        Assert.RecordCount(ReturnTransferLine, 2);
        ReturnTransferLine.SetRange("Item No.", DeletedComponentItemNo);
        ReturnTransferLine.FindFirst();
        ReturnTransferLine.TestField(Quantity, 2);
        ReturnTransferLine.Delete(true);

        // [GIVEN] The deleted component still has two units at the subcontractor
        OtherProdOrderComponent.Get(
            OtherProdOrderComponent.Status, OtherProdOrderComponent."Prod. Order No.", OtherProdOrderComponent."Prod. Order Line No.", OtherProdOrderComponent."Line No.");
        OtherProdOrderComponent.CalcFields("Subc. Qty. transf. to Subcontr");
        Assert.AreEqual(2, OtherProdOrderComponent."Subc. Qty. transf. to Subcontr", 'The deleted component must still be at the subcontractor.');
        Commit();

        // [WHEN] Creating another return from the same purchase order
        PurchaseOrderPage.OpenView();
        PurchaseOrderPage.GoToRecord(PurchaseHeader);
        asserterror PurchaseOrderPage.CreateReturnFromSubcontractor.Invoke();

        // [THEN] The error identifies both orders and explains how to proceed without changing the open return
        Assert.ExpectedError(StrSubstNo(ReturnTransferOrderAlreadyExistsErr, ReturnTransferHeader."No.", PurchaseHeader."No."));
        ReturnTransferLine.SetRange("Item No.");
        Assert.RecordCount(ReturnTransferLine, 1);
        ReturnTransferLine.FindFirst();
        ReturnTransferLine.TestField("Item No.", ProdOrderComponent."Item No.");
        ReturnTransferLine.TestField(Quantity, 2);
        ReturnTransferLine.TestField("Quantity Shipped", 0);
        ReturnTransferLine.TestField("Quantity Received", 0);
        PurchaseOrderPage.Close();
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure ReleasedReturnExplainsExistingReturnOrder()
    begin
        // [SCENARIO 660833] A released return is identified when creating another return for the same purchase order.
        VerifyExistingReturnAfterReleaseOrShipment(false);
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,HandleTransferOrder,MessageHandler,StateWIPRequest,StateWIPReturnRequest,StateWIPProposal')]
    procedure ShippedReturnExplainsExistingReturnOrder()
    begin
        // [SCENARIO 660833] A shipped but not received return is identified when creating another return for the same purchase order.
        VerifyExistingReturnAfterReleaseOrShipment(true);
    end;

    [Test]
    [HandlerFunctions('DoConfirmCreateProdOrderForSubcontractingProcess,StateWIPReturnRequest')]
    procedure NoReturnableStockWithoutOpenReturnKeepsNothingToReturnError()
    var
        Item: Record Item;
        HomeLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [SCENARIO 660833] With no outbound transfer or open return, the existing no-returnable-stock error is preserved.
        Initialize();
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", 2);
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);

        asserterror CreateReturnTransferOrderForPurchaseOrder(PurchaseHeader);

        Assert.ExpectedError(NothingToReturnErr);
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUTransferAppliesDestinationFlushing()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The outbound transfer replaces the item default with the subcontractor SKU method.
        Initialize();

        // [GIVEN] The item defaults to Pick + Manual and its subcontractor SKU defaults to Backward.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");

        // [WHEN] The subcontractor transfer is created.
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] The same component adopts Backward at the subcontractor location before posting.
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUCancelRestoresMethodBeforeRecreation()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        DestinationSKU: Record "Stockkeeping Unit";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] Cancelling an unshipped transfer restores the source method so recreation uses the updated SKU.
        Initialize();

        // [GIVEN] Component C adopted Backward when transferred from the Pick + Manual location.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        CreateOutboundSKUTransfer(PurchaseHeader);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);

        // [WHEN] The unshipped transfer is cancelled.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C returns to the source with its original method.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::"Pick + Manual", 0);

        // [WHEN] The planner corrects the destination SKU and recreates the transfer.
        DestinationSKU.Get(Destination, Component."Item No.", Component."Variant Code");
        DestinationSKU.Validate("Flushing Method", "Flushing Method"::Manual);
        DestinationSKU.Modify(true);
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] C adopts Manual rather than retaining the cancelled transfer's Backward method.
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Manual);

        // [WHEN] The replacement transfer is cancelled.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] An automatically applied Manual method can also be undone.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::"Pick + Manual", 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKULifecycleCancelAfterDirectTransferChange()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] Rebuilding a transfer line must not lose the original flushing method.
        Initialize();

        // [GIVEN] A direct transfer changed C from Pick + Manual to Backward.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        CreateOutboundSKUTransfer(PurchaseHeader);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
        FindSKUTransferLine(TransferLine, PurchaseHeader, Component);
        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsTrue(TransferHeader."Direct Transfer", 'Expected a direct transfer.');

        // [WHEN] The planner switches off Direct Transfer and cancels the order.
        TransferHeader.Validate("Direct Transfer", false);
        TransferHeader.Modify(true);
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C returns to the source with its original method.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::"Pick + Manual", 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKULifecycleCancelOriginalLineFirst()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        OriginalLine, AdditionalLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] Cancelling the line that changed flushing must leave the remaining line able to undo it.
        Initialize();

        // [GIVEN] Two outbound lines supply C.
        CreateSplitSKUTransfer(PurchaseHeader, Component, OriginalLine, AdditionalLine);

        // [WHEN] The original line is cancelled.
        OriginalLine.Delete(true);

        // [THEN] C still requires Backward at the subcontractor.
        VerifySKUComponent(Component, AdditionalLine."Transfer-to Code", "Flushing Method"::Backward, 0);

        // [WHEN] The last line is cancelled.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C returns to the source with its original method.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::"Pick + Manual", 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKULifecycleCancelAdditionalLineFirst()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        OriginalLine, AdditionalLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] Cancelling the additional line must not clear the original line's restoration state.
        Initialize();

        // [GIVEN] Two outbound lines supply C.
        CreateSplitSKUTransfer(PurchaseHeader, Component, OriginalLine, AdditionalLine);

        // [WHEN] The additional line is cancelled.
        AdditionalLine.Delete(true);

        // [THEN] C still requires Backward at the subcontractor.
        VerifySKUComponent(Component, OriginalLine."Transfer-to Code", "Flushing Method"::Backward, 0);

        // [WHEN] The original line is cancelled.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C returns to the source with its original method.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::"Pick + Manual", 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler')]
    procedure SubcSKULifecyclePostAfterOriginalLineCancelled()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        OriginalLine, AdditionalLine: Record "Transfer Line";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] A remaining transfer still supports backward consumption at receipt.
        Initialize();

        // [GIVEN] Existing stock at the subcontractor replaces the first transfer for C.
        CreateSplitSKUTransfer(PurchaseHeader, Component, OriginalLine, AdditionalLine);
        Destination := AdditionalLine."Transfer-to Code";
        CreateAndPostItemInventory(Component."Item No.", Destination, OriginalLine.Quantity);
        CreateAndPostItemInventory(Component."Item No.", Component."Location Code", AdditionalLine.Quantity);
        OriginalLine.Delete(true);

        // [WHEN] The remaining transfer is posted and the subcontracted operation is received.
        TransferHeader.Get(AdditionalLine."Document No.");
        LibraryVariableStorage.Enqueue('was successfully posted and is now deleted');
        PostDirectTransferOrder(TransferHeader);
        VerifySKUInventory(Component, Destination, 4);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] All four units are consumed at the subcontractor.
        FilterSKUConsumption(ItemLedgerEntry, Component, Destination);
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(-4, ItemLedgerEntry.Quantity, 'Receipt must consume the component at the subcontractor.');
        VerifySKUComponent(Component, Destination, "Flushing Method"::Backward, 4);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUCancelPreservesOverrideMatchingDestination()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] Cancellation must not undo a manual choice that matches the destination SKU.
        Initialize();

        // [GIVEN] The planner chose Backward for C before creating the transfer.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        Component.Validate("Flushing Method", "Flushing Method"::Backward);
        Component.Modify(true);
        CreateOutboundSKUTransfer(PurchaseHeader);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);

        // [WHEN] The transfer is deleted before shipment.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C retains the planner's choice at the source.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::Backward, 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUCancelPreservesLaterEdit()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Source, Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] A change made after transfer creation takes precedence over the original method.
        Initialize();

        // [GIVEN] The planner changes C from the adopted Backward method to Manual.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        Source := Component."Location Code";
        CreateOutboundSKUTransfer(PurchaseHeader);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
        Component.GetBySystemId(Component.SystemId);
        Component.Validate("Flushing Method", "Flushing Method"::Manual);
        Component.Modify(true);

        // [WHEN] The transfer is deleted before shipment.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C retains Manual at the source.
        VerifySKUComponent(Component, Source, "Flushing Method"::Manual, 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUCancelPreservesMethodAfterConsumption()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] Consumption posted after transfer creation prevents restoring the old method.
        Initialize();

        // [GIVEN] One unit of C is consumed from existing subcontractor stock before shipment.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::Manual);
        CreateAndPostItemInventory(Component."Item No.", Destination, 1);
        CreateOutboundSKUTransfer(PurchaseHeader);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
        PostSKUConsumption(Component, 1);

        // [WHEN] The unshipped transfer is cancelled.
        DeleteOutboundSKUTransfer(PurchaseHeader, Component);

        // [THEN] C retains the adopted method and the posted consumption.
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::Backward, 1);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUTransferRecognizesSourceSKUDefault()
    var
        ComponentItem: Record Item;
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Source, Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A default from the source SKU is not a manual override.
        Initialize();

        // [GIVEN] The source SKU defaults to Manual despite the item's Pick + Manual setting.
        CreateSKUTransferItem(ComponentItem, Source, Destination, "Flushing Method"::"Pick + Manual");
        CreateFlushingSKU(ComponentItem, Source, '', "Flushing Method"::Manual);
        CreateFlushingSKU(ComponentItem, Destination, '', "Flushing Method"::Backward);
        CreateSKUTransferPurchase(PurchaseHeader, Component, ComponentItem, Source, Destination, '', "Flushing Method"::Manual);

        // [WHEN] The subcontractor transfer is created.
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] The component adopts the destination default.
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUTransferFallsBackToItemForMissingVariantSKU()
    var
        ComponentItem: Record Item;
        ItemVariant: Record "Item Variant";
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Source, Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A blank-variant SKU cannot supply the missing variant's flushing method.
        Initialize();

        // [GIVEN] The variant defaults to Manual at the source but has no matching destination SKU.
        CreateSKUTransferItem(ComponentItem, Source, Destination, "Flushing Method"::"Pick + Manual");
        LibraryInventory.CreateItemVariant(ItemVariant, ComponentItem."No.");
        CreateFlushingSKU(ComponentItem, Source, ItemVariant.Code, "Flushing Method"::Manual);
        CreateFlushingSKU(ComponentItem, Destination, '', "Flushing Method"::Backward);
        CreateSKUTransferPurchase(PurchaseHeader, Component, ComponentItem, Source, Destination, ItemVariant.Code, "Flushing Method"::Manual);

        // [WHEN] The subcontractor transfer is created.
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] The component uses the item default, not either SKU.
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler')]
    procedure SubcSKUTransferUsesExactTrackedVariant()
    var
        ComponentItem: Record Item;
        ItemVariant: Record "Item Variant";
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Source, Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The order-tracked transfer path selects the exact variant SKU.
        Initialize();

        // [GIVEN] Only the exact variant SKU of the order-tracked item defaults to Backward.
        CreateSKUTransferItem(ComponentItem, Source, Destination, "Flushing Method"::"Pick + Manual");
        LibraryVariableStorage.Enqueue('The change will not affect existing entries.');
        ComponentItem.Validate("Order Tracking Policy", ComponentItem."Order Tracking Policy"::"Tracking Only");
        ComponentItem.Modify(true);
        LibraryInventory.CreateItemVariant(ItemVariant, ComponentItem."No.");
        CreateFlushingSKU(ComponentItem, Destination, '', "Flushing Method"::Manual);
        CreateFlushingSKU(ComponentItem, Destination, ItemVariant.Code, "Flushing Method"::Backward);
        CreateSKUTransferPurchase(PurchaseHeader, Component, ComponentItem, Source, Destination, ItemVariant.Code, "Flushing Method"::"Pick + Manual");

        // [WHEN] The subcontractor transfer is created.
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] The variant is transferred with its own SKU default.
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUTransferPreservesManualOverride()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 659213] A planner with subcontracting edit permissions can transfer a component without losing a manual override.
        Initialize();

        // [GIVEN] The planner changes the component from Pick + Manual to Manual.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        Component.Validate("Flushing Method", "Flushing Method"::Manual);
        Component.Modify(true);

        // [WHEN] The planner creates the transfer with Subcontract. - Edit through the premium manufacturing role.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet('D365 BUS PREMIUM');
        CreateOutboundSKUTransfer(PurchaseHeader);
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] Manual overrides the destination SKU's Backward setting and the edit role grants the subscriber.
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Manual);
        VerifyFlushingPreservationPermission();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUTransferPreservesMethodAfterNetZeroConsumption()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Correcting consumption to zero does not erase the component's posting history.
        Initialize();

        // [GIVEN] The component has two offsetting consumption entries at the source.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::Manual);
        PostOffsettingConsumption(Component);

        // [WHEN] The subcontractor transfer is created.
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] Both entries remain and the component retains Manual.
        VerifyOffsettingConsumption(Component);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Manual);
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder')]
    procedure SubcSKUTransferIgnoresOtherOrderConsumption()
    var
        Component, OtherComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        OtherOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Only the transferred component's own consumption history blocks defaulting.
        Initialize();

        // [GIVEN] Only a second order for the same item has consumption history.
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::Manual);
        ProdOrderLine.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.");
        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            OtherOrder, Component.Status, OtherOrder."Source Type"::Item, ProdOrderLine."Item No.", 4, Component."Location Code");
        OtherComponent.SetRange(Status, OtherOrder.Status);
        OtherComponent.SetRange("Prod. Order No.", OtherOrder."No.");
        OtherComponent.SetRange("Item No.", Component."Item No.");
        OtherComponent.FindFirst();
        PostOffsettingConsumption(OtherComponent);

        // [WHEN] Only the first order's subcontractor transfer is created.
        CreateOutboundSKUTransfer(PurchaseHeader);

        // [THEN] The second order is unchanged and the first adopts Backward.
        VerifyOffsettingConsumption(OtherComponent);
        VerifySKUComponent(OtherComponent, Component."Location Code", "Flushing Method"::Manual, 0);
        VerifySKUTransfer(PurchaseHeader, Component, Destination, "Flushing Method"::Backward);
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler')]
    procedure SubcSKUTransferRetainsDestinationMethodOnPosting()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Posting a direct transfer retains the method adopted at creation.
        Initialize();

        // [GIVEN] Four units are ready for transfer to the subcontractor.
        CreateStockedSKUTransfer(PurchaseHeader, Component, Destination, TransferHeader);

        // [WHEN] The transfer is posted.
        PostDirectTransferOrder(TransferHeader);

        // [THEN] All stock is at the subcontractor and the component still uses Backward.
        VerifySKUInventory(Component, Destination, 4);
        VerifySKUComponent(Component, Destination, "Flushing Method"::Backward, 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler')]
    procedure SubcSKUTransferReturnDeletionAfterConsumption()
    var
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        ReturnLine: Record "Transfer Line";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Deleting an unshipped return restores the location without revalidating Backward after consumption.
        Initialize();

        // [GIVEN] One unit is consumed at the subcontractor and the remaining three are on a return order.
        CreateStockedSKUTransfer(PurchaseHeader, Component, Destination, TransferHeader);
        PostDirectTransferOrder(TransferHeader);
        PostSKUConsumption(Component, 1);
        LibraryVariableStorage.Enqueue('Expected a return transfer order.');
        CreateReturnTransferOrderForPurchaseOrder(PurchaseHeader);
        ReturnLine.SetRange("Subc. Purch. Order No.", PurchaseHeader."No.");
        ReturnLine.SetRange("Subc. Return Order", true);
        ReturnLine.SetRange("Item No.", Component."Item No.");
        ReturnLine.FindFirst();
        Assert.AreEqual(3, ReturnLine.Quantity, 'Only unconsumed units should be returned.');

        // [WHEN] The unshipped return line is deleted.
        ReturnLine.Delete(true);

        // [THEN] The subcontractor location is restored with consumption and Backward flushing intact.
        VerifySKUInventory(Component, Destination, 3);
        VerifySKUComponent(Component, Destination, "Flushing Method"::Backward, 1);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmViewCreatedDocumentHandler,HandleExpectedSubcTransferOrder,ExpectedPostedTransferMessageHandler')]
    procedure SubcSKUTransferReceiptConsumesAtDestination()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        Component: Record "Prod. Order Component";
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        Destination: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Receiving the subcontracted operation automatically consumes the transferred component.
        Initialize();

        // [GIVEN] Four units have been transferred to the subcontractor without manual consumption.
        CreateStockedSKUTransfer(PurchaseHeader, Component, Destination, TransferHeader);
        PostDirectTransferOrder(TransferHeader);
        VerifySKUInventory(Component, Destination, 4);

        // [WHEN] The subcontracting order is received.
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] All four units were consumed at the subcontractor for this component.
        FilterSKUConsumption(ItemLedgerEntry, Component, Destination);
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(-4, ItemLedgerEntry.Quantity, 'Receipt must backward flush all transferred stock at the subcontractor.');
        VerifySKUInventory(Component, Destination, 0);
        VerifySKUComponent(Component, Destination, "Flushing Method"::Backward, 4);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. Purch. Subcont. Test");
        LibrarySetupStorage.Restore();
        LibraryVariableStorage.Clear();

        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. Purch. Subcont. Test");

        SubcontractingMgmtLibrary.Initialize();
        LibraryMfgManagement.Initialize();
        SubSetupLibrary.InitSetupFields();
        LibraryERMCountryData.CreateVATData();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Purch. Subcont. Test");
    end;

    local procedure CreateSKUTransferOrderFixture(var PurchaseHeader: Record "Purchase Header"; var Component: Record "Prod. Order Component"; var Destination: Code[10]; ItemMethod: Enum "Flushing Method")
    var
        ComponentItem: Record Item;
        Source: Code[10];
    begin
        CreateSKUTransferItem(ComponentItem, Source, Destination, ItemMethod);
        CreateFlushingSKU(ComponentItem, Destination, '', "Flushing Method"::Backward);
        CreateSKUTransferPurchase(PurchaseHeader, Component, ComponentItem, Source, Destination, '', ItemMethod);
    end;

    local procedure CreateSKUTransferItem(var ComponentItem: Record Item; var Source: Code[10]; var Destination: Code[10]; ItemMethod: Enum "Flushing Method")
    var
        Location: Record Location;
        ManufacturingSetup: Record "Manufacturing Setup";
        TransferRoute: Record "Transfer Route";
    begin
        ManufacturingSetup.Get();
        ManufacturingSetup.Validate("Components at Location", '');
        ManufacturingSetup.Modify(true);
        SetupSubcontractingEnvironment();
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Source := Location.Code;
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Destination := Location.Code;
        LibraryWarehouse.CreateTransferRoute(TransferRoute, Source, Destination);
        TransferRoute.Validate("Direct Transfer", true);
        TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Shipment and Receipt");
        TransferRoute.Modify(true);
        LibraryManufacturing.CreateItemManufacturing(ComponentItem, "Costing Method"::FIFO, 10, "Reordering Policy"::"Lot-for-Lot", ItemMethod, '', '');
    end;

    local procedure CreateFlushingSKU(ComponentItem: Record Item; LocationCode: Code[10]; VariantCode: Code[10]; FlushingMethod: Enum "Flushing Method")
    var
        StockkeepingUnit: Record "Stockkeeping Unit";
    begin
        LibraryInventory.CreateStockkeepingUnitForLocationAndVariant(StockkeepingUnit, LocationCode, ComponentItem."No.", VariantCode);
        StockkeepingUnit.Validate("Flushing Method", FlushingMethod);
        StockkeepingUnit.Modify(true);
    end;

    local procedure CreateSKUTransferPurchase(var PurchaseHeader: Record "Purchase Header"; var Component: Record "Prod. Order Component"; ComponentItem: Record Item; Source: Code[10]; Destination: Code[10]; VariantCode: Code[10]; SourceMethod: Enum "Flushing Method")
    var
        FinishedItem: Record Item;
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionBOMLine: Record "Production BOM Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        RoutingLink: Record "Routing Link";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
    begin
        CreateAndCalculateNeededWorkCenter(WorkCenter, true);
        Vendor.Get(WorkCenter."Subcontractor No.");
        Vendor.Validate("Subc. Location Code", Destination);
        Vendor.Modify(true);

        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLineSetup(RoutingLine, RoutingHeader, WorkCenter."No.", '100', 1, 1);
        LibraryManufacturing.CreateRoutingLink(RoutingLink);
        RoutingLine.Validate("Routing Link Code", RoutingLink.Code);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        LibraryManufacturing.CreateProductionBOMHeader(ProductionBOMHeader, ComponentItem."Base Unit of Measure");
        LibraryManufacturing.CreateProductionBOMLine(ProductionBOMHeader, ProductionBOMLine, '', ProductionBOMLine.Type::Item, ComponentItem."No.", 1);
        ProductionBOMLine.Validate("Variant Code", VariantCode);
        ProductionBOMLine.Validate("Routing Link Code", RoutingLink.Code);
        ProductionBOMLine.Validate("Component Supply Method", "Component Supply Method"::"Transfer to Vendor");
        ProductionBOMLine.Modify(true);
        ProductionBOMHeader.Validate(Status, ProductionBOMHeader.Status::Certified);
        ProductionBOMHeader.Modify(true);
        LibraryManufacturing.CreateItemManufacturing(
            FinishedItem, "Costing Method"::FIFO, 10, "Reordering Policy"::"Lot-for-Lot", "Flushing Method"::Manual, RoutingHeader."No.", ProductionBOMHeader."No.");
        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, FinishedItem."No.", 4, Source);

        LibraryVariableStorage.Enqueue('Do you want to view it?');
        LibraryVariableStorage.Enqueue(false);
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(RoutingHeader."No.", WorkCenter."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.SetRange("Operation No.", RoutingLine."Operation No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        FindTransferProdOrderComponent(Component, PurchaseLine);
        Component.FindFirst();
        Assert.AreEqual(VariantCode, Component."Variant Code", 'Production order did not inherit the BOM variant.');
        VerifySKUComponent(Component, Source, SourceMethod, 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure CreateOutboundSKUTransfer(var PurchaseHeader: Record "Purchase Header")
    begin
        LibraryVariableStorage.Enqueue('Expected an outbound transfer order.');
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
    end;

    local procedure CreateSplitSKUTransfer(var PurchaseHeader: Record "Purchase Header"; var Component: Record "Prod. Order Component"; var OriginalLine: Record "Transfer Line"; var AdditionalLine: Record "Transfer Line")
    var
        PurchaseLine: Record "Purchase Line";
        Destination: Code[10];
    begin
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Prod. Order No.", Component."Prod. Order No.");
        PurchaseLine.FindFirst();
        PurchaseLine.Validate(Quantity, 2);
        PurchaseLine.Modify(true);
        CreateOutboundSKUTransfer(PurchaseHeader);
        FindSKUTransferLine(OriginalLine, PurchaseHeader, Component);

        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.Validate(Quantity, 4);
        PurchaseLine.Modify(true);
        CreateOutboundSKUTransfer(PurchaseHeader);
        AdditionalLine.SetFilter("SystemId", '<>%1', OriginalLine.SystemId);
        FindSKUTransferLine(AdditionalLine, PurchaseHeader, Component);
        Assert.AreEqual(2, OriginalLine.Quantity, 'Unexpected original quantity.');
        Assert.AreEqual(2, AdditionalLine.Quantity, 'Unexpected additional quantity.');
        VerifySKUComponent(Component, Destination, "Flushing Method"::Backward, 0);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure CreateStockedSKUTransfer(var PurchaseHeader: Record "Purchase Header"; var Component: Record "Prod. Order Component"; var Destination: Code[10]; var TransferHeader: Record "Transfer Header")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        CreateSKUTransferOrderFixture(PurchaseHeader, Component, Destination, "Flushing Method"::"Pick + Manual");
        CreateAndPostItemInventory(Component."Item No.", Component."Location Code", 4);
        CreateOutboundSKUTransfer(PurchaseHeader);
        LibraryVariableStorage.Enqueue('was successfully posted and is now deleted');
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange("Prod. Order No.", Component."Prod. Order No.");
        PurchaseLine.FindFirst();
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
    end;

    local procedure PostSKUConsumption(Component: Record "Prod. Order Component"; Quantity: Decimal)
    var
        ComponentItem: Record Item;
        ProdOrderLine: Record "Prod. Order Line";
    begin
        Component.GetBySystemId(Component.SystemId);
        ComponentItem.Get(Component."Item No.");
        ProdOrderLine.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.");
        LibraryMfgManagement.PostConsumptionForComponent(ProdOrderLine, Component, ComponentItem, Quantity);
    end;

    local procedure PostOffsettingConsumption(Component: Record "Prod. Order Component")
    begin
        CreateAndPostItemInventory(Component."Item No.", Component."Location Code", 4);
        PostSKUConsumption(Component, 1);
        PostSKUConsumption(Component, -1);
        VerifyOffsettingConsumption(Component);
        VerifySKUComponent(Component, Component."Location Code", "Flushing Method"::Manual, 0);
    end;

    local procedure FilterSKUConsumption(var ItemLedgerEntry: Record "Item Ledger Entry"; Component: Record "Prod. Order Component"; LocationCode: Code[10])
    begin
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Consumption);
        ItemLedgerEntry.SetRange("Order Type", ItemLedgerEntry."Order Type"::Production);
        ItemLedgerEntry.SetRange("Order No.", Component."Prod. Order No.");
        ItemLedgerEntry.SetRange("Order Line No.", Component."Prod. Order Line No.");
        ItemLedgerEntry.SetRange("Prod. Order Comp. Line No.", Component."Line No.");
        ItemLedgerEntry.SetRange("Item No.", Component."Item No.");
        ItemLedgerEntry.SetRange("Variant Code", Component."Variant Code");
        ItemLedgerEntry.SetRange("Location Code", LocationCode);
    end;

    local procedure VerifyOffsettingConsumption(Component: Record "Prod. Order Component")
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        FilterSKUConsumption(ItemLedgerEntry, Component, Component."Location Code");
        Assert.RecordCount(ItemLedgerEntry, 2);
        ItemLedgerEntry.FindFirst();
        Assert.AreEqual(-1, ItemLedgerEntry.Quantity, 'Missing consumption.');
        ItemLedgerEntry.FindLast();
        Assert.AreEqual(1, ItemLedgerEntry.Quantity, 'Missing negative consumption correction.');
    end;

    local procedure VerifyFlushingPreservationPermission()
    var
        AggregatePermissionSet: Record "Aggregate Permission Set";
        ExpandedPermission: Record "Expanded Permission";
    begin
        // The manufacturing role can mask a missing grant in the subcontracting role.
        AggregatePermissionSet.SetRange("Role ID", 'Subcontract. - Edit');
        AggregatePermissionSet.FindFirst();
        Assert.IsTrue(
            ExpandedPermission.Get(AggregatePermissionSet."App ID", AggregatePermissionSet."Role ID", ExpandedPermission."Object Type"::Codeunit, Codeunit::"Subc. Comp. Flush Preservation"),
            'Subcontract. - Edit must include the flushing preservation subscriber.');
        Assert.AreEqual(ExpandedPermission."Execute Permission"::Yes, ExpandedPermission."Execute Permission", 'The flushing preservation subscriber must be executable.');
    end;

    local procedure VerifySKUComponent(Component: Record "Prod. Order Component"; ExpectedLocation: Code[10]; ExpectedMethod: Enum "Flushing Method"; ExpectedConsumption: Decimal)
    begin
        Component.GetBySystemId(Component.SystemId);
        Component.CalcFields("Act. Consumption (Qty)");
        Assert.AreEqual(ExpectedLocation, Component."Location Code", 'Unexpected component location.');
        Assert.AreEqual(4, Component."Expected Qty. (Base)", 'Unexpected component demand.');
        Assert.AreEqual(ExpectedConsumption, Component."Act. Consumption (Qty)", 'Unexpected component consumption.');
        Assert.AreEqual(4 - ExpectedConsumption, Component."Remaining Qty. (Base)", 'Unexpected remaining component quantity.');
        Assert.AreEqual(ExpectedMethod, Component."Flushing Method", 'Unexpected component flushing method at the transfer location.');
    end;

    local procedure DeleteOutboundSKUTransfer(PurchaseHeader: Record "Purchase Header"; Component: Record "Prod. Order Component")
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        FindSKUTransferLine(TransferLine, PurchaseHeader, Component);
        TransferHeader.Get(TransferLine."Document No.");
        TransferHeader.Delete(true);
    end;

    local procedure FindSKUTransferLine(var TransferLine: Record "Transfer Line"; PurchaseHeader: Record "Purchase Header"; Component: Record "Prod. Order Component")
    begin
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseHeader."No.");
        TransferLine.SetRange("Subc. Prod. Order No.", Component."Prod. Order No.");
        TransferLine.SetRange("Subc. Prod. Order Line No.", Component."Prod. Order Line No.");
        TransferLine.SetRange("Subc. Prod. Ord. Comp Line No.", Component."Line No.");
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
    end;

    local procedure VerifySKUTransfer(PurchaseHeader: Record "Purchase Header"; Component: Record "Prod. Order Component"; Destination: Code[10]; ExpectedMethod: Enum "Flushing Method")
    var
        TransferLine: Record "Transfer Line";
    begin
        FindSKUTransferLine(TransferLine, PurchaseHeader, Component);
        Assert.AreEqual(Component."Location Code", TransferLine."Transfer-from Code", 'Unexpected transfer source.');
        Assert.AreEqual(Destination, TransferLine."Transfer-to Code", 'Unexpected transfer destination.');
        Assert.AreEqual(Component."Variant Code", TransferLine."Variant Code", 'Unexpected transfer variant.');
        Assert.AreEqual(4, TransferLine."Quantity (Base)", 'Unexpected transfer quantity.');
        LibraryVariableStorage.AssertEmpty();
        VerifySKUComponent(Component, Destination, ExpectedMethod, 0);
    end;

    local procedure VerifySKUInventory(Component: Record "Prod. Order Component"; Destination: Code[10]; ExpectedQuantity: Decimal)
    var
        ComponentItem: Record Item;
    begin
        ComponentItem.Get(Component."Item No.");
        ComponentItem.SetRange("Location Filter", Component."Location Code");
        ComponentItem.CalcFields(Inventory);
        Assert.AreEqual(0, ComponentItem.Inventory, 'Stock should have left the source location.');
        ComponentItem.SetRange("Location Filter", Destination);
        ComponentItem.CalcFields(Inventory);
        Assert.AreEqual(ExpectedQuantity, ComponentItem.Inventory, 'Unexpected stock at the subcontractor.');
    end;

    local procedure SetupSubcontractingEnvironment()
    begin
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
    end;

    local procedure CreateSubcontractingWorkCenters(var WorkCenter: array[2] of Record "Work Center"; var MachineCenter: array[2] of Record "Machine Center")
    begin
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
    end;

    local procedure SetupProductionItemWithTransferComponent(var Item: Record Item; var WorkCenter: array[2] of Record "Work Center"; var MachineCenter: array[2] of Record "Machine Center"; ComponentSupplyMethod: Enum "Component Supply Method")
    begin
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, ComponentSupplyMethod);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);
    end;

    local procedure CreateProductionOrderWithTransferRoute(var ProductionOrder: Record "Production Order"; var Location: Record Location; var Item: Record Item; ProductionQty: Decimal)
    begin
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", ProductionQty, Location.Code);
    end;

    local procedure CreateSubcontractingPurchaseOrderForProdOrder(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var Item: Record Item; var WorkCenter: array[2] of Record "Work Center"; var ProductionOrder: Record "Production Order")
    begin
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");
        PurchaseLine.SetCurrentKey("Prod. Order No.", "Prod. Order Line No.", "Routing No.", "Operation No.");
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
#pragma warning disable AA0210
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
    end;

    local procedure CreateTransferOrderForPurchaseOrder(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.SetRecFilter();
        Report.Run(Report::"Subc. Create Transf. Order", true, false, PurchaseHeader);
    end;

    local procedure VerifyExistingReturnAfterReleaseOrShipment(ShipReturn: Boolean)
    var
        Item: Record Item;
        HomeLocation: Record Location;
        InTransitLocation: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReturnTransferHeader: Record "Transfer Header";
        ReturnTransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        TransferRoute: Record "Transfer Route";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseOrderPage: TestPage "Purchase Order";
    begin
        Initialize();

        // [GIVEN] Components are transferred to the subcontractor, without WIP transfers.
        SetupSubContractingProdOrder(Item, HomeLocation, WorkCenter, MachineCenter, ProductionOrder, "Component Supply Method"::"Transfer to Vendor", 2);
        CreateSubcontractingPurchaseOrderForProdOrder(PurchaseHeader, PurchaseLine, Item, WorkCenter, ProductionOrder);
        ProdOrderRoutingLine.Get(
            ProductionOrder.Status, ProductionOrder."No.", PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        ProdOrderRoutingLine."Transfer WIP Item" := false;
        ProdOrderRoutingLine.Modify(true);
        PurchaseLine."Transfer WIP Item" := false;
        PurchaseLine.Modify(true);
        CreateTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(TransferHeader, PurchaseLine, false);
        PostDirectTransferOrder(TransferHeader);

        // [GIVEN] A non-direct return can be shipped separately from receipt.
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, TransferHeader."Transfer-to Code", TransferHeader."Transfer-from Code", InTransitLocation.Code, '', '');
        CreateReturnTransferOrderForPurchaseOrder(PurchaseHeader);
        FindTransferOrderForPurchaseLine(ReturnTransferHeader, PurchaseLine, true);
        ReturnTransferHeader.TestField("Direct Transfer", false);
        if ShipReturn then
            LibraryWarehouse.PostTransferOrder(ReturnTransferHeader, true, false)
        else
            LibraryWarehouse.ReleaseTransferOrder(ReturnTransferHeader);
        ReturnTransferHeader.Get(ReturnTransferHeader."No.");
        ReturnTransferHeader.TestField(Status, ReturnTransferHeader.Status::Released);
        Commit();

        // [WHEN] Creating another return after release or shipment of the existing return.
        PurchaseOrderPage.OpenView();
        PurchaseOrderPage.GoToRecord(PurchaseHeader);
        asserterror PurchaseOrderPage.CreateReturnFromSubcontractor.Invoke();

        // [THEN] The error identifies both orders, and the existing return remains released and unreceived.
        Assert.ExpectedError(StrSubstNo(ReturnTransferOrderAlreadyExistsErr, ReturnTransferHeader."No.", PurchaseHeader."No."));
        ReturnTransferHeader.Get(ReturnTransferHeader."No.");
        ReturnTransferHeader.TestField(Status, ReturnTransferHeader.Status::Released);
        ReturnTransferLine.SetRange("Document No.", ReturnTransferHeader."No.");
        ReturnTransferLine.SetRange("Derived From Line No.", 0);
        ReturnTransferLine.FindSet();
        repeat
            ReturnTransferLine.TestField("Quantity Received", 0);
            if ShipReturn then
                ReturnTransferLine.TestField("Quantity Shipped", ReturnTransferLine.Quantity)
            else
                ReturnTransferLine.TestField("Quantity Shipped", 0);
        until ReturnTransferLine.Next() = 0;
        PurchaseOrderPage.Close();
    end;

    local procedure CreateReturnTransferOrderForPurchaseOrder(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.SetRecFilter();
        Report.Run(Report::"Subc. Create SubCReturnOrder", true, false, PurchaseHeader);
    end;

    local procedure SetupSubContractingProdOrder(var Item: Record Item; var Location: Record Location; var WorkCenter: array[2] of Record "Work Center"; var MachineCenter: array[2] of Record "Machine Center"; var ProductionOrder: Record "Production Order"; ComponentSupplyMethod: Enum "Component Supply Method"; ProductionQty: Decimal)
    begin
        SetupSubcontractingEnvironment();
        CreateSubcontractingWorkCenters(WorkCenter, MachineCenter);
        SetupProductionItemWithTransferComponent(Item, WorkCenter, MachineCenter, ComponentSupplyMethod);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateProductionOrderWithTransferRoute(ProductionOrder, Location, Item, ProductionQty);
        CreateInventoryForAllComponents(ProductionOrder);
    end;

    local procedure FindTransferProdOrderComponent(var ProdOrderComponent: Record "Prod. Order Component"; PurchaseLine: Record "Purchase Line")
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        ProdOrderRoutingLine.SetRange("Routing No.", PurchaseLine."Routing No.");
        ProdOrderRoutingLine.SetRange("Operation No.", PurchaseLine."Operation No.");
        ProdOrderRoutingLine.FindFirst();

        ProdOrderComponent.SetCurrentKey(Status, "Prod. Order No.", "Routing Link Code");
        ProdOrderComponent.SetRange(Status, "Production Order Status"::Released);
        ProdOrderComponent.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        ProdOrderComponent.SetRange("Routing Link Code", ProdOrderRoutingLine."Routing Link Code");
        ProdOrderComponent.SetRange("Subc. Purchase Order Filter", PurchaseLine."Document No.");
#pragma warning disable AA0210
        ProdOrderComponent.SetRange("Component Supply Method", ProdOrderComponent."Component Supply Method"::"Transfer to Vendor");
#pragma warning restore AA0210
    end;

    local procedure FindTransferOrderForPurchaseLine(var TransferHeader: Record "Transfer Header"; PurchaseLine: Record "Purchase Line"; IsReturnOrder: Boolean)
    var
        TransferLine: Record "Transfer Line";
    begin
#pragma warning disable AA0210
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseLine."Document No.");
        TransferLine.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        TransferLine.SetRange("Subc. Prod. Order No.", PurchaseLine."Prod. Order No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        TransferLine.SetRange("Subc. Return Order", IsReturnOrder);
#pragma warning restore AA0210
        TransferLine.FindFirst();
        TransferHeader.Get(TransferLine."Document No.");
    end;

    local procedure CreateAndPostItemInventory(ItemNo: Code[20]; LocationCode: Code[10]; Qty: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, '', Qty);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure PostDirectTransferOrder(var TransferHeader: Record "Transfer Header")
    var
        TransferOrderPage: TestPage "Transfer Order";
    begin
        TransferOrderPage.OpenView();
        TransferOrderPage.GoToRecord(TransferHeader);
        TransferOrderPage.Post.Invoke();
    end;

    local procedure ConfigureSubcontractorLocationBins(var SubcLocation: Record Location; var OpenShopFloorBin: Record Bin; var ToProductionBin: Record Bin; SubcLocationCode: Code[10])
    begin
        SubcLocation.Get(SubcLocationCode);
        SubcLocation."Bin Mandatory" := true;
        SubcLocation.Modify();
        LibraryWarehouse.CreateBin(OpenShopFloorBin, SubcLocation.Code, '', '', '');
        LibraryWarehouse.CreateBin(ToProductionBin, SubcLocation.Code, '', '', '');
        // The default production bins are assigned directly: validating them runs Location.CheckBinCode, which
        // requires a Bin Mandatory location. Bin Mandatory itself is likewise set directly because validating the
        // subcontractor location through "Subc. Location Code" deliberately rejects Bin Mandatory locations.
        SubcLocation."Open Shop Floor Bin Code" := OpenShopFloorBin.Code;
        SubcLocation."To-Production Bin Code" := ToProductionBin.Code;
        SubcLocation.Modify();
    end;

    local procedure CreateInventoryForAllComponents(ProductionOrder: Record "Production Order")
    var
        ProdOrderComponent: Record "Prod. Order Component";
    begin
        ProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
        if ProdOrderComponent.FindSet() then
            repeat
                CreateAndPostItemInventory(ProdOrderComponent."Item No.", ProdOrderComponent."Location Code", ProdOrderComponent."Expected Quantity");
            until ProdOrderComponent.Next() = 0;
    end;

    local procedure SetTransferWIPItemOnRoutingLine(RoutingNo: Code[20]; WorkCenterNo: Code[20]; TransferWIPItem: Boolean)
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
    begin
        RoutingHeader.Get(RoutingNo);
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);

        RoutingLine.SetRange("Routing No.", RoutingHeader."No.");
        RoutingLine.SetRange(Type, RoutingLine.Type::"Work Center");
        RoutingLine.SetRange("No.", WorkCenterNo);
        RoutingLine.FindFirst();
        RoutingLine."Transfer WIP Item" := TransferWIPItem;
        RoutingLine.Modify(true);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure CalcWIPQtyBaseAtSubcontractor(PurchaseLine: Record "Purchase Line"): Decimal
    var
        SubcWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
    begin
        SubcWIPLedgerEntry.SetCurrentKey("Prod. Order No.", "Prod. Order Status", "Prod. Order Line No.", "Routing Reference No.", "Routing No.", "Operation No.", "Location Code");
        SubcWIPLedgerEntry.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        SubcWIPLedgerEntry.SetRange("Prod. Order Status", "Production Order Status"::Released);
        SubcWIPLedgerEntry.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        SubcWIPLedgerEntry.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        SubcWIPLedgerEntry.SetRange("Routing No.", PurchaseLine."Routing No.");
        SubcWIPLedgerEntry.SetRange("Operation No.", PurchaseLine."Operation No.");
        SubcWIPLedgerEntry.SetRange("In Transit", false);
        SubcWIPLedgerEntry.CalcSums("Quantity (Base)");
        exit(SubcWIPLedgerEntry."Quantity (Base)");
    end;

    local procedure VerifySubcDocumentsAndWIPUnchangedAfterInvoiceDeletion(InvoiceHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; PurchRcptLine: Record "Purch. Rcpt. Line"; ExpectedWIPQtyBase: Decimal)
    var
        InvoiceLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
    begin
        Assert.IsFalse(InvoiceHeader.Get(InvoiceHeader."Document Type", InvoiceHeader."No."), 'The purchase invoice must be deleted.');
        InvoiceLine.SetRange("Document Type", InvoiceHeader."Document Type");
        InvoiceLine.SetRange("Document No.", InvoiceHeader."No.");
        Assert.RecordIsEmpty(InvoiceLine);

        Assert.IsTrue(PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No."), 'The subcontracting purchase order must not be deleted.');

        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(PurchRcptLine.Quantity, PurchRcptLine."Qty. Rcd. Not Invoiced", 'The subcontracting receipt must remain uninvoiced.');

        Assert.AreEqual(ExpectedWIPQtyBase, CalcWIPQtyBaseAtSubcontractor(PurchaseLine), 'The WIP quantity at the subcontractor must not change.');
    end;

}