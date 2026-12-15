// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Foundation.Calendar;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Family;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Utilities;

codeunit 139996 "Subc. Planning Test"
{
    // [FEATURE] Subcontracting Planning
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    [Test]
    [HandlerFunctions('MakeSupplyOrdersPageHandler')]
    procedure TransferWIPItemFromRoutingVersionThroughPlanning()
    var
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        PlanningRoutingLine: Record "Planning Routing Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        RoutingLine: Record "Routing Line";
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 648937] Transfer WIP settings from a routing version are retained through planning and production order creation
        Initialize();

        // [GIVEN] Manufactured item "I" with a certified subcontracting routing version that transfers the WIP item
        SubcontractingMgmtLibrary.SetupInventorySetup();
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        CreateCertifiedRoutingVersionWithTransferWIPItem(Item."Routing No.", WorkCenter[2]."No.", RoutingLine);

        // [GIVEN] Planning worksheet line "P" for item "I" is refreshed
        CreateAndRefreshPlanningLine(Item, Location, RequisitionWkshName, RequisitionLine);

        // [THEN] Planning line "P" uses the certified routing version and retains its WIP transfer settings
        Assert.AreEqual(RoutingLine."Version Code", RequisitionLine."Routing Version Code", 'The planning line should use the certified routing version.');
        FindPlanningRoutingLine(PlanningRoutingLine, RequisitionLine, WorkCenter[2]."No.");
        VerifyTransferWIPItemFields(PlanningRoutingLine."Transfer WIP Item", PlanningRoutingLine."Transfer Description", PlanningRoutingLine."Transfer Description 2");

        // [WHEN] Planning line "P" is carried out as a firm planned production order
        CarryOutPlanningLine(RequisitionLine);

        // [THEN] The production order routing line retains the WIP transfer settings
        FindProdOrderRoutingLine(ProdOrderRoutingLine, Item."No.", WorkCenter[2]."No.");
        VerifyTransferWIPItemFields(ProdOrderRoutingLine."Transfer WIP Item", ProdOrderRoutingLine."Transfer Description", ProdOrderRoutingLine."Transfer Description 2");
    end;

    [Test]
    [HandlerFunctions('MakeSupplyOrdersPageHandler')]
    procedure TransferWIPItemFromBaseRoutingThroughPlanning()
    var
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        PlanningRoutingLine: Record "Planning Routing Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        RoutingLine: Record "Routing Line";
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 648937] Transfer WIP settings from a base routing are retained through planning and production order creation
        Initialize();

        // [GIVEN] Manufactured item "I" with a certified subcontracting base routing that transfers the WIP item
        SubcontractingMgmtLibrary.SetupInventorySetup();
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        SetTransferWIPItemOnBaseRoutingLine(Item."Routing No.", WorkCenter[2]."No.", RoutingLine);

        // [GIVEN] Planning worksheet line "P" for item "I" is refreshed
        CreateAndRefreshPlanningLine(Item, Location, RequisitionWkshName, RequisitionLine);

        // [THEN] Planning line "P" uses the base routing and retains its WIP transfer settings
        Assert.AreEqual('', RequisitionLine."Routing Version Code", 'The planning line should use the base routing.');
        FindPlanningRoutingLine(PlanningRoutingLine, RequisitionLine, WorkCenter[2]."No.");
        VerifyTransferWIPItemFields(PlanningRoutingLine."Transfer WIP Item", PlanningRoutingLine."Transfer Description", PlanningRoutingLine."Transfer Description 2");

        // [WHEN] Planning line "P" is carried out as a firm planned production order
        CarryOutPlanningLine(RequisitionLine);

        // [THEN] The production order routing line retains the WIP transfer settings
        FindProdOrderRoutingLine(ProdOrderRoutingLine, Item."No.", WorkCenter[2]."No.");
        VerifyTransferWIPItemFields(ProdOrderRoutingLine."Transfer WIP Item", ProdOrderRoutingLine."Transfer Description", ProdOrderRoutingLine."Transfer Description 2");
    end;

    [Test]
    procedure TestTransferComponentSupplyMethodAndVendorLocationIntoPlanningComponent()
    var
        Customer: Record Customer;
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        PlanningComponent: Record "Planning Component";
        ProductionBOMLine: Record "Production BOM Line";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        ReqWkshTemplateName: Code[10];
        Direction: Option Forward,Backward;
    begin
        // [SCENARIO] Create Sales Order and test Planning Component

        // [GIVEN] Complete Setup of Manufacturing, include Work- and Machine Centers, Item
        Initialize();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        // [GIVEN] Some Parameters for Creation
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        // [GIVEN]
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);

        // [GIVEN] Create Item for Production include Routing and Prod. BOM
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        Item."Reordering Policy" := "Reordering Policy"::Order;
        Item.Modify();

        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");

        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Consignment at Vendor");

        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        LibrarySales.CreateCustomer(Customer);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, "Sales Document Type"::Order, Customer."No.", Item."No.", 5, Location.Code, WorkDate());

        // [WHEN]
        LibraryPlanning.CalcRegenPlanForPlanWksh(Item, CalcDate('<-1M>', WorkDate()), CalcDate('<+1M>', WorkDate()));

        ProductionBOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
        ProductionBOMLine.FindLast();
        PlanningComponent.SetRange("Item No.", ProductionBOMLine."No.");
        PlanningComponent.FindFirst();

        // [THEN]
        PlanningComponent.TestField("Component Supply Method", "Component Supply Method"::"Consignment at Vendor");
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        PlanningComponent.TestField("Location Code", Vendor."Subc. Location Code");

        // [WHEN] A Planning Worksheet line is added manually for the same item and Refresh Planning Line is run (bug 637499 repro)
        ReqWkshTemplateName := LibraryPlanning.SelectRequisitionTemplateName();
        LibraryPlanning.CreateRequisitionWkshName(RequisitionWkshName, ReqWkshTemplateName);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, ReqWkshTemplateName, RequisitionWkshName.Name);
        RequisitionLine.Validate(Type, RequisitionLine.Type::Item);
        RequisitionLine.Validate("No.", Item."No.");
        RequisitionLine.Validate(Quantity, LibraryRandom.RandInt(10) + 5);
        RequisitionLine.Validate("Location Code", Location.Code);
        RequisitionLine.Validate("Ending Date", WorkDate());
        RequisitionLine.Modify(true);
        LibraryPlanning.RefreshPlanningLine(RequisitionLine, Direction::Backward, true, true);

        // [THEN] The Subcontracting Type (Component Supply Method) is copied from the Production BOM Line to the Planning Component
        Clear(PlanningComponent);
        PlanningComponent.SetRange("Worksheet Template Name", RequisitionLine."Worksheet Template Name");
        PlanningComponent.SetRange("Worksheet Batch Name", RequisitionLine."Journal Batch Name");
        PlanningComponent.SetRange("Worksheet Line No.", RequisitionLine."Line No.");
        PlanningComponent.SetRange("Item No.", ProductionBOMLine."No.");
        PlanningComponent.FindFirst();
        PlanningComponent.TestField("Component Supply Method", "Component Supply Method"::"Consignment at Vendor");
        // [THEN] and the component is relocated to the subcontractor location, matching the Production Order behavior
        PlanningComponent.TestField("Location Code", Vendor."Subc. Location Code");
    end;

    [Test]
    procedure PurchaseSubcTypeProdOrderCompExcludedFromPlanning()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComp: Record "Prod. Order Component";
        ProductionBOMLine: Record "Production BOM Line";
        ProductionOrder: Record "Production Order";
        RequisitionLine: Record "Requisition Line";
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [SCENARIO 630597] Prod. Order Components with Component Supply Method "Purchase" should be
        // excluded from planning engines because they will be purchased later via the subcontracting
        // purchase order.

        // [GIVEN] Complete Setup of Manufacturing, include Work- and Machine Centers, Item
        Initialize();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        // [GIVEN] Some Parameters for Creation
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        // [GIVEN] Create subcontracting Work/Machine Centers
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);

        // [GIVEN] Create Item for Production include Routing and Prod. BOM (2 component items)
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);

        // [GIVEN] Assign Routing Link Code between subcontracting routing line and last BOM line
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");

        // [GIVEN] Set Component Supply Method = Vendor-Supplied on the linked BOM line
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");

        // [GIVEN] Set up vendor with subcontracting location
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] Set component item reordering policy to Lot-for-Lot (already done during creation)
        // [GIVEN] Create inventory for the component item so planning considers it
        ProductionBOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
        ProductionBOMLine.FindLast();
        ComponentItem.Get(ProductionBOMLine."No.");
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);

        // [GIVEN] Create and refresh Released Production Order
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        // [GIVEN] Verify prod. order component with Purchase Component Supply Method exists
        ProdOrderComp.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderComp.SetRange("Item No.", ComponentItem."No.");
        ProdOrderComp.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
        Assert.RecordIsNotEmpty(ProdOrderComp);

        // [WHEN] Run Regenerative Plan for the component item
        ComponentItem.SetRecFilter();
        LibraryPlanning.CalcRegenPlanForPlanWksh(ComponentItem, CalcDate('<-1M>', WorkDate()), CalcDate('<+1M>', WorkDate()));

        // [THEN] No requisition line is suggested for the component with Vendor-Supplied component supply method
        RequisitionLine.SetRange("No.", ComponentItem."No.");
        Assert.RecordIsEmpty(RequisitionLine);

        // [WHEN] Changing the Component Supply Method to None and run planning again
        SubcontractingMgmtLibrary.UpdateProdOrderComponentWithComponentSupplyMethod(ProductionOrder, "Component Supply Method"::Empty);
        LibraryPlanning.CalcRegenPlanForPlanWksh(ComponentItem, CalcDate('<-1M>', WorkDate()), CalcDate('<+1M>', WorkDate()));

        // [THEN] Requisition line is suggested for the component with None component supply method
        RequisitionLine.SetRange("No.", ComponentItem."No.");
        Assert.RecordIsNotEmpty(RequisitionLine);
    end;

    [Test]
    procedure VendorSuppliedComponentVisibleInPlanningWorksheetAfterRefresh()
    var
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        PlanningComponent: Record "Planning Component";
        ProductionBOMLine: Record "Production BOM Line";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        ReqWkshName: Record "Requisition Wksh. Name";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        ReqWkshTemplateName: Code[10];
        Direction: Option Forward,Backward;
    begin
        // [SCENARIO 640113] Lines with Subcontracting Type = Vendor Supplied should appear in Planning
        // Worksheet components when refreshing from Production BOM so consumption can be registered.

        // [GIVEN] Complete Setup of Manufacturing, include Work- and Machine Centers, Item
        Initialize();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);

        // [GIVEN] Create Item for Production include Routing and Prod. BOM
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);

        // [GIVEN] Assign Routing Link Code between subcontracting routing line and last BOM line
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");

        // [GIVEN] Set Component Supply Method = Vendor-Supplied on the linked BOM line
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");

        // [GIVEN] Set up vendor with subcontracting location
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] A Planning Worksheet line is added manually for the item
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        ReqWkshTemplateName := LibraryPlanning.SelectRequisitionTemplateName();
        LibraryPlanning.CreateRequisitionWkshName(RequisitionWkshName, ReqWkshTemplateName);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, ReqWkshTemplateName, RequisitionWkshName.Name);
        RequisitionLine.Validate(Type, RequisitionLine.Type::Item);
        RequisitionLine.Validate("No.", Item."No.");
        RequisitionLine.Validate(Quantity, LibraryRandom.RandInt(10) + 5);
        RequisitionLine.Validate("Location Code", Location.Code);
        RequisitionLine.Validate("Ending Date", WorkDate());
        RequisitionLine.Modify(true);

        // [WHEN] Refresh Planning Line is run
        LibraryPlanning.RefreshPlanningLine(RequisitionLine, Direction::Backward, true, true);

        // [THEN] The component with Vendor-Supplied type is present in Planning Components
        ProductionBOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
        ProductionBOMLine.FindLast();
        PlanningComponent.SetRange("Worksheet Template Name", RequisitionLine."Worksheet Template Name");
        PlanningComponent.SetRange("Worksheet Batch Name", RequisitionLine."Journal Batch Name");
        PlanningComponent.SetRange("Worksheet Line No.", RequisitionLine."Line No.");
        PlanningComponent.SetRange("Item No.", ProductionBOMLine."No.");
        Assert.RecordIsNotEmpty(PlanningComponent);

        // [THEN] The Component Supply Method is correctly transferred
        PlanningComponent.FindFirst();
        PlanningComponent.TestField("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
        // [THEN] The component is relocated to the subcontractor location for consumption registration
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        PlanningComponent.TestField("Location Code", Vendor."Subc. Location Code");

        // [THEN] No separate replenishment Requisition Line is generated for the vendor-supplied component item
        RequisitionLine.Reset();
        RequisitionLine.SetRange("Worksheet Template Name", ReqWkshTemplateName);
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
        RequisitionLine.SetRange("No.", ProductionBOMLine."No.");
        Assert.RecordIsEmpty(RequisitionLine);

        // [TEAR DOWN] Clean up the Planning Worksheet lines and names
        RequisitionLine.Reset();
        RequisitionLine.DeleteAll(true);
        ReqWkshName.DeleteAll(true);
    end;

    [Test]
    [HandlerFunctions('MakeSupplyOrdersPageHandler')]
    procedure VendorSuppliedPlanningComponentNotPlannedSeparately()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        PlanningComponent: Record "Planning Component";
        ProdOrderComponent: Record "Prod. Order Component";
        ProductionBOMLine: Record "Production BOM Line";
        ProductionOrder: Record "Production Order";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
        ReqWkshTemplateName: Code[10];
        Direction: Option Forward,Backward;
    begin
        // [SCENARIO] Planning Components with Component Supply Method = Vendor-Supplied must not
        // generate separate demand when CalcRegenPlan is run for the component item, because
        // vendor-supplied components are purchased through the subcontracting purchase order.

        // [GIVEN] Complete Setup of Manufacturing, include Work- and Machine Centers, Item
        Initialize();
        SubcontractingMgmtLibrary.SetupInventorySetup();

        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);

        // [GIVEN] Create Item for Production include Routing and Prod. BOM
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);

        // [GIVEN] Assign Routing Link Code between subcontracting routing line and last BOM line
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");

        // [GIVEN] Set Component Supply Method = Vendor-Supplied on the linked BOM line
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");

        // [GIVEN] Set up vendor with subcontracting location
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] A Planning Worksheet line for the parent item is refreshed, creating Planning Components
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        ReqWkshTemplateName := LibraryPlanning.SelectRequisitionTemplateName();
        LibraryPlanning.CreateRequisitionWkshName(RequisitionWkshName, ReqWkshTemplateName);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, ReqWkshTemplateName, RequisitionWkshName.Name);
        RequisitionLine.Validate(Type, RequisitionLine.Type::Item);
        RequisitionLine.Validate("No.", Item."No.");
        RequisitionLine.Validate(Quantity, LibraryRandom.RandInt(10) + 5);
        RequisitionLine.Validate("Location Code", Location.Code);
        RequisitionLine.Validate("Ending Date", WorkDate());
        RequisitionLine.Modify(true);
        LibraryPlanning.RefreshPlanningLine(RequisitionLine, Direction::Backward, true, true);

        // [GIVEN] The component item from the BOM with Vendor-Supplied supply method
        ProductionBOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
        ProductionBOMLine.FindLast();
        ComponentItem.Get(ProductionBOMLine."No.");

        // [WHEN] Run Regenerative Plan for the component item
        ComponentItem.SetRecFilter();
        LibraryPlanning.CalcRegenPlanForPlanWksh(ComponentItem, CalcDate('<-1M>', WorkDate()), CalcDate('<+1M>', WorkDate()));

        // [THEN] No requisition line is suggested for the Vendor-Supplied component
        RequisitionLine.SetRange("No.", ComponentItem."No.");
        Assert.RecordIsEmpty(RequisitionLine);

        // [THEN] The Vendor-Supplied Planning Component still exists in the planning worksheet (the planning
        // run must not remove it — it is needed for consumption registration in the production order)
        PlanningComponent.SetRange("Item No.", ComponentItem."No.");
        Assert.RecordIsNotEmpty(PlanningComponent);
        PlanningComponent.FindFirst();
        PlanningComponent.TestField("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");

        // [WHEN] Carry out the parent item's planning line to create a planned production order
        RequisitionLine.Reset();
        RequisitionLine.SetRange("Worksheet Template Name", ReqWkshTemplateName);
        RequisitionLine.SetRange("Journal Batch Name", RequisitionWkshName.Name);
        RequisitionLine.SetRange("No.", Item."No.");
        RequisitionLine.FindFirst();
        CarryOutPlanningLine(RequisitionLine);

        // [THEN] The created planned production order contains the Vendor-Supplied component
        // (carrying out the planning line must not strip the component from the production order)
        ProductionOrder.SetRange("Source No.", Item."No.");
        ProductionOrder.SetRange(Status, "Production Order Status"::"Firm Planned");
        ProductionOrder.FindFirst();
        ProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderComponent.SetRange("Item No.", ComponentItem."No.");
        Assert.RecordIsNotEmpty(ProdOrderComponent);
        ProdOrderComponent.FindFirst();
        ProdOrderComponent.TestField("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");

        // [WHEN] Changing the Prod. Order Component's supply method to Empty
        // (Planning Components are gone after carry-out; use the Prod. Order Component)
        ProdOrderComponent."Component Supply Method" := "Component Supply Method"::Empty;
        ProdOrderComponent.Modify();

        // [WHEN] Run Regenerative Plan again for the component item
        LibraryPlanning.CalcRegenPlanForPlanWksh(ComponentItem, CalcDate('<-1M>', WorkDate()), CalcDate('<+1M>', WorkDate()));

        // [THEN] Requisition line is now suggested for the component
        RequisitionLine.SetRange("No.", ComponentItem."No.");
        Assert.RecordIsNotEmpty(RequisitionLine);

        // [TEAR DOWN] Clean up the Planning Worksheet lines and names
        RequisitionLine.Reset();
        RequisitionLine.DeleteAll(true);
        RequisitionWkshName.DeleteAll(true);
    end;

    [Test]
    procedure VendorSuppliedPurchLineNotCancelledByPlanning()
    var
        ComponentItem: Record Item;
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionBOMLine: Record "Production BOM Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        PurchaseLineComp: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
    begin
        // [SCENARIO 650344] Planning must not cancel a Vendor-Supplied component line on a subcontracting purchase order.
        Initialize();
        SubcontractingMgmtLibrary.SetupInventorySetup();
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        // [GIVEN] A released production order with a Vendor-Supplied component linked to a subcontracting operation
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        // [GIVEN] A subcontracting purchase order containing the Vendor-Supplied component line
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        ProductionBOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
#pragma warning disable AA0210
        ProductionBOMLine.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ProductionBOMLine.FindFirst();
        ComponentItem.Get(ProductionBOMLine."No.");

        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        SubcontractingMgmtLibrary.FindComponentPurchLine(PurchaseLineComp, PurchaseLine."Document No.", ComponentItem."No.");
        PurchaseLineComp.FindFirst();
        PurchaseLineComp.TestField("Subc. Prod. Order No.", ProductionOrder."No.");

        // [WHEN] Regenerative planning is calculated for the Vendor-Supplied component
        ComponentItem.SetRecFilter();
        LibraryPlanning.CalcRegenPlanForPlanWksh(ComponentItem, CalcDate('<-1M>', WorkDate()), CalcDate('<+1M>', WorkDate()));

        // [THEN] Planning does not suggest cancelling the component purchase line
        RequisitionLine.Reset();
        RequisitionLine.SetRange("No.", ComponentItem."No.");
        RequisitionLine.SetRange("Action Message", RequisitionLine."Action Message"::Cancel);
        Assert.RecordIsEmpty(RequisitionLine);

        // [THEN] The Vendor-Supplied component purchase line remains linked to the production order
        PurchaseLineComp.FindFirst();
        PurchaseLineComp.TestField("Subc. Prod. Order No.", ProductionOrder."No.");
    end;

    [Test]
    procedure VendorSuppliedCompQtyUpdatedOnPurchOrderReschedule()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 0);
    end;

    [Test]
    procedure VendorSuppliedCompItemVendorLeadTimeOnReschedule()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '<7D>', '<5D>', '<5D>', false, 0);
    end;

    [Test]
    procedure VendorSuppliedCompSKULeadTimeOnReschedule()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '<7D>', '', '<7D>', false, 0);
    end;

    [Test]
    procedure VendorSuppliedCompVendorLeadTimeOnReschedule()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('', '', '', '<20D>', false, 0);
    end;

    [Test]
    procedure VendorSuppliedCompNonworkingDueDatesOnCreationAndReschedule()
    begin
        // [SCENARIO 650504] Nonworking component due dates remain exact after standard purchase scheduling.
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 6);
    end;

    [Test]
    [HandlerFunctions('ComponentSynchronizationNotificationHandler')]
    procedure AmbiguousLegacyDuplicateComponentsInReverseOrderAreNotMigrated()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', true, 0);
    end;

    [Test]
    [HandlerFunctions('ComponentSynchronizationNotificationHandler')]
    procedure MixedExactAndLegacySameItemComponentsRemainAmbiguous()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 1);
    end;

    [Test]
    procedure ComponentQuantityChangePreservesManualPurchaseDates()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 2);
    end;

    [Test]
    procedure ArchivedComponentsRetainOwnershipAndManualDatesOnReschedule()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 7);
    end;

    [Test]
    [HandlerFunctions('ComponentSynchronizationNotificationHandler')]
    procedure DuplicateLegacyPurchaseCandidatesAreNotMigrated()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 3);
    end;

    [Test]
    [HandlerFunctions('ComponentSynchronizationNotificationHandler')]
    procedure MissingAndOrphanedComponentsAreReported()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 4);
    end;

    [Test]
    [HandlerFunctions('RecordComponentSynchronizationNotificationHandler')]
    procedure ComponentSynchronizationNotificationsForSeveralOrdersAreKept()
    var
        SubcNotificationMgmt: Codeunit "Subc. Notification Mgmt.";
        FirstPurchaseOrderNo: Code[20];
        SecondPurchaseOrderNo: Code[20];
        SentNotificationCountErr: Label 'One notification must be sent for each purchase order.';
        FirstPurchaseOrderNotificationErr: Label 'The first notification must identify the first purchase order.';
        SecondPurchaseOrderNotificationErr: Label 'The second notification must identify the second purchase order.';
        DistinctNotificationIdErr: Label 'The notification for one purchase order must not replace the notification for another purchase order. Both notifications use ID %1.', Comment = '%1 = notification ID';
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662061] Component synchronization notifications for different purchase orders in one carry-out do not replace each other.
        Initialize();

        // [GIVEN] Two subcontracting purchase orders whose component purchase lines are not fully synchronized
        FirstPurchaseOrderNo := LibraryUtility.GenerateGUID();
        SecondPurchaseOrderNo := LibraryUtility.GenerateGUID();

        // [GIVEN] A notification is already shown for the first order, with one missing component
        SubcNotificationMgmt.ShowComponentSynchronizationNotification(FirstPurchaseOrderNo, 1, 0);

        // [WHEN] The second order is reported in the same session, with one orphaned purchase line
        SubcNotificationMgmt.ShowComponentSynchronizationNotification(SecondPurchaseOrderNo, 0, 1);

        // [THEN] A notification is sent for each purchase order
        Assert.AreEqual(2, SentSynchronizationNotificationIds.Count(), SentNotificationCountErr);
        Assert.AreEqual(Format(FirstPurchaseOrderNo), SentSynchronizationDocumentNos.Get(1), FirstPurchaseOrderNotificationErr);
        Assert.AreEqual(Format(SecondPurchaseOrderNo), SentSynchronizationDocumentNos.Get(2), SecondPurchaseOrderNotificationErr);

        // [THEN] The notifications have distinct IDs, so the second one does not replace the first one
        Assert.AreNotEqual(
            SentSynchronizationNotificationIds.Get(1), SentSynchronizationNotificationIds.Get(2),
            StrSubstNo(DistinctNotificationIdErr, SentSynchronizationNotificationIds.Get(1)));
    end;

    [Test]
    procedure LegacyComponentDatesAreSynchronizedOnFirstReschedule()
    begin
        VerifyVendorSuppliedComponentCreationAndRescheduling('<10D>', '', '', '<10D>', false, 5);
    end;

    [Test]
    procedure BlankComponentDateBaselineIsInitializedOnce()
    var
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
        BlankSourceDateInitializationErr: Label 'The first synchronization must initialize a blank source date.';
        SourceDateBaselineInitializedErr: Label 'The source date baseline must be initialized.';
        UnchangedBlankSourceDateErr: Label 'An unchanged blank source date must not modify the purchase line again.';
    begin
        // [SCENARIO 650504] A synchronized blank source date is distinguishable from an unknown legacy baseline.
        Assert.IsTrue(
            SubcPurchaseOrderCreator.SetVendorSuppliedComponentPurchaseDates(TempPurchaseLine, TempProdOrderComponent),
            BlankSourceDateInitializationErr);
        Assert.IsTrue(TempPurchaseLine."Subc. Comp. Date Initialized", SourceDateBaselineInitializedErr);
        Assert.IsFalse(
            SubcPurchaseOrderCreator.SetVendorSuppliedComponentPurchaseDates(TempPurchaseLine, TempProdOrderComponent),
            UnchangedBlankSourceDateErr);
    end;

    local procedure VerifyVendorSuppliedComponentCreationAndRescheduling(ItemLeadTime: Text[30]; SKULeadTime: Text[30]; ItemVendorLeadTime: Text[30]; ExpectedLeadTime: Text[30]; ReverseLegacyLines: Boolean; Scenario: Option Standard,MixedLegacy,ManualDates,DuplicateLegacy,MissingAndOrphaned,LegacyDates,NonworkingDueDates,ArchiveCopy)
    var
        Item: Record Item;
        ComponentItem: Record Item;
        ItemVendor: Record "Item Vendor";
        StockkeepingUnit: Record "Stockkeeping Unit";
        BaseCalendar: Record "Base Calendar";
        BaseCalendarChange: Record "Base Calendar Change";
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionBOMLine: Record "Production BOM Line";
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderComponent2: Record "Prod. Order Component";
        PurchaseLine: Record "Purchase Line";
        PurchaseLineComp: Record "Purchase Line";
        OriginalPurchaseLine: array[2] of Record "Purchase Line";
        LegacyPurchaseLine: array[2] of Record "Purchase Line";
        ExtraPurchaseLine: Record "Purchase Line";
        ExistingPurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        SubcCompFactboxMgmt: Codeunit "Subc. Comp. Factbox Mgmt.";
        ComponentDueDate: Date;
        InitialQty: Decimal;
        NewQty: Decimal;
        ComponentIndex: Integer;
        ExpectedComponentCount: Integer;
        InitialComponentPurchaseLineErr: Label 'Each vendor-supplied component must have its own purchase line after initial PO creation.';
        ComponentPurchaseLineQuantityErr: Label 'The component purchase line quantity should match its production component.';
        ComponentPurchaseLineDueDateErr: Label 'The component purchase line due date should match its production component.';
        ExpectedVendorSuppliedComponentCountErr: Label 'The test requires two matching vendor-supplied production components.';
        RescheduledComponentPurchaseLineErr: Label 'Rescheduling must update the purchase line linked to each production component.';
        RescheduledComponentPurchaseLineQuantityErr: Label 'Each vendor-supplied component purchase line quantity should match its production component after rescheduling.';
        RescheduledComponentPurchaseLineDateErr: Label 'Each vendor-supplied component purchase line date should match its production component after rescheduling.';
        ExpectedRescheduledComponentCountErr: Label 'Rescheduling must update both matching vendor-supplied component lines.';
        UnmatchedLegacyComponentQuantityErr: Label 'Exact ownership of another component must not make a legacy purchase line unambiguous.';
        ExactOwnedComponentQuantityErr: Label 'The exact-owned component must not include the legacy line belonging to the other component.';
        CopiedComponentFactBoxQuantityErr: Label 'The copied purchase line must contribute only to its own component FactBox quantity.';
        DuplicateLegacyComponentQuantityErr: Label 'The FactBox must not attribute duplicate legacy purchase candidates to a component.';
        CombinedSynchronizationNotificationErr: Label 'Missing and orphaned lines must be reported together.';
        OrphanedPurchaseLineQuantityErr: Label 'An orphaned purchase line must not be updated.';
        ChangedSourceDateBaselineErr: Label 'A changed source date must update the baseline.';
        ChangedSourceDatePromiseErr: Label 'A changed source date must clear the stale promise so the order date is recalculated.';
        ChangedSourceExpectedReceiptDateErr: Label 'The recalculated expected receipt date must match the changed component due date.';
    begin
        // [SCENARIO 637496] Worksheet creation and rescheduling keep duplicate vendor-supplied components
        // mapped to separate purchase lines with exact dates and standard purchase lead-time precedence.

        // [GIVEN] A subcontracting setup with a Vendor-Supplied component
        Initialize();
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        // [GIVEN] A released production order
        InitialQty := LibraryRandom.RandIntInRange(5, 10);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", InitialQty);

        // [GIVEN] Two matching vendor-supplied components with separate quantities and due dates
        ProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ProdOrderComponent.FindFirst();
        ComponentItem.Get(ProdOrderComponent."Item No.");
        Clear(ComponentItem."Lead Time Calculation");
        if ItemLeadTime <> '' then
            Evaluate(ComponentItem."Lead Time Calculation", ItemLeadTime);
        Evaluate(ComponentItem."Safety Lead Time", '<3D>');
        ComponentItem.Modify(true);
        Location.Get(ProdOrderComponent."Location Code");
        BaseCalendar.Code := CopyStr(
            LibraryUtility.GenerateRandomCode(BaseCalendar.FieldNo(Code), Database::"Base Calendar"),
            1, MaxStrLen(BaseCalendar.Code));
        BaseCalendar.Name := 'Component Purchase';
        BaseCalendar.Insert();
        BaseCalendarChange."Base Calendar Code" := BaseCalendar.Code;
        ComponentDueDate := CalcDate('<30D>', WorkDate());
        BaseCalendarChange.Validate(Date, CalcDate('<-2D>', ComponentDueDate));
        BaseCalendarChange.Description := 'Handling calendar test';
        BaseCalendarChange.Nonworking := true;
        BaseCalendarChange.Insert(true);
        Evaluate(Location."Inbound Whse. Handling Time", '<2D>');
        Location."Base Calendar Code" := BaseCalendar.Code;
        Location.Modify(true);
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Evaluate(Vendor."Lead Time Calculation", '<20D>');
        Vendor."Base Calendar Code" := BaseCalendar.Code;
        Vendor.Modify(true);
        if SKULeadTime <> '' then begin
            LibraryInventory.CreateStockkeepingUnitForLocationAndVariant(
                StockkeepingUnit, Location.Code, ComponentItem."No.", ProdOrderComponent."Variant Code");
            Evaluate(StockkeepingUnit."Lead Time Calculation", SKULeadTime);
            Evaluate(StockkeepingUnit."Safety Lead Time", '<3D>');
            StockkeepingUnit.Modify(true);
        end;
        if ItemVendorLeadTime <> '' then begin
            LibraryInventory.CreateItemVendor(ItemVendor, Vendor."No.", ComponentItem."No.");
            ItemVendor.Validate("Variant Code", ProdOrderComponent."Variant Code");
            Evaluate(ItemVendor."Lead Time Calculation", ItemVendorLeadTime);
            ItemVendor.Modify(true);
        end;
        ProdOrderComponent."Due Date" := ComponentDueDate;
        ProdOrderComponent.Modify(true);

        ProdOrderComponent2.Init();
        ProdOrderComponent2.TransferFields(ProdOrderComponent);
        ProdOrderComponent2."Line No." += 10000;
        ProdOrderComponent2."Expected Quantity" += 5;
        ProdOrderComponent2."Expected Qty. (Base)" += 5;
        ProdOrderComponent2."Remaining Quantity" += 5;
        ProdOrderComponent2."Remaining Qty. (Base)" += 5;
        ProdOrderComponent2."Due Date" := CalcDate('<1D>', ComponentDueDate);
        ProdOrderComponent2.Insert();

        if Scenario = Scenario::NonworkingDueDates then begin
            BaseCalendarChange.Validate(Date, ProdOrderComponent."Due Date");
            BaseCalendarChange.Insert(true);
            BaseCalendarChange.Validate(Date, ProdOrderComponent2."Due Date");
            BaseCalendarChange.Insert(true);
        end;

        // [GIVEN] A subcontracting purchase order created via the requisition worksheet
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [GIVEN] The vendor-supplied component purchase line exists
        ProductionBOMLine.SetRange("Production BOM No.", Item."Production BOM No.");
#pragma warning disable AA0210
        ProductionBOMLine.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ProductionBOMLine.FindFirst();
        ComponentItem.Get(ProductionBOMLine."No.");

        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        SubcontractingMgmtLibrary.FindComponentPurchLine(PurchaseLineComp, PurchaseLine."Document No.", ComponentItem."No.");
        ProdOrderComponent.FindSet();
        repeat
            PurchaseLineComp.Reset();
            SubcontractingMgmtLibrary.FindComponentPurchLine(PurchaseLineComp, PurchaseLine."Document No.", ComponentItem."No.");
            PurchaseLineComp.SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent."Line No.");
            Assert.IsTrue(PurchaseLineComp.FindFirst(), InitialComponentPurchaseLineErr);
            Assert.AreEqual(ProdOrderComponent."Remaining Quantity", PurchaseLineComp.Quantity, ComponentPurchaseLineQuantityErr);
            Assert.AreEqual(ProdOrderComponent."Due Date", PurchaseLineComp."Expected Receipt Date", ComponentPurchaseLineDueDateErr);
            AssertVendorSuppliedComponentPurchaseDates(ProdOrderComponent, PurchaseLineComp, Location, Vendor, BaseCalendar, ExpectedLeadTime);
            ExpectedComponentCount += 1;
            OriginalPurchaseLine[ExpectedComponentCount] := PurchaseLineComp;
        until ProdOrderComponent.Next() = 0;
        Assert.AreEqual(2, ExpectedComponentCount, ExpectedVendorSuppliedComponentCountErr);

        case Scenario of
            Scenario::MixedLegacy:
                begin
                    // The first component is legacy, while the same-item second component retains exact ownership.
                    PurchaseLineComp := OriginalPurchaseLine[1];
                    PurchaseLineComp."Subc. Prod. Comp. Line No." := 0;
                    PurchaseLineComp.Modify();
                    ProdOrderComponent.FindFirst();
                    Assert.AreEqual(
                        0,
                        SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
                        UnmatchedLegacyComponentQuantityErr);
                    ExpectedMissingComponentCount := 1;
                    ProdOrderComponent.FindLast();
                    Assert.AreEqual(
                        OriginalPurchaseLine[2]."Outstanding Qty. (Base)",
                        SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
                        ExactOwnedComponentQuantityErr);
                end;
            Scenario::ManualDates, Scenario::LegacyDates, Scenario::ArchiveCopy:
                for ComponentIndex := 1 to 2 do begin
                    PurchaseLineComp := OriginalPurchaseLine[ComponentIndex];
                    PurchaseLineComp.Validate("Expected Receipt Date", CalcDate('<60D>', WorkDate()));
                    PurchaseLineComp."Requested Receipt Date" := CalcDate('<61D>', WorkDate());
                    PurchaseLineComp."Promised Receipt Date" := CalcDate('<62D>', WorkDate());
                    if Scenario = Scenario::LegacyDates then begin
                        PurchaseLineComp."Subc. Last Comp. Due Date" := 0D;
                        PurchaseLineComp."Subc. Comp. Date Initialized" := false;
                    end;
                    PurchaseLineComp.Modify();
                    OriginalPurchaseLine[ComponentIndex] := PurchaseLineComp;
                end;
            Scenario::DuplicateLegacy:
                begin
                    PurchaseLineComp := OriginalPurchaseLine[2];
                    PurchaseLineComp."Subc. Prod. Comp. Line No." := 0;
                    PurchaseLineComp.Modify();
                    LegacyPurchaseLine[1] := PurchaseLineComp;
                    ExtraPurchaseLine := PurchaseLineComp;
                    ExistingPurchaseLine.SetRange("Document Type", PurchaseLineComp."Document Type");
                    ExistingPurchaseLine.SetRange("Document No.", PurchaseLineComp."Document No.");
                    ExistingPurchaseLine.FindLast();
                    ExtraPurchaseLine."Line No." := ExistingPurchaseLine."Line No." + 10000;
                    ExtraPurchaseLine.Insert();
                    LegacyPurchaseLine[2] := ExtraPurchaseLine;
                    ProdOrderComponent.FindLast();
                    Assert.AreEqual(
                        0, SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
                        DuplicateLegacyComponentQuantityErr);
                    ExpectedMissingComponentCount := 1;
                end;
            Scenario::MissingAndOrphaned:
                begin
                    OriginalPurchaseLine[1].Delete();
                    ExtraPurchaseLine := OriginalPurchaseLine[2];
                    ExistingPurchaseLine.SetRange("Document Type", ExtraPurchaseLine."Document Type");
                    ExistingPurchaseLine.SetRange("Document No.", ExtraPurchaseLine."Document No.");
                    ExistingPurchaseLine.FindLast();
                    ExtraPurchaseLine."Line No." := ExistingPurchaseLine."Line No." + 10000;
                    ExtraPurchaseLine."Subc. Prod. Comp. Line No." += 10000;
                    ExtraPurchaseLine.Insert();
                    ExpectedMissingComponentCount := 1;
                    ExpectedOrphanedLineCount := 1;
                end;
        end;

        if Scenario = Scenario::ArchiveCopy then
            ArchiveAndCopyComponentPurchaseOrder(PurchaseLine, OriginalPurchaseLine);

        if ReverseLegacyLines then begin
            ExpectedMissingComponentCount := 2;
            Assert.AreEqual(
                RequisitionLine."Prod. Order Line No.", RequisitionLine."Routing Reference No.",
                'This regression requires a non-Family routing reference equal to the output line number.');
            for ComponentIndex := 1 to 2 do
                OriginalPurchaseLine[ComponentIndex].Delete();
            for ComponentIndex := 1 to 2 do begin
                PurchaseLineComp := OriginalPurchaseLine[ComponentIndex];
                PurchaseLineComp."Line No." := OriginalPurchaseLine[3 - ComponentIndex]."Line No.";
                PurchaseLineComp."Subc. Prod. Comp. Line No." := 0;
                PurchaseLineComp.Insert();
                LegacyPurchaseLine[ComponentIndex] := PurchaseLineComp;
            end;
        end;

        // [WHEN] The production order quantity is increased and refreshed
        NewQty := InitialQty + LibraryRandom.RandIntInRange(3, 7);
        ProdOrderLine.SetRange(Status, "Production Order Status"::Released);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();
        ProdOrderLine.Validate(Quantity, NewQty);
        ProdOrderLine.Modify(true);

        ProdOrderComponent.Reset();
        ProdOrderComponent.SetRange(Status, "Production Order Status"::Released);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ExpectedComponentCount := 0;
        ProdOrderComponent.FindSet();
        repeat
            ExpectedComponentCount += 1;
            ProdOrderComponent."Remaining Quantity" := ProdOrderComponent."Remaining Quantity" + ExpectedComponentCount;
            if not (Scenario in [Scenario::ManualDates, Scenario::ArchiveCopy]) then
                ProdOrderComponent."Due Date" := CalcDate('<' + Format(30 + ExpectedComponentCount) + 'D>', WorkDate())
            else
                ProdOrderComponent."Due Date" := OriginalPurchaseLine[ExpectedComponentCount]."Subc. Last Comp. Due Date";
            if Scenario = Scenario::NonworkingDueDates then
                ProdOrderComponent."Due Date" := CalcDate('<' + Format(40 + ExpectedComponentCount) + 'D>', WorkDate());
            ProdOrderComponent.Modify();
            if Scenario = Scenario::NonworkingDueDates then begin
                BaseCalendarChange.Validate(Date, ProdOrderComponent."Due Date");
                BaseCalendarChange.Insert(true);
            end;
        until ProdOrderComponent.Next() = 0;

        // [WHEN] CalculateSubcontracts is run again and carried out (reschedule path)
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);

        Assert.IsTrue(
            RequisitionLine."Action Message" in
                [RequisitionLine."Action Message"::"Change Qty.",
                 RequisitionLine."Action Message"::"Resched. & Chg. Qty."],
            'Requisition line should have a Change Qty or Reschedule action message.');

        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        if Scenario = Scenario::MixedLegacy then begin
            Assert.AreEqual(1, ComponentSynchronizationNotificationCount, CombinedSynchronizationNotificationErr);
            PurchaseLineComp.Get(OriginalPurchaseLine[1]."Document Type", OriginalPurchaseLine[1]."Document No.", OriginalPurchaseLine[1]."Line No.");
            Assert.AreEqual(0, PurchaseLineComp."Subc. Prod. Comp. Line No.", UnmatchedLegacyComponentQuantityErr);
            Assert.AreEqual(OriginalPurchaseLine[1].Quantity, PurchaseLineComp.Quantity, 'An ambiguous legacy quantity must remain unchanged.');
            Assert.AreEqual(OriginalPurchaseLine[1]."Expected Receipt Date", PurchaseLineComp."Expected Receipt Date", 'An ambiguous legacy date must remain unchanged.');
            ProdOrderComponent.FindLast();
            PurchaseLineComp.Get(OriginalPurchaseLine[2]."Document Type", OriginalPurchaseLine[2]."Document No.", OriginalPurchaseLine[2]."Line No.");
            Assert.AreEqual(ProdOrderComponent."Remaining Quantity", PurchaseLineComp.Quantity, RescheduledComponentPurchaseLineQuantityErr);
            AssertVendorSuppliedComponentPurchaseDates(ProdOrderComponent, PurchaseLineComp, Location, Vendor, BaseCalendar, ExpectedLeadTime);
            exit;
        end;

        if ReverseLegacyLines or (Scenario = Scenario::DuplicateLegacy) then begin
            Assert.AreEqual(1, ComponentSynchronizationNotificationCount, 'Skipped synchronization must produce one aggregate notification.');
            for ComponentIndex := 1 to 2 do begin
                PurchaseLineComp.Get(
                    LegacyPurchaseLine[ComponentIndex]."Document Type",
                    LegacyPurchaseLine[ComponentIndex]."Document No.",
                    LegacyPurchaseLine[ComponentIndex]."Line No.");
                Assert.AreEqual(0, PurchaseLineComp."Subc. Prod. Comp. Line No.", 'Ambiguous legacy component identity must remain unknown.');
                Assert.AreEqual(
                    LegacyPurchaseLine[ComponentIndex]."Subc. Prod. Order Line No.", PurchaseLineComp."Subc. Prod. Order Line No.",
                    'Ambiguous legacy output identity must remain unchanged.');
                Assert.AreEqual(LegacyPurchaseLine[ComponentIndex].Quantity, PurchaseLineComp.Quantity, 'Ambiguous legacy quantity must remain unchanged.');
                Assert.AreEqual(LegacyPurchaseLine[ComponentIndex]."Order Date", PurchaseLineComp."Order Date", 'Ambiguous legacy order date must remain unchanged.');
                Assert.AreEqual(LegacyPurchaseLine[ComponentIndex]."Expected Receipt Date", PurchaseLineComp."Expected Receipt Date", 'Ambiguous legacy due date must remain unchanged.');
                Assert.AreEqual(LegacyPurchaseLine[ComponentIndex]."Planned Receipt Date", PurchaseLineComp."Planned Receipt Date", 'Ambiguous legacy planned date must remain unchanged.');
                Assert.AreEqual(LegacyPurchaseLine[ComponentIndex]."Requested Receipt Date", PurchaseLineComp."Requested Receipt Date", 'Ambiguous legacy requested date must remain unchanged.');
            end;
            exit;
        end;

        if Scenario = Scenario::MissingAndOrphaned then begin
            Assert.AreEqual(1, ComponentSynchronizationNotificationCount, CombinedSynchronizationNotificationErr);
            ExtraPurchaseLine.Get(ExtraPurchaseLine."Document Type", ExtraPurchaseLine."Document No.", ExtraPurchaseLine."Line No.");
            Assert.AreEqual(
                OriginalPurchaseLine[2].Quantity, ExtraPurchaseLine.Quantity, OrphanedPurchaseLineQuantityErr);
            exit;
        end;

        // [THEN] Rescheduling updates each component's own purchase line quantity and dates
        ExpectedComponentCount := 0;
        ProdOrderComponent.Reset();
        ProdOrderComponent.SetRange(Status, "Production Order Status"::Released);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderComponent.SetRange("Item No.", ComponentItem."No.");
#pragma warning disable AA0210
        ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ProdOrderComponent.FindSet();
        repeat
            PurchaseLineComp.Reset();
            SubcontractingMgmtLibrary.FindComponentPurchLine(PurchaseLineComp, PurchaseLine."Document No.", ComponentItem."No.");
            PurchaseLineComp.SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent."Line No.");
            Assert.IsTrue(PurchaseLineComp.FindFirst(), RescheduledComponentPurchaseLineErr);
            Assert.AreEqual(
                ProdOrderComponent."Remaining Quantity",
                PurchaseLineComp.Quantity,
                RescheduledComponentPurchaseLineQuantityErr);
            ExpectedComponentCount += 1;
            if Scenario in [Scenario::ManualDates, Scenario::ArchiveCopy] then begin
                Assert.AreEqual(OriginalPurchaseLine[ExpectedComponentCount]."Order Date", PurchaseLineComp."Order Date", 'Manual order dates must be preserved.');
                Assert.AreEqual(OriginalPurchaseLine[ExpectedComponentCount]."Expected Receipt Date", PurchaseLineComp."Expected Receipt Date", 'Manual expected receipt dates must be preserved.');
                Assert.AreEqual(OriginalPurchaseLine[ExpectedComponentCount]."Planned Receipt Date", PurchaseLineComp."Planned Receipt Date", 'Manual planned receipt dates must be preserved.');
                Assert.AreEqual(OriginalPurchaseLine[ExpectedComponentCount]."Requested Receipt Date", PurchaseLineComp."Requested Receipt Date", 'Manual requested receipt dates must be preserved.');
                Assert.AreEqual(OriginalPurchaseLine[ExpectedComponentCount]."Promised Receipt Date", PurchaseLineComp."Promised Receipt Date", 'Manual promised receipt dates must be preserved.');
                Assert.AreEqual(ProdOrderComponent."Due Date", PurchaseLineComp."Subc. Last Comp. Due Date", 'The source-date baseline must be recorded.');
                if Scenario = Scenario::ArchiveCopy then
                    Assert.AreEqual(
                        PurchaseLineComp."Outstanding Qty. (Base)",
                        SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
                        CopiedComponentFactBoxQuantityErr);
            end else begin
                Assert.AreEqual(
                    ProdOrderComponent."Due Date",
                    PurchaseLineComp."Expected Receipt Date",
                    RescheduledComponentPurchaseLineDateErr);
                if Scenario in [Scenario::LegacyDates, Scenario::NonworkingDueDates] then begin
                    Assert.IsTrue(PurchaseLineComp."Subc. Comp. Date Initialized", 'Synchronization must initialize the component date baseline.');
                    Assert.AreEqual(ProdOrderComponent."Due Date", PurchaseLineComp."Subc. Last Comp. Due Date", ChangedSourceDateBaselineErr);
                    Assert.AreEqual(0D, PurchaseLineComp."Promised Receipt Date", ChangedSourceDatePromiseErr);
                end;
                AssertVendorSuppliedComponentPurchaseDates(ProdOrderComponent, PurchaseLineComp, Location, Vendor, BaseCalendar, ExpectedLeadTime);
            end;
        until ProdOrderComponent.Next() = 0;
        Assert.AreEqual(2, ExpectedComponentCount, ExpectedRescheduledComponentCountErr);

        if Scenario in [Scenario::ManualDates, Scenario::LegacyDates, Scenario::ArchiveCopy] then begin
            // A subsequent source-date change must recalculate the manually adjusted dates.
            ProdOrderLine.Validate(Quantity, NewQty + 1);
            ProdOrderLine.Modify(true);
            ProdOrderComponent.FindSet();
            repeat
                ProdOrderComponent."Due Date" := CalcDate('<90D>', WorkDate());
                ProdOrderComponent.Modify();
            until ProdOrderComponent.Next() = 0;
            SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
            SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);
            ProdOrderComponent.FindSet();
            repeat
                PurchaseLineComp.Reset();
                SubcontractingMgmtLibrary.FindComponentPurchLine(PurchaseLineComp, PurchaseLine."Document No.", ComponentItem."No.");
                PurchaseLineComp.SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent."Line No.");
                PurchaseLineComp.FindFirst();
                Assert.AreEqual(ProdOrderComponent."Due Date", PurchaseLineComp."Subc. Last Comp. Due Date", ChangedSourceDateBaselineErr);
                Assert.AreEqual(0D, PurchaseLineComp."Promised Receipt Date", ChangedSourceDatePromiseErr);
                Assert.AreEqual(ProdOrderComponent."Due Date", PurchaseLineComp."Expected Receipt Date", ChangedSourceExpectedReceiptDateErr);
                AssertVendorSuppliedComponentPurchaseDates(ProdOrderComponent, PurchaseLineComp, Location, Vendor, BaseCalendar, ExpectedLeadTime);
            until ProdOrderComponent.Next() = 0;
        end;
    end;

    local procedure ArchiveAndCopyComponentPurchaseOrder(var PurchaseLine: Record "Purchase Line"; var OriginalPurchaseLine: array[2] of Record "Purchase Line")
    var
        FromPurchaseHeader: Record "Purchase Header";
        ToPurchaseHeader: Record "Purchase Header";
        PurchaseHeaderArchive: Record "Purchase Header Archive";
        PurchaseLineArchive: Record "Purchase Line Archive";
        CopiedPurchaseLine: Record "Purchase Line";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        LibraryPurchase: Codeunit "Library - Purchase";
        ComponentIndex: Integer;
        ArchivedComponentIdentityErr: Label 'Archiving must retain the exact component identity.';
        ArchivedComponentDateBaselineErr: Label 'Archiving must retain the component source-date baseline.';
        ArchivedComponentDateInitializedErr: Label 'Archiving must retain the initialized component date flag.';
        CopiedComponentCountErr: Label 'Copying must retain one purchase line for each exact component.';
        CopiedComponentDateBaselineErr: Label 'Copying must retain the component source-date baseline.';
    begin
        // [SCENARIO 650504] Archiving and copying without recalculation retains exact ownership and the source-date baseline.
        FromPurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        // Copy Document uses the header's expected receipt date, so align it with the manually adjusted component dates.
        FromPurchaseHeader."Expected Receipt Date" := OriginalPurchaseLine[1]."Expected Receipt Date";
        FromPurchaseHeader.Modify();
        ArchiveManagement.StorePurchDocument(FromPurchaseHeader, false);
        PurchaseHeaderArchive.SetRange("Document Type", FromPurchaseHeader."Document Type");
        PurchaseHeaderArchive.SetRange("No.", FromPurchaseHeader."No.");
        PurchaseHeaderArchive.FindLast();
        for ComponentIndex := 1 to 2 do begin
            PurchaseLineArchive.Get(
                OriginalPurchaseLine[ComponentIndex]."Document Type", OriginalPurchaseLine[ComponentIndex]."Document No.",
                PurchaseHeaderArchive."Doc. No. Occurrence", PurchaseHeaderArchive."Version No.",
                OriginalPurchaseLine[ComponentIndex]."Line No.");
            Assert.AreEqual(
                OriginalPurchaseLine[ComponentIndex]."Subc. Prod. Comp. Line No.", PurchaseLineArchive."Subc. Prod. Comp. Line No.",
                ArchivedComponentIdentityErr);
            Assert.AreEqual(
                OriginalPurchaseLine[ComponentIndex]."Subc. Last Comp. Due Date", PurchaseLineArchive."Subc. Last Comp. Due Date",
                ArchivedComponentDateBaselineErr);
            Assert.IsTrue(PurchaseLineArchive."Subc. Comp. Date Initialized", ArchivedComponentDateInitializedErr);
        end;

        // Remove the original supply so rescheduling and FactBox totals exercise only the copied order.
        FromPurchaseHeader.Delete(true);
        LibraryPurchase.CreatePurchHeader(ToPurchaseHeader, ToPurchaseHeader."Document Type"::Order, PurchaseHeaderArchive."Buy-from Vendor No.");
        CopyDocumentMgt.SetProperties(true, false, false, false, true, false, false);
        CopyDocumentMgt.SetArchDocVal(PurchaseHeaderArchive."Doc. No. Occurrence", PurchaseHeaderArchive."Version No.");
        CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Arch. Order", PurchaseHeaderArchive."No.", ToPurchaseHeader);
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, PurchaseLine."No.", PurchaseLine."Prod. Order No.");

        for ComponentIndex := 1 to 2 do begin
            CopiedPurchaseLine.Reset();
            CopiedPurchaseLine.SetRange("Document Type", ToPurchaseHeader."Document Type");
            CopiedPurchaseLine.SetRange("Document No.", ToPurchaseHeader."No.");
            CopiedPurchaseLine.SetRange("Subc. Prod. Order Line No.", OriginalPurchaseLine[ComponentIndex]."Subc. Prod. Order Line No.");
            CopiedPurchaseLine.SetRange("Subc. Prod. Comp. Line No.", OriginalPurchaseLine[ComponentIndex]."Subc. Prod. Comp. Line No.");
            Assert.AreEqual(1, CopiedPurchaseLine.Count(), CopiedComponentCountErr);
            CopiedPurchaseLine.FindFirst();
            Assert.AreEqual(
                OriginalPurchaseLine[ComponentIndex]."Subc. Last Comp. Due Date", CopiedPurchaseLine."Subc. Last Comp. Due Date",
                CopiedComponentDateBaselineErr);
            Assert.IsTrue(CopiedPurchaseLine."Subc. Comp. Date Initialized", 'Copying must retain the initialized component date flag.');
            Assert.AreEqual(OriginalPurchaseLine[ComponentIndex]."Order Date", CopiedPurchaseLine."Order Date", 'Copying must retain the manual order date.');
            Assert.AreEqual(OriginalPurchaseLine[ComponentIndex]."Expected Receipt Date", CopiedPurchaseLine."Expected Receipt Date", 'Copying must retain the manual expected receipt date when it matches the header.');
            Assert.AreEqual(OriginalPurchaseLine[ComponentIndex]."Planned Receipt Date", CopiedPurchaseLine."Planned Receipt Date", 'Copying must retain the manual planned receipt date.');
            Assert.AreEqual(OriginalPurchaseLine[ComponentIndex]."Requested Receipt Date", CopiedPurchaseLine."Requested Receipt Date", 'Copying must retain the manual requested receipt date.');
            Assert.AreEqual(OriginalPurchaseLine[ComponentIndex]."Promised Receipt Date", CopiedPurchaseLine."Promised Receipt Date", 'Copying must retain the manual promised receipt date.');
            // Standard Copy Document takes the expected receipt date from the target header.
            Assert.AreEqual(ToPurchaseHeader."Expected Receipt Date", CopiedPurchaseLine."Expected Receipt Date", 'Copying must retain standard header date behavior.');
            OriginalPurchaseLine[ComponentIndex] := CopiedPurchaseLine;
        end;
    end;

    [Test]
    [HandlerFunctions('ComponentPurchaseLinesPageHandler')]
    procedure VendorSuppliedCompQtyUpdatedOnFamilyPurchOrderReschedule()
    var
        Family: Record Family;
        FamilyLine: Record "Family Line";
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        PurchaseLineComp: Record "Purchase Line";
        ExactPurchaseLineComp: Record "Purchase Line";
        ExtraLegacyPurchaseLine: Record "Purchase Line";
        MatchedPurchaseLine: Record "Purchase Line";
        ExistingPurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
        SubcCompFactboxMgmt: Codeunit "Subc. Comp. Factbox Mgmt.";
        SubcReqWkshMakeOrd: Codeunit "Subc. Req. Wksh. Make Ord.";
        InitialQuantity: Decimal;
        NewComponentQuantity: Decimal;
        NewComponentDueDate: Date;
        FamilyRoutingReferenceErr: Label 'The Family routing reference should be zero.';
        FamilyProdOrderLineReferenceErr: Label 'The Family production-order line number must differ from the routing reference.';
        InitialComponentPurchaseLineErr: Label 'The component purchase line should store the actual production-order line number.';
        FamilyRescheduleActionErr: Label 'The Family requisition line should request a component quantity or date reschedule.';
        MigratedComponentPurchaseLineErr: Label 'Rescheduling should migrate the legacy routing reference and component identity.';
        FamilyComponentQuantityErr: Label 'The Family component purchase quantity should be updated.';
        FamilyComponentDateErr: Label 'The Family component purchase date should be updated.';
        LegacyFamilyComponentOutstandingQuantityErr: Label 'An unambiguous legacy Family component purchase line should remain visible in the outstanding quantity.';
        MixedFamilyComponentOutstandingQuantityErr: Label 'An unambiguous legacy Family component purchase line should be included together with exact-identity lines.';
        ExactOwnedComponentLegacyMigrationErr: Label 'Read-only legacy visibility must not permit migration to an exact-owned component.';
        DuplicateLegacyExactQuantityErr: Label 'All legacy lines with one possible source component must remain visible alongside exact quantities.';
        LegacyReceivedQuantityErr: Label 'Received quantities must include all unambiguously owned legacy and exact lines.';
    begin
        // [SCENARIO] A vendor-supplied component is rescheduled for a Family output whose production line number differs from the shared routing reference.
        Initialize();
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        LibraryManufacturing.CreateFamily(Family);
        LibraryManufacturing.CreateFamilyLine(FamilyLine, Family."No.", Item."No.", 1);
        Family.Validate("Routing No.", Item."Routing No.");
        Family.Modify(true);

        InitialQuantity := LibraryRandom.RandIntInRange(5, 10);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Family, Family."No.", InitialQuantity);

        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.SetRange("Item No.", Item."No.");
        ProdOrderLine.FindFirst();
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.AreEqual(0, ProdOrderRoutingLine."Routing Reference No.", FamilyRoutingReferenceErr);
        Assert.IsTrue(
            ProdOrderLine."Line No." <> ProdOrderRoutingLine."Routing Reference No.",
            FamilyProdOrderLineReferenceErr);

        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        ProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", ProdOrderLine."Line No.");
#pragma warning disable AA0210
        ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ProdOrderComponent.FindFirst();
        SubcontractingMgmtLibrary.FindComponentPurchLine(
            PurchaseLineComp, PurchaseLine."Document No.", ProdOrderComponent."Item No.");
        PurchaseLineComp.SetRange("Subc. Prod. Order Line No.", ProdOrderLine."Line No.");
        PurchaseLineComp.SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent."Line No.");
        Assert.IsTrue(PurchaseLineComp.FindFirst(), InitialComponentPurchaseLineErr);

        // Simulate a component purchase line created before the line-number field was corrected.
        PurchaseLineComp."Subc. Prod. Order Line No." := ProdOrderRoutingLine."Routing Reference No.";
        PurchaseLineComp."Subc. Prod. Comp. Line No." := 0;
        PurchaseLineComp.Modify();
        Assert.AreEqual(
            PurchaseLineComp."Outstanding Qty. (Base)",
            SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
            LegacyFamilyComponentOutstandingQuantityErr);

        // Read-only totals retain an unambiguous legacy line alongside exact ownership of the same component.
        ExactPurchaseLineComp := PurchaseLineComp;
        ExistingPurchaseLine.SetRange("Document Type", PurchaseLineComp."Document Type");
        ExistingPurchaseLine.SetRange("Document No.", PurchaseLineComp."Document No.");
        ExistingPurchaseLine.FindLast();
        ExactPurchaseLineComp."Line No." := ExistingPurchaseLine."Line No." + 10000;
        ExactPurchaseLineComp."Subc. Prod. Order Line No." := ProdOrderLine."Line No.";
        ExactPurchaseLineComp."Subc. Prod. Comp. Line No." := ProdOrderComponent."Line No.";
        ExactPurchaseLineComp.Insert();
        Assert.AreEqual(
            PurchaseLineComp."Outstanding Qty. (Base)" + ExactPurchaseLineComp."Outstanding Qty. (Base)",
            SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
            MixedFamilyComponentOutstandingQuantityErr);
        Assert.IsFalse(
            SubcReqWkshMakeOrd.FindUniqueLegacyComponentPurchaseLine(
                MatchedPurchaseLine, ProdOrderComponent, ProdOrderRoutingLine, PurchaseLineComp."Document No."),
            ExactOwnedComponentLegacyMigrationErr);

        // Multiple legacy lines have known ownership when there is only one source component.
        ExtraLegacyPurchaseLine := PurchaseLineComp;
        ExtraLegacyPurchaseLine."Line No." := ExactPurchaseLineComp."Line No." + 10000;
        ExtraLegacyPurchaseLine.Insert();
        Assert.AreEqual(
            PurchaseLineComp."Outstanding Qty. (Base)" + ExactPurchaseLineComp."Outstanding Qty. (Base)" + ExtraLegacyPurchaseLine."Outstanding Qty. (Base)",
            SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
            DuplicateLegacyExactQuantityErr);
        PurchaseLineComp."Qty. Received (Base)" := 1;
        PurchaseLineComp.Modify();
        ExactPurchaseLineComp."Qty. Received (Base)" := 2;
        ExactPurchaseLineComp.Modify();
        ExtraLegacyPurchaseLine."Qty. Received (Base)" := 3;
        ExtraLegacyPurchaseLine.Modify();
        Assert.AreEqual(
            6, SubcCompFactboxMgmt.GetPurchOrderQtyReceivedBaseFromProdOrderComp(ProdOrderComponent), LegacyReceivedQuantityErr);
        ExpectedPurchaseLines[1] := PurchaseLineComp;
        ExpectedPurchaseLines[2] := ExactPurchaseLineComp;
        ExpectedPurchaseLines[3] := ExtraLegacyPurchaseLine;
        ExpectedPurchaseLineCount := 3;
        SubcCompFactboxMgmt.ShowPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent);
        SubcCompFactboxMgmt.ShowPurchOrderQtyReceivedBaseFromProdOrderComp(ProdOrderComponent);
        Assert.AreEqual(2, PurchaseLineDrilldownCount, 'Both drilldowns must show the selected purchase lines.');
        ExactPurchaseLineComp.Delete();
        Assert.AreEqual(
            PurchaseLineComp."Outstanding Qty. (Base)" + ExtraLegacyPurchaseLine."Outstanding Qty. (Base)",
            SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent),
            DuplicateLegacyExactQuantityErr);
        Assert.AreEqual(
            4, SubcCompFactboxMgmt.GetPurchOrderQtyReceivedBaseFromProdOrderComp(ProdOrderComponent), LegacyReceivedQuantityErr);
        Assert.IsFalse(
            SubcReqWkshMakeOrd.FindUniqueLegacyComponentPurchaseLine(
                MatchedPurchaseLine, ProdOrderComponent, ProdOrderRoutingLine, PurchaseLineComp."Document No."),
            'Read-only visibility of multiple legacy lines must not permit migration.');
        ExpectedPurchaseLines[2] := ExtraLegacyPurchaseLine;
        ExpectedPurchaseLineCount := 2;
        SubcCompFactboxMgmt.ShowPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent);
        SubcCompFactboxMgmt.ShowPurchOrderQtyReceivedBaseFromProdOrderComp(ProdOrderComponent);
        Assert.AreEqual(4, PurchaseLineDrilldownCount, 'Both drilldowns must include multiple legacy lines without an exact line.');
        ExtraLegacyPurchaseLine.Delete();
        PurchaseLineComp."Qty. Received (Base)" := 0;
        PurchaseLineComp.Modify();

        ProdOrderLine.Validate(Quantity, InitialQuantity + 1);
        ProdOrderLine.Modify(true);
        ProdOrderComponent.FindFirst();
        NewComponentQuantity := ProdOrderComponent."Remaining Quantity" + 1;
        NewComponentDueDate := CalcDate('<30D>', WorkDate());
        ProdOrderComponent."Remaining Quantity" := NewComponentQuantity;
        ProdOrderComponent."Due Date" := NewComponentDueDate;
        ProdOrderComponent.Modify();

        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        Assert.IsTrue(
            RequisitionLine."Action Message" in
                [RequisitionLine."Action Message"::"Change Qty.",
                 RequisitionLine."Action Message"::"Resched. & Chg. Qty."],
            FamilyRescheduleActionErr);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        PurchaseLineComp.Reset();
        SubcontractingMgmtLibrary.FindComponentPurchLine(
            PurchaseLineComp, PurchaseLine."Document No.", ProdOrderComponent."Item No.");
        PurchaseLineComp.SetRange("Subc. Prod. Order Line No.", ProdOrderLine."Line No.");
        PurchaseLineComp.SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent."Line No.");
        Assert.IsTrue(PurchaseLineComp.FindFirst(), MigratedComponentPurchaseLineErr);
        Assert.AreEqual(NewComponentQuantity, PurchaseLineComp.Quantity, FamilyComponentQuantityErr);
        Assert.AreEqual(NewComponentDueDate, PurchaseLineComp."Expected Receipt Date", FamilyComponentDateErr);
    end;

    [Test]
    [HandlerFunctions('ComponentSynchronizationNotificationHandler')]
    procedure AmbiguousLegacyFamilyComponentLineIsNotMigratedToAnotherOutput()
    begin
        VerifyAmbiguousLegacyFamilyComponentOwnership(false);
    end;

    [Test]
    [HandlerFunctions('ComponentSynchronizationNotificationHandler')]
    procedure ExactOwnedFamilyOutputDoesNotDisambiguateLegacyComponent()
    begin
        VerifyAmbiguousLegacyFamilyComponentOwnership(true);
    end;

    local procedure VerifyAmbiguousLegacyFamilyComponentOwnership(KeepExactOwner: Boolean)
    var
        Family: Record Family;
        FamilyLine: array[2] of Record "Family Line";
        Item: Record Item;
        SecondOutputItem: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: array[2] of Record "Prod. Order Component";
        MovedProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: array[2] of Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        PurchaseLineComp: array[2] of Record "Purchase Line";
        ExistingPurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
        SubcCompFactboxMgmt: Codeunit "Subc. Comp. Factbox Mgmt.";
        InitialQuantity: Decimal;
        NewComponentQuantity: Decimal;
        NewComponentDueDate: Date;
        OutputIndex: Integer;
        OriginalPurchaseQuantity: array[2] of Decimal;
        OriginalPurchaseDueDate: array[2] of Date;
        AmbiguousFamilyPurchaseOrderErr: Label 'Both Family outputs must share one subcontracting purchase order for this regression.';
        FamilyOutputPurchaseLineErr: Label 'Each Family output must have its own vendor-supplied component purchase line.';
        FamilyOutputSharedComponentErr: Label 'Both Family outputs must share the same vendor-supplied component.';
        AmbiguousLegacyPurchaseLineQuantityErr: Label 'Rescheduling one Family output must not overwrite an ambiguous legacy component purchase line.';
        AmbiguousLegacyPurchaseLineDateErr: Label 'Rescheduling one Family output must not overwrite the date on an ambiguous legacy component purchase line.';
        AmbiguousLegacyPurchaseLineIdentityErr: Label 'An ambiguous legacy component purchase line must not be relinked to another Family output.';
        FamilyOutputRescheduleActionErr: Label 'The second Family output should have a quantity or date reschedule action.';
        FamilyComponentOutstandingQuantityErr: Label 'The Family component outstanding quantity should use the actual production-line identity.';
    begin
        // [SCENARIO] Rescheduling one Family output does not migrate a legacy component purchase line shared by multiple outputs.
        Initialize();
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);

        LibraryInventory.CreateItem(SecondOutputItem);
        SecondOutputItem.Validate("Production BOM No.", Item."Production BOM No.");
        SecondOutputItem.Modify(true);

        LibraryManufacturing.CreateFamily(Family);
        LibraryManufacturing.CreateFamilyLine(FamilyLine[1], Family."No.", Item."No.", 1);
        LibraryManufacturing.CreateFamilyLine(FamilyLine[2], Family."No.", SecondOutputItem."No.", 1);
        Family.Validate("Routing No.", Item."Routing No.");
        Family.Modify(true);

        InitialQuantity := LibraryRandom.RandIntInRange(5, 10);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Family, Family."No.", InitialQuantity);

        for OutputIndex := 1 to 2 do begin
            ProdOrderLine[OutputIndex].SetRange(Status, ProductionOrder.Status);
            ProdOrderLine[OutputIndex].SetRange("Prod. Order No.", ProductionOrder."No.");
            if OutputIndex = 1 then
                ProdOrderLine[OutputIndex].SetRange("Item No.", Item."No.")
            else
                ProdOrderLine[OutputIndex].SetRange("Item No.", SecondOutputItem."No.");
            Assert.IsTrue(ProdOrderLine[OutputIndex].FindFirst(), FamilyOutputPurchaseLineErr);

            ProdOrderComponent[OutputIndex].SetRange(Status, ProductionOrder.Status);
            ProdOrderComponent[OutputIndex].SetRange("Prod. Order No.", ProductionOrder."No.");
            ProdOrderComponent[OutputIndex].SetRange("Prod. Order Line No.", ProdOrderLine[OutputIndex]."Line No.");
#pragma warning disable AA0210
            ProdOrderComponent[OutputIndex].SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
            Assert.IsTrue(ProdOrderComponent[OutputIndex].FindFirst(), FamilyOutputPurchaseLineErr);
        end;
        Assert.AreEqual(
            ProdOrderComponent[1]."Item No.",
            ProdOrderComponent[2]."Item No.",
            FamilyOutputSharedComponentErr);

        // Give the second output a different component line number than the first one.
        MovedProdOrderComponent := ProdOrderComponent[2];
        MovedProdOrderComponent."Line No." := ProdOrderComponent[1]."Line No." + 10000;
        MovedProdOrderComponent.Insert();
        ProdOrderComponent[2].Delete();
        ProdOrderComponent[2].SetRange("Line No.", MovedProdOrderComponent."Line No.");
        Assert.IsTrue(ProdOrderComponent[2].FindFirst(), FamilyOutputPurchaseLineErr);

        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter[2]."No.");
        ProdOrderRoutingLine.FindFirst();

        for OutputIndex := 1 to 2 do begin
            PurchaseLineComp[OutputIndex].SetRange("Document Type", PurchaseLineComp[OutputIndex]."Document Type"::Order);
            PurchaseLineComp[OutputIndex].SetRange("Subc. Prod. Order No.", ProductionOrder."No.");
            PurchaseLineComp[OutputIndex].SetRange("Subc. Prod. Order Line No.", ProdOrderLine[OutputIndex]."Line No.");
            PurchaseLineComp[OutputIndex].SetRange("Subc. Operation No.", ProdOrderRoutingLine."Operation No.");
            PurchaseLineComp[OutputIndex].SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent[OutputIndex]."Line No.");
            PurchaseLineComp[OutputIndex].SetRange("No.", ProdOrderComponent[OutputIndex]."Item No.");
            Assert.IsTrue(PurchaseLineComp[OutputIndex].FindFirst(), FamilyOutputPurchaseLineErr);
            OriginalPurchaseQuantity[OutputIndex] := PurchaseLineComp[OutputIndex].Quantity;
            OriginalPurchaseDueDate[OutputIndex] := PurchaseLineComp[OutputIndex]."Expected Receipt Date";
            Assert.AreEqual(
                PurchaseLineComp[OutputIndex]."Outstanding Qty. (Base)",
                SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent[OutputIndex]),
                FamilyComponentOutstandingQuantityErr);
        end;
        Assert.AreEqual(
            PurchaseLineComp[1]."Document No.",
            PurchaseLineComp[2]."Document No.",
            AmbiguousFamilyPurchaseOrderErr);

        if KeepExactOwner then begin
            PurchaseLineComp[2].Delete();
            ExistingPurchaseLine.SetRange("Document Type", PurchaseLineComp[1]."Document Type");
            ExistingPurchaseLine.SetRange("Document No.", PurchaseLineComp[1]."Document No.");
            ExistingPurchaseLine.FindLast();
            PurchaseLineComp[2].Reset();
            PurchaseLineComp[2] := PurchaseLineComp[1];
            PurchaseLineComp[2]."Line No." := ExistingPurchaseLine."Line No." + 10000;
            PurchaseLineComp[2].Insert();
            OriginalPurchaseQuantity[2] := PurchaseLineComp[2].Quantity;
            OriginalPurchaseDueDate[2] := PurchaseLineComp[2]."Expected Receipt Date";
        end;

        // An exact line on the first output does not prove that an additional legacy line belongs to the second output.
        for OutputIndex := 1 to 2 do
            if not KeepExactOwner or (OutputIndex = 2) then begin
                PurchaseLineComp[OutputIndex]."Subc. Prod. Order Line No." := ProdOrderRoutingLine."Routing Reference No.";
                PurchaseLineComp[OutputIndex]."Subc. Prod. Comp. Line No." := 0;
                PurchaseLineComp[OutputIndex].Modify();
            end;
        Assert.AreEqual(
            0, SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent[2]),
            AmbiguousLegacyPurchaseLineIdentityErr);
        if KeepExactOwner then
            Assert.AreEqual(
                PurchaseLineComp[1]."Outstanding Qty. (Base)",
                SubcCompFactboxMgmt.GetPurchOrderOutstandingQtyBaseFromProdOrderComp(ProdOrderComponent[1]),
                FamilyComponentOutstandingQuantityErr);

        // Reschedule the second output first, where a routing-reference match cannot identify its purchase line.
        ExpectedMissingComponentCount := 1;
        ProdOrderLine[2].Validate(Quantity, InitialQuantity + 1);
        ProdOrderLine[2].Modify(true);
        ProdOrderComponent[2].FindFirst();
        NewComponentQuantity := ProdOrderComponent[2]."Remaining Quantity" + 3;
        NewComponentDueDate := CalcDate('<30D>', WorkDate());
        ProdOrderComponent[2]."Remaining Quantity" := NewComponentQuantity;
        ProdOrderComponent[2]."Due Date" := NewComponentDueDate;
        ProdOrderComponent[2].Modify();

        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        RequisitionLine.SetRange("Prod. Order Line No.", ProdOrderLine[2]."Line No.");
        Assert.IsTrue(RequisitionLine.FindFirst(), FamilyOutputPurchaseLineErr);
        Assert.IsTrue(
            RequisitionLine."Action Message" in
                [RequisitionLine."Action Message"::"Change Qty.",
                 RequisitionLine."Action Message"::"Resched. & Chg. Qty."],
            FamilyOutputRescheduleActionErr);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        for OutputIndex := 1 to 2 do begin
            PurchaseLineComp[OutputIndex].Get(
                PurchaseLineComp[OutputIndex]."Document Type",
                PurchaseLineComp[OutputIndex]."Document No.",
                PurchaseLineComp[OutputIndex]."Line No.");
            Assert.AreEqual(
                OriginalPurchaseQuantity[OutputIndex],
                PurchaseLineComp[OutputIndex].Quantity,
                AmbiguousLegacyPurchaseLineQuantityErr);
            Assert.AreEqual(
                OriginalPurchaseDueDate[OutputIndex],
                PurchaseLineComp[OutputIndex]."Expected Receipt Date",
                AmbiguousLegacyPurchaseLineDateErr);
            if KeepExactOwner and (OutputIndex = 1) then begin
                Assert.AreEqual(ProdOrderLine[1]."Line No.", PurchaseLineComp[1]."Subc. Prod. Order Line No.", FamilyComponentOutstandingQuantityErr);
                Assert.AreEqual(ProdOrderComponent[1]."Line No.", PurchaseLineComp[1]."Subc. Prod. Comp. Line No.", FamilyComponentOutstandingQuantityErr);
            end else begin
                Assert.AreEqual(
                    ProdOrderRoutingLine."Routing Reference No.",
                    PurchaseLineComp[OutputIndex]."Subc. Prod. Order Line No.",
                    AmbiguousLegacyPurchaseLineIdentityErr);
                Assert.AreEqual(0, PurchaseLineComp[OutputIndex]."Subc. Prod. Comp. Line No.", AmbiguousLegacyPurchaseLineIdentityErr);
            end;
        end;
    end;

    [Test]
    procedure VendorSuppliedCompPurchUoMKeptOnReschedule()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662060] Rescheduling keeps an unchanged component requirement in the purchase line's own unit of measure.
        VerifyComponentPurchaseUnitOfMeasureOnReschedule(8, 8, 4, 0, 2);
    end;

    [Test]
    procedure VendorSuppliedCompPurchUoMQtyConvertedOnReschedule()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662060] Rescheduling converts a changed component requirement into the purchase line's own unit of measure.
        VerifyComponentPurchaseUnitOfMeasureOnReschedule(8, 12, 4, 0, 3);
    end;

    [Test]
    procedure VendorSuppliedCompPurchUoMRoundedUpOnReschedule()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662060] Rescheduling rounds a converted component requirement up to the purchase unit's rounding precision.
        VerifyComponentPurchaseUnitOfMeasureOnReschedule(8, 9, 4, 1, 3);
    end;

    [Test]
    procedure VendorSuppliedCompPurchUoMFractionRoundedUpOnReschedule()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662060] Rescheduling rounds up a converted requirement whose fraction is below the default quantity precision.
        VerifyComponentPurchaseUnitOfMeasureOnReschedule(8, 4.00001, 4, 1, 2);
    end;

    [Test]
    procedure VendorSuppliedCompPurchUoMLargeFactorNotZeroOnReschedule()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662060] Rescheduling does not round a positive requirement to zero in a purchase unit with a large conversion factor.
        VerifyComponentPurchaseUnitOfMeasureOnReschedule(1000000, 1, 1000000, 0, 0.00001);
    end;

    local procedure VerifyComponentPurchaseUnitOfMeasureOnReschedule(InitialComponentQty: Decimal; RescheduledComponentQty: Decimal; QtyPerPurchaseUnit: Decimal; PurchaseUnitRoundingPrecision: Decimal; ExpectedPurchaseQty: Decimal)
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        MachineCenter: array[2] of Record "Machine Center";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        PurchaseLineComp: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        WorkCenter: array[2] of Record "Work Center";
        ProdOrderQty: Decimal;
        ComponentBaseUnitErr: Label 'The component must use its base unit of measure.';
        InitialComponentPurchaseQtyErr: Label 'The component purchase line must be created with the component quantity.';
        RescheduleActionErr: Label 'The requisition line should request a quantity change.';
        PurchaseUnitOfMeasureErr: Label 'Rescheduling must keep the purchase unit of measure of the component purchase line.';
        PurchaseQuantityErr: Label 'The component purchase quantity must represent the production requirement in the purchase unit of measure.';
        PurchaseQuantityBaseErr: Label 'The component purchase base quantity must match the converted purchase quantity.';
        PurchaseQuantityCoverageErr: Label 'The component purchase base quantity must cover the production requirement.';
    begin
        Initialize();

        // [GIVEN] A released production order with a vendor-supplied component in its base unit of measure
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLinkByBOMNo(Item, WorkCenter[2]."No.");
        SubcontractingMgmtLibrary.UpdateProdBomWithComponentSupplyMethod(Item, "Component Supply Method"::"Vendor-Supplied");
        SubcontractingMgmtLibrary.UpdateVendorWithSubcontractingLocationCode(WorkCenter[2]);
        ProdOrderQty := LibraryRandom.RandIntInRange(5, 10);
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", ProdOrderQty);

        // [GIVEN] The component requires InitialComponentQty base units
        ProdOrderComponent.SetRange(Status, ProductionOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
#pragma warning restore AA0210
        ProdOrderComponent.FindFirst();
        Assert.AreEqual(1, ProdOrderComponent."Qty. per Unit of Measure", ComponentBaseUnitErr);
        ProdOrderComponent."Remaining Quantity" := InitialComponentQty;
        ProdOrderComponent."Remaining Qty. (Base)" := InitialComponentQty;
        ProdOrderComponent.Modify();

        // [GIVEN] The component item has a purchase unit of measure of QtyPerPurchaseUnit base units
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, ProdOrderComponent."Item No.", QtyPerPurchaseUnit);
        ItemUnitOfMeasure.Validate("Qty. Rounding Precision", PurchaseUnitRoundingPrecision);
        ItemUnitOfMeasure.Modify(true);

        // [GIVEN] A subcontracting purchase order created from the subcontracting worksheet
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [GIVEN] The component purchase line is changed to the purchase unit with the same base quantity
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        SubcontractingMgmtLibrary.FindComponentPurchLine(PurchaseLineComp, PurchaseLine."Document No.", ProdOrderComponent."Item No.");
#pragma warning disable AA0210
        PurchaseLineComp.SetRange("Subc. Prod. Comp. Line No.", ProdOrderComponent."Line No.");
#pragma warning restore AA0210
        PurchaseLineComp.FindFirst();
        Assert.AreEqual(InitialComponentQty, PurchaseLineComp.Quantity, InitialComponentPurchaseQtyErr);
        PurchaseLineComp.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        PurchaseLineComp.Validate(Quantity, InitialComponentQty / QtyPerPurchaseUnit);
        PurchaseLineComp.Modify(true);

        // [GIVEN] The production order quantity is increased and the component requires RescheduledComponentQty base units
        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();
        ProdOrderLine.Validate(Quantity, ProdOrderQty + 1);
        ProdOrderLine.Modify(true);
        ProdOrderComponent.Find();
        ProdOrderComponent."Remaining Quantity" := RescheduledComponentQty;
        ProdOrderComponent."Remaining Qty. (Base)" := RescheduledComponentQty;
        ProdOrderComponent.Modify();

        // [WHEN] Calculate Subcontracts and carry out the quantity change
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        Assert.IsTrue(
            RequisitionLine."Action Message" in
                [RequisitionLine."Action Message"::"Change Qty.",
                 RequisitionLine."Action Message"::"Resched. & Chg. Qty."],
            RescheduleActionErr);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The component purchase line keeps its purchase unit and its base quantity covers the requirement
        PurchaseLineComp.Get(PurchaseLineComp."Document Type", PurchaseLineComp."Document No.", PurchaseLineComp."Line No.");
        Assert.AreEqual(ItemUnitOfMeasure.Code, PurchaseLineComp."Unit of Measure Code", PurchaseUnitOfMeasureErr);
        Assert.AreEqual(ExpectedPurchaseQty, PurchaseLineComp.Quantity, PurchaseQuantityErr);
        Assert.AreEqual(ExpectedPurchaseQty * QtyPerPurchaseUnit, PurchaseLineComp."Quantity (Base)", PurchaseQuantityBaseErr);
        Assert.IsTrue(PurchaseLineComp."Quantity (Base)" >= RescheduledComponentQty, PurchaseQuantityCoverageErr);
    end;

    local procedure AssertVendorSuppliedComponentPurchaseDates(ProdOrderComponent: Record "Prod. Order Component"; PurchaseLine: Record "Purchase Line"; Location: Record Location; Vendor: Record Vendor; BaseCalendar: Record "Base Calendar"; ExpectedLeadTime: Text[30])
    var
        CustomizedCalendarChange: array[2] of Record "Customized Calendar Change";
        CalendarManagement: Codeunit "Calendar Management";
        ExpectedDateFormula: DateFormula;
        ExpectedPlannedReceiptDate: Date;
        ExpectedOrderDate: Date;
        SafetyLeadTimeAssertMsg: Label 'The component purchase line must use the explicit safety lead time.';
        InboundHandlingTimeAssertMsg: Label 'The component purchase line must use the location inbound handling time.';
        LeadTimeAssertMsg: Label 'Purchase lead time must follow Item Vendor, SKU, Item, then Vendor precedence.';
        PlannedReceiptDateAssertMsg: Label 'Planned receipt date must include exactly three days safety lead time and two days inbound handling time with the location calendar.';
        OrderDateAssertMsg: Label 'Order date must use the expected purchase lead time and respect the vendor and location calendars.';
    begin
        Evaluate(ExpectedDateFormula, '<3D>');
        Assert.AreEqual(ExpectedDateFormula, PurchaseLine."Safety Lead Time", SafetyLeadTimeAssertMsg);
        Evaluate(ExpectedDateFormula, '<2D>');
        Assert.AreEqual(ExpectedDateFormula, PurchaseLine."Inbound Whse. Handling Time", InboundHandlingTimeAssertMsg);
        Evaluate(ExpectedDateFormula, ExpectedLeadTime);
        Assert.AreEqual(ExpectedDateFormula, PurchaseLine."Lead Time Calculation", LeadTimeAssertMsg);
        CustomizedCalendarChange[1].SetSource(
            CustomizedCalendarChange[1]."Source Type"::Location, Location.Code, '', BaseCalendar.Code);
        ExpectedPlannedReceiptDate :=
            CalendarManagement.CalcDateBOC2('<5D>', ProdOrderComponent."Due Date", CustomizedCalendarChange, false);
        CustomizedCalendarChange[1].SetSource(
            CustomizedCalendarChange[1]."Source Type"::Vendor, Vendor."No.", '', BaseCalendar.Code);
        CustomizedCalendarChange[2].SetSource(
            CustomizedCalendarChange[2]."Source Type"::Location, Location.Code, '', BaseCalendar.Code);

        Assert.AreEqual(
            ExpectedPlannedReceiptDate, PurchaseLine."Planned Receipt Date",
            PlannedReceiptDateAssertMsg);
        ExpectedOrderDate :=
            CalendarManagement.CalcDateBOC2(ExpectedLeadTime, ExpectedPlannedReceiptDate, CustomizedCalendarChange, true);
        Assert.AreEqual(
            ExpectedOrderDate,
            PurchaseLine."Order Date",
            OrderDateAssertMsg);
    end;

    local procedure Initialize()
    begin
        ExpectedMissingComponentCount := 0;
        ExpectedOrphanedLineCount := 0;
        ComponentSynchronizationNotificationCount := 0;
        Clear(SentSynchronizationNotificationIds);
        Clear(SentSynchronizationDocumentNos);
        Clear(ExpectedPurchaseLines);
        ExpectedPurchaseLineCount := 0;
        PurchaseLineDrilldownCount := 0;
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. Planning Test");
        LibrarySetupStorage.Restore();

        SubcontractingMgmtLibrary.Initialize();
        SubcontractingMgmtLibrary.UpdateSubMgmtSetup_ComponentAtLocation("Components at Location"::Purchase);
        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();

        LibraryMfgManagement.Initialize();

        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. Planning Test");

        SubSetupLibrary.InitSetupFields();
        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Planning Test");
    end;

    local procedure CreateCertifiedRoutingVersionWithTransferWIPItem(RoutingNo: Code[20]; WorkCenterNo: Code[20]; var RoutingLine: Record "Routing Line")
    var
        RoutingVersion: Record "Routing Version";
        SourceRoutingLine: Record "Routing Line";
        VersionRoutingLine: Record "Routing Line";
        VersionCode: Code[20];
    begin
        VersionCode := 'V1';
        LibraryManufacturing.CreateRoutingVersion(RoutingVersion, RoutingNo, VersionCode);

        SourceRoutingLine.SetRange("Routing No.", RoutingNo);
        SourceRoutingLine.SetRange("Version Code", '');
        SourceRoutingLine.FindSet();
        repeat
            VersionRoutingLine.Init();
            VersionRoutingLine.TransferFields(SourceRoutingLine, true);
            VersionRoutingLine."Version Code" := RoutingVersion."Version Code";
            VersionRoutingLine.Insert(true);
        until SourceRoutingLine.Next() = 0;

        SetTransferWIPItemOnRoutingLine(RoutingNo, RoutingVersion."Version Code", WorkCenterNo, RoutingLine);
        RoutingVersion.Validate("Starting Date", WorkDate());
        RoutingVersion.Validate(Status, RoutingVersion.Status::Certified);
        RoutingVersion.Modify(true);
    end;

    local procedure SetTransferWIPItemOnBaseRoutingLine(RoutingNo: Code[20]; WorkCenterNo: Code[20]; var RoutingLine: Record "Routing Line")
    var
        RoutingHeader: Record "Routing Header";
    begin
        RoutingHeader.Get(RoutingNo);
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);

        SetTransferWIPItemOnRoutingLine(RoutingNo, '', WorkCenterNo, RoutingLine);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure SetTransferWIPItemOnRoutingLine(RoutingNo: Code[20]; VersionCode: Code[20]; WorkCenterNo: Code[20]; var RoutingLine: Record "Routing Line")
    begin
        RoutingLine.SetRange("Routing No.", RoutingNo);
        RoutingLine.SetRange("Version Code", VersionCode);
        RoutingLine.SetRange(Type, RoutingLine.Type::"Work Center");
        RoutingLine.SetRange("No.", WorkCenterNo);
        RoutingLine.FindFirst();
        RoutingLine.Validate("Transfer WIP Item", true);
        RoutingLine.Validate("Transfer Description", 'WIP transfer description');
        RoutingLine.Validate("Transfer Description 2", 'WIP transfer description 2');
        RoutingLine.Modify(true);
    end;

    local procedure CreateAndRefreshPlanningLine(Item: Record Item; var Location: Record Location; var RequisitionWkshName: Record "Requisition Wksh. Name"; var RequisitionLine: Record "Requisition Line")
    var
        ReqWkshTemplateName: Code[10];
        Direction: Option Forward,Backward;
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        ReqWkshTemplateName := LibraryPlanning.SelectRequisitionTemplateName();
        LibraryPlanning.CreateRequisitionWkshName(RequisitionWkshName, ReqWkshTemplateName);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, ReqWkshTemplateName, RequisitionWkshName.Name);
        RequisitionLine.Validate(Type, RequisitionLine.Type::Item);
        RequisitionLine.Validate("No.", Item."No.");
        RequisitionLine.Validate(Quantity, LibraryRandom.RandInt(10) + 5);
        RequisitionLine.Validate("Location Code", Location.Code);
        RequisitionLine.Validate("Ending Date", WorkDate());
        RequisitionLine.Modify(true);

        LibraryPlanning.RefreshPlanningLine(RequisitionLine, Direction::Backward, true, true);
        RequisitionLine.Find();
    end;

    local procedure FindPlanningRoutingLine(var PlanningRoutingLine: Record "Planning Routing Line"; RequisitionLine: Record "Requisition Line"; WorkCenterNo: Code[20])
    begin
        PlanningRoutingLine.SetRange("Worksheet Template Name", RequisitionLine."Worksheet Template Name");
        PlanningRoutingLine.SetRange("Worksheet Batch Name", RequisitionLine."Journal Batch Name");
        PlanningRoutingLine.SetRange("Worksheet Line No.", RequisitionLine."Line No.");
        PlanningRoutingLine.SetRange(Type, PlanningRoutingLine.Type::"Work Center");
        PlanningRoutingLine.SetRange("No.", WorkCenterNo);
        PlanningRoutingLine.FindFirst();
    end;

    local procedure CarryOutPlanningLine(var RequisitionLine: Record "Requisition Line")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        ManufacturingUserTemplate: Record "Manufacturing User Template";
    begin
        if not ManufacturingUserTemplate.Get(CopyStr(UserId(), 1, 50)) then
            LibraryPlanning.CreateManufUserTemplate(
                ManufacturingUserTemplate, CopyStr(UserId(), 1, 50),
                ManufacturingUserTemplate."Make Orders"::"All Lines",
                ManufacturingUserTemplate."Create Purchase Order"::"Make Purch. Orders",
                ManufacturingUserTemplate."Create Production Order"::"Firm Planned",
                ManufacturingUserTemplate."Create Transfer Order"::"Make Trans. Orders");

        LibraryUtility.UpdateSetupNoSeriesCode(
            Database::"Manufacturing Setup", ManufacturingSetup.FieldNo("Firm Planned Order Nos."));
        RequisitionLine.SetRecFilter();
        LibraryPlanning.MakeSupplyOrders(ManufacturingUserTemplate, RequisitionLine);
    end;

    local procedure FindProdOrderRoutingLine(var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ItemNo: Code[20]; WorkCenterNo: Code[20])
    var
        ProductionOrder: Record "Production Order";
    begin
        ProductionOrder.SetRange(Status, ProductionOrder.Status::"Firm Planned");
        ProductionOrder.SetRange("Source Type", ProductionOrder."Source Type"::Item);
        ProductionOrder.SetRange("Source No.", ItemNo);
        ProductionOrder.FindFirst();

        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange(Type, ProdOrderRoutingLine.Type::"Work Center");
        ProdOrderRoutingLine.SetRange("No.", WorkCenterNo);
        ProdOrderRoutingLine.FindFirst();
    end;

    local procedure VerifyTransferWIPItemFields(TransferWIPItem: Boolean; TransferDescription: Text[100]; TransferDescription2: Text[50])
    begin
        Assert.IsTrue(TransferWIPItem, 'Transfer WIP Item should be enabled.');
        Assert.AreEqual('WIP transfer description', TransferDescription, 'Transfer Description should be retained.');
        Assert.AreEqual('WIP transfer description 2', TransferDescription2, 'Transfer Description 2 should be retained.');
    end;

    [ModalPageHandler]
    procedure MakeSupplyOrdersPageHandler(var MakeSupplyOrders: Page "Make Supply Orders"; var Response: Action)
    begin
        Response := ACTION::LookupOK;
    end;

    [SendNotificationHandler]
    procedure ComponentSynchronizationNotificationHandler(var ComponentSynchronizationNotification: Notification): Boolean
    var
        MissingSynchronizationNotificationIdErr: Label 'The synchronization notification must have an ID.';
        SkippedComponentNotificationCountErr: Label 'The notification must report the skipped component count.';
        OrphanedLineNotificationCountErr: Label 'The notification must report the orphaned purchase line count.';
    begin
        Assert.IsFalse(IsNullGuid(ComponentSynchronizationNotification.Id), MissingSynchronizationNotificationIdErr);
        Assert.AreEqual(
            Format(ExpectedMissingComponentCount, 0, 9), ComponentSynchronizationNotification.GetData('MissingComponentCount'),
            SkippedComponentNotificationCountErr);
        Assert.AreEqual(
            Format(ExpectedOrphanedLineCount, 0, 9), ComponentSynchronizationNotification.GetData('OrphanedLineCount'),
            OrphanedLineNotificationCountErr);
        Assert.AreNotEqual('', ComponentSynchronizationNotification.GetData('PurchaseDocumentNo'), 'The purchase order must be identified.');
        ComponentSynchronizationNotificationCount += 1;
        exit(true);
    end;

    [SendNotificationHandler]
    procedure RecordComponentSynchronizationNotificationHandler(var ComponentSynchronizationNotification: Notification): Boolean
    begin
        SentSynchronizationNotificationIds.Add(Format(ComponentSynchronizationNotification.Id));
        SentSynchronizationDocumentNos.Add(ComponentSynchronizationNotification.GetData('PurchaseDocumentNo'));
        exit(true);
    end;

    [PageHandler]
    procedure ComponentPurchaseLinesPageHandler(var PurchaseLines: TestPage "Purchase Lines")
    var
        PurchaseLineIndex: Integer;
        ActualPurchaseLineCount: Integer;
    begin
        for PurchaseLineIndex := 1 to ExpectedPurchaseLineCount do
            Assert.IsTrue(
                PurchaseLines.GoToRecord(ExpectedPurchaseLines[PurchaseLineIndex]),
                'Every unambiguously owned purchase line must be visible.');
        Assert.IsTrue(PurchaseLines.First(), 'The drilldown must include the component purchase lines.');
        repeat
            ActualPurchaseLineCount += 1;
        until not PurchaseLines.Next();
        Assert.AreEqual(ExpectedPurchaseLineCount, ActualPurchaseLineCount, 'The drilldown must not include unrelated purchase lines.');
        PurchaseLineDrilldownCount += 1;
    end;

    var
        ExpectedPurchaseLines: array[3] of Record "Purchase Line";
        Assert: Codeunit Assert;
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        IsInitialized: Boolean;
        Subcontracting: Boolean;
        UnitCostCalculation: Option Time,Units;
        ExpectedMissingComponentCount: Integer;
        ExpectedOrphanedLineCount: Integer;
        ComponentSynchronizationNotificationCount: Integer;
        ExpectedPurchaseLineCount: Integer;
        PurchaseLineDrilldownCount: Integer;
        SentSynchronizationNotificationIds: List of [Text];
        SentSynchronizationDocumentNos: List of [Text];
}
