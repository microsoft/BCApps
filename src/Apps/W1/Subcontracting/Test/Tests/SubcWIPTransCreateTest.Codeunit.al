// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Family;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.TestLibraries.Utilities;

codeunit 149911 "Subc. WIP Trans. Create Test"
{
    // [FEATURE] WIP Item Transfer for Subcontracting
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    [Test]
    procedure WIPSelectionRejectsPersistentBufferBeforeMutation()
    var
        PurchaseLine: Record "Purchase Line";
        TempProductionLine: Record "Prod. Order Line" temporary;
        TempRouting: Record "Prod. Order Routing Line" temporary;
        SubcontractingManagement: Codeunit "Subcontracting Management";
        SourceVersions: Dictionary of [Text, BigInteger];
    begin
        // [SCENARIO 654802] Invalid buffer arguments are rejected before clearing any selection buffers.
        Initialize();
        TempProductionLine.Insert();
        TempRouting.Insert();

        // [WHEN] A persistent purchase buffer is supplied alongside temporary output buffers.
        asserterror SubcontractingManagement.ProtectWIPSelection(PurchaseLine, TempProductionLine, TempRouting, SourceVersions);

        // [THEN] The internal error is generic and precedes buffer deletion or persistent selection reads.
        Assert.ExpectedError('An error has occurred. If the error persists, please contact your system administrator.');
        Assert.AreEqual(1, TempProductionLine.Count(), 'Invalid arguments must not clear the production buffer.');
        Assert.AreEqual(1, TempRouting.Count(), 'Invalid arguments must not clear the routing buffer.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    [Scope('OnPrem')]
    procedure CoveredWIPExplainsWhyNoTransferIsCreated()
    var
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        SubcPurchaseHeaderExt: Codeunit "Subc. Purchase Header Ext";
        OriginalQuantity: Decimal;
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [SCENARIO 648962] An existing WIP-only transfer fully covers positive eligible demand.
        Initialize();

        // [GIVEN] WIP demand with no eligible components is fully covered by an outbound transfer.
        CreateWIPOnlyTransfer(PurchaseHeader, TransferHeader, TransferLine);
        OriginalQuantity := TransferLine.Quantity;
        Assert.IsTrue(OriginalQuantity > 0, 'The WIP transfer must cover positive demand.');
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(PurchaseHeader);

        // [WHEN] Attempting to create the same WIP transfer again.
        asserterror PurchaseOrder.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Coverage is explained and no duplicate WIP quantity is created.
        Assert.ExpectedError(SubcPurchaseHeaderExt.CreateCoveredTransferErrorInfo(PurchaseHeader).Message);
        Assert.AreEqual(1, TransferLine.Count(), 'No duplicate WIP line should be created.');
        TransferLine.FindFirst();
        Assert.AreEqual(OriginalQuantity, TransferLine.Quantity, 'Covered WIP quantity must not change.');
        PurchaseOrder.Close();
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    [Scope('OnPrem')]
    procedure ShippedWIPCoverageExplainsAndNavigates()
    var
        PurchaseHeader: Record "Purchase Header";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        SubcPurchaseHeaderExt: Codeunit "Subc. Purchase Header Ext";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [SCENARIO 648962] WIP in transit explains coverage and the released unposted document remains navigable.
        Initialize();

        // [GIVEN] A WIP-only outbound transfer has been shipped but not received.
        CreateWIPOnlyTransfer(PurchaseHeader, TransferHeader, TransferLine);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);
        TransferHeader.Get(TransferHeader."No.");
        TransferLine.FindFirst();
        Assert.AreEqual(TransferLine.Quantity, TransferLine."Quantity Shipped", 'The WIP transfer must be shipped.');
        Assert.AreEqual(TransferHeader.Status::Released, TransferHeader.Status, 'The in-transit document must be released.');
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(PurchaseHeader);

        // [WHEN] Attempting another transfer while WIP is in transit.
        asserterror PurchaseOrder.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Coverage is explained and the action opens the existing shipped transfer.
        Assert.ExpectedError(SubcPurchaseHeaderExt.CreateCoveredTransferErrorInfo(PurchaseHeader).Message);
        PurchaseOrder.Close();
        OpenedTransferOrderNo := '';
        SubcPurchaseHeaderExt.ShowOutboundTransferOrdersForPurchHeader(
            SubcPurchaseHeaderExt.CreateCoveredTransferErrorInfo(PurchaseHeader));
        Assert.AreEqual(TransferHeader."No.", OpenedTransferOrderNo, 'The action must open the shipped outbound transfer.');
    end;

    local procedure CreateWIPOnlyTransfer(var PurchaseHeader: Record "Purchase Header"; var TransferHeader: Record "Transfer Header"; var TransferLine: Record "Transfer Line")
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        CreateAndUpdateTransferRoute(ProductionOrder."Location Code", Vendor."Subc. Location Code");
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(PurchaseHeader);
        PurchaseOrder.CreateTransfOrdToSubcontractor.Invoke();
        PurchaseOrder.Close();
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Transfer WIP Item", true);
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.SetRange("Derived From Line No.", 0);
        Assert.AreEqual(1, TransferLine.Count(), 'Expected exactly one WIP transfer line.');
        TransferLine.FindFirst();
        TransferHeader.Get(TransferLine."Document No.");
    end;

    [Test]
    procedure TransferWIPItemFlagFromRoutingLineToPurchaseLine()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        SubcCalculateSubContracts: Report "Subc. Calculate Subcontracts";
    begin
        // [SCENARIO] The "Transfer WIP Item" flag set on a Routing Line is propagated through the
        // Prod. Order Routing Line to the Purchase Line when the subcontracting purchase order
        // is created via the Subcontracting Worksheet (Calculate Subcontracts → Carry Out Action).

        // [GIVEN] Complete setup of Manufacturing, Work- and Machine Centers, subcontracting item
        Initialize();

        // [GIVEN] Create work centers and machine centers
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);

        // [GIVEN] Create item with routing and prod. BOM – set "Transfer WIP Item" on routing
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh released production order
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        // [GIVEN] Verify Prod. Order Routing Line carries the flag
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.IsTrue(ProdOrderRoutingLine."Transfer WIP Item",
            'Prod. Order Routing Line must inherit Transfer WIP Item from Routing Line.');

        // [GIVEN] Setup requisition worksheet
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);

        // [WHEN] Calculate Subcontracts and Carry Out Action Msg creates Purchase Order
        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;

        SubcCalculateSubContracts.SetWkShLine(RequisitionLine);
        SubcCalculateSubContracts.UseRequestPage(false);
        SubcCalculateSubContracts.RunModal();

        RequisitionLine.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
#pragma warning disable AA0210
        RequisitionLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning restore AA0210
        RequisitionLine.FindFirst();

        CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
        CarryOutActionMsgReq.UseRequestPage(false);
        CarryOutActionMsgReq.RunModal();

        // [THEN] Purchase Line carries "Transfer WIP Item" = true
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();

        Assert.IsTrue(PurchaseLine."Transfer WIP Item",
            'Purchase Line must carry "Transfer WIP Item" = true from Prod. Order Routing Line.');
    end;

    [Test]
    procedure TransferWIPItemFlagNotSetWhenRoutingLineHasFlagOff()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        SubcCalculateSubContracts: Report "Subc. Calculate Subcontracts";
    begin
        // [SCENARIO] When "Transfer WIP Item" is NOT set on the Routing Line,
        // the Purchase Line must NOT have the flag set.

        // [GIVEN] Setup
        Initialize();
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        // Routing line "Transfer WIP Item" defaults to false – do NOT set it

        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        // [GIVEN] Verify flag is false on Prod. Order Routing Line
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.IsFalse(ProdOrderRoutingLine."Transfer WIP Item",
            'Prod. Order Routing Line must NOT have Transfer WIP Item when routing line does not set it.');

        // [GIVEN] Setup worksheet
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);

        // [WHEN] Create Purchase Order via Subcontracting Worksheet
        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;

        SubcCalculateSubContracts.SetWkShLine(RequisitionLine);
        SubcCalculateSubContracts.UseRequestPage(false);
        SubcCalculateSubContracts.RunModal();

        RequisitionLine.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
#pragma warning disable AA0210
        RequisitionLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning restore AA0210
        RequisitionLine.FindFirst();

        CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
        CarryOutActionMsgReq.UseRequestPage(false);
        CarryOutActionMsgReq.RunModal();

        // [THEN] Purchase Line carries "Transfer WIP Item" = false
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();

        Assert.IsFalse(PurchaseLine."Transfer WIP Item",
            'Purchase Line must NOT carry "Transfer WIP Item" when routing line flag is off.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPAndCompTransferOrderCreatedFromSubcontrPurchOrder_SameLocation()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When a Subcontracting Purchase Order is created for a routing line with
        // "Transfer WIP Item" = true, running "Create Transfer Order to Subcontractor" creates
        // a WIP Transfer Line with "Transfer WIP Item" = true, correct item, quantity, and locations.
        // Component lines and WIP Transfer Lines are created with the same locations.

        // [GIVEN] Complete setup
        Initialize();

        // [GIVEN] Work centers, machine centers, item with routing + BOM
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] Set "Transfer WIP Item" on the subcontracting routing line
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Set up component transfer infrastructure
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Create and refresh production order
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);
        SubcontractingMgmtLibrary.CreateTransferRoute(WorkCenter[2], ProductionOrder);

        // [WHEN] Create Subcontracting Purchase Order from Prod. Order Routing
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        // [WHEN] Create Transfer Order to Subcontractor
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] A WIP Transfer Line exists with correct properties
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferLine, 2);

        //Only One transfer header should have been created for both the component and WIP transfer lines
        TransferLine.FindFirst();
        TransferLine.SetFilter("Document No.", '<>%1', TransferLine."Document No.");
        Assert.RecordCount(TransferLine, 0);

        //Only one of the two lines should have the Transfer WIP Item flag set
        TransferLine.SetRange("Document No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);

        TransferLine.FindFirst();
        Assert.AreEqual(Item."No.", TransferLine."Item No.",
            'WIP Transfer Line must reference the production order parent item.');
        Assert.AreEqual(ProductionOrder.Quantity, TransferLine.Quantity,
            'WIP Transfer Line must have the same quantity as the production order.');

        // [THEN] Transfer header has correct from/to locations
        TransferHeader.Get(TransferLine."Document No.");
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Assert.AreEqual(Vendor."Subc. Location Code", TransferHeader."Transfer-to Code",
            'WIP Transfer must go TO the subcontractor location.');

        // [TEARDOWN]
        TransferHeader.Delete(true);
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrders')]
    procedure WIPAndCompTransferOrderCreatedFromSubcontrPurchOrder_DifferentLocation()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When a Subcontracting Purchase Order is created for a routing line with
        // "Transfer WIP Item" = true, running "Create Transfer Order to Subcontractor" creates
        // a WIP Transfer Line with "Transfer WIP Item" = true, correct item, quantity, and locations.
        // Component lines and WIP Transfer Lines are created with different locations.

        // [GIVEN] Complete setup
        Initialize();

        // [GIVEN] Work centers, machine centers, item with routing + BOM
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] Set "Transfer WIP Item" on the subcontracting routing line
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Set up component transfer infrastructure
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Create and refresh production order
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);
        SubcontractingMgmtLibrary.UpdateProdOrderCompWithLocationCode(ProductionOrder."No."); //different location for component transfer than WIP transfer
        SubcontractingMgmtLibrary.CreateTransferRoute(WorkCenter[2], ProductionOrder);

        // [WHEN] Create Subcontracting Purchase Order from Prod. Order Routing
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        // [WHEN] Create Transfer Order to Subcontractor
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Transfer Lines exists with correct properties
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferLine, 2);

        //two transfer headers should have been created for both the component and WIP transfer lines
        TransferLine.FindFirst();
        TransferLine.SetFilter("Document No.", '<>%1', TransferLine."Document No.");
        Assert.RecordCount(TransferLine, 1);

        //Only one of the two lines should have the Transfer WIP Item flag set
        TransferLine.SetRange("Document No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);

        TransferLine.FindFirst();
        Assert.AreEqual(Item."No.", TransferLine."Item No.",
            'WIP Transfer Line must reference the production order parent item.');
        Assert.AreEqual(ProductionOrder.Quantity, TransferLine.Quantity,
            'WIP Transfer Line must have the same quantity as the production order.');

        // [THEN] Transfer header has correct from/to locations
        TransferHeader.Get(TransferLine."Document No.");
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Assert.AreEqual(Vendor."Subc. Location Code", TransferHeader."Transfer-to Code",
            'WIP Transfer must go TO the subcontractor location.');
    end;

    [Test]
    [HandlerFunctions('HandleMultipleTransferOrders')]
    procedure MultipleWIPTransferOrdersFromPurchaseOrderOpenTransferOrdersPage()
    var
        Item: Record Item;
        Location: array[2] of Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: array[2] of Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        TransferHeader: Record "Transfer Header";
        WorkCenter: array[2] of Record "Work Center";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        SubcCalculateSubContracts: Report "Subc. Calculate Subcontracts";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO 641284] Creating WIP transfer orders for purchase lines from production orders at different locations opens all transfer orders.
        Initialize();

        // [GIVEN] A subcontracting item with WIP transfer enabled
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Two released production orders for the item at different locations
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location[1]);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location[2]);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder[1], "Production Order Status"::Released,
            ProductionOrder[1]."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5, Location[1].Code);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder[2], "Production Order Status"::Released,
            ProductionOrder[2]."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5, Location[2].Code);

        // [GIVEN] One subcontracting purchase order containing a line for each production order
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;
        WorkCenter[2].SetRecFilter();
        SubcCalculateSubContracts.SetTableView(WorkCenter[2]);
        SubcCalculateSubContracts.SetWkShLine(RequisitionLine);
        SubcCalculateSubContracts.UseRequestPage(false);
        SubcCalculateSubContracts.RunModal();

        RequisitionLine.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
        Assert.RecordCount(RequisitionLine, 2);
        RequisitionLine.FindFirst();
        CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
        CarryOutActionMsgReq.UseRequestPage(false);
        CarryOutActionMsgReq.RunModal();

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
#pragma warning restore AA0210
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, 2);

        // [WHEN] Create Transfer Order to Subcontractor is invoked from the purchase order
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] A transfer order was created for each production order location
        TransferHeader.SetRange("Subcontr. Purch. Order No.", PurchaseHeader."No.");
        TransferHeader.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferHeader, 2);
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferOrderNotCreatedWhenFlagIsOff()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When "Transfer WIP Item" flag is NOT set on the routing line, creating
        // a Transfer Order to Subcontractor must NOT create a WIP Transfer Line.

        // [GIVEN] Setup
        Initialize();
        SubcontractingMgmtLibrary.UpdateManufacturingSetupWithSubcontractingLocation();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        // Do NOT set Transfer WIP Item on routing line

        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();

        SubcontractingMgmtLibrary.UpdateProdOrderCompWithLocationCode(ProductionOrder."No.");
        SubcontractingMgmtLibrary.CreateTransferRoute(WorkCenter[2], ProductionOrder);

        // [WHEN] Create Purchase Order and Transfer Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] No WIP Transfer Line exists
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Transfer WIP Item", true);
        Assert.RecordIsEmpty(TransferLine);
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure NoWIPTransferCreatedWhenExpectedEqualsPostedQuantity()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        SubcPurchaseHeaderExt: Codeunit "Subc. Purchase Header Ext";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO 648962] Posted WIP covering positive eligible demand produces an explanatory error without a new transfer.
        Initialize();

        // [GIVEN] Work centers, machine centers, item with routing + BOM
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] Set "Transfer WIP Item" on the subcontracting routing line
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh production order
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Get routing line information
        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();

        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();

        // [GIVEN] Create first Subcontracting Purchase Order and Transfer Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [GIVEN] Verify first WIP Transfer Line was created
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();

        // [GIVEN] Simulate posting the transfer by creating WIP Ledger Entry with quantity equal to expected quantity
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
            WIPLedgerEntry, Item."No.", Vendor."Subc. Location Code",
            ProductionOrder, ProdOrderLine, ProdOrderRoutingLine,
            WorkCenter[2]."No.", ProductionOrder.Quantity, false);

        // [GIVEN] Delete the first transfer order to allow re-creation attempt
        TransferHeader.Get(TransferLine."Document No.");
        TransferHeader.Delete(true);
        Assert.AreEqual(0, TransferLine.Count(), 'The posted-only setup must have no open WIP transfer lines.');

        // [WHEN] Attempt to create Transfer Order to Subcontractor again
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        asserterror PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] The error explains that transfer activity already covers the demand, and no WIP transfer is created.
        Assert.ExpectedError(SubcPurchaseHeaderExt.CreateCoveredTransferErrorInfo(PurchaseHeader).Message);
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPReturnTransferOrderCreatedWithCorrectLocations()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        ProdOrderLocationCode: Code[10];
        SubcLocationCode: Code[10];
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] After a WIP Transfer Order has been created and posted, creating
        // a Return Transfer Order creates a WIP Return Transfer Line with reversed
        // from/to locations compared to the original WIP Transfer Order.

        // [GIVEN] Complete setup
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh production order
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [WHEN] Create Subcontracting Purchase Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [GIVEN] Get the WIP Transfer Line and locate the subcontractor location
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        SubcLocationCode := Vendor."Subc. Location Code";

        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();
        ProdOrderLocationCode := ProdOrderLine."Location Code";

        // [GIVEN] Find the routing line to get operation details
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();

        // [GIVEN] Mock WIP Ledger Entry at subcontractor location (simulates posted WIP transfer)
        SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
            WIPLedgerEntry, Item."No.", SubcLocationCode,
            ProductionOrder, ProdOrderLine, ProdOrderRoutingLine,
            '', LibraryRandom.RandInt(10) + 1, false);

        // [WHEN] Create Return Transfer Order from Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateReturnFromSubcontractor.Invoke();

        // [THEN] A WIP Return Transfer Line exists
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", true);
        Assert.RecordIsNotEmpty(TransferLine);

        TransferLine.FindFirst();
        Assert.AreEqual(Item."No.", TransferLine."Item No.",
            'WIP Return Transfer Line must reference the production order parent item.');
        Assert.AreEqual(WIPLedgerEntry."Quantity (Base)", TransferLine.Quantity,
            'WIP Return Transfer Line must have the same quantity as the WIP Ledger Entry.');

        // [THEN] Return Transfer Header has reversed locations (from subcontractor, to company WH)
        TransferHeader.Get(TransferLine."Document No.");
        Assert.AreEqual(SubcLocationCode, TransferHeader."Transfer-from Code",
            'Return WIP Transfer must come FROM the subcontractor location.');
        Assert.AreEqual(ProdOrderLocationCode, TransferHeader."Transfer-to Code",
            'Return WIP Transfer must go TO the Prod. Order Line location (company WH).');

        // [TEARDOWN]
        WIPLedgerEntry.DeleteAll();
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferOrderFromSubc1ToSubc2WhenPreviousOpIsSubcontracting()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor1: Record Vendor;
        Vendor2: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        Subc1LocationCode: Code[10];
        Subc2LocationCode: Code[10];
        WIPQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When a WIP item has been processed at Subcontractor 1 (the immediate previous
        // subcontracting operation), creating a Transfer Order to Subcontractor 2 creates a WIP
        // Transfer Line going FROM Subcontractor 1's location TO Subcontractor 2's location.
        // The quantity on the WIP Transfer Line matches the WIP Ledger Entry at Subcontractor 1.

        // [GIVEN] Complete setup
        Initialize();
        SubcontractingMgmtLibrary.UpdateManufacturingSetupWithSubcontractingLocation();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        // [GIVEN] Two subcontracting work centers, each with their own vendor and location
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] Set "Transfer WIP Item" on Subcontractor 1 and Subcontractor 2 routing line (the current operation)
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[1]."No.", true);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Assign dedicated subcontractor locations to both vendors
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[1]);
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Create and refresh released production order
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();

        // [GIVEN] Read subcontractor location codes after all vendor updates
        Vendor1.Get(WorkCenter[1]."Subcontractor No.");
        Vendor2.Get(WorkCenter[2]."Subcontractor No.");
        Subc1LocationCode := Vendor1."Subc. Location Code";
        Subc2LocationCode := Vendor2."Subc. Location Code";

        // [GIVEN] Locate the Prod. Order line and the routing line for Subcontractor 1 (previous op)
        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();

        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[1]."No.");
        ProdOrderRoutingLine.FindLast();

        // [GIVEN] Insert a WIP Ledger Entry at Subcontractor 1's location, simulating that
        // the production item has been processed and is physically at Subcontractor 1
        WIPQty := LibraryRandom.RandInt(10) + 1;
        SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
            WIPLedgerEntry, Item."No.", Subc1LocationCode,
            ProductionOrder, ProdOrderLine, ProdOrderRoutingLine,
            WorkCenter[1]."No.", WIPQty, false);

        // [WHEN] Create Subcontracting Purchase Order for Subcontractor 2's operation
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Create Transfer Order to Subcontractor 2
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] A WIP Transfer Line exists for the production order
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferLine, 1);

        TransferLine.FindFirst();
        Assert.AreEqual(Item."No.", TransferLine."Item No.",
            'WIP Transfer Line must reference the production order parent item.');
        Assert.AreEqual(WIPQty, TransferLine.Quantity,
            'WIP Transfer Line quantity must match the WIP Ledger Entry at Subcontractor 1.');

        // [THEN] Transfer Header must go FROM Subcontractor 1's location TO Subcontractor 2's location
        TransferHeader.Get(TransferLine."Document No.");
        Assert.AreEqual(Subc1LocationCode, TransferHeader."Transfer-from Code",
            'WIP Transfer must come FROM Subcontractor 1''s location (previous subcontracting operation).');
        Assert.AreEqual(Subc2LocationCode, TransferHeader."Transfer-to Code",
            'WIP Transfer must go TO Subcontractor 2''s location.');

        // [TEARDOWN]
        WIPLedgerEntry.DeleteAll();
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrders')]
    procedure WIPTransferOrdersCreatedForParallelRoutingPredecessors()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        Loc30TransferFound: Boolean;
        ProdOrderLocTransferFound: Boolean;
        Loc30Code: Code[10];
        Loc40Code: Code[10];
        ProdOrderLocationCode: Code[10];
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] For a parallel routing 10 → 20 | 30 → 40 where:
        //   Creating a Transfer Order to Subcontractor for op 40's purchase order
        //   must create TWO separate WIP Transfer Orders:
        //   1. From Prod. Order Line location (our warehouse) → Subc40 location
        //      (path through non-SC op 20; WIP remains at our warehouse)
        //   2. From Subc30 location → Subc40 location
        //      (path through SC op 30; WIP is at Subc30's location)

        // [GIVEN] Complete setup
        Initialize();

        // [GIVEN] Parallel routing with machine centers, work centers and item
        SubcWarehouseLibrary.CreateParallelRoutingItemWithSubcontracting(
            Item, MachineCenter, WorkCenter);

        // [GIVEN] Get subcontractor location codes from work centers
        Vendor.Get(WorkCenter[1]."Subcontractor No.");
        Loc30Code := Vendor."Subc. Location Code";
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Loc40Code := Vendor."Subc. Location Code";

        // [GIVEN] Create released production order
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        // [GIVEN] Set the production order line location to Manufacturing "Components at Location"
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        ProdOrderLocationCode := ProductionOrder."Location Code";

        // [GIVEN] Create transfer routes for both WIP paths:
        //   1. ProdOrderLocation → Loc40  (non-SC op 20 path: WIP stays at our warehouse)
        CreateAndUpdateTransferRoute(ProdOrderLocationCode, Loc40Code);

        //   2. Loc30 → Loc40  (SC op 30 path: WIP is at Subc30 location)
        CreateAndUpdateTransferRoute(Loc30Code, Loc40Code);

        // [WHEN] Create a subcontracting purchase order for op 40 (the last SC operation)
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Create Transfer Orders to Subcontractor 40 — two parallel predecessors → two transfer orders
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Exactly two WIP Transfer Lines exist (one per parallel predecessor path)
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferLine, 2);

        // [THEN] The two WIP Transfer Lines belong to two different Transfer Headers
        TransferLine.FindFirst();
        TransferLine.SetFilter("Document No.", '<>%1', TransferLine."Document No.");
        Assert.RecordCount(TransferLine, 1);

        // [THEN] Both WIP Transfer Lines reference the production order parent item,
        //        carry the full production order quantity (parallel routing preset),
        //        and each header delivers TO Subcontractor 40's location
        //        while coming FROM one of the two distinct source locations
        TransferLine.SetRange("Document No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.FindSet();
        repeat
            Assert.AreEqual(Item."No.", TransferLine."Item No.",
                'Each WIP Transfer Line must reference the production order parent item.');
            Assert.AreEqual(ProductionOrder.Quantity, TransferLine.Quantity,
                'Each parallel WIP Transfer Line must carry the full production order quantity.');

            TransferHeader.Get(TransferLine."Document No.");
            Assert.AreEqual(Loc40Code, TransferHeader."Transfer-to Code",
                'Both WIP Transfer Orders must go TO Subcontractor 40''s location.');

            if TransferHeader."Transfer-from Code" = ProdOrderLocationCode then
                ProdOrderLocTransferFound := true
            else
                if TransferHeader."Transfer-from Code" = Loc30Code then
                    Loc30TransferFound := true;
        until TransferLine.Next() = 0;

        // [THEN] One WIP transfer originates from our warehouse (non-SC op 20 path)
        Assert.IsTrue(ProdOrderLocTransferFound,
            'A WIP Transfer from the Prod. Order Line location (non-SC op 20 path) to Subc. 40 must exist.');

        // [THEN] One WIP transfer originates from Subcontractor 30''s location (SC op 30 path)
        Assert.IsTrue(Loc30TransferFound,
            'A WIP Transfer from Subcontractor 30''s location (SC op 30 path) to Subc. 40 must exist.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure DeleteReturnTransferOrderAndRecreateSucceeds()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        SubcLocationCode: Code[10];
        WIPQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] After creating a WIP return transfer order and deleting it,
        // the user must be able to re-create it from the same purchase order.
        Initialize();

        // [GIVEN] A subcontracting setup with WIP Transfer enabled
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [GIVEN] Mock WIP Ledger Entry at subcontractor location (simulates posted WIP transfer)
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        SubcLocationCode := Vendor."Subc. Location Code";

        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();

        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();

        WIPQty := LibraryRandom.RandInt(10) + 1;
        SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
            WIPLedgerEntry, Item."No.", SubcLocationCode,
            ProductionOrder, ProdOrderLine, ProdOrderRoutingLine,
            '', WIPQty, false);

        // [GIVEN] Create the first return transfer order
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateReturnFromSubcontractor.Invoke();

        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", true);
        Assert.RecordIsNotEmpty(TransferLine);
        TransferLine.FindFirst();

        // [WHEN] The return transfer order is deleted
        TransferHeader.Get(TransferLine."Document No.");
        TransferHeader.Delete(true);

        // [VERIFY] Return transfer line no longer exists
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", true);
        Assert.RecordIsEmpty(TransferLine);

        // [WHEN] The return transfer order is created again
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateReturnFromSubcontractor.Invoke();

        // [THEN] A new return transfer line is created successfully
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", true);
        Assert.RecordIsNotEmpty(TransferLine);
        TransferLine.FindFirst();
        Assert.AreEqual(WIPQty, TransferLine.Quantity,
            'Recreated WIP return transfer line must have the same quantity as the WIP Ledger Entry.');

        // [TEARDOWN]
        WIPLedgerEntry.DeleteAll();
    end;

    [Test]
    [HandlerFunctions('HandleTransferOrder')]
    procedure WIPTransferCreatedPerProdOrderLineInFamilyProductionOrder()
    var
        Family: Record Family;
        FamilyLine: array[2] of Record "Family Line";
        FamilyItem: array[2] of Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        SubcCalculateSubContracts: Report "Subc. Calculate Subcontracts";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] A Production Order sourced from a Family with 2 family items shares a single
        // subcontracting routing (Transfer WIP Item = true on the subcontracting operation).
        // For every prod order line one purchase line is created via the subcontracting worksheet.
        // When "Create Transfer Order to Subcontractor" is invoked on the purchase order,
        // a separate WIP Transfer Line is created for each prod order line / family item.

        // [GIVEN] Complete setup
        Initialize();
        SubcontractingMgmtLibrary.UpdateManufacturingSetupWithSubcontractingLocation();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        // [GIVEN] Create subcontracting work centers and machine centers
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);

        // [GIVEN] Create two plain items that will become the family line output items
        LibraryInventory.CreateItem(FamilyItem[1]);
        LibraryInventory.CreateItem(FamilyItem[2]);

        // [GIVEN] Create a Production Family with both items as family lines
        LibraryManufacturing.CreateFamily(Family);
        LibraryManufacturing.CreateFamilyLine(FamilyLine[1], Family."No.", FamilyItem[1]."No.", 1);
        LibraryManufacturing.CreateFamilyLine(FamilyLine[2], Family."No.", FamilyItem[2]."No.", 1);

        // [GIVEN] Build a routing with the subcontracting work center and assign it to the family
        CreateFamilyRoutingWithSubcontractingWC(Family, WorkCenter[2]."No.");

        // [GIVEN] Set "Transfer WIP Item" on the subcontracting routing line
        SetTransferWIPItemOnRoutingLine(Family."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Give WC[2]'s vendor a dedicated subcontracting location
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");

        // [GIVEN] Create a released production order for the family
        // → produces 2 Prod. Order Lines (one per family item), each with the family routing
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Family, Family."No.", LibraryRandom.RandInt(10) + 5);

        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Create a transfer route from the prod order line location to the subcontractor location
        CreateAndUpdateTransferRoute(GetManufacturingSetupCompLocation(), Vendor."Subc. Location Code");
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();

        // [WHEN] Calculate Subcontracts: produces one requisition line per prod order routing line (= 2)
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;

        SubcCalculateSubContracts.SetWkShLine(RequisitionLine);
        SubcCalculateSubContracts.UseRequestPage(false);
        SubcCalculateSubContracts.RunModal();

        RequisitionLine.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
#pragma warning disable AA0210
        RequisitionLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning restore AA0210
        // 2 requisition lines expected – one per family item / prod order line
        Assert.RecordCount(RequisitionLine, 2);
        RequisitionLine.FindFirst();

        // [WHEN] Carry Out Action processes all lines in the batch → creates purchase lines
        CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
        CarryOutActionMsgReq.UseRequestPage(false);
        CarryOutActionMsgReq.RunModal();

        // [THEN] 2 purchase lines exist for the production order – one per prod order line / family item
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        Assert.RecordCount(PurchaseLine, 2);

        // [WHEN] Invoke "Create Transfer Order to Subcontractor" on the purchase order
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Exactly 2 WIP Transfer Lines exist – one per family item / prod order line
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        Assert.RecordCount(TransferLine, 2);

        // [THEN] Each WIP Transfer Line references one of the two family items
        TransferLine.FindSet();
        repeat
            Assert.IsTrue(
                (TransferLine."Item No." = FamilyItem[1]."No.") or (TransferLine."Item No." = FamilyItem[2]."No."),
                'Each WIP Transfer Line must reference one of the two family items.');
        until TransferLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferQuantityFollowsChangedPurchaseLineQuantity()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        ChangedQty: Decimal;
        OriginalQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When the purchase line quantity is changed from the original production order
        // quantity, the WIP transfer line must use the updated purchase line quantity, not the
        // original production order quantity.

        // [GIVEN] Complete setup with Transfer WIP Item = true on the subcontracting routing line
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Set up component transfer infrastructure (needed so TransferRoute can be created)
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Create and refresh production order with the original quantity
        OriginalQty := LibraryRandom.RandInt(5) + 2;
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", OriginalQty);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);
        SubcontractingMgmtLibrary.CreateTransferRoute(WorkCenter[2], ProductionOrder);

        // [GIVEN] Create Subcontracting Purchase Order (purchase line qty = OriginalQty initially)
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        // [GIVEN] Change the purchase line quantity to a larger value
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();
        ChangedQty := OriginalQty + LibraryRandom.RandInt(5) + 1;
        PurchaseLine.Validate(Quantity, ChangedQty);
        PurchaseLine.Modify(true);

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Create Transfer Order to Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] WIP Transfer Line quantity equals the changed purchase line quantity (not the original prod. order qty)
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
        Assert.AreEqual(ChangedQty, TransferLine.Quantity,
            'WIP Transfer Line quantity must follow the changed purchase line quantity, not the original production order quantity.');
        Assert.AreNotEqual(OriginalQty, TransferLine.Quantity,
            'WIP Transfer Line quantity must not equal the original production order quantity when the purchase line was changed.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferUsesUnitOfMeasureFromPurchaseLine()
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferLine: Record "Transfer Line";
        UnitOfMeasure: Record "Unit of Measure";
        WorkCenter: array[2] of Record "Work Center";
        BoxQtyPerPCS: Decimal;
        ProdOrderQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When the item has a non-base Purchase Unit of Measure (e.g. BOX = 10 PCS),
        // the WIP Transfer Order line must use the purchase line UOM (BOX) and quantity,
        // not the base UOM (PCS) from the production order line.
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Add a non-base UOM BOX (= 10 PCS) to the item and set it as the Purchase UOM
        BoxQtyPerPCS := 10;
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUnitOfMeasure, Item."No.", UnitOfMeasure.Code, BoxQtyPerPCS);
        Item.Validate("Purch. Unit of Measure", UnitOfMeasure.Code);
        Item.Modify(true);

        // [GIVEN] Create and refresh production order with a quantity that is a whole multiple of BoxQtyPerPCS
        ProdOrderQty := BoxQtyPerPCS * (LibraryRandom.RandInt(5) + 1);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", ProdOrderQty);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);
        SubcontractingMgmtLibrary.CreateTransferRoute(WorkCenter[2], ProductionOrder);

        // [GIVEN] Create Subcontracting Purchase Order — the purchase line will carry UOM = BOX
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();

        // [GIVEN] Verify the purchase line received the item's Purch. Unit of Measure (BOX)
        PurchaseLine.Validate("Unit of Measure Code", UnitOfMeasure.Code);
        PurchaseLine.Validate(Quantity, ProdOrderQty / BoxQtyPerPCS);
        PurchaseLine.Modify(true);

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Create Transfer Order to Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] The WIP Transfer Line uses the purchase line UOM (BOX), not the base UOM (PCS)
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
        Assert.AreEqual(UnitOfMeasure.Code, TransferLine."Unit of Measure Code",
            'WIP Transfer Line Unit of Measure must match the purchase line UOM (BOX), not the base UOM (PCS).');
        Assert.AreEqual(PurchaseLine.Quantity, TransferLine.Quantity,
            'WIP Transfer Line quantity must equal the purchase line quantity (in BOX).');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferPartiallyPostedTransfersRemainingQuantity()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        AlreadyPostedQty: Decimal;
        FullQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When part of the WIP has already been posted at the vendor location,
        // creating a Transfer Order to Subcontractor must only transfer the remaining
        // quantity (FullQty - AlreadyPostedQty), not the full purchase line quantity.

        // [GIVEN] Complete setup with Transfer WIP Item = true on the subcontracting routing line
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh production order with a quantity that allows a partial remainder
        FullQty := LibraryRandom.RandIntInRange(6, 10);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", FullQty);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Locate the Prod. Order line and the routing line
        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();

        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();

        // [GIVEN] Create Subcontracting Purchase Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        // [GIVEN] Simulate that a partial quantity has already been transferred and posted at the vendor location
        AlreadyPostedQty := LibraryRandom.RandIntInRange(1, FullQty - 1);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
            WIPLedgerEntry, Item."No.", Vendor."Subc. Location Code",
            ProductionOrder, ProdOrderLine, ProdOrderRoutingLine,
            WorkCenter[2]."No.", AlreadyPostedQty, false);

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Create Transfer Order to Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Transfer line quantity equals only the remaining quantity
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
        Assert.AreEqual(FullQty - AlreadyPostedQty, TransferLine.Quantity,
            'WIP Transfer Line quantity must equal the remaining quantity (full qty minus already posted), not the full quantity.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferAfterQuantityIncreaseTransfersOnlyAdditionalQuantity()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        ChangedQty: Decimal;
        OriginalQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO] When the purchase line quantity is increased after the original quantity
        // has already been fully posted at the vendor location, creating a Transfer Order must
        // only transfer the additional quantity (ChangedQty - OriginalQty), not the full new quantity.

        // [GIVEN] Complete setup with Transfer WIP Item = true on the subcontracting routing line
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh production order with the original quantity
        OriginalQty := LibraryRandom.RandIntInRange(3, 7);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", OriginalQty);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Locate the Prod. Order line and routing line
        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();

        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();

        // [GIVEN] Create Subcontracting Purchase Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();

        // [GIVEN] Simulate that the original quantity has been fully posted at the vendor location
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
            WIPLedgerEntry, Item."No.", Vendor."Subc. Location Code",
            ProductionOrder, ProdOrderLine, ProdOrderRoutingLine,
            WorkCenter[2]."No.", OriginalQty, false);

        // [GIVEN] Increase the purchase line quantity beyond the already-posted amount
        ChangedQty := OriginalQty + LibraryRandom.RandIntInRange(1, 5);
        PurchaseLine.Validate(Quantity, ChangedQty);
        PurchaseLine.Modify(true);

        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Create Transfer Order to Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] Transfer line quantity equals only the additional quantity (ChangedQty - OriginalQty)
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
        Assert.AreEqual(ChangedQty - OriginalQty, TransferLine.Quantity,
            'WIP Transfer Line quantity must equal only the additional quantity after the purchase line increase, not the full changed quantity.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferRemainderCreatedWhenOpenLineQuantityReduced()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        FullQty: Decimal;
        ReducedQty: Decimal;
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO 639382] When an open (unposted) WIP transfer line had its quantity reduced,
        // re-running "Create Transfer Order to Subcontractor" must create the remaining quantity
        // instead of erroring that there is nothing to create.

        // [GIVEN] Complete setup with Transfer WIP Item = true on the subcontracting routing line
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh production order with a quantity that allows a partial remainder
        FullQty := LibraryRandom.RandIntInRange(6, 10);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", FullQty);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Create Subcontracting Purchase Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [GIVEN] Create the initial WIP Transfer Order with the full quantity
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();
        PurchaseHeaderPage.Close();

        // [GIVEN] Reduce the open WIP transfer line quantity (do not post it)
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
        TransferLine.SetRange("Subc. Return Order", false);
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
        ReducedQty := FullQty - LibraryRandom.RandIntInRange(1, FullQty - 1);
        TransferLine.Validate(Quantity, ReducedQty);
        TransferLine.Modify(true);

        // [WHEN] Re-run Create Transfer Order to Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] The remaining quantity is now covered (reduced line + new remainder line = FullQty)
        TransferLine.CalcSums(Quantity);
        Assert.AreEqual(FullQty, TransferLine.Quantity,
            'Re-running Create Transfer Order must create the remaining WIP quantity after the open line was reduced.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure ToggleOffDirectTransferOnWIPTransferOrderDoesNotError()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO 638816] Toggling off "Direct Transfer" on a Transfer Order with a WIP item line
        // must not throw "No items are currently in transit" error.

        // [GIVEN] Complete setup with Transfer WIP Item enabled
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Create and refresh released production order
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Create subcontracting purchase order and WIP Transfer Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [GIVEN] Transfer Order created with Direct Transfer = Yes and WIP Transfer Line
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.FindFirst();

        TransferHeader.Get(TransferLine."Document No.");

        // IMPORTANT: this route must be created only after the transfer order is created.
        // The missing route at creation time forces Direct Transfer = true on the header.
        // Creating a matching in-transit route now allows toggling Direct Transfer off.
        CreateAndUpdateTransferRoute(TransferHeader."Transfer-from Code", TransferHeader."Transfer-to Code");

        Assert.IsTrue(TransferHeader."Direct Transfer",
            'Transfer Header must have Direct Transfer = true when no in-transit route exists.');

        // [WHEN] Toggle Direct Transfer from Yes to No
        TransferHeader.Validate("Direct Transfer", false);
        TransferHeader.Modify(true);

        // [THEN] No error is thrown - Direct Transfer is successfully turned off
        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsFalse(TransferHeader."Direct Transfer",
            'Transfer Header Direct Transfer must be false after toggling off.');

        // [THEN] WIP Transfer Line still exists with correct quantity
        TransferLine.Reset();
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.FindFirst();
        Assert.IsTrue(TransferLine."Transfer WIP Item",
            'WIP Transfer Line must still have Transfer WIP Item = true after Direct Transfer toggle.');
        Assert.AreEqual(ProductionOrder.Quantity, TransferLine.Quantity,
            'WIP Transfer Line quantity must be preserved after toggling Direct Transfer.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure WIPTransferLineDescriptionNotClearedWhenDirectTransferEnabled()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
        ItemDescription: Text[100];
    begin
        // A WIP Transfer Line created without a Transfer Description on the routing line
        // gets its description from the item. When Direct Transfer is enabled on the Transfer Header
        // afterwards, the description must not be cleared.
        Initialize();

        // [GIVEN] Work centers, machine centers, and item with routing (Transfer Description left empty)
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");

        // [GIVEN] Create and refresh released production order at manufacturing components location
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Transfer route WITH in-transit location so the Transfer Header is created with Direct Transfer = false
        CreateAndUpdateTransferRoute(GetManufacturingSetupCompLocation(), Vendor."Subc. Location Code");

        // [GIVEN] Create subcontracting purchase order and then a WIP Transfer Order
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [GIVEN] WIP Transfer Line was created with the item description (Transfer Description is empty)
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.FindFirst();

        Item.Get(TransferLine."Item No.");
        ItemDescription := Item.Description;
        Assert.AreNotEqual('', ItemDescription, 'Item description must not be empty for this test to be meaningful.');
        Assert.AreEqual(ItemDescription, TransferLine.Description,
            'WIP Transfer Line description must be set from item description when Transfer Description is empty.');

        // [GIVEN] Transfer Header was created with Direct Transfer = false (in-transit route exists)
        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsFalse(TransferHeader."Direct Transfer",
            'Transfer Header must initially have Direct Transfer = false when a transit route exists.');

        // [WHEN] Enable Direct Transfer on the Transfer Header
        TransferHeader.Validate("Direct Transfer", true);
        TransferHeader.Modify(true);

        // [THEN] WIP Transfer Line description is preserved and not cleared
        TransferLine.FindFirst();
        Assert.AreEqual(ItemDescription, TransferLine.Description,
            'WIP Transfer Line description must not be cleared when Direct Transfer is enabled on the header.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure NoErrorWhenTogglingOffDirectTransferOnWIPTransferOrder()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO 638816] Toggling off Direct Transfer on a Subcontracting Transfer Order
        // with a WIP item line must not throw "No items are currently in transit" error.

        // [GIVEN] Complete setup with subcontracting WIP item
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");

        // [GIVEN] Create and refresh released production order at manufacturing components location
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] NO transfer route exists → Transfer Header created with Direct Transfer = true
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [GIVEN] WIP Transfer Line exists with Direct Transfer = true on the header
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.FindFirst();

        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsTrue(TransferHeader."Direct Transfer",
            'Transfer Header must initially have Direct Transfer = true when no transit route exists.');

        // [GIVEN] Create a transit route so toggling off Direct Transfer can set In-Transit Code
        CreateAndUpdateTransferRoute(TransferHeader."Transfer-from Code", TransferHeader."Transfer-to Code");

        // [WHEN] Toggle off Direct Transfer on the Transfer Header
        TransferHeader.Validate("Direct Transfer", false);
        TransferHeader.Modify(true);

        // [THEN] No error is thrown and Direct Transfer is now false
        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsFalse(TransferHeader."Direct Transfer",
            'Direct Transfer must be toggled off successfully without error.');

        // [THEN] WIP Transfer Line still exists and has Transfer WIP Item = true
        TransferLine.FindFirst();
        Assert.IsTrue(TransferLine."Transfer WIP Item",
            'WIP Transfer Line must retain Transfer WIP Item = true after toggling off Direct Transfer.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting,HandleTransferOrder')]
    procedure TogglingOffDirectTransferWithoutTransitRouteOnWIPTransferOrder()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [SCENARIO 638816] Toggling off Direct Transfer on a Subcontracting Transfer Order with a
        // WIP item line must not throw "No items are currently in transit" even when NO transfer route
        // exists (In-Transit Code stays empty), matching the reproduction reported after the first fix.

        // [GIVEN] Complete setup with subcontracting WIP item
        Initialize();

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Create and refresh released production order at manufacturing components location
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] NO transfer route exists -> Transfer Header created with Direct Transfer = true
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [GIVEN] WIP Transfer Line exists with Direct Transfer = true on the header
        TransferLine.SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.SetRange("Subc. Return Order", false);
        TransferLine.FindFirst();

        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsTrue(TransferHeader."Direct Transfer",
            'Transfer Header must initially have Direct Transfer = true when no transit route exists.');

        // [WHEN] Toggle off Direct Transfer on the Transfer Header while In-Transit Code is empty
        // (no transit route was created, so no In-Transit Code can be inherited)
        TransferHeader.Validate("Direct Transfer", false);
        TransferHeader.Modify(true);

        // [THEN] No "No items are currently in transit" error is thrown and Direct Transfer is now false
        TransferHeader.Get(TransferLine."Document No.");
        Assert.IsFalse(TransferHeader."Direct Transfer",
            'Direct Transfer must be toggled off successfully without error even without a transit route.');

        // [THEN] WIP Transfer Line still exists and retains Transfer WIP Item = true
        TransferLine.FindFirst();
        Assert.IsTrue(TransferLine."Transfer WIP Item",
            'WIP Transfer Line must retain Transfer WIP Item = true after toggling off Direct Transfer.');
    end;

    [Test]
    [HandlerFunctions('DoNotConfirmShowCreatedPurchOrderForSubcontracting')]
    procedure WIPTransferCreationFailsWithTestFieldErrorWhenSubcLocationBlank()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        PurchaseHeaderPage: TestPage "Purchase Order";
    begin
        // [FEATURE] WIP Item Transfer for Subcontracting
        // [SCENARIO 638815] When both the Vendor "Subc. Location Code" and the Purchase Header
        // "Subc. Location Code" are blank, creating a WIP Transfer Order must raise a TestField
        // error on Vendor "Subc. Location Code" instead of the generic "Nothing to create" error.

        // [GIVEN] Complete subcontracting setup with Transfer WIP Item = true on the routing line
        Initialize();

        // [GIVEN] Work centers, machine centers, item with routing + BOM
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);

        // [GIVEN] Create and refresh released production order at the components location
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);
        SetProdOrderLocationToCompSetupLocationAndRefresh(ProductionOrder);

        // [GIVEN] Create Subcontracting Purchase Order from Prod. Order Routing
        // (vendor already has a Subc. Location Code from CreateAndCalculateNeededWorkAndMachineCenter,
        //  so the purchase header inherits it; we will clear both afterwards)
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [GIVEN] Both the Vendor "Subc. Location Code" and the Purchase Header "Subc. Location Code" are cleared
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Vendor."Subc. Location Code" := '';
        Vendor.Modify();

        PurchaseHeader."Subc. Location Code" := '';
        PurchaseHeader.Modify();

        // [WHEN] Attempting to create a Transfer Order to the Subcontractor
        PurchaseHeaderPage.OpenView();
        PurchaseHeaderPage.GoToRecord(PurchaseHeader);
        asserterror PurchaseHeaderPage.CreateTransfOrdToSubcontractor.Invoke();

        // [THEN] A targeted TestField error on "Subc. Location Code" is raised
        //        (not the generic "Nothing to create" error — that is the current, unfixed behaviour)
        Assert.ExpectedErrorCode('TestField');
        Assert.ExpectedError('Subcontracting Location Code');
    end;

    [Test]
    procedure ProdOrderRoutingLineTransferWIPItemValidationFailsForMachineCenterType()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [SCENARIO] Validating Transfer WIP Item = true on a Prod. Order Routing Line with
        // Machine Center type fails, even when the parent Work Center has a Subcontractor No.
        Initialize();

        // [GIVEN] Subcontracting work centers with machine centers and an item with routing + BOM
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] A released production order to create Prod. Order Routing Lines
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", 1);

        // [GIVEN] A Prod. Order Routing Line with Type = Machine Center
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange(Type, ProdOrderRoutingLine.Type::"Machine Center");
        ProdOrderRoutingLine.FindFirst();

        // [WHEN] Transfer WIP Item is set to true on the Machine Center routing line
        // [THEN] An error is raised because the line type must be Work Center
        asserterror ProdOrderRoutingLine.Validate("Transfer WIP Item", true);
        Assert.ExpectedTestFieldError(ProdOrderRoutingLine.FieldCaption(Type), Format(ProdOrderRoutingLine.Type::"Work Center"));
    end;

    [Test]
    procedure ProdOrderRoutingPageTransferWIPItemDisabledForMachineCenterLine()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        WorkCenter: array[2] of Record "Work Center";
        ProdOrderRtng: TestPage "Prod. Order Routing";
    begin
        // [SCENARIO] Transfer WIP Item field is disabled on Prod. Order Routing page for a Machine
        // Center routing line, even when the parent Work Center has a Subcontractor No.
        Initialize();

        // [GIVEN] Subcontracting work centers with machine centers and an item with routing + BOM
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] A released production order to create Prod. Order Routing Lines
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", 1);

        // [GIVEN] A Prod. Order Routing Line with Type = Machine Center
        ProdOrderRoutingLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange(Type, ProdOrderRoutingLine.Type::"Machine Center");
        ProdOrderRoutingLine.FindFirst();

        // [WHEN] The Prod. Order Routing page is opened for that line
        ProdOrderRtng.OpenEdit();
        ProdOrderRtng.GoToRecord(ProdOrderRoutingLine);

        // [THEN] Transfer WIP Item is not enabled (Machine Center type is not eligible)
        Assert.IsFalse(ProdOrderRtng."Transfer WIP Item".Enabled(), ProdOrderRoutingTransferWIPEnabledErr);
        ProdOrderRtng.Close();
    end;

    [Test]
    [HandlerFunctions('CaptureReturnOrderCard,CaptureReturnOrdersList')]
    procedure MultipleWIPReturnsFromOneProductionOrderOpenExactList()
    var
        PurchaseHeader: Record "Purchase Header";
        UnrelatedPurchaseHeader: Record "Purchase Header";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting] [WIP Return]
        // [SCENARIO] Two lines of one production order at different locations open exactly their two returns.
        Initialize();
        LibraryVariableStorage.Clear();

        // [GIVEN] An unrelated return for "P1" opens its real card.
        CreateReturnNavigationPurchaseOrder(UnrelatedPurchaseHeader, 1);
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(UnrelatedPurchaseHeader);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();
        VerifyReturnNavigation(UnrelatedPurchaseHeader, 1, 'Card');

        // [GIVEN] "P2" contains two lines for the same item on one released production order.
        CreateReturnNavigationPurchaseOrder(PurchaseHeader, 2);
        CreateOutboundNavigationDecoy(PurchaseHeader);

        // [WHEN] Create Return from Subcontractor is invoked for "P2".
        PurchaseOrder.GoToRecord(PurchaseHeader);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();

        // [THEN] Exactly the two linked returns, and no unrelated or outbound orders, appear in a list.
        VerifyReturnNavigation(PurchaseHeader, 2, 'List');
        PurchaseOrder.Close();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('CaptureReturnOrderCard,CaptureReturnOrdersList')]
    procedure ReusedWIPReturnFromAnotherPurchaseOrderAppearsInList()
    var
        OtherPurchaseHeader: Record "Purchase Header";
        OtherReturnLine: Record "Transfer Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        OtherReturnNo: Code[20];
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting] [WIP Return]
        // [SCENARIO 653930] Returns from another purchase order remain excluded from current-order navigation.
        Initialize();
        LibraryVariableStorage.Clear();

        // [GIVEN] "P1" has two production lines; "P2" reserves half the first line's WIP on a return.
        CreateReturnNavigationPurchaseOrder(PurchaseHeader, 2);
        LibraryPurchase.CreatePurchHeader(OtherPurchaseHeader, OtherPurchaseHeader."Document Type"::Order, PurchaseHeader."Buy-from Vendor No.");
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.FindFirst();
        PurchaseLine."Document No." := OtherPurchaseHeader."No.";
        PurchaseLine.Insert(true);
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(OtherPurchaseHeader);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();
        VerifyReturnNavigation(OtherPurchaseHeader, 1, 'Card');
        TransferLine.SetRange("Subc. Purch. Order No.", OtherPurchaseHeader."No.");
        TransferLine.SetRange("Subc. Return Order", true);
        TransferLine.FindFirst();
        OtherReturnNo := TransferLine."Document No.";
        TransferLine.Validate(Quantity, TransferLine.Quantity / 2);
        TransferLine.Modify(true);
        OtherReturnLine := TransferLine;
        Assert.AreEqual(5, OtherReturnLine.Quantity, 'The competing return must reserve only half of the first production line''s WIP.');
        CreateOutboundNavigationDecoy(PurchaseHeader);

        // [WHEN] "P1" creates its returns while "P2" has a matching open header.
        PurchaseOrder.GoToRecord(PurchaseHeader);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();

        // [THEN] "P1" does not reuse the "P2" header.
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseHeader."No.");
        TransferLine.SetRange("Subc. Return Order", true);
        TransferLine.FindSet();
        repeat
            Assert.AreNotEqual(OtherReturnNo, TransferLine."Document No.", 'The current purchase order must not reuse another purchase order''s return header.');
            TransferHeader.Get(TransferLine."Document No.");
            Assert.AreEqual(PurchaseHeader."No.", TransferHeader."Subcontr. Purch. Order No.", 'The return header must belong to the current purchase order.');
        until TransferLine.Next() = 0;
        TransferLine.SetRange("Subc. Prod. Order Line No.", OtherReturnLine."Subc. Prod. Order Line No.");
        TransferLine.FindFirst();
        Assert.AreEqual(5, TransferLine.Quantity, 'The current purchase must return only the uncommitted half of the shared source.');
        OtherReturnLine.Get(OtherReturnLine."Document No.", OtherReturnLine."Line No.");
        Assert.AreEqual(5, OtherReturnLine.Quantity, 'The competing purchase''s return must remain unchanged.');

        // [THEN] Only the two current-order return numbers appear in the list, excluding outbound and "P2" orders.
        VerifyReturnNavigation(PurchaseHeader, 2, 'List');
        PurchaseOrder.Close();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('HandleTransferOrder')]
    procedure ReturnFromDistinctProductionOrdersKeepsComponentAndWIPIsolation()
    var
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: array[2] of Record "Production Order";
        PurchaseHeader: array[2] of Record "Purchase Header";
        TransferHeader: array[2] of Record "Transfer Header";
        ReturnHeader: array[2] of Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        ComponentLineCount: array[2] of Integer;
        ComponentQuantity: array[2] of Decimal;
        OtherReturnLineCount: Integer;
        OtherReturnQuantity: Decimal;
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [FEATURE] [Subcontracting] [WIP Return]
        // [SCENARIO 653930] Distinct production orders retain their component and WIP return quantities and references.
        Initialize();

        // [GIVEN] Two distinct production orders use the same subcontractor and transfer locations, with quantities 10 and 15.
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Transfer to Vendor");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        CreateAndUpdateTransferRoute(Location.Code, Vendor."Subc. Location Code");

        CreateAndPostReturnTransferSource(
            Item, WorkCenter[2], Location, 10, ProductionOrder[1], PurchaseHeader[1], TransferHeader[1],
            ComponentLineCount[1], ComponentQuantity[1]);
        CreateAndPostReturnTransferSource(
            Item, WorkCenter[2], Location, 15, ProductionOrder[2], PurchaseHeader[2], TransferHeader[2],
            ComponentLineCount[2], ComponentQuantity[2]);
        Assert.AreNotEqual(ProductionOrder[1]."No.", ProductionOrder[2]."No.", 'The regression must use distinct production orders.');
        Assert.AreNotEqual(PurchaseHeader[1]."No.", PurchaseHeader[2]."No.", 'The regression must use distinct purchase orders.');
        Assert.IsTrue(ComponentLineCount[2] > 0, 'The selected order must contain transferred components.');
        Assert.IsTrue(ComponentQuantity[2] > 0, 'The selected order must contain a positive component quantity.');

        // [WHEN] PO-A creates its return while PO-B has not created one yet.
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(PurchaseHeader[1]);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();
        ReturnHeader[1].SetRange("Subcontr. Purch. Order No.", PurchaseHeader[1]."No.");
        ReturnHeader[1].SetRange("Subc. Return Order", true);
        ReturnHeader[1].FindFirst();
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseHeader[1]."No.");
        TransferLine.SetRange("Subc. Return Order", true);
        TransferLine.SetRange("Derived From Line No.", 0);
        Assert.RecordCount(TransferLine, ComponentLineCount[1] + 1);
        if TransferLine.FindSet() then
            repeat
                Assert.AreEqual(ProductionOrder[1]."No.", TransferLine."Subc. Prod. Order No.", 'PO-A return line must reference PO-A''s production order.');
            until TransferLine.Next() = 0;
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", false);
#pragma warning restore AA0210
        TransferLine.CalcSums(Quantity);
        Assert.AreEqual(ComponentQuantity[1], TransferLine.Quantity, 'PO-A component return quantity must match its posted outbound components.');
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        TransferLine.FindFirst();
        Assert.AreEqual(10, TransferLine.Quantity, 'PO-A WIP return quantity must match PO-A.');

#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item");
#pragma warning restore AA0210
        OtherReturnLineCount := TransferLine.Count();
        TransferLine.CalcSums(Quantity);
        OtherReturnQuantity := TransferLine.Quantity;

        // [WHEN] PO-B creates its return with PO-A's matching open return still available.
        PurchaseOrder.GoToRecord(PurchaseHeader[2]);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();
        ReturnHeader[2].SetRange("Subcontr. Purch. Order No.", PurchaseHeader[2]."No.");
        ReturnHeader[2].SetRange("Subc. Return Order", true);
        ReturnHeader[2].FindFirst();

        // [THEN] PO-B contains only its own component and WIP lines with the posted quantities.
        Assert.AreNotEqual(ReturnHeader[1]."No.", ReturnHeader[2]."No.", 'Distinct purchase orders must use distinct return headers.');
        TransferLine.Reset();
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseHeader[2]."No.");
        TransferLine.SetRange("Subc. Return Order", true);
        TransferLine.SetRange("Derived From Line No.", 0);
        Assert.RecordCount(TransferLine, ComponentLineCount[2] + 1);
        if TransferLine.FindSet() then
            repeat
                Assert.AreEqual(ProductionOrder[2]."No.", TransferLine."Subc. Prod. Order No.", 'Return line must reference PO-B''s production order.');
                Assert.AreEqual(PurchaseHeader[2]."No.", TransferLine."Subc. Purch. Order No.", 'Return line must reference PO-B.');
            until TransferLine.Next() = 0;

#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", false);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, ComponentLineCount[2]);
        TransferLine.CalcSums(Quantity);
        Assert.AreEqual(ComponentQuantity[2], TransferLine.Quantity, 'PO-B component return quantity must match its posted outbound components.');
#pragma warning disable AA0210
        TransferLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.RecordCount(TransferLine, 1);
        TransferLine.FindFirst();
        Assert.AreEqual(15, TransferLine.Quantity, 'PO-B WIP return quantity must match PO-B.');

        // [THEN] PO-A's return remains unchanged and contains no PO-B lines.
        TransferLine.Reset();
        TransferLine.SetRange("Document No.", ReturnHeader[1]."No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        Assert.RecordCount(TransferLine, OtherReturnLineCount);
        TransferLine.CalcSums(Quantity);
        Assert.AreEqual(OtherReturnQuantity, TransferLine.Quantity, 'Creating PO-B''s return must not change PO-A''s return quantity.');
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseHeader[2]."No.");
        Assert.RecordIsEmpty(TransferLine);

        PurchaseOrder.Close();
    end;

    [Test]
    [HandlerFunctions('CaptureReturnOrderCard')]
    procedure SingleWIPReturnOpensRealTransferOrderCard()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting] [WIP Return]
        // [SCENARIO] A purchase order with one WIP return opens the real transfer order card.
        Initialize();
        LibraryVariableStorage.Clear();

        // [GIVEN] "P" has one production line with WIP at the subcontractor.
        CreateReturnNavigationPurchaseOrder(PurchaseHeader, 1);

        // [WHEN] Create Return from Subcontractor is invoked for "P".
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(PurchaseHeader);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();

        // [THEN] The card shows the exact persisted return document.
        VerifyReturnNavigation(PurchaseHeader, 1, 'Card');
        PurchaseOrder.Close();
        LibraryVariableStorage.AssertEmpty();
    end;

    [PageHandler]
    procedure HandleTransferOrder(var TransfOrderPage: TestPage "Transfer Order")
    begin
        OpenedTransferOrderNo := CopyStr(TransfOrderPage."No.".Value(), 1, MaxStrLen(OpenedTransferOrderNo));
        TransfOrderPage.OK().Invoke();
    end;

    [PageHandler]
    procedure HandleTransferOrders(var TransfOrderPage: TestPage "Transfer Orders")
    begin
        TransfOrderPage.OK().Invoke();
    end;

    [PageHandler]
    procedure HandleMultipleTransferOrders(var TransferOrders: TestPage "Transfer Orders")
    var
        NoOfTransferOrders: Integer;
    begin
        if TransferOrders.First() then
            repeat
                NoOfTransferOrders += 1;
            until not TransferOrders.Next();
        Assert.AreEqual(2, NoOfTransferOrders, 'The Transfer Orders page must show all transfer orders created for the purchase order.');
        TransferOrders.OK().Invoke();
    end;

    [MessageHandler]
    procedure HandleCreateTransferOrderMsg(Message: Text[1024])
    begin
    end;

    [ConfirmHandler]
    procedure DoNotConfirmShowCreatedPurchOrderForSubcontracting(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. WIP Trans. Create Test");
        LibrarySetupStorage.Restore();

        SubcontractingMgmtLibrary.Initialize();
        SubcontractingMgmtLibrary.UpdateSubMgmtSetup_ComponentAtLocation("Components at Location"::Purchase);
        LibraryMfgManagement.Initialize();

        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. WIP Trans. Create Test");

        SubSetupLibrary.InitSetupFields();
        // Next lines should be uncommented if the Wizard has been moved to the Base App
        // SubSetupLibrary.ConfigureSubManagementForNothingPresentScenario("Subc. Show/Edit Type"::Hide, "Subc. Show/Edit Type"::Hide);
        // SubSetupLibrary.ConfigureSubManagementForBothPresentScenario("Subc. Show/Edit Type"::Hide, "Subc. Show/Edit Type"::Hide);
        LibraryERMCountryData.CreateVATData();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();

        SubcontractingMgmtLibrary.UpdateManufacturingSetupWithSubcontractingLocation();
        SubcontractingMgmtLibrary.SetupInventorySetup();
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. WIP Trans. Create Test");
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
        RoutingLine.Validate("Transfer WIP Item", TransferWIPItem);
        RoutingLine.Modify(true);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure SetProdOrderLocationToCompSetupLocationAndRefresh(var ProductionOrder: Record "Production Order")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        ProductionOrder.Validate("Location Code", ManufacturingSetup."Components at Location");
        ProductionOrder.Modify();

        LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, true, true, true, false);
    end;

    local procedure CreateAndUpdateTransferRoute(FromLocationCode: Code[10]; ToLocationCode: Code[10])
    var
        Location: Record Location;
        TransferRoute: Record "Transfer Route";
    begin
        LibraryWarehouse.CreateInTransitLocation(Location);
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, FromLocationCode, ToLocationCode, Location.Code, '', '');
    end;

    local procedure CreateFamilyRoutingWithSubcontractingWC(var Family: Record Family; WorkCenterNo: Code[20])
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
    begin
        // Creates a minimal serial routing containing only the subcontracting work center
        // and assigns it to the family.
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", WorkCenterNo);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        Family.Validate("Routing No.", RoutingHeader."No.");
        Family.Modify(true);
    end;

    local procedure GetManufacturingSetupCompLocation(): Code[10]
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        exit(ManufacturingSetup."Components at Location");
    end;

    local procedure CreateAndPostReturnTransferSource(
        Item: Record Item;
        WorkCenter: Record "Work Center";
        Location: Record Location;
        Quantity: Decimal;
        var ProductionOrder: Record "Production Order";
        var PurchaseHeader: Record "Purchase Header";
        var TransferHeader: Record "Transfer Header";
        var ComponentLineCount: Integer;
        var ComponentQuantity: Decimal)
    var
        Component: Record "Prod. Order Component";
        ComponentItem: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        PurchaseLine: Record "Purchase Line";
        TransferLine: Record "Transfer Line";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", Quantity, Location.Code);

        Component.SetRange(Status, ProductionOrder.Status);
        Component.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        Component.SetRange("Component Supply Method", Component."Component Supply Method"::"Transfer to Vendor");
#pragma warning restore AA0210
        if Component.FindSet(true) then
            repeat
                Component.Validate("Location Code", Location.Code);
                Component.Modify(true);
            until Component.Next() = 0;

        SubcWarehouseLibrary.CreateSubcontractingOrderFromProdOrderRouting(
            Item."Routing No.", WorkCenter."No.", ProductionOrder."No.", PurchaseLine);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(PurchaseHeader);
        PurchaseOrder.CreateTransfOrdToSubcontractor.Invoke();
        PurchaseOrder.Close();

        TransferHeader.SetRange("Subcontr. Purch. Order No.", PurchaseHeader."No.");
        TransferHeader.SetRange("Subc. Return Order", false);
        TransferHeader.FindFirst();
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        TransferLine.FindSet();
        repeat
            if not TransferLine."Transfer WIP Item" then begin
                ComponentItem.Get(TransferLine."Item No.");
                LibraryInventory.CreateItemJournalLineInItemTemplate(
                    ItemJournalLine, ComponentItem."No.", Location.Code, '', TransferLine.Quantity);
                EnsureComponentPostingAccountsExist(ItemJournalLine, ComponentItem, Location);
                LibraryInventory.PostItemJournalLine(
                    ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
                ComponentLineCount += 1;
                ComponentQuantity += TransferLine.Quantity;
            end;
        until TransferLine.Next() = 0;

        LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
    end;

    local procedure EnsureComponentPostingAccountsExist(ItemJournalLine: Record "Item Journal Line"; ComponentItem: Record Item; Location: Record Location)
    var
        GeneralPostingSetup: Record "General Posting Setup";
        GLAccount: Record "G/L Account";
        InventoryPostingSetup: Record "Inventory Posting Setup";
    begin
        GeneralPostingSetup.Get(ItemJournalLine."Gen. Bus. Posting Group", ItemJournalLine."Gen. Prod. Posting Group");
        EnsureGLAccountExists(GeneralPostingSetup."Inventory Adjmt. Account", GLAccount);
        if InventoryPostingSetup.Get(Location.Code, ComponentItem."Inventory Posting Group") then begin
            EnsureGLAccountExists(InventoryPostingSetup."Inventory Account", GLAccount);
            EnsureGLAccountExists(InventoryPostingSetup."Inventory Account (Interim)", GLAccount);
        end;
    end;

    local procedure EnsureGLAccountExists(AccountNo: Code[20]; var GLAccount: Record "G/L Account")
    begin
        if (AccountNo = '') or GLAccount.Get(AccountNo) then
            exit;

        GLAccount.Init();
        GLAccount.Validate("No.", AccountNo);
        GLAccount.Validate(Name, AccountNo);
        GLAccount.Validate("Account Type", GLAccount."Account Type"::Posting);
        GLAccount.Insert(true);
    end;

    local procedure CreateReturnNavigationPurchaseOrder(var PurchaseHeader: Record "Purchase Header"; NumberOfLines: Integer)
    var
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        Vendor: Record Vendor;
        WIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        WorkCenter: array[2] of Record "Work Center";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        SubcCalculateSubcontracts: Report "Subc. Calculate Subcontracts";
        LineIndex: Integer;
    begin
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnRoutingLine(Item."Routing No.", WorkCenter[2]."No.", true);
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, ProductionOrder.Status::Released, ProductionOrder."Source Type"::Item, Item."No.", 0);
        for LineIndex := 1 to NumberOfLines do begin
            LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
            LibraryManufacturing.CreateProdOrderLine(
                ProdOrderLine, ProductionOrder.Status, ProductionOrder."No.", Item."No.", '', Location.Code, 10);
            CreateAndUpdateTransferRoute(Vendor."Subc. Location Code", Location.Code);
        end;
        LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, false, true, true, false);
        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        Assert.RecordCount(ProdOrderLine, NumberOfLines);
        ProdOrderLine.FindSet();
        repeat
            ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
            ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
            ProdOrderRoutingLine.SetRange("Routing Reference No.", ProdOrderLine."Routing Reference No.");
            ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
            ProdOrderRoutingLine.FindFirst();
            SubcontractingMgmtLibrary.CreateWIPLedgerEntry(
                WIPLedgerEntry, Item."No.", Vendor."Subc. Location Code",
                ProductionOrder, ProdOrderLine, ProdOrderRoutingLine, WorkCenter[2]."No.", 10, false);
        until ProdOrderLine.Next() = 0;

        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;
        WorkCenter[2].SetRecFilter();
        SubcCalculateSubcontracts.SetTableView(WorkCenter[2]);
        SubcCalculateSubcontracts.SetWkShLine(RequisitionLine);
        SubcCalculateSubcontracts.UseRequestPage(false);
        SubcCalculateSubcontracts.RunModal();
        RequisitionLine.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
        Assert.RecordCount(RequisitionLine, NumberOfLines);
        RequisitionLine.FindFirst();
        CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
        CarryOutActionMsgReq.UseRequestPage(false);
        CarryOutActionMsgReq.RunModal();

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.RecordCount(PurchaseLine, NumberOfLines);
    end;

    local procedure CreateOutboundNavigationDecoy(PurchaseHeader: Record "Purchase Header")
    var
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.FindFirst();
        LibraryInventory.CreateTransferHeader(TransferHeader);
        TransferHeader."Subcontr. Purch. Order No." := PurchaseHeader."No.";
        TransferHeader.Modify(true);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, PurchaseLine."No.", 1);
        TransferLine."Subc. Purch. Order No." := PurchaseHeader."No.";
        TransferLine.Modify(true);
    end;

    local procedure VerifyReturnNavigation(PurchaseHeader: Record "Purchase Header"; ExpectedCount: Integer; ExpectedPageType: Text)
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ExpectedNumbers: List of [Code[20]];
        ActualNumbers: List of [Text];
        DocumentNo: Code[20];
        NumberIndex: Integer;
    begin
        TransferLine.SetRange("Subc. Purch. Order No.", PurchaseHeader."No.");
        TransferLine.SetRange("Subc. Return Order", true);
        TransferLine.SetRange("Derived From Line No.", 0);
        Assert.RecordCount(TransferLine, ExpectedCount);
        TransferLine.FindSet();
        repeat
            TransferHeader.Get(TransferLine."Document No.");
            Assert.IsTrue(TransferHeader."Subc. Return Order", 'The linked document must be a real return order.');
            if not ExpectedNumbers.Contains(TransferHeader."No.") then
                ExpectedNumbers.Add(TransferHeader."No.");
        until TransferLine.Next() = 0;
        Assert.AreEqual(ExpectedCount, ExpectedNumbers.Count(), 'Each source location must have a distinct return header.');
        Assert.AreEqual(ExpectedPageType, LibraryVariableStorage.DequeueText(), 'Return navigation must choose the correct page type.');
        Assert.AreEqual(ExpectedCount, LibraryVariableStorage.DequeueInteger(), 'Return navigation must show exactly the linked return orders.');
        for NumberIndex := 1 to ExpectedCount do
            ActualNumbers.Add(LibraryVariableStorage.DequeueText());
        foreach DocumentNo in ExpectedNumbers do
            Assert.IsTrue(ActualNumbers.Contains(DocumentNo), StrSubstNo(ReturnDocumentMissingErr, DocumentNo));
        LibraryVariableStorage.AssertEmpty();
    end;

    [PageHandler]
    procedure CaptureReturnOrderCard(var TransferOrder: TestPage "Transfer Order")
    begin
        LibraryVariableStorage.Enqueue('Card');
        LibraryVariableStorage.Enqueue(1);
        LibraryVariableStorage.Enqueue(TransferOrder."No.".Value());
        TransferOrder.OK().Invoke();
    end;

    [PageHandler]
    procedure CaptureReturnOrdersList(var TransferOrders: TestPage "Transfer Orders")
    var
        DocumentNumbers: List of [Text];
        DocumentNo: Text;
    begin
        if TransferOrders.First() then
            repeat
                DocumentNumbers.Add(TransferOrders."No.".Value());
            until not TransferOrders.Next();
        LibraryVariableStorage.Enqueue('List');
        LibraryVariableStorage.Enqueue(DocumentNumbers.Count());
        foreach DocumentNo in DocumentNumbers do
            LibraryVariableStorage.Enqueue(DocumentNo);
        TransferOrders.OK().Invoke();
    end;

    var
        Assert: Codeunit Assert;
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        IsInitialized: Boolean;
        OpenedTransferOrderNo: Code[20];
        ProdOrderRoutingTransferWIPEnabledErr: Label 'Transfer WIP Item should not be enabled for a Machine Center prod. order routing line.';
        ReturnDocumentMissingErr: Label 'The return page must include document %1.', Comment = '%1 = Transfer Order No.';
}