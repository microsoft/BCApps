// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Finance.Currency;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Reports;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.StandardCost;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.TestLibraries.Utilities;

codeunit 139982 "Subc. Pricing Test"
{
    // [FEATURE] Subcontracting Pricing
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure TestCheckSubcontractorPriceInFactbox()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: array[2] of Record "Work Center";
        SubPurchaseLineFactbox: TestPage "Subc. Purchase Line Factbox";
    begin
        // [SCENARIO] Create Subcontracting Purchase Order directly from Prod. Order Routing Line
        // Check if No of SubcontractorPrices is displayed

        // [GIVEN] Complete Setup of Manufacturing, include Work- and Machine Centers, Item
        Initialize();

        // [GIVEN] Some Parameters for Creation
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;

        // [GIVEN]
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);

        // [GIVEN] Create Item for Production include Routing and Prod. BOM
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);

        SubcontractingMgmtLibrary.CreateSubcontractorPrice(Item, WorkCenter[2]."No.", SubcontractorPrice);

        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
          ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();

        // [WHEN] Create Subcontracting Purchase Order from Prod. Order Routing
        SubcontractingMgmtLibrary.CreateSubcontractingOrderFromProdOrderRtngPage(Item."Routing No.", WorkCenter[2]."No.");

        // [THEN] Check if Purchase Line exists
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Work Center No.", WorkCenter[2]."No.");
#pragma warning restore AA0210
        PurchaseLine.FindFirst();

        SubPurchaseLineFactbox.OpenView();
        SubPurchaseLineFactbox.GoToRecord(PurchaseLine);
        Assert.AreEqual(SubPurchaseLineFactbox.SubcontractingPrices.Value, Format(SubcontractorPrice.Count()), '');
    end;

    [Test]
    procedure CreatedSubcPurchLineUsesPriceForBackwardScheduledOrderDate()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
    begin
        // [SCENARIO 648535] A new subcontracting purchase line uses the price valid on its backward-scheduled order date
        Initialize();

        // [GIVEN] A subcontracting operation with adjacent prices before and from WorkDate
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);

        // [WHEN] A purchase order is created for the subcontracting operation
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");

        // [THEN] The purchase line uses the earlier price valid on its backward-scheduled order date
        Assert.IsTrue(PurchaseLine."Order Date" < WorkDate(), 'The purchase line order date must be backward-scheduled before WorkDate.');
        Assert.AreEqual(EarlierPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must use the subcontractor price valid on its order date.');
    end;

    [Test]
    procedure ReqWkshCreatedSubcPurchLineUsesPriceForBackwardScheduledOrderDate()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
    begin
        // [SCENARIO 648535] A worksheet-created subcontracting purchase line uses the price valid on its backward-scheduled order date
        Initialize();

        // [GIVEN] A subcontracting operation with adjacent prices before and from WorkDate
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);

        // [WHEN] The worksheet action is carried out for the subcontracting operation
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The purchase line uses the earlier price valid on its backward-scheduled order date
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        Assert.IsTrue(PurchaseLine."Order Date" < WorkDate(), 'The purchase line order date must be backward-scheduled before WorkDate.');
        Assert.AreEqual(EarlierPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must use the subcontractor price valid on its order date.');
    end;

    [Test]
    procedure ExpectedReceiptDateChangeRepricesBackwardScheduledSubcPurchLine()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        NewExpectedReceiptDate: Date;
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
    begin
        // [SCENARIO 648535] Rescheduling a subcontracting purchase line reapplies the date-effective price
        Initialize();

        // [GIVEN] A backward-scheduled subcontracting purchase line using the price valid before WorkDate
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);
        Assert.AreEqual(EarlierPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must initially use the earlier subcontractor price.');
        NewExpectedReceiptDate := CalcDate('<20D>', WorkDate());

        // [WHEN] Expected Receipt Date is moved so Planned Receipt Date backward-schedules Order Date into the later price period
        PurchaseLine.Validate("Expected Receipt Date", NewExpectedReceiptDate);

        // [THEN] The purchase line uses the later price valid on its rescheduled order date
        Assert.IsTrue(PurchaseLine."Order Date" >= WorkDate(), 'The rescheduled purchase line order date must be on or after WorkDate.');
        Assert.AreEqual(LaterPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must use the subcontractor price valid on its rescheduled order date.');
    end;

    [Test]
    procedure PlannedReceiptDateChangeRepricesSubcPurchLine()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        NewPlannedReceiptDate: Date;
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
    begin
        // [SCENARIO 648535] Changing Planned Receipt Date directly reapplies the price for the resulting order date
        Initialize();

        // [GIVEN] A backward-scheduled subcontracting purchase line using the price valid before WorkDate
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);
        Assert.AreEqual(EarlierPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must initially use the earlier subcontractor price.');
        NewPlannedReceiptDate := CalcDate('<20D>', WorkDate());

        // [WHEN] Planned Receipt Date is changed directly
        PurchaseLine.Validate("Planned Receipt Date", NewPlannedReceiptDate);

        // [THEN] The purchase line uses the later price valid on the resulting order date
        Assert.IsTrue(PurchaseLine."Order Date" >= WorkDate(), 'The resulting purchase line order date must be on or after WorkDate.');
        Assert.AreEqual(LaterPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must use the subcontractor price valid on the resulting order date.');
    end;

    [Test]
    procedure OrderDateChangeRepricesSubcPurchLine()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
    begin
        // [SCENARIO 648535] Changing a subcontracting purchase line order date reapplies the date-effective price
        Initialize();

        // [GIVEN] A backward-scheduled subcontracting purchase line using the price valid before WorkDate
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);
        Assert.AreEqual(EarlierPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must initially use the earlier subcontractor price.');

        // [WHEN] Order Date is changed to WorkDate
        PurchaseLine.Validate("Order Date", WorkDate());

        // [THEN] The purchase line uses the later price valid from WorkDate
        Assert.AreEqual(LaterPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must use the subcontractor price valid on its changed order date.');
    end;

    [Test]
    procedure NoMatchPriceListPreservesCalculatedWorksheetCostForTimeBasedRouting()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        CalculatedWorksheetCost: Decimal;
        RoutingRate: Decimal;
    begin
        // [SCENARIO 648535] Carry-out preserves the calculated worksheet Direct Unit Cost when
        // no subcontractor price covers the purchase-line date and the routing has a nontrivial
        // per-output-unit multiplier, instead of overwriting with the raw routing rate.
        Initialize();

        // [GIVEN] A subcontracting item whose routing operation has a multi-minute Run Time
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        WorkCenter.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(10, 100, 2));
        WorkCenter.Modify(true);
        RoutingHeader.Get(Item."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);
        RoutingLine.SetRange("Routing No.", Item."Routing No.");
        RoutingLine.FindFirst();
        RoutingLine.Validate("Run Time", 5);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        // [GIVEN] No subcontractor price entries exist for the operation
        SubcontractorPrice.SetRange("Vendor No.", Vendor."No.");
        SubcontractorPrice.SetRange("Work Center No.", WorkCenter."No.");
        SubcontractorPrice.SetRange("Item No.", Item."No.");
        Assert.IsTrue(SubcontractorPrice.IsEmpty(), 'Test setup expects no subcontractor prices for the operation.');

        // [GIVEN] A released production order whose worksheet line reflects the time-based cost
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();
        RoutingRate := ProdOrderRoutingLine."Direct Unit Cost";

        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        CalculatedWorksheetCost := RequisitionLine."Direct Unit Cost";
        Assert.AreNotEqual(RoutingRate, CalculatedWorksheetCost, 'Test setup expects the calculated worksheet cost to include the routing multiplier.');

        // [WHEN] The worksheet action is carried out
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The purchase line preserves the calculated worksheet cost instead of falling
        // back to the raw routing rate
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        Assert.AreEqual(CalculatedWorksheetCost, PurchaseLine."Direct Unit Cost",
            'Carry-out must preserve the worksheet Direct Unit Cost when no subcontractor price matches the purchase-line date.');
        Assert.AreNotEqual(RoutingRate, PurchaseLine."Direct Unit Cost",
            'The purchase line must not fall back to the raw routing Direct Unit Cost when a proper worksheet cost was calculated.');
    end;

    [Test]
    procedure NoMatchPriceListFallbackUsesCalculatedCostForUnitsAndTime()
    var
        ProdOrderLine: Record "Prod. Order Line";
        PurchaseLine: Record "Purchase Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        TimeDirectUnitCost: Decimal;
        UnitsDirectUnitCost: Decimal;
    begin
        // [SCENARIO 648535] Direct purchase-line repricing without a matching price uses the
        // standard subcontracting calculation for both unit- and time-based operations.
        Initialize();

        CreateNoPriceSubcontractingPurchaseLine(
            PurchaseLine, ProdOrderLine, Enum::"Unit Cost Calculation Type"::Units);
        UnitsDirectUnitCost := PurchaseLine."Direct Unit Cost";
        Assert.AreNotEqual(0, UnitsDirectUnitCost, 'Test setup expects a nonzero Units Direct Unit Cost.');
        PurchaseLine."Direct Unit Cost" := 0;

        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        Assert.AreEqual(
            UnitsDirectUnitCost, PurchaseLine."Direct Unit Cost",
            'The Units fallback must match the Direct Unit Cost calculated when the purchase line was created.');

        CreateNoPriceSubcontractingPurchaseLine(
            PurchaseLine, ProdOrderLine, Enum::"Unit Cost Calculation Type"::Time);
        TimeDirectUnitCost := PurchaseLine."Direct Unit Cost";
        Assert.AreNotEqual(0, TimeDirectUnitCost, 'Test setup expects a nonzero Time Direct Unit Cost.');
        Assert.AreNotEqual(UnitsDirectUnitCost, TimeDirectUnitCost, 'Test setup expects Units and Time calculations to produce different costs.');
        PurchaseLine."Direct Unit Cost" := 0;

        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        Assert.AreEqual(
            TimeDirectUnitCost, PurchaseLine."Direct Unit Cost",
            'The Time fallback must match the Direct Unit Cost calculated when the purchase line was created.');
    end;

    [Test]
    procedure FinalPurchaseLineDateAppliesPriceWhenReqLineDateHasNoPrice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        FinalOrderDate: Date;
        FinalDatePrice: Decimal;
    begin
        // [SCENARIO 648535] An automatically calculated worksheet fallback is repriced when
        // the final purchase-line date has an applicable subcontractor price.
        Initialize();

        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        WorkCenter.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(10, 100, 2));
        WorkCenter.Modify(true);
        Evaluate(Item."Lead Time Calculation", '<5D>');
        Item.Modify(true);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(
            RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        FinalOrderDate := RequisitionLine."Order Date";
        FinalDatePrice := LibraryRandom.RandDecInRange(100, 200, 2);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '',
            FinalOrderDate, Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", FinalDatePrice);
        SubcontractorPrice.Modify(true);

        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(
            PurchaseLine, Item."No.", ProductionOrder."No.");
        Assert.AreEqual(
            FinalOrderDate, PurchaseLine."Order Date",
            'The purchase-line Order Date must equal the final worksheet Order Date.');
        Assert.AreEqual(
            FinalDatePrice, PurchaseLine."Direct Unit Cost",
            'The price valid on the final purchase-line date must replace the automatic worksheet fallback.');
    end;

    [Test]
    procedure ReqLinePriceAboveMinimumQuantityPreservesCalculatedFallback()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        CalculatedFallbackCost: Decimal;
    begin
        // [SCENARIO 648535] A requisition-line price whose minimum quantity is too high does
        // not replace the standard calculated subcontracting cost with zero.
        Initialize();

        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        WorkCenter.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(10, 100, 2));
        WorkCenter.Modify(true);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(
            RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        CalculatedFallbackCost := RequisitionLine."Direct Unit Cost";
        Assert.AreNotEqual(0, CalculatedFallbackCost, 'Test setup expects a nonzero calculated fallback cost.');
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '',
            RequisitionLine."Order Date", RequisitionLine."Unit of Measure Code",
            RequisitionLine.Quantity + 1, RequisitionLine."Currency Code");
        SubcontractorPrice.Validate("Direct Unit Cost", CalculatedFallbackCost * 2);
        SubcontractorPrice.Modify(true);

        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        Assert.AreEqual(
            CalculatedFallbackCost, RequisitionLine."Direct Unit Cost",
            'A requisition-line price above the quantity threshold must preserve the calculated fallback.');
    end;

    [Test]
    procedure NoApplicableMinimumQuantityPriceUsesCalculatedFallback()
    var
        ProdOrderLine: Record "Prod. Order Line";
        PurchaseLine: Record "Purchase Line";
        SubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        CalculatedFallbackCost: Decimal;
    begin
        // [SCENARIO 648535] A date-compatible price with a minimum quantity above the purchase
        // quantity is not an applicable price and must not replace the calculated fallback with zero.
        Initialize();

        CreateNoPriceSubcontractingPurchaseLine(
            PurchaseLine, ProdOrderLine, Enum::"Unit Cost Calculation Type"::Time);
        CalculatedFallbackCost := PurchaseLine."Direct Unit Cost";
        Assert.AreNotEqual(0, CalculatedFallbackCost, 'Test setup expects a nonzero calculated fallback cost.');
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, PurchaseLine."Work Center No.", PurchaseLine."Buy-from Vendor No.",
            PurchaseLine."No.", '', PurchaseLine."Variant Code", PurchaseLine."Order Date",
            PurchaseLine."Unit of Measure Code", PurchaseLine.Quantity + 1, PurchaseLine."Currency Code");
        SubcontractorPrice.Validate("Direct Unit Cost", CalculatedFallbackCost * 2);
        SubcontractorPrice.Modify(true);
        PurchaseLine."Direct Unit Cost" := 0;

        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        Assert.AreEqual(
            CalculatedFallbackCost, PurchaseLine."Direct Unit Cost",
            'A price above the purchase quantity threshold must not suppress the calculated fallback.');
    end;

    [Test]
    procedure ApplicableZeroPriceIsNotReplacedByCalculatedFallback()
    var
        ProdOrderLine: Record "Prod. Order Line";
        PurchaseLine: Record "Purchase Line";
        SubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
    begin
        // [SCENARIO 648535] A matched price tier can intentionally have a zero direct unit cost.
        Initialize();

        CreateNoPriceSubcontractingPurchaseLine(
            PurchaseLine, ProdOrderLine, Enum::"Unit Cost Calculation Type"::Time);
        Assert.AreNotEqual(0, PurchaseLine."Direct Unit Cost", 'Test setup expects a nonzero calculated fallback cost.');
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, PurchaseLine."Work Center No.", PurchaseLine."Buy-from Vendor No.",
            PurchaseLine."No.", '', PurchaseLine."Variant Code", PurchaseLine."Order Date",
            PurchaseLine."Unit of Measure Code", 0, PurchaseLine."Currency Code");

        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        Assert.AreEqual(
            0, PurchaseLine."Direct Unit Cost",
            'An applicable zero price must not be replaced by the calculated fallback.');
    end;

    [Test]
    procedure NoMatchPriceListFallbackHandlesZeroExpectedOutputQuantity()
    var
        ProdOrderLine: Record "Prod. Order Line";
        PurchaseLine: Record "Purchase Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
    begin
        // [SCENARIO 648535] Time-based fallback pricing returns zero instead of dividing by
        // zero when the production order has no expected operation output quantity.
        Initialize();

        CreateNoPriceSubcontractingPurchaseLine(
            PurchaseLine, ProdOrderLine, Enum::"Unit Cost Calculation Type"::Time);
        ProdOrderLine.Validate(Quantity, 0);
        ProdOrderLine.Modify(true);

        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        Assert.AreEqual(
            0, PurchaseLine."Direct Unit Cost",
            'The no-price fallback must be zero when expected operation output quantity is zero.');
    end;

    [Test]
    procedure ManualWorksheetDirectUnitCostOverridePreservedOnCarryOut()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
        ManualCost: Decimal;
    begin
        // [SCENARIO 648535] Carry-out preserves a manually overridden worksheet Direct Unit
        // Cost even when a subcontractor price valid on the purchase-line date exists, so
        // deliberate worksheet values are not silently replaced by the automatic lookup.
        Initialize();

        // [GIVEN] A subcontracting operation with adjacent price-list entries and a worksheet
        // line whose Direct Unit Cost has been manually overridden to a distinct value
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        ManualCost := EarlierPrice + LaterPrice;
        Assert.AreNotEqual(RequisitionLine."Direct Unit Cost", ManualCost, 'Test setup expects the manual override to differ from the automatic price.');
        RequisitionLine.Validate("Direct Unit Cost", ManualCost);
        RequisitionLine.Modify(true);

        // [WHEN] The worksheet action is carried out
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The purchase line preserves the manually overridden cost
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        Assert.AreEqual(ManualCost, PurchaseLine."Direct Unit Cost",
            'Carry-out must preserve a manually overridden worksheet Direct Unit Cost.');
    end;

    [Test]
    procedure DateEditsOnReleasedSubcPurchOrderLinePreserveFinancialTerms()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
        NewPlannedReceiptDate: Date;
        OriginalDirectUnitCost: Decimal;
        OriginalLineDiscount: Decimal;
    begin
        // [SCENARIO 648535] Editing Planned Receipt Date and Order Date on a released
        // subcontracting purchase order line must succeed without a status-open error and must
        // not silently change financial terms, matching base test coverage in
        // ERMSalesPurchStatusError CanChangePlannedReceiptDateOnReleasedPurchOrderLine and
        // CanChangeOrderDateOnReleasedPurchOrderLine.
        Initialize();

        // [GIVEN] A backward-scheduled subcontracting purchase line then released to the vendor
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        OriginalDirectUnitCost := PurchaseLine."Direct Unit Cost";
        OriginalLineDiscount := PurchaseLine."Line Discount %";
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");

        // [WHEN] Planned Receipt Date is edited on the released line to move Order Date into
        // the later price period
        NewPlannedReceiptDate := CalcDate('<20D>', WorkDate());
        PurchaseLine.Validate("Planned Receipt Date", NewPlannedReceiptDate);

        // [THEN] The edit is accepted and the released financial terms are preserved
        PurchaseLine.TestField("Planned Receipt Date", NewPlannedReceiptDate);
        Assert.AreEqual(OriginalDirectUnitCost, PurchaseLine."Direct Unit Cost",
            'Direct Unit Cost must not change when Planned Receipt Date is edited on a released subcontracting line.');
        Assert.AreEqual(OriginalLineDiscount, PurchaseLine."Line Discount %",
            'Line Discount % must not change when Planned Receipt Date is edited on a released subcontracting line.');

        // [WHEN] Order Date is edited directly on the released line
        PurchaseLine.Validate("Order Date", WorkDate());

        // [THEN] The edit is accepted and financial terms remain preserved
        PurchaseLine.TestField("Order Date", WorkDate());
        Assert.AreEqual(OriginalDirectUnitCost, PurchaseLine."Direct Unit Cost",
            'Direct Unit Cost must not change when Order Date is edited on a released subcontracting line.');
        Assert.AreEqual(OriginalLineDiscount, PurchaseLine."Line Discount %",
            'Line Discount % must not change when Order Date is edited on a released subcontracting line.');
    end;

    [Test]
    procedure LeadTimeCalculationOnlyOrderDateShiftRepricesSubcPurchLine()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        NewLeadTime: DateFormula;
        EarlierPrice: Decimal;
        LaterPrice: Decimal;
        AlignedDate: Date;
        OriginalPlannedReceiptDate: Date;
    begin
        // [SCENARIO 648535] A rescheduling that keeps Planned Receipt Date unchanged but
        // reassigns Order Date across a price boundary — for example changing Lead Time
        // Calculation on an open line with nonblank Requested and Planned Receipt Dates and
        // blank Promised Receipt Date — must reprice the subcontracting purchase line.
        Initialize();

        // [GIVEN] A backward-scheduled subcontracting purchase line initially using the
        // earlier price
        CreateDateEffectiveSubcontractingScenario(Item, ProductionOrder, ProdOrderRoutingLine, EarlierPrice, LaterPrice);
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        Assert.AreEqual(EarlierPrice, PurchaseLine."Direct Unit Cost", 'Initial purchase-line Direct Unit Cost must match the earlier subcontractor price.');

        // [GIVEN] Requested Receipt Date is populated and Promised Receipt Date blank so that
        // the Lead Time Calculation change validates Planned Receipt Date without changing it
        // and reassigns Order Date directly, and Planned Receipt Date sits in the later price
        // period so a zero-day lead time places Order Date there.
        AlignedDate := CalcDate('<20D>', WorkDate());
        PurchaseLine.Validate("Requested Receipt Date", AlignedDate);
        PurchaseLine.Validate("Promised Receipt Date", 0D);
        OriginalPlannedReceiptDate := PurchaseLine."Planned Receipt Date";
        Assert.IsTrue(OriginalPlannedReceiptDate >= WorkDate(), 'Planned Receipt Date must reach the later price period for this test scenario.');

        // [WHEN] Lead Time Calculation is set to zero so Order Date shifts to Planned Receipt
        // Date without changing that field
        Evaluate(NewLeadTime, '<0D>');
        PurchaseLine.Validate("Lead Time Calculation", NewLeadTime);

        // [THEN] Planned Receipt Date is unchanged, Order Date crossed the boundary and the
        // line reprices from the resulting Order Date
        Assert.AreEqual(OriginalPlannedReceiptDate, PurchaseLine."Planned Receipt Date", 'Planned Receipt Date must remain unchanged for a lead-time-only reschedule.');
        Assert.IsTrue(PurchaseLine."Order Date" >= WorkDate(), 'Order Date must reach the later price period after the lead-time-only reschedule.');
        Assert.AreEqual(LaterPrice, PurchaseLine."Direct Unit Cost", 'The purchase line must reprice to the subcontractor price valid on the resulting Order Date after a lead-time-only reschedule.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteWorkCenterWithPricesDeletesRelatedPrices()
    var
        Item: Record Item;
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
        WorkCenterNo: Code[20];
    begin
        // [SCENARIO 620643] Deleting a Work Center deletes all associated Subcontractor Prices

        // [GIVEN] A work center with a subcontractor and multiple Subcontractor Prices
        Initialize();
        LibraryMfgManagement.CreateWorkCenterWithCalendar(WorkCenter, 0);
        WorkCenter.Validate("Subcontractor No.", LibraryMfgManagement.CreateSubcontractorWithCurrency(''));
        WorkCenter.Modify(true);
        LibraryInventory.CreateItem(Item);
        WorkCenterNo := WorkCenter."No.";
        SubcontractingMgmtLibrary.CreateSubContractingPrice(SubcontractorPrice, WorkCenterNo, WorkCenter."Subcontractor No.", Item."No.", '', '', WorkDate(), '', 0, '');
        SubcontractingMgmtLibrary.CreateSubContractingPrice(SubcontractorPrice, WorkCenterNo, WorkCenter."Subcontractor No.", Item."No.", '', '', WorkDate(), '', 10, '');

        // [WHEN] The work center is deleted
        WorkCenter.Delete(true);

        // [THEN] All Subcontractor Prices for the work center are deleted
        SubcontractorPrice.SetRange("Work Center No.", WorkCenterNo);
        Assert.IsTrue(SubcontractorPrice.IsEmpty(), 'Subcontractor prices must be deleted when work center is deleted');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteItemWithPricesDeletesRelatedPrices()
    var
        Item: Record Item;
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
        ItemNo: Code[20];
    begin
        // [SCENARIO 620643] Deleting an Item deletes all associated Subcontractor Prices

        // [GIVEN] An item with multiple Subcontractor Prices
        Initialize();
        LibraryMfgManagement.CreateWorkCenterWithCalendar(WorkCenter, 0);
        WorkCenter.Validate("Subcontractor No.", LibraryMfgManagement.CreateSubcontractorWithCurrency(''));
        WorkCenter.Modify(true);
        LibraryInventory.CreateItem(Item);
        ItemNo := Item."No.";
        SubcontractingMgmtLibrary.CreateSubContractingPrice(SubcontractorPrice, WorkCenter."No.", WorkCenter."Subcontractor No.", ItemNo, '', '', WorkDate(), '', 0, '');
        SubcontractingMgmtLibrary.CreateSubContractingPrice(SubcontractorPrice, WorkCenter."No.", WorkCenter."Subcontractor No.", ItemNo, '', '', WorkDate(), '', 10, '');

        // [WHEN] The item is deleted
        Item.Delete(true);

        // [THEN] All Subcontractor Prices for the item are deleted
        SubcontractorPrice.SetRange("Item No.", ItemNo);
        Assert.IsTrue(SubcontractorPrice.IsEmpty(), 'Subcontractor prices must be deleted when item is deleted');
    end;

    [Test]
    procedure StandardTaskCodePropagatedAndDrivesSubcPriceLookup()
    var
        Item: Record Item;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionLineWithStdTask: Record "Requisition Line";
        RequisitionLineNoStdTask: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        StandardTask: Record "Standard Task";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: array[2] of Record "Work Center";
        SubcCalculateSubContract: Report "Subc. Calculate Subcontracts";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        LibraryUtility: Codeunit "Library - Utility";
        PriceWithoutStdTask: Decimal;
        PriceWithStdTask: Decimal;
        SecondOperationNo: Code[10];
    begin
        // [SCENARIO 633226] Standard Task Code propagates from Routing → Prod. Order Routing → Subcontracting Worksheet,
        // is editable on the worksheet, and drives Subcontractor Price lookup. Editing or clearing it on a worksheet
        // line re-applies the matching subcontractor price; carrying out creates Purchase Lines with the correct unit costs.

        Initialize();

        // [GIVEN] Subcontracting setup with a worksheet template
        Subcontracting := true;
        UnitCostCalculation := UnitCostCalculation::Units;
        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();

        // [GIVEN] Work centers and a manufacturing item with routing and BOM
        //         (helper creates one subcontracting routing line on WorkCenter[2] without a Standard Task)
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, Subcontracting, UnitCostCalculation);
        SubcWarehouseLibrary.CreateItemForProductionWithCostOverrides(Item, WorkCenter, MachineCenter);

        // [GIVEN] A standard task code
        LibraryManufacturing.CreateStandardTask(StandardTask);

        // [GIVEN] A second subcontracting routing line on the same work center, with the standard task assigned
        SecondOperationNo := AddSubcRoutingLineWithStandardTask(Item."Routing No.", WorkCenter[2]."No.", StandardTask.Code);

        // [GIVEN] Two subcontractor prices for the item / work center / vendor:
        //         - PriceWithoutStdTask, with no Standard Task Code
        //         - PriceWithStdTask = 2 * PriceWithoutStdTask, tied to StandardTask.Code
        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        PriceWithoutStdTask := LibraryRandom.RandIntInRange(50, 200);
        PriceWithStdTask := PriceWithoutStdTask * 2;

        SubcontractorPrice.Reset();
        SubcontractorPrice.SetRange("Vendor No.", Vendor."No.");
        SubcontractorPrice.SetRange("Item No.", Item."No.");
        SubcontractorPrice.DeleteAll();

        Clear(SubcontractorPrice);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter[2]."No.", Vendor."No.", Item."No.", '', '',
            CalcDate('<-1Y>', WorkDate()), Item."Base Unit of Measure", 0, Vendor."Currency Code");
        SubcontractorPrice."Direct Unit Cost" := PriceWithoutStdTask;
        SubcontractorPrice.Modify();

        Clear(SubcontractorPrice);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter[2]."No.", Vendor."No.", Item."No.", StandardTask.Code, '',
            CalcDate('<-1Y>', WorkDate()), Item."Base Unit of Measure", 0, Vendor."Currency Code");
        SubcontractorPrice."Direct Unit Cost" := PriceWithStdTask;
        SubcontractorPrice.Modify();

        // [GIVEN] A released production order
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, ProductionOrder."Source Type"::Item, Item."No.", LibraryRandom.RandInt(10) + 5);

        // [THEN] Standard Task Code is propagated from Routing Line to Prod. Order Routing Line on the second operation
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Operation No.", SecondOperationNo);
        ProdOrderRoutingLine.FindFirst();
        Assert.AreEqual(
            StandardTask.Code, ProdOrderRoutingLine."Standard Task Code",
            'Standard Task Code must be propagated from Routing Line to Prod. Order Routing Line.');

        // [GIVEN] An empty subcontracting worksheet
        ReqWkshTemplate.Name := SelectRequisitionTemplateName();
        RequisitionWkshName.Init();
        RequisitionWkshName.Validate("Worksheet Template Name", ReqWkshTemplate.Name);
        RequisitionWkshName.Validate(
            Name,
            CopyStr(
                LibraryUtility.GenerateRandomCode(RequisitionWkshName.FieldNo(Name), Database::"Requisition Wksh. Name"),
                1, LibraryUtility.GetFieldLength(Database::"Requisition Wksh. Name", RequisitionWkshName.FieldNo(Name))));
        RequisitionWkshName.Insert(true);

        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;

        // [WHEN] Calculate Subcontracts is run on the worksheet
        SubcCalculateSubContract.SetWkShLine(RequisitionLine);
        SubcCalculateSubContract.UseRequestPage(false);
        SubcCalculateSubContract.RunModal();

        // [THEN] On the worksheet line for the operation with a standard task, Standard Task Code is populated
        //        and the standard-task-bound price is applied
        RequisitionLineWithStdTask.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLineWithStdTask.SetRange("Journal Batch Name", RequisitionWkshName.Name);
#pragma warning disable AA0210
        RequisitionLineWithStdTask.SetRange("Prod. Order No.", ProductionOrder."No.");
        RequisitionLineWithStdTask.SetRange("Operation No.", SecondOperationNo);
#pragma warning restore AA0210
        RequisitionLineWithStdTask.FindFirst();
        Assert.AreEqual(
            StandardTask.Code, RequisitionLineWithStdTask."Subc. Standard Task Code",
            'Standard Task Code must be propagated from Prod. Order Routing Line to the Subcontracting Worksheet line.');
        Assert.AreEqual(
            PriceWithStdTask, RequisitionLineWithStdTask."Direct Unit Cost",
            'Subcontractor Price tied to the Standard Task Code must be applied to the worksheet line.');

        // [THEN] On the worksheet line for the operation without a standard task, the un-tagged subcontractor price is applied
        RequisitionLineNoStdTask.SetRange("Worksheet Template Name", RequisitionWkshName."Worksheet Template Name");
        RequisitionLineNoStdTask.SetRange("Journal Batch Name", RequisitionWkshName.Name);
#pragma warning disable AA0210
        RequisitionLineNoStdTask.SetRange("Prod. Order No.", ProductionOrder."No.");
        RequisitionLineNoStdTask.SetFilter("Operation No.", '<>%1', SecondOperationNo);
#pragma warning restore AA0210
        RequisitionLineNoStdTask.FindFirst();
        Assert.AreEqual(
            '', RequisitionLineNoStdTask."Subc. Standard Task Code",
            'Standard Task Code must be empty on the worksheet line that has no standard task on the routing.');
        Assert.AreEqual(
            PriceWithoutStdTask, RequisitionLineNoStdTask."Direct Unit Cost",
            'Subcontractor Price for the un-tagged combination must be applied to the worksheet line.');

        // [WHEN] User clears Standard Task Code on the worksheet line
        RequisitionLineWithStdTask.Validate("Subc. Standard Task Code", '');
        RequisitionLineWithStdTask.Modify(true);

        // [THEN] Direct Unit Cost falls back to the un-tagged subcontractor price
        Assert.AreEqual(
            PriceWithoutStdTask, RequisitionLineWithStdTask."Direct Unit Cost",
            'Clearing Standard Task Code on the worksheet line must re-apply the un-tagged subcontractor price.');

        // [WHEN] User re-sets Standard Task Code on the worksheet line
        RequisitionLineWithStdTask.Validate("Subc. Standard Task Code", StandardTask.Code);
        RequisitionLineWithStdTask.Modify(true);

        // [THEN] Direct Unit Cost is restored to the standard-task-bound subcontractor price
        Assert.AreEqual(
            PriceWithStdTask, RequisitionLineWithStdTask."Direct Unit Cost",
            'Re-setting Standard Task Code on the worksheet line must re-apply the standard-task-bound subcontractor price.');

        // [WHEN] Carry Out Action Message creates the Subcontracting Purchase Order from the worksheet
        Clear(RequisitionLine);
        RequisitionLine."Worksheet Template Name" := RequisitionWkshName."Worksheet Template Name";
        RequisitionLine."Journal Batch Name" := RequisitionWkshName.Name;
        CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
        CarryOutActionMsgReq.UseRequestPage(false);
        CarryOutActionMsgReq.RunModal();

        // [THEN] The purchase line for the operation with a standard task has Direct Unit Cost = PriceWithStdTask
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.SetRange("No.", Item."No.");
#pragma warning disable AA0210
        PurchaseLine.SetRange("Prod. Order No.", ProductionOrder."No.");
#pragma warning restore AA0210
        PurchaseLine.SetRange("Operation No.", SecondOperationNo);
        PurchaseLine.FindFirst();
        Assert.AreEqual(
            PriceWithStdTask, PurchaseLine."Direct Unit Cost",
            'Subcontracting Purchase Line for the operation with a standard task must use the standard-task-bound subcontractor price.');

        // [THEN] The purchase line for the operation without a standard task has Direct Unit Cost = PriceWithoutStdTask
        PurchaseLine.SetFilter("Operation No.", '<>%1', SecondOperationNo);
        PurchaseLine.FindFirst();
        Assert.AreEqual(
            PriceWithoutStdTask, PurchaseLine."Direct Unit Cost",
            'Subcontracting Purchase Line for the operation without a standard task must use the un-tagged subcontractor price.');
    end;

    [Test]
    procedure StandardTaskOnWorkCenterOperationWithBlankNoDoesNotCalcSubcPrice()
    var
        Item: Record Item;
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        NewProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        StandardTask: Record "Standard Task";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 661107] Validating Standard Task Code on a work center operation with a blank No. does not run subcontracting price calculation
        Initialize();

        // [GIVEN] A firm planned production order for an item with a subcontracting routing
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::"Firm Planned", "Prod. Order Source Type"::Item, Item."No.", 1);

        // [GIVEN] A standard task with a description
        LibraryManufacturing.CreateStandardTask(StandardTask);
        StandardTask.Validate(Description, StandardTask.Code);
        StandardTask.Modify(true);

        // [GIVEN] A new work center operation with a blank No. on the production order routing
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.FindLast();
        NewProdOrderRoutingLine.Init();
        NewProdOrderRoutingLine.Status := ProdOrderRoutingLine.Status;
        NewProdOrderRoutingLine."Prod. Order No." := ProdOrderRoutingLine."Prod. Order No.";
        NewProdOrderRoutingLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        NewProdOrderRoutingLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        NewProdOrderRoutingLine."Operation No." :=
            CopyStr(IncStr(ProdOrderRoutingLine."Operation No."), 1, MaxStrLen(NewProdOrderRoutingLine."Operation No."));
        NewProdOrderRoutingLine.Validate(Type, NewProdOrderRoutingLine.Type::"Work Center");
        NewProdOrderRoutingLine.Insert(true);

        // [WHEN] Standard Task Code is validated before No. is entered
        NewProdOrderRoutingLine.Validate("Standard Task Code", StandardTask.Code);
        NewProdOrderRoutingLine.Modify(true);

        // [THEN] The standard task is applied to the operation
        NewProdOrderRoutingLine.Get(
            NewProdOrderRoutingLine.Status, NewProdOrderRoutingLine."Prod. Order No.", NewProdOrderRoutingLine."Routing Reference No.",
            NewProdOrderRoutingLine."Routing No.", NewProdOrderRoutingLine."Operation No.");
        Assert.AreEqual(StandardTask.Code, NewProdOrderRoutingLine."Standard Task Code", 'Standard Task Code must be set on the operation with a blank No.');
        Assert.AreEqual(StandardTask.Description, NewProdOrderRoutingLine.Description, 'Description must be taken from the standard task.');

        // [THEN] No subcontracting price is applied to the operation
        Assert.AreEqual(0, NewProdOrderRoutingLine."Direct Unit Cost", 'Direct Unit Cost must not be calculated for an operation with a blank No.');
    end;

    [Test]
    procedure StandardTaskOnSubcOperationAppliesStandardTaskSubcPrice()
    var
        Item: Record Item;
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        StandardTask: Record "Standard Task";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        PriceWithStdTask: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 661107] Validating Standard Task Code on a subcontracting operation applies the subcontractor price for that standard task
        Initialize();

        // [GIVEN] A subcontracting item with a single-operation routing on a subcontracting work center
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');

        // [GIVEN] A standard task
        LibraryManufacturing.CreateStandardTask(StandardTask);

        // [GIVEN] Subcontractor prices without a standard task (10) and for the standard task (20)
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", 10);
        SubcontractorPrice.Modify(true);
        PriceWithStdTask := 20;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", StandardTask.Code, '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", PriceWithStdTask);
        SubcontractorPrice.Modify(true);

        // [GIVEN] A firm planned production order for the item
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::"Firm Planned", "Prod. Order Source Type"::Item, Item."No.", 1);
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.FindFirst();

        // [WHEN] Standard Task Code is validated on the subcontracting operation
        ProdOrderRoutingLine.Validate("Standard Task Code", StandardTask.Code);
        ProdOrderRoutingLine.Modify(true);

        // [THEN] Direct Unit Cost is the subcontractor price for the standard task
        Assert.AreEqual(
            PriceWithStdTask, ProdOrderRoutingLine."Direct Unit Cost",
            'Validating Standard Task Code on a subcontracting operation must apply the subcontractor price for that standard task.');
    end;

    [Test]
    procedure RoutingPriceUsesOrderUoMWhenMultipleUoMPricesExist()
    var
        Item: Record Item;
        ItemUOM: Record "Item Unit of Measure";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        InSubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        UnitCostCalcType: Enum "Unit Cost Calculation Type";
        AltUOMCode: Code[10];
        DirUnitCost, IndirCostPct, OvhdRate, UnitCost : Decimal;
        PcsPrice, SetPrice : Decimal;
        QtyPerSet: Integer;
    begin
        // [SCENARIO 636059] SetRoutingPriceListCost must select the Subcontractor Price row matching
        // the order's Unit of Measure (with blank fallback). With prices in both Base UoM and an
        // alternative UoM that sorts after it, the routing line must pick the Base UoM price when
        // the order is in Base UoM — not the alphabetically-last alternative-UoM row.
        Initialize();

        // [GIVEN] Item with Base UoM and an alternative UoM (10 base per alt) whose code sorts after the base.
        LibraryInventory.CreateItem(Item);
        QtyPerSet := 10;
        AltUOMCode := CreateUOMCodeSortingAfter(Item."Base Unit of Measure");
        LibraryInventory.CreateItemUnitOfMeasure(ItemUOM, Item."No.", AltUOMCode, QtyPerSet);

        // [GIVEN] Vendor and Work Center with the vendor as its subcontractor; zero indirect/overhead.
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Modify(true);

        // [GIVEN] Two subcontractor prices — Base UoM = 1001, alternative UoM = 1004.
        PcsPrice := 1001;
        SetPrice := 1004;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", PcsPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), AltUOMCode, 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", SetPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] InSubcontractorPrice staged as SetSubcontractorPriceForPriceCalculation would — order in Base UoM.
        InSubcontractorPrice."Vendor No." := Vendor."No.";
        InSubcontractorPrice."Item No." := Item."No.";
        InSubcontractorPrice."Standard Task Code" := '';
        InSubcontractorPrice."Work Center No." := WorkCenter."No.";
        InSubcontractorPrice."Variant Code" := '';
        InSubcontractorPrice."Unit of Measure Code" := Item."Base Unit of Measure";
        InSubcontractorPrice."Starting Date" := WorkDate();
        InSubcontractorPrice."Currency Code" := '';

        // [WHEN] SetRoutingPriceListCost runs for a Prod. Order Routing Line of qty 1 in the Base UoM.
        SubcPriceManagement.SetRoutingPriceListCost(
            InSubcontractorPrice, WorkCenter, DirUnitCost, IndirCostPct, OvhdRate, UnitCost, UnitCostCalcType, 1, 1, 1);

        // [THEN] Direct Unit Cost equals the Base UoM price (1001), not the alt-UoM derived 100.40.
        Assert.AreEqual(
            PcsPrice, DirUnitCost,
            'SetRoutingPriceListCost must pick the Subcontractor Price row matching the order''s Unit of Measure.');
    end;

    [Test]
    procedure RoutingPriceUsesLCYWhenForeignCurrencyPriceExists()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        InSubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        UnitCostCalcType: Enum "Unit Cost Calculation Type";
        ForeignCurrencyCode: Code[10];
        DirUnitCost, IndirCostPct, OvhdRate, UnitCost : Decimal;
        LCYPrice: Decimal;
    begin
        // [SCENARIO 638367] SetRoutingPriceListCost must filter Subcontractor Price by Currency Code so the
        // LCY (blank-currency) price drives Calc Standard Cost / Prod. Order Routing, not the alphabetically-last
        // foreign-currency row picked by FindLast() when Currency Code is left unfiltered.
        Initialize();

        // [GIVEN] Item, vendor and a subcontracting work center with zero indirect/overhead.
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);

        // [GIVEN] A foreign currency whose code sorts after the blank LCY code.
        ForeignCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 15, 15);

        // [GIVEN] Two subcontractor prices — LCY = 10 and the foreign currency = 20.
        LCYPrice := 10;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", LCYPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, ForeignCurrencyCode);
        SubcontractorPrice.Validate("Direct Unit Cost", 20);
        SubcontractorPrice.Modify(true);

        // [GIVEN] InSubcontractorPrice staged for an LCY routing line (blank Currency Code).
        StageInSubcontractorPrice(InSubcontractorPrice, Vendor, WorkCenter, Item, '', '');

        // [WHEN] SetRoutingPriceListCost runs for a routing line of qty 1 in the base UoM.
        SubcPriceManagement.SetRoutingPriceListCost(
            InSubcontractorPrice, WorkCenter, DirUnitCost, IndirCostPct, OvhdRate, UnitCost, UnitCostCalcType, 1, 1, 1);

        // [THEN] The LCY price (10) is used, not the foreign-currency price converted to LCY.
        Assert.AreEqual(
            LCYPrice, DirUnitCost,
            'SetRoutingPriceListCost must use the LCY subcontractor price, not a foreign-currency row.');
    end;

    [Test]
    procedure RoutingPriceFallsBackToCatchAllStandardTaskCode()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        InSubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        UnitCostCalcType: Enum "Unit Cost Calculation Type";
        DirUnitCost, IndirCostPct, OvhdRate, UnitCost : Decimal;
        CatchAllPrice: Decimal;
    begin
        // [SCENARIO 638400] On the Prod. Order Routing path, SetRoutingPriceListCost must fall back to the
        // catch-all (blank Standard Task Code) subcontractor price when the routing line carries a Standard
        // Task Code that has no dedicated price — instead of leaving the routing cost in place.
        Initialize();

        // [GIVEN] Item, vendor, subcontracting work center and a single catch-all price (blank task, blank variant).
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);
        CatchAllPrice := 333;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", CatchAllPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] InSubcontractorPrice staged for a routing line with a Standard Task Code that has no own price.
        StageInSubcontractorPrice(InSubcontractorPrice, Vendor, WorkCenter, Item, '', 'TASK1');

        // [WHEN] SetRoutingPriceListCost runs.
        SubcPriceManagement.SetRoutingPriceListCost(
            InSubcontractorPrice, WorkCenter, DirUnitCost, IndirCostPct, OvhdRate, UnitCost, UnitCostCalcType, 1, 1, 1);

        // [THEN] The catch-all price (333) is applied.
        Assert.AreEqual(
            CatchAllPrice, DirUnitCost,
            'SetRoutingPriceListCost must fall back to the blank-Standard-Task-Code price.');
    end;

    [Test]
    procedure RoutingPriceFallsBackToCatchAllVariantCode()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        InSubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        UnitCostCalcType: Enum "Unit Cost Calculation Type";
        DirUnitCost, IndirCostPct, OvhdRate, UnitCost : Decimal;
        CatchAllPrice: Decimal;
    begin
        // [SCENARIO 638400] On the Prod. Order Routing path, SetRoutingPriceListCost must fall back to the
        // catch-all (blank Variant Code) subcontractor price when the prod. order line has a Variant Code
        // that has no dedicated price.
        Initialize();

        // [GIVEN] Item, vendor, subcontracting work center and a single catch-all price (blank variant, blank task).
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);
        CatchAllPrice := 333;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", CatchAllPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] InSubcontractorPrice staged for a routing line with a Variant Code that has no own price.
        StageInSubcontractorPrice(InSubcontractorPrice, Vendor, WorkCenter, Item, 'VAR1', '');

        // [WHEN] SetRoutingPriceListCost runs.
        SubcPriceManagement.SetRoutingPriceListCost(
            InSubcontractorPrice, WorkCenter, DirUnitCost, IndirCostPct, OvhdRate, UnitCost, UnitCostCalcType, 1, 1, 1);

        // [THEN] The catch-all price (333) is applied.
        Assert.AreEqual(
            CatchAllPrice, DirUnitCost,
            'SetRoutingPriceListCost must fall back to the blank-Variant-Code price.');
    end;

    [Test]
    procedure RoutingPricePrefersVariantSpecificOverStandardTaskSpecific()
    var
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        StandardTask: Record "Standard Task";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        InSubcontractorPrice: Record "Subcontractor Price";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        UnitCostCalcType: Enum "Unit Cost Calculation Type";
        DirUnitCost, IndirCostPct, OvhdRate, UnitCost : Decimal;
        VariantPrice, TaskPrice : Decimal;
    begin
        // [SCENARIO 638400] When a routing line matches BOTH a variant-specific price (blank Standard Task Code)
        // and a standard-task-specific price (blank Variant Code), the lookup must be deterministic. With empty
        // fallback on both fields, FindLast follows the Subcontractor Price primary key order, where Variant Code
        // (field 4) precedes Standard Task Code (field 5), so the variant-specific row wins. This pins that
        // precedence so it stays consistent across the routing, worksheet, and purchase-line lookups.
        Initialize();

        // [GIVEN] Item (with a variant), a standard task, vendor and a subcontracting work center.
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        LibraryManufacturing.CreateStandardTask(StandardTask);

        // [GIVEN] A variant-specific price (blank task = 100) and a standard-task-specific price (blank variant = 200).
        VariantPrice := 100;
        TaskPrice := 200;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', ItemVariant.Code, WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", VariantPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", StandardTask.Code, '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", TaskPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] InSubcontractorPrice staged for a routing line carrying both the variant and the standard task.
        StageInSubcontractorPrice(InSubcontractorPrice, Vendor, WorkCenter, Item, ItemVariant.Code, StandardTask.Code);

        // [WHEN] SetRoutingPriceListCost runs.
        SubcPriceManagement.SetRoutingPriceListCost(
            InSubcontractorPrice, WorkCenter, DirUnitCost, IndirCostPct, OvhdRate, UnitCost, UnitCostCalcType, 1, 1, 1);

        // [THEN] The variant-specific price (100) wins over the standard-task-specific price (200).
        Assert.AreEqual(
            VariantPrice, DirUnitCost,
            'When both a variant-specific and a standard-task-specific price match, the variant-specific price (per PK order) must win.');
    end;

    [Test]
    procedure WorksheetPriceFallsBackToCatchAllStandardTaskCode()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        RequisitionLine: Record "Requisition Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        CatchAllPrice: Decimal;
    begin
        // [SCENARIO 638400] On the Subcontracting Worksheet path, GetSubcPriceForReqLine must fall back to the
        // catch-all (blank Standard Task Code) subcontractor price when the worksheet line carries a Standard
        // Task Code that has no dedicated price.
        Initialize();

        // [GIVEN] Item, vendor, subcontracting work center and a single catch-all price (blank task, blank variant).
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);
        CatchAllPrice := 333;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", CatchAllPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] A worksheet (requisition) line with a Standard Task Code that has no own price.
        StageRequisitionLine(RequisitionLine, Vendor, WorkCenter, Item, '', 'TASK1');

        // [WHEN] GetSubcPriceForReqLine runs.
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] The catch-all price (333) is applied to the worksheet line.
        Assert.AreEqual(
            CatchAllPrice, RequisitionLine."Direct Unit Cost",
            'GetSubcPriceForReqLine must fall back to the blank-Standard-Task-Code price.');
    end;

    [Test]
    procedure WorksheetPriceFallsBackToCatchAllVariantCode()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        RequisitionLine: Record "Requisition Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        CatchAllPrice: Decimal;
    begin
        // [SCENARIO 638400] On the Subcontracting Worksheet path, GetSubcPriceForReqLine must fall back to the
        // catch-all (blank Variant Code) subcontractor price when the worksheet line has a Variant Code that
        // has no dedicated price.
        Initialize();

        // [GIVEN] Item, vendor, subcontracting work center and a single catch-all price (blank variant, blank task).
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);
        CatchAllPrice := 333;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", CatchAllPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] A worksheet (requisition) line with a Variant Code that has no own price.
        StageRequisitionLine(RequisitionLine, Vendor, WorkCenter, Item, 'VAR1', '');

        // [WHEN] GetSubcPriceForReqLine runs.
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] The catch-all price (333) is applied to the worksheet line.
        Assert.AreEqual(
            CatchAllPrice, RequisitionLine."Direct Unit Cost",
            'GetSubcPriceForReqLine must fall back to the blank-Variant-Code price.');
    end;

    [Test]
    procedure ProdOrderRoutingUnitCostUsesLCYWhenForeignCurrencyPriceExists()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ForeignCurrencyCode: Code[10];
        LCYPrice: Decimal;
    begin
        // [SCENARIO 638367] Refreshing a Released Production Order must price the subcontracting Prod. Order
        // Routing line from the LCY (blank-currency) subcontractor price, not from the alphabetically-last
        // foreign-currency price converted to LCY. End-to-end check of the routing path via the
        // OnAfterTransferRoutingLine subscriber -> ApplySubcontractorPricingToProdOrderRouting.
        Initialize();

        // [GIVEN] A subcontracting item with a single-operation routing on a subcontracting work center.
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');

        // [GIVEN] A foreign currency with a non-LCY exchange rate whose code sorts after blank/LCY.
        ForeignCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 15, 15);

        // [GIVEN] Two subcontractor prices for the item/work center/vendor — LCY = 10 and foreign = 20.
        LCYPrice := 10;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", LCYPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, ForeignCurrencyCode);
        SubcontractorPrice.Validate("Direct Unit Cost", 20);
        SubcontractorPrice.Modify(true);

        // [WHEN] A Released Production Order for the item is created and refreshed.
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, "Prod. Order Source Type"::Item, Item."No.", 1);

        // [THEN] The Prod. Order Routing line Direct Unit Cost and Unit Cost per equal the LCY price (10).
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.AreEqual(
            LCYPrice, ProdOrderRoutingLine."Direct Unit Cost",
            'Prod. Order Routing Direct Unit Cost must use the LCY subcontractor price, not a foreign-currency one.');
        Assert.AreEqual(
            LCYPrice, ProdOrderRoutingLine."Unit Cost per",
            'Prod. Order Routing Unit Cost per must use the LCY subcontractor price, not a foreign-currency one.');
    end;

    [Test]
    procedure ProdOrderRoutingUnitCostUsesLCYAmongMultipleForeignCurrencies()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        FirstForeignCurrencyCode: Code[10];
        SecondForeignCurrencyCode: Code[10];
        LCYPrice: Decimal;
    begin
        // [SCENARIO 638367] Even when several foreign-currency prices exist (all sorting after blank on the
        // primary key), the Prod. Order Routing line must still resolve to the single LCY (blank-currency) price.
        Initialize();

        // [GIVEN] A subcontracting item with a single-operation routing on a subcontracting work center.
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');

        // [GIVEN] Two foreign currencies with non-LCY exchange rates.
        FirstForeignCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 15, 15);
        SecondForeignCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 12, 12);

        // [GIVEN] An LCY price (10) and two foreign-currency prices (20 and 18).
        LCYPrice := 10;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", LCYPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, FirstForeignCurrencyCode);
        SubcontractorPrice.Validate("Direct Unit Cost", 20);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, SecondForeignCurrencyCode);
        SubcontractorPrice.Validate("Direct Unit Cost", 18);
        SubcontractorPrice.Modify(true);

        // [WHEN] A Released Production Order for the item is created and refreshed.
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, "Prod. Order Source Type"::Item, Item."No.", 1);

        // [THEN] The Prod. Order Routing line still resolves to the LCY price (10).
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.AreEqual(
            LCYPrice, ProdOrderRoutingLine."Direct Unit Cost",
            'Prod. Order Routing Direct Unit Cost must use the LCY price even among multiple foreign-currency prices.');
        Assert.AreEqual(
            LCYPrice, ProdOrderRoutingLine."Unit Cost per",
            'Prod. Order Routing Unit Cost per must use the LCY price even among multiple foreign-currency prices.');
    end;

    [Test]
    procedure ProdOrderRoutingUnitCostUsesVendorCurrencyPriceWhenVendorHasCurrency()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        VendorCurrencyCode: Code[10];
        LCYPrice: Decimal;
        VendorCurrencyPrice: Decimal;
    begin
        // [SCENARIO 638367] When the subcontractor vendor has a foreign Currency Code and a Subcontractor Price
        // exists in that currency, the Prod. Order Routing line must be priced from the vendor-currency price
        // (converted to LCY) so it stays consistent with the purchase order, not from the blank/LCY price.
        Initialize();

        // [GIVEN] A subcontractor vendor with a foreign currency (1:1 exchange rate) and a subcontracting item.
        VendorCurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 1, 1);
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, VendorCurrencyCode);

        // [GIVEN] Two subcontractor prices — LCY = 10 (blank currency) and vendor-currency = 20.
        LCYPrice := 10;
        VendorCurrencyPrice := 20;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", LCYPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, VendorCurrencyCode);
        SubcontractorPrice.Validate("Direct Unit Cost", VendorCurrencyPrice);
        SubcontractorPrice.Modify(true);

        // [WHEN] A Released Production Order for the item is created and refreshed.
        SubcontractingMgmtLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released, "Prod. Order Source Type"::Item, Item."No.", 1);

        // [THEN] The Prod. Order Routing line resolves to the vendor-currency price (20), converted 1:1 to LCY.
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.AreEqual(
            VendorCurrencyPrice, ProdOrderRoutingLine."Direct Unit Cost",
            'Prod. Order Routing Direct Unit Cost must use the vendor-currency subcontractor price, not the blank/LCY one.');
        Assert.AreEqual(
            VendorCurrencyPrice, ProdOrderRoutingLine."Unit Cost per",
            'Prod. Order Routing Unit Cost per must use the vendor-currency subcontractor price, not the blank/LCY one.');
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostWithZeroLotSizeUsesOneUnitPrice()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Zero item lot size uses the one-unit subcontractor price.
        Initialize();

        // [GIVEN] Item "I" has zero lot size and price tiers at quantities one and ten.
        CreateLotSizePricingScenario(Item, 0, false);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Both subcontracted and standard cost use the one-unit price.
        VerifyLotSizeStandardCost(Item, 30, 30);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostWithOneLotSizeUsesOneUnitPrice()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Item lot size one selects the minimum-quantity-one price.
        Initialize();

        // [GIVEN] Item "I" has lot size one and price tiers at quantities one and ten.
        CreateLotSizePricingScenario(Item, 1, false);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Both subcontracted and standard cost use the one-unit price.
        VerifyLotSizeStandardCost(Item, 30, 30);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostBelowLotSizePriceThresholdUsesOneUnitPrice()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Item lot size nine does not qualify for the quantity-ten price.
        Initialize();

        // [GIVEN] Item "I" has lot size nine and price tiers at quantities one and ten.
        CreateLotSizePricingScenario(Item, 9, false);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Both subcontracted and standard cost remain at the one-unit price.
        VerifyLotSizeStandardCost(Item, 30, 30);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostAtLotSizePriceThresholdUsesQuantityPrice()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Item lot size ten qualifies for the quantity-ten price.
        Initialize();

        // [GIVEN] Item "I" has lot size ten while its routing line retains lot size one.
        CreateLotSizePricingScenario(Item, 10, false);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Both subcontracted and standard cost use the quantity-ten price per unit.
        VerifyLotSizeStandardCost(Item, 20, 20);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostAboveLotSizePriceThresholdUsesQuantityPrice()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Item lot size eleven still qualifies for the quantity-ten price.
        Initialize();

        // [GIVEN] Item "I" has lot size eleven while its routing line retains lot size one.
        CreateLotSizePricingScenario(Item, 11, false);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] The selected quantity price is not divided by the item lot size again.
        VerifyLotSizeStandardCost(Item, 20, 20);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostWithBlankPriceUOMUsesItemLotSize()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Blank-UOM prices use the item lot size as the base quantity.
        Initialize();

        // [GIVEN] Item "I" has lot size ten and both price tiers have blank UOM.
        CreateLotSizePricingScenario(Item, 10, true);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Both subcontracted and standard cost use the quantity-ten price.
        VerifyLotSizeStandardCost(Item, 20, 20);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostWithSetupAndOneLotSizeRollsUpForty()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Lot size one combines setup cost ten and subcontracted cost thirty.
        Initialize();

        // [GIVEN] Item "I" has lot size one and a separate setup operation costing ten.
        CreateLotSizePricingScenario(Item, 1, false);
        AddSetupCostRoutingOperation(Item);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Subcontracted cost is thirty and total standard cost is forty.
        VerifyLotSizeStandardCost(Item, 30, 40);
    end;

    [Test]
    [HandlerFunctions('StandardCostLevelSelectionHandler')]
    procedure StandardCostWithSetupAndTenLotSizeRollsUpTwentyOne()
    var
        Item: Record Item;
        CalculateStandardCost: Codeunit "Calculate Standard Cost";
    begin
        // [FEATURE] [AI test 0.3] [Subcontracting Pricing]
        // [SCENARIO] Lot size ten combines setup cost one per unit and subcontracted cost twenty.
        Initialize();

        // [GIVEN] Item "I" has lot size ten and a separate setup operation costing ten.
        CreateLotSizePricingScenario(Item, 10, false);
        AddSetupCostRoutingOperation(Item);

        // [WHEN] Standard cost is calculated for "I".
        CalculateStandardCost.CalcItem(Item."No.", false);

        // [THEN] Subcontracted cost is twenty and total standard cost is twenty-one.
        VerifyLotSizeStandardCost(Item, 20, 21);
    end;

    local procedure CreateDateEffectiveSubcontractingScenario(var Item: Record Item; var ProductionOrder: Record "Production Order"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var EarlierPrice: Decimal; var LaterPrice: Decimal)
    var
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
    begin
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        Evaluate(Item."Lead Time Calculation", '<5D>');
        Item.Modify(true);

        EarlierPrice := 100;
        LaterPrice := 200;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', CalcDate('<-1M>', WorkDate()), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Ending Date", CalcDate('<-1D>', WorkDate()));
        SubcontractorPrice.Validate("Direct Unit Cost", EarlierPrice);
        SubcontractorPrice.Modify(true);
        Clear(SubcontractorPrice);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", LaterPrice);
        SubcontractorPrice.Modify(true);

        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();
    end;

    local procedure CreateSubcontractingOrderDateScenario(var Item: Record Item; var ProductionOrder: Record "Production Order"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var ExpectedOrderDate: Date)
    var
        ItemVendor: Record "Item Vendor";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        LeadTimeManagement: Codeunit "Lead-Time Management";
        ItemVendorLeadTime: DateFormula;
        VendorLeadTime: DateFormula;
        RefOrderType: Enum "Requisition Ref. Order Type";
    begin
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Units);
        WorkCenter.Modify(true);

        Evaluate(VendorLeadTime, '<9D>');
        Vendor.Validate("Lead Time Calculation", VendorLeadTime);
        Vendor.Modify(true);

        Evaluate(ItemVendorLeadTime, '<2D>');
        ItemVendor.Init();
        ItemVendor.Validate("Vendor No.", Vendor."No.");
        ItemVendor.Validate("Item No.", Item."No.");
        ItemVendor.Validate("Lead Time Calculation", ItemVendorLeadTime);
        ItemVendor.Insert(true);

        RoutingHeader.Get(Item."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);
        RoutingLine.SetRange("Routing No.", Item."Routing No.");
        RoutingLine.FindFirst();
        RoutingLine.Validate("Run Time", 2 * 24 * 60);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, CalcDate('<10D>', WorkDate()));
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();
        Assert.IsTrue(ProdOrderRoutingLine."Starting Date" < ProdOrderRoutingLine."Ending Date", RoutingOperationSpansMultipleDaysAssertMsg);

        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();
        Assert.AreEqual(
            Format(ItemVendorLeadTime),
            LeadTimeManagement.PurchaseLeadTime(Item."No.", ProdOrderLine."Location Code", ProdOrderLine."Variant Code", Vendor."No."),
            ItemVendorLeadTimePrecedenceAssertMsg);
        ExpectedOrderDate :=
            LeadTimeManagement.GetPlannedStartingDate(
                Item."No.", ProdOrderLine."Location Code", ProdOrderLine."Variant Code", Vendor."No.", Format(ItemVendorLeadTime),
                RefOrderType::Purchase, ProdOrderRoutingLine."Starting Date");
    end;

    local procedure CreateSubcontractingPurchaseLine(var PurchaseLine: Record "Purchase Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ItemNo: Code[20]; ProdOrderNo: Code[20])
    var
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
    begin
        SubcPurchaseOrderCreator.CreateSubcontractingPurchaseOrderFromRoutingLine(ProdOrderRoutingLine);
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, ItemNo, ProdOrderNo);
    end;

    local procedure CreateNoPriceSubcontractingPurchaseLine(var PurchaseLine: Record "Purchase Line"; var ProdOrderLine: Record "Prod. Order Line"; UnitCostCalculationType: Enum "Unit Cost Calculation Type")
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
    begin
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        WorkCenter.Validate("Direct Unit Cost", 10);
        WorkCenter.Validate("Unit Cost Calculation", UnitCostCalculationType);
        WorkCenter.Modify(true);

        RoutingHeader.Get(Item."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);
        RoutingLine.SetRange("Routing No.", Item."Routing No.");
        RoutingLine.FindFirst();
        RoutingLine.Validate("Run Time", 5);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        SubcontractorPrice.SetRange("Vendor No.", Vendor."No.");
        SubcontractorPrice.SetRange("Work Center No.", WorkCenter."No.");
        SubcontractorPrice.SetRange("Item No.", Item."No.");
        Assert.IsTrue(SubcontractorPrice.IsEmpty(), 'Test setup expects no subcontractor prices for the operation.');

        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();

        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");

        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        ProdOrderLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderLine.FindFirst();
    end;

    local procedure CreateItemVendorAndSubcontractingWorkCenter(var Item: Record Item; var Vendor: Record Vendor; var WorkCenter: Record "Work Center")
    begin
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Modify(true);
    end;

    local procedure CreateSubcontractingItemWithSingleOperationRouting(var Item: Record Item; var Vendor: Record Vendor; var WorkCenter: Record "Work Center"; VendorCurrencyCode: Code[10])
    var
        RoutingNo: Code[20];
    begin
        Vendor.Get(LibraryMfgManagement.CreateSubcontractorWithCurrency(VendorCurrencyCode));

        LibraryMfgManagement.CreateWorkCenterWithCalendar(WorkCenter, 0);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Modify(true);

        RoutingNo := CreateCertifiedSubcontractingRouting(WorkCenter."No.");

        LibraryInventory.CreateItem(Item);
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Validate("Routing No.", RoutingNo);
        Item.Modify(true);
    end;

    local procedure CreateCertifiedSubcontractingRouting(WorkCenterNo: Code[20]): Code[20]
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        CapacityUnitOfMeasure: Record "Capacity Unit of Measure";
    begin
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);

#pragma warning disable AA0210
        CapacityUnitOfMeasure.SetRange(Type, CapacityUnitOfMeasure.Type::Minutes);
#pragma warning restore AA0210
        CapacityUnitOfMeasure.FindFirst();

        LibraryManufacturing.CreateRoutingLineSetup(RoutingLine, RoutingHeader, WorkCenterNo, '10', 0, 1);
        RoutingLine.Validate("Run Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Validate("Setup Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Modify(true);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        exit(RoutingHeader."No.");
    end;

    local procedure AddSubcRoutingLineWithStandardTask(RoutingNo: Code[20]; WorkCenterNo: Code[20]; StandardTaskCode: Code[10]) NewOperationNo: Code[10]
    var
        CapacityUnitOfMeasure: Record "Capacity Unit of Measure";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
    begin
#pragma warning disable AA0210
        CapacityUnitOfMeasure.SetRange(Type, CapacityUnitOfMeasure.Type::Minutes);
#pragma warning restore AA0210
        CapacityUnitOfMeasure.FindFirst();

        RoutingHeader.Get(RoutingNo);
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);

        // Use a number larger than any existing operation so the certification-time ordering check is satisfied.
        NewOperationNo := CopyStr(IncStr(FindLastRoutingOperationNo(RoutingNo)), 1, MaxStrLen(NewOperationNo));

        LibraryManufacturing.CreateRoutingLineSetup(
            RoutingLine, RoutingHeader, WorkCenterNo, NewOperationNo,
            LibraryRandom.RandInt(5), LibraryRandom.RandInt(5));
        RoutingLine.Validate("Run Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Validate("Setup Time Unit of Meas. Code", CapacityUnitOfMeasure.Code);
        RoutingLine.Validate("Standard Task Code", StandardTaskCode);
        RoutingLine.Modify(true);

        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure FindLastRoutingOperationNo(RoutingNo: Code[20]): Code[10]
    var
        RoutingLine: Record "Routing Line";
    begin
        RoutingLine.SetRange("Routing No.", RoutingNo);
        RoutingLine.FindLast();
        exit(RoutingLine."Operation No.");
    end;

    local procedure StageInSubcontractorPrice(var InSubcontractorPrice: Record "Subcontractor Price"; Vendor: Record Vendor; WorkCenter: Record "Work Center"; Item: Record Item; VariantCode: Code[10]; StandardTaskCode: Code[10])
    begin
        // Mirrors how SetSubcontractorPriceForPriceCalculation stages the lookup record for a routing line.
        InSubcontractorPrice.Init();
        InSubcontractorPrice."Vendor No." := Vendor."No.";
        InSubcontractorPrice."Item No." := Item."No.";
        InSubcontractorPrice."Standard Task Code" := StandardTaskCode;
        InSubcontractorPrice."Work Center No." := WorkCenter."No.";
        InSubcontractorPrice."Variant Code" := VariantCode;
        InSubcontractorPrice."Unit of Measure Code" := Item."Base Unit of Measure";
        InSubcontractorPrice."Starting Date" := WorkDate();
        InSubcontractorPrice."Currency Code" := '';
    end;

    local procedure StageRequisitionLine(var RequisitionLine: Record "Requisition Line"; Vendor: Record Vendor; WorkCenter: Record "Work Center"; Item: Record Item; VariantCode: Code[10]; StandardTaskCode: Code[10])
    begin
        RequisitionLine.Init();
        RequisitionLine.Type := RequisitionLine.Type::Item;
        RequisitionLine."No." := Item."No.";
        RequisitionLine."Vendor No." := Vendor."No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Variant Code" := VariantCode;
        RequisitionLine."Subc. Standard Task Code" := StandardTaskCode;
        RequisitionLine."Unit of Measure Code" := Item."Base Unit of Measure";
        RequisitionLine."Currency Code" := '';
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine.Quantity := 1;
    end;

    [Test]
    procedure WorksheetDirectUnitCostUsesQtyPerUoMNotBaseQtyForUoMConversion()
    var
        Item: Record Item;
        ItemUOM: Record "Item Unit of Measure";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        RequisitionLine: Record "Requisition Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        QtyPerSet: Integer;
        PriceListUnitCost: Decimal;
    begin
        // [SCENARIO 636078] Calculate Subcontracts must compute Direct Unit Cost on the Subcontracting
        // Worksheet using the per-UoM conversion factor (GetQuantityForUOM()), not the total base
        // quantity (GetQuantityBase()) of the order.

        // [GIVEN] Item with PCS base UoM and a SET alternative UoM (10 PCS per SET).
        Initialize();
        LibraryInventory.CreateItem(Item);
        QtyPerSet := 10;
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUOM, Item."No.", QtyPerSet);

        // [GIVEN] Vendor and Work Center with the vendor as its subcontractor.
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Modify(true);

        // [GIVEN] A subcontractor price in the blank fallback UoM with Minimum Quantity 1 and Direct
        // Unit Cost 1000 — the blank-UoM row matches the SET line's '%1|%2' UoM filter and exercises
        // the cross-UoM conversion (PriceListUOM resolves to the item's base UoM).
        PriceListUnitCost := 1000;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), '', 1, '');
        SubcontractorPrice.Validate("Direct Unit Cost", PriceListUnitCost);
        SubcontractorPrice.Modify(true);

        // [GIVEN] A staged Requisition Line for 3 SET (= 30 PCS in base UoM).
        RequisitionLine.Init();
        RequisitionLine."No." := Item."No.";
        RequisitionLine."Unit of Measure Code" := ItemUOM.Code;
        RequisitionLine."Vendor No." := Vendor."No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine.Quantity := 3;

        // [WHEN] The subcontractor price is applied to the requisition line.
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] Direct Unit Cost = price-list cost * Qty-per-UoM (1000 * 10 = 10000),
        // not price-list cost * total base quantity (1000 * 30 = 30000 — the pre-fix behavior).
        Assert.AreEqual(
            PriceListUnitCost * QtyPerSet, RequisitionLine."Direct Unit Cost",
            'Direct Unit Cost on the Subcontracting Worksheet must be derived from Qty. per Unit of Measure, not from total base quantity.');

        // [WHEN] The same price is applied to a Requisition Line using the base UoM (no conversion needed).
        Clear(RequisitionLine);
        RequisitionLine.Init();
        RequisitionLine."No." := Item."No.";
        RequisitionLine."Unit of Measure Code" := Item."Base Unit of Measure";
        RequisitionLine."Vendor No." := Vendor."No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine.Quantity := 30;
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] Direct Unit Cost equals the price-list cost (the same-UoM path is unchanged by the fix).
        Assert.AreEqual(
            PriceListUnitCost, RequisitionLine."Direct Unit Cost",
            'Direct Unit Cost must equal the price-list cost when the worksheet UoM matches the price-list UoM.');
    end;

    [Test]
    procedure ReqLinePriceUsesOrderUoMWhenFixedUOMIsEmpty()
    var
        Item: Record Item;
        ItemUOM: Record "Item Unit of Measure";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        RequisitionLine: Record "Requisition Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        AltUOMCode: Code[10];
        PcsPrice, SetPrice : Decimal;
        QtyPerSet: Integer;
    begin
        // [SCENARIO 636059] GetSubcPriceForReqLine must filter Subcontractor Prices by the
        // requisition line's Unit of Measure (with blank fallback) even when the caller passes
        // FixedUOM = '' — otherwise the alphabetically-last UoM row wins regardless of the line's UoM.
        Initialize();

        // [GIVEN] Item with Base UoM and an alternative UoM (10 base per alt) whose code sorts after the base.
        LibraryInventory.CreateItem(Item);
        QtyPerSet := 10;
        AltUOMCode := CreateUOMCodeSortingAfter(Item."Base Unit of Measure");
        LibraryInventory.CreateItemUnitOfMeasure(ItemUOM, Item."No.", AltUOMCode, QtyPerSet);

        // [GIVEN] Vendor and Work Center with the vendor as its subcontractor.
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Modify(true);

        // [GIVEN] Two subcontractor prices — Base UoM = 1001, alternative UoM = 1004.
        PcsPrice := 1001;
        SetPrice := 1004;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", PcsPrice);
        SubcontractorPrice.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), AltUOMCode, 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", SetPrice);
        SubcontractorPrice.Modify(true);

        // [GIVEN] A staged Requisition Line in the Base UoM with FixedUOM = ''.
        RequisitionLine.Init();
        RequisitionLine."No." := Item."No.";
        RequisitionLine."Unit of Measure Code" := Item."Base Unit of Measure";
        RequisitionLine."Vendor No." := Vendor."No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine.Quantity := 1;

        // [WHEN] GetSubcPriceForReqLine is called with no FixedUOM.
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] Direct Unit Cost equals the Base UoM price (1001), not the alt-UoM derived 100.40.
        Assert.AreEqual(
            PcsPrice, RequisitionLine."Direct Unit Cost",
            'GetSubcPriceForReqLine must pick the price row matching the line''s Unit of Measure when FixedUOM is empty.');
    end;

    [Test]
    procedure NoApplicablePriceTierClearsStalePricelistStateOnReqLine()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        RequisitionLine: Record "Requisition Line";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        PriceListUnitCost: Decimal;
    begin
        // [SCENARIO 648535] When recalculating a requisition line and no subcontractor price
        // tier applies (every tier's Minimum Quantity exceeds the line quantity), GetSubcPriceForReqLine
        // must clear any previously populated Subc. Pricelist Cost, Subc. UoM for Pricelist, and
        // conversion ratios instead of leaving stale price-list state paired with the fallback cost.
        Initialize();

        // [GIVEN] Item, vendor, and work center linked as a subcontractor.
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Modify(true);

        // [GIVEN] A subcontractor price with Minimum Quantity 1, applicable to a line with Quantity 5.
        PriceListUnitCost := 1000;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), '', 1, '');
        SubcontractorPrice.Validate("Direct Unit Cost", PriceListUnitCost);
        SubcontractorPrice.Modify(true);

        RequisitionLine.Init();
        RequisitionLine."No." := Item."No.";
        RequisitionLine."Unit of Measure Code" := Item."Base Unit of Measure";
        RequisitionLine."Vendor No." := Vendor."No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine.Quantity := 5;

        // [GIVEN] The line is priced once, populating the price-list cost/UoM and conversion ratios.
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');
        Assert.AreNotEqual(0, RequisitionLine."Subc. Pricelist Cost", 'Test setup expects a nonzero Subc. Pricelist Cost.');
        Assert.AreNotEqual('', RequisitionLine."Subc. UoM for Pricelist", 'Test setup expects a populated Subc. UoM for Pricelist.');

        // [GIVEN] The line's quantity drops below every price tier's Minimum Quantity.
        SubcontractorPrice.Rename(
            SubcontractorPrice."Vendor No.", SubcontractorPrice."Item No.", SubcontractorPrice."Work Center No.",
            SubcontractorPrice."Variant Code", SubcontractorPrice."Standard Task Code", SubcontractorPrice."Starting Date",
            SubcontractorPrice."Unit of Measure Code", 100, SubcontractorPrice."Currency Code");
        RequisitionLine.Quantity := 1;

        // [WHEN] The requisition line is recalculated and no price tier applies.
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] The stale price-list cost, UoM, and conversion ratios are cleared.
        Assert.AreEqual(0, RequisitionLine."Subc. Pricelist Cost", 'Subc. Pricelist Cost must be reset when no price tier applies.');
        Assert.AreEqual('', RequisitionLine."Subc. UoM for Pricelist", 'Subc. UoM for Pricelist must be reset when no price tier applies.');
        Assert.AreEqual(1, RequisitionLine."Base UM Qty/PL UM Qty", 'Base UM Qty/PL UM Qty must be reset to 1 when no price tier applies.');
        Assert.AreEqual(1, RequisitionLine."PL UM Qty/Base UM Qty", 'PL UM Qty/Base UM Qty must be reset to 1 when no price tier applies.');
    end;

    [Test]
    procedure FactboxCountsBlankUoMPriceWhenPurchLineHasUoM()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcontractorPrice: Record "Subcontractor Price";
        PurchaseLine: Record "Purchase Line";
        SubcPurchFactboxMgmt: Codeunit "Subc. Purch. Factbox Mgmt.";
    begin
        // [SCENARIO] A subcontractor price with a blank Unit of Measure Code must be counted
        // in the Purchase Order FactBox when the purchase line specifies a Unit of Measure Code.
        // Previously, the FactBox used SetRange on Unit of Measure Code (exact match), so a
        // blank-UoM price was invisible whenever the purchase line had a specific UoM.
        Initialize();

        // [GIVEN] An item, vendor, and work center linked as a subcontractor.
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Modify(true);

        // [GIVEN] A subcontractor price recorded with a blank Unit of Measure Code.
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), '', 0, '');

        // [GIVEN] A purchase line for the same item/vendor/work center with a specific UoM.
        PurchaseLine.Init();
        PurchaseLine.Type := PurchaseLine.Type::Item;
        PurchaseLine."No." := Item."No.";
        PurchaseLine."Buy-from Vendor No." := Vendor."No.";
        PurchaseLine."Work Center No." := WorkCenter."No.";
        PurchaseLine."Unit of Measure Code" := Item."Base Unit of Measure";
        PurchaseLine."Currency Code" := '';
        PurchaseLine."Variant Code" := '';

        // [WHEN] The FactBox counts applicable subcontractor prices.
        // [THEN] The blank-UoM price is counted even though the purchase line has a specific UoM.
        Assert.AreEqual(
            1, SubcPurchFactboxMgmt.CalcNoOfPurchasePrices(PurchaseLine),
            'A subcontractor price with blank Unit of Measure must appear in the FactBox when the purchase line has a specific UoM.');
    end;


    local procedure CreateUOMCodeSortingAfter(BaseUOMCode: Code[10]): Code[10]
    var
        UnitOfMeasure: Record "Unit of Measure";
        LibraryUtility: Codeunit "Library - Utility";
        NewCode: Code[10];
    begin
        // LibraryInventory.CreateUnitOfMeasureCode generates a hex-only code (truncated GUID), so
        // any code with a 'Z' prefix is guaranteed to sort after it. This makes the multi-UoM test
        // deterministic — without the fix, FindLast() picks the alt UoM row.
        repeat
            NewCode := CopyStr('Z' + LibraryUtility.GenerateGUID(), 1, MaxStrLen(NewCode));
        until not UnitOfMeasure.Get(NewCode);
        UnitOfMeasure.Init();
        UnitOfMeasure.Code := NewCode;
        UnitOfMeasure.Description := NewCode;
        UnitOfMeasure.Insert(true);
        if UnitOfMeasure.Code <= BaseUOMCode then
            Error('Test setup: generated UoM code %1 must sort after base UoM code %2.', UnitOfMeasure.Code, BaseUOMCode);
        exit(UnitOfMeasure.Code);
    end;

    local procedure SelectRequisitionTemplateName(): Code[10]
    var
        ReqWkshTemplate: Record "Req. Wksh. Template";
        LibraryUtility: Codeunit "Library - Utility";
    begin
        ReqWkshTemplate.SetRange(Type, ReqWkshTemplate.Type::Subcontracting);
        ReqWkshTemplate.SetRange(Recurring, false);
        if not ReqWkshTemplate.FindFirst() then begin
            ReqWkshTemplate.Init();
            ReqWkshTemplate.Validate(
              Name, LibraryUtility.GenerateRandomCode(ReqWkshTemplate.FieldNo(Name), Database::"Req. Wksh. Template"));
            ReqWkshTemplate.Insert(true);
            ReqWkshTemplate.Validate(Type, ReqWkshTemplate.Type::Subcontracting);
            ReqWkshTemplate."Page ID" := Page::"Subc. Subcontracting Worksheet";
            ReqWkshTemplate.Modify(true);
        end;
        exit(ReqWkshTemplate.Name);
    end;

    [Test]
    procedure TimeBasedSubcontractorPriceIncludesRunTime()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        ExpectedDirectUnitCost: Decimal;
        Price: Decimal;
        RunTime: Decimal;
    begin
        // [SCENARIO 653252] A subcontractor price for a time-based operation includes Run Time
        Initialize();

        // [GIVEN] A time-based subcontracting operation with Run Time 2 and a matching price of 2000
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, '');
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Time);
        WorkCenter.Modify(true);

        RunTime := 2;
        RoutingHeader.Get(Item."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);
        RoutingLine.SetRange("Routing No.", Item."Routing No.");
        RoutingLine.FindFirst();
        RoutingLine.Validate("Run Time", RunTime);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        Price := 2000;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '',
            WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", Price);
        SubcontractorPrice.Modify(true);
        ExpectedDirectUnitCost := Price * RunTime;

        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();

        // [WHEN] Calculate Subcontracts creates the worksheet line
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(
            RequisitionWkshName, ProductionOrder."No.", RequisitionLine);

        // [THEN] The worksheet cost is the price multiplied by Run Time
        Assert.AreEqual(
            ExpectedDirectUnitCost, RequisitionLine."Direct Unit Cost",
            WorksheetDirectUnitCostErr);

        // [WHEN] The worksheet action is carried out
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(
            PurchaseLine, Item."No.", ProductionOrder."No.");

        // [THEN] The purchase line retains the time-derived cost
        Assert.AreEqual(
            ExpectedDirectUnitCost, PurchaseLine."Direct Unit Cost",
            CarriedOutPurchaseLineDirectUnitCostErr);

        // [WHEN] Automatic purchase-line repricing runs
        PurchaseLine."Direct Unit Cost" := 0;
        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        // [THEN] Repricing restores the time-derived cost
        Assert.AreEqual(
            ExpectedDirectUnitCost, PurchaseLine."Direct Unit Cost",
            AutomaticPurchaseLineRepricingErr);

        // [WHEN] Create Subcontracting Order is run directly for another production order
        Clear(ProductionOrder);
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ProdOrderRoutingLine.Reset();
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();
        Clear(PurchaseLine);
        CreateSubcontractingPurchaseLine(
            PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");

        // [THEN] The directly created purchase line uses the time-derived cost
        Assert.AreEqual(
            ExpectedDirectUnitCost, PurchaseLine."Direct Unit Cost",
            DirectlyCreatedPurchaseLineDirectUnitCostErr);
    end;

    [Test]
    procedure TimeBasedMinimumAmountMatchesStandardAndPurchaseCost()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        RoutingLine: Record "Routing Line";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        ExpectedDirectUnitCost: Decimal;
        Price: Decimal;
        RunTime: Decimal;
        StandardCost: Decimal;
    begin
        // [SCENARIO 653252] Standard costing and purchase pricing apply the Minimum Amount before the time factor
        Initialize();

        // [GIVEN] A time-based operation with Run Time 2, price 100 and a Minimum Amount of 150
        RunTime := 2;
        CreateTimeBasedSubcontractingScenario(Item, Vendor, WorkCenter, '', RunTime);
        Price := 100;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '',
            WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", Price);
        SubcontractorPrice.Validate("Minimum Amount", 150);
        SubcontractorPrice.Modify(true);

        // [GIVEN] The Minimum Amount is applied before the time factor, resulting in 150 * 2 = 300
        ExpectedDirectUnitCost := SubcontractorPrice."Minimum Amount" * RunTime;

        // [WHEN] Standard cost is calculated for the item
        RoutingLine.SetRange("Routing No.", Item."Routing No.");
        RoutingLine.FindFirst();
        SubcPriceManagement.CalcStandardCostOnAfterCalcRtngLineCost(RoutingLine, 1, Item, WorkDate(), StandardCost);

        // [THEN] Standard costing applies the Minimum Amount before the time factor
        Assert.AreEqual(ExpectedDirectUnitCost, StandardCost, TimeBasedMinimumAmountErr);

        CreateReleasedProdOrderAndFindRoutingLine(ProductionOrder, ProdOrderRoutingLine, Item, WorkCenter."No.");

        // [WHEN] The subcontracting purchase line is priced through Subc. Price Management
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        PurchaseLine.TestField("Buy-from Vendor No.", Vendor."No.");
        PurchaseLine.TestField("Work Center No.", WorkCenter."No.");
        PurchaseLine.TestField("Unit of Measure Code", SubcontractorPrice."Unit of Measure Code");
        PurchaseLine.TestField("Currency Code", SubcontractorPrice."Currency Code");
        PurchaseLine."Order Date" := WorkDate();
        PurchaseLine."Direct Unit Cost" := 0;
        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        // [THEN] Purchase pricing uses the same ordering and cost as standard costing
        Assert.AreEqual(
            StandardCost, PurchaseLine."Direct Unit Cost",
            TimeBasedMinimumAmountErr);
    end;

    [Test]
    procedure TimeBasedSubcontractorPriceUsesLineCurrencyRoundingPrecision()
    var
        Currency: Record Currency;
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RequisitionLine: Record "Requisition Line";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        CurrencyCode: Code[10];
        ExpectedDirectUnitCost: Decimal;
        Price: Decimal;
        RunTime: Decimal;
    begin
        // [SCENARIO 653252] A foreign-currency time-based price is rounded with the currency's Unit-Amount Rounding Precision
        Initialize();

        // [GIVEN] A foreign currency (1:1 exchange) with Unit-Amount Rounding Precision 0.1
        CurrencyCode := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 1, 1);
        Currency.Get(CurrencyCode);
        Currency.Validate("Unit-Amount Rounding Precision", 0.1);
        Currency.Modify(true);

        // [GIVEN] A time-based operation with Run Time 1.5 and a price of 1.26 in that currency
        RunTime := 1.5;
        CreateTimeBasedSubcontractingScenario(Item, Vendor, WorkCenter, CurrencyCode, RunTime);
        Price := 1.26;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '',
            WorkDate(), Item."Base Unit of Measure", 0, CurrencyCode);
        SubcontractorPrice.Validate("Direct Unit Cost", Price);
        SubcontractorPrice.Modify(true);

        // [GIVEN] The time-adjusted price 1.89 rounds to 1.9 at the currency's precision
        Currency.Get(CurrencyCode);
        ExpectedDirectUnitCost := Round(Price * RunTime, Currency."Unit-Amount Rounding Precision");

        CreateReleasedProdOrderAndFindRoutingLine(ProductionOrder, ProdOrderRoutingLine, Item, WorkCenter."No.");

        // [WHEN] A foreign-currency requisition line for the operation is priced through Subc. Price Management
        StageTimeBasedRequisitionLine(RequisitionLine, Vendor, WorkCenter, Item, ProdOrderRoutingLine, CurrencyCode);
        SubcPriceManagement.GetSubcPriceForReqLine(RequisitionLine, '');

        // [THEN] The cost is rounded with the line-currency precision, not the LCY precision
        Assert.AreEqual(
            ExpectedDirectUnitCost, RequisitionLine."Direct Unit Cost",
            TimeBasedCurrencyRoundingErr);
    end;

    [Test]
    procedure TimeBasedSubcontractorPriceIncludesProductionLineScrap()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SubcontractorPrice: Record "Subcontractor Price";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        SubcPriceManagement: Codeunit "Subc. Price Management";
        ExpectedDirectUnitCost: Decimal;
        Price: Decimal;
        RunTime: Decimal;
        ScrapPct: Decimal;
    begin
        // [SCENARIO 653252] Production-line scrap increases the time-based subcontracting cost
        Initialize();

        // [GIVEN] A time-based operation with Run Time 2 and price 100
        RunTime := 2;
        CreateTimeBasedSubcontractingScenario(Item, Vendor, WorkCenter, '', RunTime);
        Price := 100;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '',
            WorkDate(), Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", Price);
        SubcontractorPrice.Modify(true);

        // [GIVEN] A released production order whose line has 10% scrap
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ScrapPct := 10;
        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();
        ProdOrderLine.Validate("Scrap %", ScrapPct);
        ProdOrderLine.Modify(true);

        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenter."No.");
        ProdOrderRoutingLine.FindFirst();

        // [GIVEN] The expected cost includes the scrap-inflated run time (100 * 2 * 1.1)
        ExpectedDirectUnitCost := Price * RunTime * (1 + ScrapPct / 100);

        // [WHEN] The subcontracting purchase line is priced through Subc. Price Management
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");
        PurchaseLine.TestField("Buy-from Vendor No.", Vendor."No.");
        PurchaseLine.TestField("Work Center No.", WorkCenter."No.");
        PurchaseLine.TestField("Unit of Measure Code", SubcontractorPrice."Unit of Measure Code");
        PurchaseLine.TestField("Currency Code", SubcontractorPrice."Currency Code");
        PurchaseLine."Order Date" := WorkDate();
        PurchaseLine."Direct Unit Cost" := 0;
        SubcPriceManagement.GetSubcPriceForPurchLine(PurchaseLine);

        // [THEN] The cost reflects the additional time required for production-line scrap
        Assert.AreEqual(
            ExpectedDirectUnitCost, PurchaseLine."Direct Unit Cost",
            TimeBasedProdLineScrapErr);
    end;

    local procedure CreateTimeBasedSubcontractingScenario(var Item: Record Item; var Vendor: Record Vendor; var WorkCenter: Record "Work Center"; CurrencyCode: Code[10]; RunTime: Decimal)
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
    begin
        CreateSubcontractingItemWithSingleOperationRouting(Item, Vendor, WorkCenter, CurrencyCode);
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Time);
        WorkCenter.Modify(true);

        RoutingHeader.Get(Item."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);
        RoutingLine.SetRange("Routing No.", Item."Routing No.");
        RoutingLine.FindFirst();
        RoutingLine.Validate("Run Time", RunTime);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure CreateReleasedProdOrderAndFindRoutingLine(var ProductionOrder: Record "Production Order"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; Item: Record Item; WorkCenterNo: Code[20])
    begin
        LibraryManufacturing.CreateProductionOrder(
            ProductionOrder, "Production Order Status"::Released, Item, '', '', 1, WorkDate());
        ProdOrderRoutingLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", WorkCenterNo);
        ProdOrderRoutingLine.FindFirst();
    end;

    local procedure StageTimeBasedRequisitionLine(var RequisitionLine: Record "Requisition Line"; Vendor: Record Vendor; WorkCenter: Record "Work Center"; Item: Record Item; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; CurrencyCode: Code[10])
    begin
        RequisitionLine.Init();
        RequisitionLine.Type := RequisitionLine.Type::Item;
        RequisitionLine."No." := Item."No.";
        RequisitionLine."Vendor No." := Vendor."No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Unit of Measure Code" := Item."Base Unit of Measure";
        RequisitionLine."Currency Code" := CurrencyCode;
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine.Quantity := 1;
        RequisitionLine."Prod. Order No." := ProdOrderRoutingLine."Prod. Order No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine."Operation No." := ProdOrderRoutingLine."Operation No.";
    end;

    [Test]
    procedure SubcontractingWorksheetOrderDateUsesLeadTimeBeforeRoutingStart()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        ExpectedOrderDate: Date;
    begin
        // [SCENARIO 653858] Worksheet and purchase order use the purchase lead time before the routing operation starts.
        Initialize();

        // [GIVEN] A multi-day subcontracting operation with an Item Vendor lead time that overrides the Vendor lead time.
        CreateSubcontractingOrderDateScenario(Item, ProductionOrder, ProdOrderRoutingLine, ExpectedOrderDate);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);

        // [WHEN] Subcontracts are calculated and carried out.
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);

        // [THEN] The worksheet order date is calculated backward from the routing start, while its due date is the routing end.
        Assert.AreEqual(ExpectedOrderDate, RequisitionLine."Order Date", WorksheetOrderDateAssertMsg);
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date", RequisitionLine."Due Date", WorksheetDueDateAssertMsg);

        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The resulting purchase line preserves the worksheet order date and routing end date.
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        Assert.AreEqual(RequisitionLine."Order Date", PurchaseLine."Order Date", PurchaseLineOrderDateAssertMsg);
        Assert.AreEqual(PurchaseLine."Planned Receipt Date", PurchaseLine."Requested Receipt Date", PurchaseLineRequestedReceiptDateAssertMsg);
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date", PurchaseLine."Expected Receipt Date", PurchaseLineExpectedReceiptDateAssertMsg);
    end;

    [Test]
    procedure DirectSubcontractingOrderDateUsesLeadTimeBeforeRoutingStart()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ExpectedOrderDate: Date;
    begin
        // [SCENARIO 653858] Direct creation uses the purchase lead time before the routing operation starts.
        Initialize();

        // [GIVEN] A multi-day subcontracting operation with an Item Vendor lead time that overrides the Vendor lead time.
        CreateSubcontractingOrderDateScenario(Item, ProductionOrder, ProdOrderRoutingLine, ExpectedOrderDate);

        // [WHEN] The subcontracting purchase order is created directly from the routing line.
        CreateSubcontractingPurchaseLine(PurchaseLine, ProdOrderRoutingLine, Item."No.", ProductionOrder."No.");

        // [THEN] Its order date is calculated from the routing start and its expected receipt date remains the routing end.
        Assert.AreEqual(ExpectedOrderDate, PurchaseLine."Order Date", PurchaseLineLeadTimeOrderDateAssertMsg);
        Assert.AreEqual(PurchaseLine."Planned Receipt Date", PurchaseLine."Requested Receipt Date", PurchaseLineRequestedReceiptDateAssertMsg);
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date", PurchaseLine."Expected Receipt Date", PurchaseLineExpectedReceiptDateAssertMsg);
    end;

    [Test]
    procedure ExistingSubcontractingOrderUsesChangedLeadTimeBeforeRoutingStart()
    var
        Item: Record Item;
        ItemVendor: Record "Item Vendor";
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
        LeadTimeManagement: Codeunit "Lead-Time Management";
        ChangedLeadTime: DateFormula;
        InitialOrderDate: Date;
        ChangedOrderDate: Date;
        InitialPrice: Decimal;
        ChangedPrice: Decimal;
        RefOrderType: Enum "Requisition Ref. Order Type";
    begin
        // [SCENARIO 653858] Rescheduling an existing subcontracting order uses the changed lead time before the routing start.
        Initialize();

        // [GIVEN] An existing subcontracting order whose initial Order Date selects a date-effective price.
        CreateSubcontractingOrderDateScenario(Item, ProductionOrder, ProdOrderRoutingLine, InitialOrderDate);
        ItemVendor.SetRange("Item No.", Item."No.");
        ItemVendor.FindFirst();
        Evaluate(ChangedLeadTime, '<4D>');
        ChangedOrderDate :=
            LeadTimeManagement.GetPlannedStartingDate(
                Item."No.", '', '', ItemVendor."Vendor No.", Format(ChangedLeadTime),
                RefOrderType::Purchase, ProdOrderRoutingLine."Starting Date");
        Assert.IsTrue(ChangedOrderDate < InitialOrderDate, ChangedLeadTimeOrderDateAssertMsg);

        InitialPrice := 200;
        ChangedPrice := 100;
        WorkCenter.Get(ProdOrderRoutingLine."Work Center No.");
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", ItemVendor."Vendor No.", Item."No.", '', '', ChangedOrderDate, Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Ending Date", ChangedOrderDate);
        SubcontractorPrice.Validate("Direct Unit Cost", ChangedPrice);
        SubcontractorPrice.Modify(true);
        Clear(SubcontractorPrice);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", ItemVendor."Vendor No.", Item."No.", '', '', InitialOrderDate, Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", InitialPrice);
        SubcontractorPrice.Modify(true);

        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        Assert.AreEqual(InitialPrice, RequisitionLine."Direct Unit Cost", InitialWorksheetPriceAssertMsg);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [WHEN] Item Vendor lead time and the production quantity change, making the existing order eligible for recalculation.
        ItemVendor.Validate("Lead Time Calculation", ChangedLeadTime);
        ItemVendor.Modify(true);
        ProdOrderLine.SetRange(Status, ProductionOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProdOrderLine.FindFirst();
        ProdOrderLine.Validate(Quantity, ProdOrderLine.Quantity + 1);
        ProdOrderLine.Modify(true);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        Assert.IsTrue(
            RequisitionLine."Action Message" in
                [RequisitionLine."Action Message"::"Change Qty.",
                 RequisitionLine."Action Message"::"Resched. & Chg. Qty."],
            ExistingPurchaseLineActionAssertMsg);
        Assert.AreEqual(ChangedOrderDate, RequisitionLine."Order Date", RecalculatedWorksheetOrderDateAssertMsg);
        Assert.AreEqual(ChangedPrice, RequisitionLine."Direct Unit Cost", RecalculatedWorksheetPriceAssertMsg);
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The existing purchase line preserves the routing-based dates and the price for the final Order Date.
        SubcontractingMgmtLibrary.FindSubcPurchLineForProdOrder(PurchaseLine, Item."No.", ProductionOrder."No.");
        Assert.AreEqual(ChangedOrderDate, PurchaseLine."Order Date", ExistingPurchaseLineOrderDateAssertMsg);
        Assert.AreEqual(PurchaseLine."Planned Receipt Date", PurchaseLine."Requested Receipt Date", ExistingPurchaseLineRequestedReceiptDateAssertMsg);
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date", PurchaseLine."Expected Receipt Date", ExistingPurchaseLineExpectedReceiptDateAssertMsg);
        Assert.AreEqual(ChangedPrice, PurchaseLine."Direct Unit Cost", ExistingPurchaseLinePriceAssertMsg);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler')]
    procedure WorksheetVendorChangeKeepsDueDate()
    var
        Item: Record Item;
        NewVendor: Record Vendor;
        ProductionOrder: Record "Production Order";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        RoutingLineAfterChange: Record "Prod. Order Routing Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        ReqJnlManagement: Codeunit ReqJnlManagement;
        SubcSubcontractingWorksheet: TestPage "Subc. Subcontracting Worksheet";
        BaselineDueDate: Date;
        ExpectedOrderDate: Date;
    begin
        // [SCENARIO 654803] Changing only Vendor No. on the worksheet keeps the routing-based Due Date.
        Initialize();

        // [GIVEN] A calculated worksheet line for a multi-day subcontracting operation and another subcontractor.
        CreateSubcontractingOrderDateScenario(Item, ProductionOrder, ProdOrderRoutingLine, ExpectedOrderDate);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        SubcontractingMgmtLibrary.CalculateSubcontractsAndFindReqLine(RequisitionWkshName, ProductionOrder."No.", RequisitionLine);
        BaselineDueDate := RequisitionLine."Due Date";
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date", BaselineDueDate, WorksheetDueDateAssertMsg);
        NewVendor.Get(LibraryMfgManagement.CreateSubcontractorWithCurrency(''));

        // [WHEN] Change the worksheet vendor and decline the operation subcontractor change.
        SubcSubcontractingWorksheet.Trap();
        ReqJnlManagement.TemplateSelectionFromBatch(RequisitionWkshName);
        SubcSubcontractingWorksheet.GoToRecord(RequisitionLine);
        SubcSubcontractingWorksheet."Vendor No.".SetValue(NewVendor."No.");
        SubcSubcontractingWorksheet.Close();

        // [THEN] Only the worksheet vendor changes, not the due date, subcontractor or routing schedule.
        Assert.AreEqual(
            StrSubstNo(ChangeRoutingVendorQst, ProdOrderRoutingLine."Operation No.", ProductionOrder."No.", RequisitionLine."Vendor No.", NewVendor."No."),
            LibraryVariableStorage.DequeueText(), 'Unexpected worksheet confirmation.');
        LibraryVariableStorage.AssertEmpty();
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.AreEqual(NewVendor."No.", RequisitionLine."Vendor No.", VendorChangeVendorAssertMsg);
        Assert.AreEqual(BaselineDueDate, RequisitionLine."Due Date", VendorChangeDueDateAssertMsg);
        RoutingLineAfterChange.Get(
            ProdOrderRoutingLine.Status, ProdOrderRoutingLine."Prod. Order No.", ProdOrderRoutingLine."Routing Reference No.",
            ProdOrderRoutingLine."Routing No.", ProdOrderRoutingLine."Operation No.");
        Assert.AreEqual(ProdOrderRoutingLine."Subc. Subcontractor No.", RoutingLineAfterChange."Subc. Subcontractor No.", 'The operation subcontractor must not change.');
        Assert.AreEqual(ProdOrderRoutingLine."Starting Date-Time", RoutingLineAfterChange."Starting Date-Time", VendorChangeRoutingScheduleAssertMsg);
        Assert.AreEqual(ProdOrderRoutingLine."Ending Date-Time", RoutingLineAfterChange."Ending Date-Time", VendorChangeRoutingScheduleAssertMsg);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. Pricing Test");
        LibrarySetupStorage.Restore();

        SubcontractingMgmtLibrary.Initialize();
        SubcontractingMgmtLibrary.UpdateSubMgmtSetup_ComponentAtLocation("Components at Location"::Purchase);
        LibraryMfgManagement.CreateSubcontractingReqWkshTemplateAndNameAndUpdateSetup();
        LibraryVariableStorage.Clear();

        LibraryMfgManagement.Initialize();

        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. Pricing Test");

        SubSetupLibrary.InitSetupFields();
        LibraryERMCountryData.CreateVATData();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Pricing Test");
    end;

    [Test]
    [HandlerFunctions('DetailedCalculationRequestPageHandler')]
    procedure DetailedCalculationReportUsesSubcontractorPricing()
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        SubcontractorPrice: Record "Subcontractor Price";
        BaseTierPriceAmount: Decimal;
        LotSizeTierPriceAmount: Decimal;
        WorkCenterDirectCost: Decimal;
        XmlParameters: Text;
    begin
        // [SCENARIO 638464] Report "Detailed Calculation" must use subcontractor pricing for
        // work centers with a subcontractor when the Subcontracting app is installed, via
        // the OnAfterGetRecordRoutingLineOnBeforeCalcRoutingCostPerUnit event.
        Initialize();

        // [GIVEN] Item with a routing that has a single Work Center operation.
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        WorkCenterDirectCost := 50;
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Direct Unit Cost", WorkCenterDirectCost);
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Validate("Unit Cost", WorkCenterDirectCost);
        WorkCenter.Modify(true);

        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingLine.Validate("Run Time", 1);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        Item.Validate("Routing No.", RoutingHeader."No.");
        Item.Validate("Lot Size", 10);
        Item.Modify(true);

        // [GIVEN] Subcontractor prices of 300 for quantity one and 200 for quantity ten.
        BaseTierPriceAmount := 300;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 1, '');
        SubcontractorPrice.Validate("Direct Unit Cost", BaseTierPriceAmount);
        SubcontractorPrice.Modify(true);
        LotSizeTierPriceAmount := 200;
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), Item."Base Unit of Measure", 10, '');
        SubcontractorPrice.Validate("Direct Unit Cost", LotSizeTierPriceAmount);
        SubcontractorPrice.Modify(true);

        // [WHEN] Run the "Detailed Calculation" report (BaseApp 99000756) for this item.
        Commit();
        Item.SetRecFilter();
        XmlParameters := Report.RunRequestPage(Report::"Detailed Calculation");
        LibraryReportDataset.RunReportAndLoad(Report::"Detailed Calculation", Item, XmlParameters);

        // [THEN] The ProdUnitCost in the report dataset equals the quantity-ten price (200),
        // not the quantity-one price (300) or the Work Center's generic Direct Unit Cost (50).
        LibraryReportDataset.AssertElementWithValueExists('ProdUnitCost', LotSizeTierPriceAmount);
    end;

    local procedure CreateLotSizePricingScenario(var Item: Record Item; LotSize: Decimal; BlankPriceUOM: Boolean)
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        PriceUOMCode: Code[10];
    begin
        CreateItemVendorAndSubcontractingWorkCenter(Item, Vendor, WorkCenter);
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Units);
        WorkCenter.Validate("Direct Unit Cost", 50);
        WorkCenter.Validate("Specific Unit Cost", false);
        WorkCenter.Modify(true);

        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingLine.Validate("Lot Size", 1);
        RoutingLine.Validate("Setup Time", 0);
        RoutingLine.Validate("Run Time", 1);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);

        Item.Validate("Costing Method", Item."Costing Method"::Standard);
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Validate("Routing No.", RoutingHeader."No.");
        Item.Validate("Lot Size", LotSize);
        Item.Validate("Indirect Cost %", 0);
        Item.Validate("Overhead Rate", 0);
        Item.Validate("Scrap %", 0);
        Item.Modify(true);

        PriceUOMCode := Item."Base Unit of Measure";
        if BlankPriceUOM then
            PriceUOMCode := '';
        CreateLotSizePriceTier(Item, Vendor, WorkCenter, PriceUOMCode, 1, 30);
        CreateLotSizePriceTier(Item, Vendor, WorkCenter, PriceUOMCode, 10, 20);
    end;

    local procedure CreateLotSizePriceTier(Item: Record Item; Vendor: Record Vendor; WorkCenter: Record "Work Center"; PriceUOMCode: Code[10]; MinimumQuantity: Decimal; DirectUnitCost: Decimal)
    var
        SubcontractorPrice: Record "Subcontractor Price";
    begin
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", Vendor."No.", Item."No.", '', '', WorkDate(), PriceUOMCode, MinimumQuantity, '');
        SubcontractorPrice.Validate("Direct Unit Cost", DirectUnitCost);
        SubcontractorPrice.Modify(true);
    end;

    local procedure AddSetupCostRoutingOperation(Item: Record Item)
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
    begin
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Time);
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Validate("Direct Unit Cost", 10);
        WorkCenter.Validate("Specific Unit Cost", false);
        WorkCenter.Modify(true);

        RoutingHeader.Get(Item."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::New);
        RoutingHeader.Modify(true);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '20', RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingLine.Validate("Setup Time Unit of Meas. Code", WorkCenter."Unit of Measure Code");
        RoutingLine.Validate("Run Time Unit of Meas. Code", WorkCenter."Unit of Measure Code");
        RoutingLine.Validate("Lot Size", 1);
        RoutingLine.Validate("Concurrent Capacities", 1);
        RoutingLine.Validate("Setup Time", 1);
        RoutingLine.Validate("Run Time", 0);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure VerifyLotSizeStandardCost(var Item: Record Item; ExpectedSubcontractedCost: Decimal; ExpectedStandardCost: Decimal)
    begin
        Item.Get(Item."No.");
        Assert.AreEqual(
            ExpectedSubcontractedCost, Item."Rolled-up Subcontracted Cost",
            'Rolled-up subcontracted cost must use the price tier for the item lot size.');
        Assert.AreEqual(
            ExpectedStandardCost, Item."Standard Cost",
            'Standard cost must combine the lot-size subcontractor price with setup cost per unit.');
    end;

    [StrMenuHandler]
    procedure StandardCostLevelSelectionHandler(Options: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := 1;
    end;

    [RequestPageHandler]
    procedure DetailedCalculationRequestPageHandler(var DetailedCalculationRequestPage: TestRequestPage "Detailed Calculation")
    begin
        // Empty handler used to close the request page. We use default settings.
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        case true of
            Question.Contains('Do you really want to change Inventory Account although value entries exist?'),
            Question.Contains('Do you want to create a production order from'),
            Question.Contains('Do you really want to change Inventory Account (Interim) although value entries exist?'):
                Reply := true;
            else
                Reply := false;
        end;
    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibraryReportDataset: Codeunit "Library - Report Dataset";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        IsInitialized: Boolean;
        Subcontracting: Boolean;
        UnitCostCalculation: Option Time,Units;
        WorksheetDirectUnitCostErr: Label 'The worksheet Direct Unit Cost must include Run Time for a time-based subcontractor price.';
        CarriedOutPurchaseLineDirectUnitCostErr: Label 'The carried-out purchase line Direct Unit Cost must include Run Time for a time-based subcontractor price.';
        AutomaticPurchaseLineRepricingErr: Label 'Automatic purchase-line repricing must include Run Time for a time-based subcontractor price.';
        DirectlyCreatedPurchaseLineDirectUnitCostErr: Label 'The directly created purchase line Direct Unit Cost must include Run Time for a time-based subcontractor price.';
        TimeBasedMinimumAmountErr: Label 'Standard costing and purchase pricing must apply the Minimum Amount before the time factor.';
        TimeBasedCurrencyRoundingErr: Label 'The time-based Direct Unit Cost must be rounded with the purchase-line currency precision.';
        TimeBasedProdLineScrapErr: Label 'The time-based Direct Unit Cost must include production-line scrap.';
        ChangedLeadTimeOrderDateAssertMsg: Label 'The changed lead time must move the Order Date earlier.';
        ExistingPurchaseLineActionAssertMsg: Label 'The existing purchase line must be eligible for a change or reschedule action.';
        ExistingPurchaseLineExpectedReceiptDateAssertMsg: Label 'The existing purchase line Expected Receipt Date must equal the routing operation Ending Date.';
        ExistingPurchaseLineOrderDateAssertMsg: Label 'The existing purchase line Order Date must use the changed lead time before the routing starts.';
        ExistingPurchaseLinePriceAssertMsg: Label 'The existing purchase line must use the price valid on its final Order Date.';
        ExistingPurchaseLineRequestedReceiptDateAssertMsg: Label 'The existing purchase line Requested Receipt Date must equal its Planned Receipt Date.';
        InitialWorksheetPriceAssertMsg: Label 'The initial worksheet line must use the price valid on its Order Date.';
        ItemVendorLeadTimePrecedenceAssertMsg: Label 'Item Vendor lead time must take precedence over Vendor lead time.';
        PurchaseLineExpectedReceiptDateAssertMsg: Label 'The purchase line Expected Receipt Date must equal the routing operation Ending Date.';
        PurchaseLineLeadTimeOrderDateAssertMsg: Label 'The purchase line Order Date must account for purchase lead time before the routing starts.';
        PurchaseLineOrderDateAssertMsg: Label 'The purchase line Order Date must equal the worksheet Order Date.';
        PurchaseLineRequestedReceiptDateAssertMsg: Label 'The purchase line Requested Receipt Date must equal its Planned Receipt Date.';
        RecalculatedWorksheetOrderDateAssertMsg: Label 'The recalculated worksheet Order Date must use the changed lead time before the routing start.';
        RecalculatedWorksheetPriceAssertMsg: Label 'The recalculated worksheet line must use the price valid on its changed Order Date.';
        RoutingOperationSpansMultipleDaysAssertMsg: Label 'The test requires a routing operation that spans multiple days.';
        WorksheetDueDateAssertMsg: Label 'The worksheet Due Date must equal the routing operation Ending Date.';
        WorksheetOrderDateAssertMsg: Label 'The worksheet Order Date must account for purchase lead time before the routing starts.';
        VendorChangeDueDateAssertMsg: Label 'Changing only the vendor must not change the worksheet Due Date.';
        VendorChangeRoutingScheduleAssertMsg: Label 'Changing the worksheet vendor must not change the production routing schedule.';
        VendorChangeVendorAssertMsg: Label 'The worksheet vendor must be the changed vendor.';
        ChangeRoutingVendorQst: Label 'Do you want to update the subcontractor on operation %1 of production order %2 from %3 to %4?', Comment = '%1 = operation number, %2 = production order number, %3 = previous vendor number, %4 = new vendor number';
}
