// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Costing;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;

codeunit 20508 "Subc. Price Management"
{
    var
        ManufacturingSetup: Record "Manufacturing Setup";
#if not CLEAN28
#pragma warning disable AL0432
        SubcFeatureFlagHandler: Codeunit "Subc. Feature Flag Handler";
#pragma warning restore AL0432
#endif

    procedure ApplySubcontractorPricingToProdOrderRouting(var ProdOrderLine: Record "Prod. Order Line"; var RoutingLine: Record "Routing Line"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    var
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if not ManufacturingSetup.Get() then
            exit;

        if ProdOrderRoutingLine.Type <> "Capacity Type Routing"::"Work Center" then
            exit;

        WorkCenter.Get(ProdOrderRoutingLine."Work Center No.");

        if WorkCenter."Subcontractor No." = '' then
            exit;

        SetSubcontractorPriceForPriceCalculation(
                SubcontractorPrice,
                WorkCenter."Subcontractor No.",
                ProdOrderLine."Item No.",
                ProdOrderLine."Variant Code",
                ProdOrderRoutingLine."Standard Task Code",
                WorkCenter."No.",
                ProdOrderLine."Unit of Measure Code",
                WorkDate());

        SetRoutingPriceListCost(
          SubcontractorPrice,
          WorkCenter,
          ProdOrderRoutingLine."Direct Unit Cost",
          ProdOrderRoutingLine."Indirect Cost %",
          ProdOrderRoutingLine."Overhead Rate",
          ProdOrderRoutingLine."Unit Cost per",
          ProdOrderRoutingLine."Unit Cost Calculation",
          ProdOrderLine.Quantity,
          ProdOrderLine."Qty. per Unit of Measure",
          ProdOrderLine."Quantity (Base)");
    end;

    procedure ApplySubcontractorPricingToPlanningRouting(var RequisitionLine: Record "Requisition Line"; var RoutingLine: Record "Routing Line"; var PlanningRoutingLine: Record "Planning Routing Line")
    var
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if not ManufacturingSetup.Get() then
            exit;

        if RoutingLine.Type <> "Capacity Type Routing"::"Work Center" then
            exit;

        WorkCenter.Get(RoutingLine."Work Center No.");

        if WorkCenter."Subcontractor No." = '' then
            exit;

        SetSubcontractorPriceForPriceCalculation(
            SubcontractorPrice,
            WorkCenter."Subcontractor No.",
            RequisitionLine."No.",
            RequisitionLine."Variant Code",
            PlanningRoutingLine."Standard Task Code",
            WorkCenter."No.",
            RequisitionLine."Unit of Measure Code",
            RequisitionLine."Order Date");

        SetRoutingPriceListCost(
          SubcontractorPrice,
          WorkCenter,
          PlanningRoutingLine."Direct Unit Cost",
          PlanningRoutingLine."Indirect Cost %",
          PlanningRoutingLine."Overhead Rate",
          PlanningRoutingLine."Unit Cost per",
          PlanningRoutingLine."Unit Cost Calculation",
          RequisitionLine.Quantity,
          RequisitionLine."Qty. per Unit of Measure",
          RequisitionLine."Quantity (Base)");

        PlanningRoutingLine.Validate("Direct Unit Cost");

        PlanningRoutingLine.UpdateDatetime();
    end;

    procedure CalcStandardCostOnAfterCalcRtngLineCost(RoutingLine: Record "Routing Line"; MfgItemQtyBase: Decimal; var SLSub: Decimal)
    var
        Item: Record Item;
        WorkCenter: Record "Work Center";
        SubcSessionState: Codeunit "Subc. Session State";
        ItemRecordID: RecordId;
        RecRef: RecordRef;
        CalculationDate: Date;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if RoutingLine.Type <> "Capacity Type Routing"::"Work Center" then
            exit;

        if RoutingLine."No." = '' then
            exit;

        WorkCenter.SetLoadFields("Subcontractor No.");
        if not WorkCenter.Get(RoutingLine."No.") then
            exit;

        if WorkCenter."Subcontractor No." = '' then
            exit;

        SubcSessionState.GetRecordID('OnBeforeCalcRoutingLineCosts', ItemRecordID);
        if ItemRecordID.TableNo() <> 0 then
            RecRef := ItemRecordID.GetRecord()
        else begin
            SubcSessionState.GetRecordID('OnCalcMfgItemOnBeforeCalcRtngCost', ItemRecordID);
            if ItemRecordID.TableNo() = 0 then
                exit;
            RecRef := ItemRecordID.GetRecord()
        end;

        RecRef.SetTable(Item);
        Item.SetLoadFields("Lot Size", "Base Unit of Measure");
        Item.Get(Item."No.");
        CalculationDate := SubcSessionState.GetDate('OnAfterSetProperties');
        if CalculationDate = 0D then
            CalculationDate := WorkDate();

        CalcStandardCostOnAfterCalcRtngLineCost(RoutingLine, MfgItemQtyBase, Item, CalculationDate, SLSub);

        SubcSessionState.ClearAllDictionariesForKey('OnBeforeCalcRoutingLineCosts');
        SubcSessionState.ClearAllDictionariesForKey('OnCalcMfgItemOnBeforeCalcRtngCost');
    end;

    internal procedure CalcStandardCostOnAfterCalcRtngLineCost(RoutingLine: Record "Routing Line"; MfgItemQtyBase: Decimal; Item: Record Item; CalculationDate: Date; var SLSub: Decimal)
    var
        MfgCostCalculationMgt: Codeunit "Mfg. Cost Calculation Mgt.";
        CostTime: Decimal;
        DirectUnitCost: Decimal;
        IndirCostPct: Decimal;
        OvhdRate: Decimal;
        UnitCost: Decimal;
        UnitCostCalculationType: Enum "Unit Cost Calculation Type";
    begin
        UnitCost := RoutingLine."Unit Cost per";
        CalcRtngCostPerUnit(RoutingLine."No.", DirectUnitCost, IndirCostPct, OvhdRate, UnitCost, UnitCostCalculationType, Item, RoutingLine."Standard Task Code", CalculationDate);

        ManufacturingSetup.SetLoadFields("Cost Incl. Setup");
        ManufacturingSetup.Get();

        CostTime :=
          MfgCostCalculationMgt.CalculateCostTime(
            MfgItemQtyBase,
            RoutingLine."Setup Time", RoutingLine."Setup Time Unit of Meas. Code",
            RoutingLine."Run Time", RoutingLine."Run Time Unit of Meas. Code", RoutingLine."Lot Size",
            RoutingLine."Scrap Factor % (Accumulated)", RoutingLine."Fixed Scrap Qty. (Accum.)",
            RoutingLine."Work Center No.", UnitCostCalculationType, ManufacturingSetup."Cost Incl. Setup",
            RoutingLine."Concurrent Capacities");
        SLSub := (CostTime * DirectUnitCost);
    end;

    local procedure CalcRtngCostPerUnit(No: Code[20]; var DirUnitCost: Decimal; var IndirCostPct: Decimal; var OvhdRate: Decimal; var UnitCost: Decimal; var UnitCostCalculationType: Enum "Unit Cost Calculation Type"; Item: Record Item; StandardTaskCode: Code[10]; CalculationDate: Date)
    var
        SubContractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
        LotSize: Decimal;
    begin
        WorkCenter.Get(No);
        LotSize := Item."Lot Size";
        if LotSize = 0 then
            LotSize := 1;

        SetSubcontractorPriceForPriceCalculation(
            SubContractorPrice,
            WorkCenter."Subcontractor No.",
            Item."No.",
            '',
            StandardTaskCode,
            WorkCenter."No.",
            Item."Base Unit of Measure",
            CalculationDate);

        SetRoutingPriceListCost(
            SubContractorPrice,
            WorkCenter,
            DirUnitCost,
            IndirCostPct,
            OvhdRate,
            UnitCost,
            UnitCostCalculationType,
            LotSize,
            1,
            LotSize);
    end;

    procedure GetSubcPriceList(var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        GetSubcPriceList(ProdOrderRoutingLine, false);
    end;

    internal procedure GetSubcPriceList(var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; SaveOriginalCost: Boolean)
    var
        ProdOrderLine: Record "Prod. Order Line";
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
        VendorNo: Code[20];
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if (ProdOrderRoutingLine.Type <> "Capacity Type"::"Work Center") then
            exit;

        if ProdOrderRoutingLine."No." = '' then
            exit;

        WorkCenter.Get(ProdOrderRoutingLine."No.");

        if (ProdOrderRoutingLine.GetEffectiveSubcontractorNo() = '') and (ProdOrderRoutingLine."Vendor No. Subc. Price" = '') then
            exit;

        VendorNo := ProdOrderRoutingLine.GetEffectiveSubcontractorNo();
        if ProdOrderRoutingLine."Vendor No. Subc. Price" <> '' then
            VendorNo := ProdOrderRoutingLine."Vendor No. Subc. Price";

        GetLine(ProdOrderLine, ProdOrderRoutingLine);

        SetSubcontractorPriceForPriceCalculation(
            SubcontractorPrice,
            VendorNo,
            ProdOrderLine."Item No.",
            ProdOrderLine."Variant Code",
            ProdOrderRoutingLine."Standard Task Code",
            WorkCenter."No.",
            ProdOrderLine."Unit of Measure Code",
            WorkDate());

        // Repricing can overwrite both routing costs. Keep the initial cost for subsequent purchase quantity and date edits.
        if SaveOriginalCost then begin
            ProdOrderRoutingLine."Subc. Original Direct Cost" := GetOperationDirectCost(WorkCenter, ProdOrderRoutingLine."Unit Cost per");
            ProdOrderRoutingLine."Subc. Original Cost Saved" := true;
        end;

        SetRoutingPriceListCost(
            SubcontractorPrice,
            WorkCenter,
            ProdOrderRoutingLine."Direct Unit Cost",
            ProdOrderRoutingLine."Indirect Cost %",
            ProdOrderRoutingLine."Overhead Rate",
            ProdOrderRoutingLine."Unit Cost per",
            ProdOrderRoutingLine."Unit Cost Calculation",
            ProdOrderLine.Quantity,
            ProdOrderLine."Qty. per Unit of Measure",
            ProdOrderLine."Quantity (Base)");
    end;

    local procedure GetLine(var ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        ProdOrderLine.SetRange(Status, ProdOrderRoutingLine.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        ProdOrderLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        ProdOrderLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderLine.FindFirst();
    end;

    procedure SetRoutingPriceListCost(var InSubcontractorPrice: Record "Subcontractor Price"; WorkCenter: Record "Work Center"; var DirUnitCost: Decimal; var IndirCostPct: Decimal; var OvhdRate: Decimal; var UnitCost: Decimal; var UnitCostCalculationType: Enum "Unit Cost Calculation Type"; QtyUoM: Decimal; ProdQtyPerUom: Decimal; QtyBase: Decimal)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        SubcontractorPrice: Record "Subcontractor Price";
        PriceListUOM: Code[10];
        DirectCost: Decimal;
        PriceListCost: Decimal;
        PriceListQty: Decimal;
        PriceListQtyPerUOM: Decimal;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        PriceListQtyPerUOM := 0;
        PriceListQty := 0;
        PriceListCost := 0;
        DirectCost := 0;
        PriceListUOM := '';

        UnitCostCalculationType := WorkCenter."Unit Cost Calculation";
        IndirCostPct := WorkCenter."Indirect Cost %";
        OvhdRate := WorkCenter."Overhead Rate";
        DirUnitCost := GetOperationDirectCost(WorkCenter, UnitCost);
        if not WorkCenter."Specific Unit Cost" then
            UnitCost := WorkCenter."Unit Cost";

        if InSubcontractorPrice."Starting Date" = 0D then
            InSubcontractorPrice."Starting Date" := WorkDate();

        SubcontractorPrice.Reset();
        SubcontractorPrice.SetRange("Vendor No.", InSubcontractorPrice."Vendor No.");
        SubcontractorPrice.SetRange("Work Center No.", InSubcontractorPrice."Work Center No.");
        SubcontractorPrice.SetRange("Item No.", InSubcontractorPrice."Item No.");
        SubcontractorPrice.SetFilter("Variant Code", '%1|%2', InSubcontractorPrice."Variant Code", '');
        SubcontractorPrice.SetFilter("Unit of Measure Code", '%1|%2', InSubcontractorPrice."Unit of Measure Code", '');
        SubcontractorPrice.SetFilter("Standard Task Code", '%1|%2', InSubcontractorPrice."Standard Task Code", '');
        SubcontractorPrice.SetFilter("Currency Code", '%1|%2', InSubcontractorPrice."Currency Code", '');
        SubcontractorPrice.SetRange("Starting Date", 0D, InSubcontractorPrice."Starting Date");
        SubcontractorPrice.SetFilter("Ending Date", '>=%1|%2', InSubcontractorPrice."Starting Date", 0D);
        if SubcontractorPrice.FindLast() then begin
            if SubcontractorPrice."Unit of Measure Code" = InSubcontractorPrice."Unit of Measure Code" then begin
                PriceListQtyPerUOM := ProdQtyPerUom;
                PriceListQty := QtyUoM;
                PriceListUOM := SubcontractorPrice."Unit of Measure Code";
            end else
                GetUOMPrice(InSubcontractorPrice."Item No.", QtyBase, SubcontractorPrice, PriceListUOM, PriceListQtyPerUOM, PriceListQty);

            GetPriceByUOM(SubcontractorPrice, PriceListQty, PriceListCost);
            if PriceListCost <> 0 then begin
                ConvertPriceToUOM(InSubcontractorPrice."Unit of Measure Code", ProdQtyPerUom, PriceListUOM, PriceListQtyPerUOM, PriceListCost, DirectCost);
                if SubcontractorPrice."Currency Code" <> '' then
                    ConvertPriceFromCurrency(SubcontractorPrice."Currency Code", InSubcontractorPrice."Starting Date", DirectCost);
                GeneralLedgerSetup.Get();
                DirectCost := Round(DirectCost, GeneralLedgerSetup."Unit-Amount Rounding Precision");
                DirUnitCost := DirectCost;
                UnitCost := (DirUnitCost * (1 + IndirCostPct / 100) + OvhdRate);
            end;
        end;
    end;

    local procedure GetOperationDirectCost(WorkCenter: Record "Work Center"; UnitCost: Decimal): Decimal
    begin
        if WorkCenter."Specific Unit Cost" then
            exit((UnitCost - WorkCenter."Overhead Rate") / (1 + WorkCenter."Indirect Cost %" / 100));
        exit(WorkCenter."Direct Unit Cost");
    end;

    local procedure GetUOMPrice(ItemNo: Code[20]; QtyBase: Decimal; SubcontractorPrice: Record "Subcontractor Price"; var PriceListUOM: Code[10]; var PriceListQtyPerUOM: Decimal; var PriceListQty: Decimal)
    var
        Item: Record Item;
        UnitofMeasureManagement: Codeunit "Unit of Measure Management";
    begin
        Item.SetLoadFields("Base Unit of Measure");
        Item.Get(ItemNo);
        PriceListQtyPerUOM := UnitofMeasureManagement.GetQtyPerUnitOfMeasure(Item, SubcontractorPrice."Unit of Measure Code");

        if (PriceListQtyPerUOM = 1) and (SubcontractorPrice."Unit of Measure Code" = '') then
            PriceListUOM := Item."Base Unit of Measure"
        else
            PriceListUOM := SubcontractorPrice."Unit of Measure Code";

        PriceListQty := QtyBase / PriceListQtyPerUOM;
    end;

    local procedure GetPriceByUOM(var SubcontractorPrice: Record "Subcontractor Price"; PriceListQty: Decimal; var PriceListCost: Decimal): Boolean
    begin
        SubcontractorPrice.SetRange("Minimum Quantity", 0, PriceListQty);
        SubcontractorPrice.SetRange("Unit of Measure Code", SubcontractorPrice."Unit of Measure Code");
        if not SubcontractorPrice.FindLast() then
            exit(false);

        PriceListCost := SubcontractorPrice."Direct Unit Cost";
        if (PriceListCost <> 0) and (PriceListQty <> 0) then
            if (PriceListCost * PriceListQty) < SubcontractorPrice."Minimum Amount" then
                PriceListCost := SubcontractorPrice."Minimum Amount" / PriceListQty;
        exit(true);
    end;

    procedure ConvertPriceToUOM(ProdUOM: Code[10]; ProdQtyPerUoM: Decimal; PriceListUOM: Code[10]; PriceListQtyPerUOM: Decimal; PriceListCost: Decimal; var DirectCost: Decimal)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if ProdUOM <> PriceListUOM then begin
            DirectCost := PriceListCost / PriceListQtyPerUOM;
            DirectCost := DirectCost * ProdQtyPerUoM;
        end else
            DirectCost := PriceListCost;
    end;

    local procedure ConvertPriceToCurrency(TargetCurrencyCode: Code[10]; PriceListCurrencyCode: Code[10]; PriceListCost: Decimal; var DirectCost: Decimal)
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        GeneralLedgerSetup: Record "General Ledger Setup";
        UnitAmtRngPrecision: Decimal;
    begin
        if TargetCurrencyCode = '' then begin
            GeneralLedgerSetup.SetLoadFields("Unit-Amount Rounding Precision");
            GeneralLedgerSetup.Get();
            UnitAmtRngPrecision := GeneralLedgerSetup."Unit-Amount Rounding Precision";
        end else begin
            Currency.SetLoadFields("Unit-Amount Rounding Precision");
            Currency.Get(TargetCurrencyCode);
            Currency.TestField("Unit-Amount Rounding Precision");
            UnitAmtRngPrecision := Currency."Unit-Amount Rounding Precision";
        end;

        case true of
            TargetCurrencyCode = PriceListCurrencyCode:
                DirectCost := Round(DirectCost, UnitAmtRngPrecision);
            (TargetCurrencyCode <> '') and (PriceListCurrencyCode = ''):
                DirectCost := CurrencyExchangeRate.ExchangeAmtLCYToFCY(
                    WorkDate(), TargetCurrencyCode, PriceListCost,
                    CurrencyExchangeRate.ExchangeRate(WorkDate(), TargetCurrencyCode));
            (TargetCurrencyCode = '') and (PriceListCurrencyCode <> ''):
                DirectCost := CurrencyExchangeRate.ExchangeAmtFCYToLCY(
                    WorkDate(), PriceListCurrencyCode, PriceListCost,
                    CurrencyExchangeRate.ExchangeRate(WorkDate(), PriceListCurrencyCode));
            (TargetCurrencyCode <> '') and (PriceListCurrencyCode <> ''):
                DirectCost := CurrencyExchangeRate.ExchangeAmtFCYToFCY(
                    WorkDate(), PriceListCurrencyCode, TargetCurrencyCode, PriceListCost);
        end;

        DirectCost := Round(DirectCost, UnitAmtRngPrecision);
    end;

    local procedure ConvertPriceFromCurrency(CurrencyCode: Code[10]; OrderDate: Date; var DirectCost: Decimal)
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
    begin
        Currency.Get(CurrencyCode);
        DirectCost := CurrencyExchangeRate.ExchangeAmtFCYToLCY(
            OrderDate, CurrencyCode, DirectCost,
            CurrencyExchangeRate.ExchangeRate(OrderDate, CurrencyCode));
    end;

    procedure GetSubcPriceForReqLine(var RequisitionLine: Record "Requisition Line"; FixedUOM: Code[10])
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        SubcontractorPrice: Record "Subcontractor Price";
        PriceListUOM: Code[10];
        OrderDate: Date;
        CostFactor: Decimal;
        DirectCost: Decimal;
        PriceListCost: Decimal;
        PriceListQty: Decimal;
        PriceListQtyPerUOM: Decimal;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        OrderDate := RequisitionLine."Order Date";
        if OrderDate = 0D then
            OrderDate := WorkDate();

        SubcontractorPrice.SetRange("Vendor No.", RequisitionLine."Vendor No.");
        SubcontractorPrice.SetRange("Work Center No.", RequisitionLine."Work Center No.");
        SubcontractorPrice.SetRange("Item No.", RequisitionLine."No.");
        SubcontractorPrice.SetFilter("Variant Code", '%1|%2', RequisitionLine."Variant Code", '');
        if FixedUOM <> '' then
            SubcontractorPrice.SetRange("Unit of Measure Code", FixedUOM)
        else
            if RequisitionLine."Unit of Measure Code" <> '' then
                SubcontractorPrice.SetFilter("Unit of Measure Code", '%1|%2', RequisitionLine."Unit of Measure Code", '');
        SubcontractorPrice.SetFilter("Standard Task Code", '%1|%2', RequisitionLine."Subc. Standard Task Code", '');
        SubcontractorPrice.SetFilter("Currency Code", '%1|%2', RequisitionLine."Currency Code", '');
        SubcontractorPrice.SetRange("Starting Date", 0D, OrderDate);
        SubcontractorPrice.SetFilter("Ending Date", '>=%1|%2', OrderDate, 0D);

        OnGetSubcPriceForReqLineOnAfterSetFilters(SubcontractorPrice, RequisitionLine, FixedUOM);

        if SubcontractorPrice.FindLast() then begin
            if SubcontractorPrice."Unit of Measure Code" = RequisitionLine."Unit of Measure Code" then begin
                PriceListQtyPerUOM := RequisitionLine.GetQuantityForUOM();
                PriceListQty := RequisitionLine.Quantity;
                PriceListUOM := RequisitionLine."Unit of Measure Code";
            end else
                GetUOMPrice(RequisitionLine."No.", RequisitionLine.GetQuantityBase(), SubcontractorPrice, PriceListUOM, PriceListQtyPerUOM, PriceListQty);

            CostFactor := 1;
            if RequisitionLine."Prod. Order No." <> '' then begin
                GetProdOrderRtngLine(
                    RequisitionLine."Prod. Order No.", RequisitionLine."Routing Reference No.",
                    RequisitionLine."Routing No.", RequisitionLine."Operation No.", ProdOrderRoutingLine);
                CostFactor := GetOperationCostFactor(ProdOrderRoutingLine);
            end;

            if not GetPriceByUOM(SubcontractorPrice, PriceListQty, PriceListCost) then begin
                RequisitionLine."Subc. Pricelist Cost" := 0;
                RequisitionLine."Subc. UoM for Pricelist" := '';
                RequisitionLine."Base UM Qty/PL UM Qty" := 1;
                RequisitionLine."PL UM Qty/Base UM Qty" := 1;
            end else begin
                PriceListCost *= CostFactor;
                if PriceListCost <> 0 then begin
                    ConvertPriceToUOM(RequisitionLine."Unit of Measure Code", RequisitionLine.GetQuantityForUOM(), PriceListUOM, PriceListQtyPerUOM, PriceListCost, DirectCost);
                    ConvertPriceToCurrency(RequisitionLine."Currency Code", SubcontractorPrice."Currency Code", PriceListCost, DirectCost);
                end;
                RequisitionLine."Direct Unit Cost" := DirectCost;
                RequisitionLine."Subc. Pricelist Cost" := PriceListCost;
                RequisitionLine."Subc. UoM for Pricelist" := PriceListUOM;
                RequisitionLine."Base UM Qty/PL UM Qty" := PriceListQtyPerUOM;
                if RequisitionLine."Base UM Qty/PL UM Qty" = 0 then
                    RequisitionLine."Base UM Qty/PL UM Qty" := 1;
                if RequisitionLine."Unit of Measure Code" = RequisitionLine."Subc. UoM for Pricelist" then
                    RequisitionLine."PL UM Qty/Base UM Qty" := RequisitionLine.Quantity
                else
                    RequisitionLine."PL UM Qty/Base UM Qty" := RequisitionLine.GetQuantityBase() / RequisitionLine."Base UM Qty/PL UM Qty";
                if RequisitionLine."PL UM Qty/Base UM Qty" = 0 then
                    RequisitionLine."PL UM Qty/Base UM Qty" := 1;
            end;

            OnAfterGetSubcPriceForReqLine(SubcontractorPrice, RequisitionLine, FixedUOM, CostFactor, DirectCost, PriceListCost, PriceListQty, PriceListQtyPerUOM);
        end;
    end;

    internal procedure GetAutomaticSubcCostForReqLine(RequisitionLine: Record "Requisition Line"): Decimal
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        exit(GetAutomaticSubcCostForReqLine(RequisitionLine, ProdOrderRoutingLine));
    end;

    internal procedure SetRoutingPriceLoadFields(var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        ProdOrderRoutingLine.SetLoadFields(
            "Standard Task Code", Type, "Unit Cost Calculation", "Direct Unit Cost",
            "Subc. Original Direct Cost", "Subc. Original Cost Saved",
            "Expected Operation Cost Amt.", "Expected Capacity Ovhd. Cost", "Subc. Subcontractor No.", "Vendor No. Subc. Price",
            "Overhead Rate", "Work Center No.", "Setup Time", "Setup Time Unit of Meas. Code", "Run Time", "Run Time Unit of Meas. Code",
            "Lot Size", "Scrap Factor % (Accumulated)", "Fixed Scrap Qty. (Accum.)", "Concurrent Capacities");
    end;

    internal procedure GetAutomaticSubcCostForReqLine(RequisitionLine: Record "Requisition Line"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Decimal
    begin
        SetRoutingPriceLoadFields(ProdOrderRoutingLine);
        GetProdOrderRtngLine(
            RequisitionLine."Prod. Order No.", RequisitionLine."Routing Reference No.",
            RequisitionLine."Routing No.", RequisitionLine."Operation No.", ProdOrderRoutingLine);
        ProdOrderRoutingLine.TestField(Type, "Capacity Type"::"Work Center");
        RequisitionLine."Direct Unit Cost" := GetNonPriceListDirectCost(ProdOrderRoutingLine);
        GetSubcPriceForReqLine(RequisitionLine, '');
        exit(RequisitionLine."Direct Unit Cost");
    end;

    // A requisition line cost is automatic when it equals either the price-aware calculated cost or the calculated fallback cost
    // that the worksheet used before a subcontractor price became valid for the line's order date.
    internal procedure IsAutomaticSubcCostForReqLine(RequisitionLine: Record "Requisition Line"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Boolean
    var
        AutomaticCost: Decimal;
    begin
        AutomaticCost := GetAutomaticSubcCostForReqLine(RequisitionLine, ProdOrderRoutingLine);
        if RequisitionLine."Direct Unit Cost" = AutomaticCost then
            exit(true);

        exit(RequisitionLine."Direct Unit Cost" = GetNonPriceListDirectCost(ProdOrderRoutingLine));
    end;

    procedure GetSubcPriceForPurchLine(var PurchaseLine: Record "Purchase Line")
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        GetSubcPriceForPurchLine(PurchaseLine, ProdOrderRoutingLine);
    end;

    // ProdOrderRoutingLine can be pre-populated by the caller (e.g. from a prior GetAutomaticSubcCostForReqLine call
    // for the same operation) to avoid re-reading the same Prod. Order Routing Line record.
    procedure GetSubcPriceForPurchLine(var PurchaseLine: Record "Purchase Line"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    var
        SubcontractingManagement: Codeunit "Subcontracting Management";
        OrderDate: Date;
        DirectCost: Decimal;
        CostFactor: Decimal;
        IsWizardOperation: Boolean;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        OrderDate := PurchaseLine."Order Date";
        if OrderDate = 0D then
            OrderDate := WorkDate();

        if not IsProdOrderRoutingLineForPurchLine(ProdOrderRoutingLine, PurchaseLine) then begin
            SetRoutingPriceLoadFields(ProdOrderRoutingLine);
            GetProdOrderRtngLine(
                PurchaseLine."Prod. Order No.", PurchaseLine."Routing Reference No.",
                PurchaseLine."Routing No.", PurchaseLine."Operation No.", ProdOrderRoutingLine);
        end;

        IsWizardOperation := SubcontractingManagement.IsPurchaseWizardOperation(ProdOrderRoutingLine);
        if IsWizardOperation then
            CostFactor := GetWizardCostFactorAndUpdateOverhead(PurchaseLine, ProdOrderRoutingLine);

        if not TryGetSubcPriceListCostForPurchLine(PurchaseLine, OrderDate, DirectCost, ProdOrderRoutingLine, IsWizardOperation, CostFactor) then begin
            ProdOrderRoutingLine.TestField(Type, "Capacity Type"::"Work Center");
            if IsWizardOperation then begin
                // The wizard produces in base units but retains the purchase unit even after clearing base supply.
                if ProdOrderRoutingLine."Subc. Original Cost Saved" then
                    DirectCost := ProdOrderRoutingLine."Subc. Original Direct Cost"
                else
                    DirectCost := ProdOrderRoutingLine."Direct Unit Cost";
                DirectCost := DirectCost * CostFactor * PurchaseLine.GetQuantityPerUOM();
                ConvertWizardCostToDocumentPrice(PurchaseLine, '', DirectCost);
            end else
                DirectCost := GetNonPriceListDirectCost(ProdOrderRoutingLine);
        end;

        PurchaseLine."Direct Unit Cost" := DirectCost;
        PurchaseLine.Validate("Line Discount %");
    end;

    local procedure GetWizardCostFactorAndUpdateOverhead(var PurchaseLine: Record "Purchase Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line") CostFactor: Decimal
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        ProdOrderLine: Record "Prod. Order Line";
        BaseQuantity: Decimal;
    begin
        if ProdOrderRoutingLine."Unit Cost Calculation" <> ProdOrderRoutingLine."Unit Cost Calculation"::Time then
            exit(1);

        // Purchase validation reprices before the production quantity is synchronized. Use the new base output for both costs.
        BaseQuantity := PurchaseLine.GetQuantityBase();
        ProdOrderLine.SetLoadFields("Scrap %");
        ProdOrderLine.Get(ProdOrderRoutingLine.Status, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.");
        CostFactor := CalculateTimePerOutput(ProdOrderRoutingLine, BaseQuantity, ProdOrderLine."Scrap %", BaseQuantity);
        GeneralLedgerSetup.Get();
        // Purchase Line.GetOverheadRateFCY applies the purchase unit factor itself.
        PurchaseLine."Overhead Rate" := Round(ProdOrderRoutingLine."Overhead Rate" * CostFactor, GeneralLedgerSetup."Unit-Amount Rounding Precision");
    end;

    local procedure ConvertWizardCostToDocumentPrice(PurchaseLine: Record "Purchase Line"; PriceCurrencyCode: Code[10]; var DirectCost: Decimal)
    var
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        PurchaseHeader: Record "Purchase Header";
    begin
        Currency.Initialize(PurchaseLine."Currency Code");
        PurchaseHeader.SetLoadFields("Currency Factor", "Prices Including VAT");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        if (PriceCurrencyCode = '') and (PurchaseLine."Currency Code" <> '') then begin
            PurchaseHeader.TestField("Currency Factor");
            DirectCost := CurrencyExchangeRate.ExchangeAmtLCYToFCY(PurchaseLine.GetDate(), PurchaseLine."Currency Code", DirectCost, PurchaseHeader."Currency Factor");
        end;
        if PurchaseHeader."Prices Including VAT" then
            DirectCost *= 1 + PurchaseLine.GetVATPct() / 100;
        DirectCost := Round(DirectCost, Currency."Unit-Amount Rounding Precision");
    end;

    local procedure TryGetSubcPriceListCostForPurchLine(PurchaseLine: Record "Purchase Line"; OrderDate: Date; var DirectCost: Decimal; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; IsWizardOperation: Boolean; CostFactor: Decimal): Boolean
    var
        SubcontractorPrice: Record "Subcontractor Price";
        PriceListUOM: Code[10];
        PriceListCost, PriceListQty, PriceListQtyPerUOM : Decimal;
    begin
        DirectCost := 0;
        SubcontractorPrice.SetRange("Vendor No.", PurchaseLine."Buy-from Vendor No.");
        SubcontractorPrice.SetRange("Work Center No.", PurchaseLine."Work Center No.");
        SubcontractorPrice.SetRange("Item No.", PurchaseLine."No.");
        SubcontractorPrice.SetFilter("Variant Code", '%1|%2', PurchaseLine."Variant Code", '');
        SubcontractorPrice.SetFilter("Unit of Measure Code", '%1|%2', PurchaseLine."Unit of Measure Code", '');
        SubcontractorPrice.SetFilter("Standard Task Code", '%1|%2', ProdOrderRoutingLine."Standard Task Code", '');
        SubcontractorPrice.SetFilter("Currency Code", '%1|%2', PurchaseLine."Currency Code", '');
        SubcontractorPrice.SetRange("Starting Date", 0D, OrderDate);
        SubcontractorPrice.SetFilter("Ending Date", '>=%1|%2', OrderDate, 0D);

        if not SubcontractorPrice.FindLast() then
            exit(false);

        if SubcontractorPrice."Unit of Measure Code" = PurchaseLine."Unit of Measure Code" then
            PriceListUOM := SubcontractorPrice."Unit of Measure Code";
        GetUOMPrice(PurchaseLine."No.", GetQuantityBase(PurchaseLine), SubcontractorPrice, PriceListUOM, PriceListQtyPerUOM, PriceListQty);
        if not IsWizardOperation then
            CostFactor := GetOperationCostFactor(ProdOrderRoutingLine);
        if not GetPriceByUOM(SubcontractorPrice, PriceListQty, PriceListCost) then
            exit(false);
        PriceListCost *= CostFactor;
        if PriceListCost = 0 then
            exit(true);

        ConvertPriceToUOM(PurchaseLine."Unit of Measure Code", PurchaseLine.GetQuantityPerUOM(), PriceListUOM, PriceListQtyPerUOM, PriceListCost, DirectCost);
        if IsWizardOperation then
            ConvertWizardCostToDocumentPrice(PurchaseLine, SubcontractorPrice."Currency Code", DirectCost)
        else
            ConvertPriceToCurrency(PurchaseLine."Currency Code", SubcontractorPrice."Currency Code", PriceListCost, DirectCost);
        exit(true);
    end;

    local procedure GetOperationCostFactor(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Decimal
    begin
        if ProdOrderRoutingLine."Unit Cost Calculation" <> ProdOrderRoutingLine."Unit Cost Calculation"::Time then
            exit(1);

        exit(GetTimeBasedOperationCostFactor(ProdOrderRoutingLine));
    end;

    local procedure GetTimeBasedOperationCostFactor(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Decimal
    var
        ProdOrderLine: Record "Prod. Order Line";
    begin
        GetLine(ProdOrderLine, ProdOrderRoutingLine);
        ProdOrderLine.CalcFields("Total Exp. Oper. Output (Qty.)");
        exit(CalculateTimePerOutput(ProdOrderRoutingLine, ProdOrderLine."Quantity (Base)", ProdOrderLine."Scrap %", ProdOrderLine."Total Exp. Oper. Output (Qty.)"));
    end;

    local procedure CalculateTimePerOutput(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; BaseQuantity: Decimal; ScrapPercent: Decimal; OutputQuantity: Decimal): Decimal
    var
        ManufacturingSetup2: Record "Manufacturing Setup";
        MfgCostCalculationMgt: Codeunit "Mfg. Cost Calculation Mgt.";
        CostTime: Decimal;
        MfgItemQtyBase: Decimal;
    begin
        if OutputQuantity = 0 then
            exit(0);

        ManufacturingSetup2.SetLoadFields("Cost Incl. Setup");
        ManufacturingSetup2.Get();
        MfgItemQtyBase := MfgCostCalculationMgt.CalcQtyAdjdForBOMScrap(BaseQuantity, ScrapPercent);
        CostTime :=
            MfgCostCalculationMgt.CalculateCostTime(
                MfgItemQtyBase,
                ProdOrderRoutingLine."Setup Time", ProdOrderRoutingLine."Setup Time Unit of Meas. Code",
                ProdOrderRoutingLine."Run Time", ProdOrderRoutingLine."Run Time Unit of Meas. Code",
                ProdOrderRoutingLine."Lot Size", ProdOrderRoutingLine."Scrap Factor % (Accumulated)",
                ProdOrderRoutingLine."Fixed Scrap Qty. (Accum.)", ProdOrderRoutingLine."Work Center No.",
                ProdOrderRoutingLine."Unit Cost Calculation", ManufacturingSetup2."Cost Incl. Setup",
                ProdOrderRoutingLine."Concurrent Capacities");
        exit(CostTime / OutputQuantity);
    end;

    local procedure GetNonPriceListDirectCost(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Decimal
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        ProdOrderLine: Record "Prod. Order Line";
    begin
        ProdOrderLine.SetLoadFields("Qty. per Unit of Measure");
        GetLine(ProdOrderLine, ProdOrderRoutingLine);
        GeneralLedgerSetup.Get();
        if ProdOrderRoutingLine."Unit Cost Calculation" = ProdOrderRoutingLine."Unit Cost Calculation"::Units then
            exit(
                Round(
                    ProdOrderRoutingLine."Direct Unit Cost" * ProdOrderLine."Qty. per Unit of Measure",
                    GeneralLedgerSetup."Unit-Amount Rounding Precision"));

        ProdOrderLine.CalcFields("Total Exp. Oper. Output (Qty.)");
        if ProdOrderLine."Total Exp. Oper. Output (Qty.)" = 0 then
            exit(0);

        exit(
            Round(
                (ProdOrderRoutingLine."Expected Operation Cost Amt." - ProdOrderRoutingLine."Expected Capacity Ovhd. Cost") /
                ProdOrderLine."Total Exp. Oper. Output (Qty.)",
                GeneralLedgerSetup."Unit-Amount Rounding Precision"));
    end;

    local procedure GetProdOrderRtngLine(ProdOrderNo: Code[20]; RtngRefNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        ProdOrderRoutingLine.SetFilter(Status, '%1|%2', ProdOrderRoutingLine.Status::Released, ProdOrderRoutingLine.Status::Finished);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProdOrderNo);
        ProdOrderRoutingLine.SetRange("Routing Reference No.", RtngRefNo);
        ProdOrderRoutingLine.SetRange("Routing No.", RoutingNo);
        ProdOrderRoutingLine.SetRange("Operation No.", OperationNo);

        ProdOrderRoutingLine.FindFirst();
    end;

    local procedure IsProdOrderRoutingLineForPurchLine(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; PurchaseLine: Record "Purchase Line"): Boolean
    begin
        exit(
            (ProdOrderRoutingLine."Prod. Order No." <> '') and
            (ProdOrderRoutingLine."Prod. Order No." = PurchaseLine."Prod. Order No.") and
            (ProdOrderRoutingLine."Routing Reference No." = PurchaseLine."Routing Reference No.") and
            (ProdOrderRoutingLine."Routing No." = PurchaseLine."Routing No.") and
            (ProdOrderRoutingLine."Operation No." = PurchaseLine."Operation No."));
    end;

    local procedure SetSubcontractorPriceForPriceCalculation(var SubcontractorPrice: Record "Subcontractor Price"; VendorNo: Code[20]; ItemNo: Code[20]; VariantCode: Code[10]; StandardTaskCode: Code[10]; WorkCenterNo: Code[20]; UoM: Code[10]; StartingDate: Date)
    var
        Vendor: Record Vendor;
    begin
        SubcontractorPrice."Vendor No." := VendorNo;
        SubcontractorPrice."Item No." := ItemNo;
        SubcontractorPrice."Standard Task Code" := StandardTaskCode;
        SubcontractorPrice."Work Center No." := WorkCenterNo;
        SubcontractorPrice."Variant Code" := VariantCode;
        SubcontractorPrice."Unit of Measure Code" := UoM;
        SubcontractorPrice."Starting Date" := StartingDate;
        Vendor.SetLoadFields("Currency Code");
        if Vendor.Get(VendorNo) then
            SubcontractorPrice."Currency Code" := Vendor."Currency Code"
        else
            SubcontractorPrice."Currency Code" := '';
    end;

    local procedure GetQuantityBase(var PurchaseLine: Record "Purchase Line"): Decimal
    var
        ItemUnitofMeasure: Record "Item Unit of Measure";
    begin
        ItemUnitofMeasure.Get(PurchaseLine."No.", PurchaseLine."Unit of Measure Code");
        exit(Round(PurchaseLine.Quantity * ItemUnitofMeasure."Qty. per Unit of Measure", 0.00001));
    end;

    [IntegrationEvent(false, false)]
    local procedure OnGetSubcPriceForReqLineOnAfterSetFilters(var SubcontractorPrice: Record "Subcontractor Price"; var RequisitionLine: Record "Requisition Line"; FixedUnitOfMeasureCode: Code[10])
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterGetSubcPriceForReqLine(SubcontractorPrice: Record "Subcontractor Price"; var RequisitionLine: Record "Requisition Line"; FixedUnitOfMeasureCode: Code[10]; CostFactor: Decimal; DirectCost: Decimal; PriceListCost: Decimal; PriceListQuantity: Decimal; PriceListQuantityPerUnitOfMeasure: Decimal)
    begin
    end;
}
