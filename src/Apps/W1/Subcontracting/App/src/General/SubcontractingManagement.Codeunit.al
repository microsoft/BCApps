// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Foundation.Company;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Utilities;

codeunit 20505 "Subcontracting Management"
{
    var
        ManufacturingSetup: Record "Manufacturing Setup";
#if not CLEAN28
#pragma warning disable AL0432
        SubcFeatureFlagHandler: Codeunit "Subc. Feature Flag Handler";
#pragma warning restore AL0432
#endif
        RoutingLinkUpdConfQst: Label 'If you change the Work Center, you will also change the default location for components with Routing Link Code=%1.\Do you want to continue anyway?', Comment = '%1=Routing Link Code';
        SuccessfullyUpdatedMsg: Label 'Successfully updated.';
        UpdateIsCancelledErr: Label 'The update is cancelled.';
        WorkCenterVendorDoesntExistErr: Label 'Subcontractor %1 on Work Center %2 does not exist.', Comment = 'Parameter %1 - subcontractor/vendor number, %2 - work center number.';
        PurchOrderExistErr: Label 'The currently selected component %1 is already used in Purchase Order %2. Therefore, it is not permitted to change the %3 field.', Comment = '%1=Item No, %2=Purchase Order No, %3=Field Caption';
        ProductionBlockedOutputItemErr: Label 'You cannot produce %1 %2 because the %3 is %4 on the %1 card.', Comment = '%1 - Table Caption (Item), %2 - Item No., %3 - Field Caption, %4 - Field Value';
        ProductionBlockedOutputItemVariantErr: Label 'You cannot produce variant %1 for %2 %3 because it is blocked for production output.', Comment = '%1 - Item Variant Code, %2 - Table Caption (Item), %3 - Item No.';
        HasManufacturingSetup: Boolean;

    procedure ChangeLocationOnProdOrderComponent(var ProdOrderComponent: Record "Prod. Order Component"; VendorSubcontrLocation: Code[10]; OriginalLocationCode: Code[10]; OriginalBinCode: Code[20])
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        case ProdOrderComponent."Component Supply Method" of
            "Component Supply Method"::"Consignment at Vendor",
            "Component Supply Method"::"Vendor-Supplied":
                if (VendorSubcontrLocation <> '') and (ProdOrderComponent."Location Code" <> VendorSubcontrLocation) then
                    ValidateProdOrderCompLocationPreservingFlushingMethod(ProdOrderComponent, VendorSubcontrLocation);

            "Component Supply Method"::"Transfer to Vendor",
            "Component Supply Method"::Empty:
                begin
                    if (ProdOrderComponent."Location Code" <> OriginalLocationCode) and (OriginalLocationCode <> '') then begin
                        ValidateProdOrderCompLocationPreservingFlushingMethod(ProdOrderComponent, OriginalLocationCode);
                        ProdOrderComponent."Subc. Original Location Code" := '';
                    end;
                    if (ProdOrderComponent."Bin Code" <> OriginalBinCode) and (OriginalBinCode <> '') then begin
                        ProdOrderComponent.Validate("Bin Code", OriginalBinCode);
                        ProdOrderComponent."Subc. Orig. Bin Code" := '';
                    end;
                end;
        end;
    end;

    internal procedure ValidateProdOrderCompLocationPreservingFlushingMethod(var ProdOrderComponent: Record "Prod. Order Component"; NewLocationCode: Code[10])
    var
        PreservedFlushingMethod: Enum "Flushing Method";
        PreservedLocationCode: Code[10];
        PreservedBinCode: Code[20];
    begin
        // Validating "Location Code" re-reads the planning parameters from the item or SKU (Prod. Order Component.GetUpdateFromSKU),
        // which silently overwrites a manually chosen "Flushing Method". Subcontracting only shuttles the component between the
        // shop floor and the subcontractor location, so a manually set "Flushing Method" must survive that automatic move.
        // The "Flushing Method" is restored by direct assignment on purpose: re-validating it errors once consumption has been
        // posted at the subcontractor (see the return leg), which is a lifecycle subcontracting must support.
        PreservedFlushingMethod := ProdOrderComponent."Flushing Method";
        PreservedLocationCode := ProdOrderComponent."Location Code";
        PreservedBinCode := ProdOrderComponent."Bin Code";

        ProdOrderComponent.Validate("Location Code", NewLocationCode);

        if ProdOrderComponent."Flushing Method" <> PreservedFlushingMethod then
            ProdOrderComponent."Flushing Method" := PreservedFlushingMethod;

        // Restoring the "Flushing Method" by direct assignment does not undo the "Bin Code" that the "Location Code"/temporary
        // "Flushing Method" validation already derived (GetDefaultBin/GetUpdateFromSKU -> UpdateBin). Realign the default bin with
        // the preserved flushing method so it never lingers on the bin picked for the item/SKU flushing method.
        if ProdOrderComponent."Location Code" <> PreservedLocationCode then
            // The component actually moved: recompute the default bin, now evaluated against the preserved flushing method.
            ProdOrderComponent.GetDefaultBin()
        else
            // Same location (e.g. the direct-transfer post revalidates the current location to trigger side effects): keep the
            // component on the bin it already had instead of the one derived for the temporary flushing method.
            ProdOrderComponent."Bin Code" := PreservedBinCode;
    end;

    procedure ChangeLocationOnPlanningComponent(var PlanningComponent: Record "Planning Component"; VendorSubcontrLocation: Code[10]; OriginalLocationCode: Code[10]; OriginalBinCode: Code[20])
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        case PlanningComponent."Component Supply Method" of
            "Component Supply Method"::"Consignment at Vendor",
            "Component Supply Method"::"Vendor-Supplied":
                if (VendorSubcontrLocation <> '') and (PlanningComponent."Location Code" <> VendorSubcontrLocation) then
                    PlanningComponent.Validate("Location Code", VendorSubcontrLocation);

            "Component Supply Method"::"Transfer to Vendor",
            "Component Supply Method"::Empty:
                begin
                    if (PlanningComponent."Location Code" <> OriginalLocationCode) and (OriginalLocationCode <> '') then begin
                        PlanningComponent.Validate("Location Code", OriginalLocationCode);
                        PlanningComponent."Orig. Location Code" := '';
                    end;
                    if (PlanningComponent."Bin Code" <> OriginalBinCode) and (OriginalBinCode <> '') then begin
                        PlanningComponent.Validate("Bin Code", OriginalBinCode);
                        PlanningComponent."Orig. Bin Code" := '';
                    end;
                end;
        end;
    end;

    procedure DelLocationLinkedComponents(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ShowMsg: Boolean)
    var
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
        StockkeepingUnit: Record "Stockkeeping Unit";
        ConfirmManagement: Codeunit "Confirm Management";
        PlanningGetParameters: Codeunit "Planning-Get Parameters";
        IsHandled: Boolean;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        ProdOrderComponent.SetRange(Status, ProdOrderRoutingLine.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderComponent.SetRange("Routing Link Code", ProdOrderRoutingLine."Routing Link Code");
        if not ProdOrderComponent.IsEmpty() then begin
            ProdOrderComponent.FindSet();
            if ShowMsg then
                if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(RoutingLinkUpdConfQst, ProdOrderRoutingLine."Routing Link Code"), true) then
                    Error(UpdateIsCancelledErr);

            IsHandled := false;
            OnDelLocationLinkedComponentsOnBeforeUpdateComponentLocations(ProdOrderRoutingLine, ProdOrderComponent, IsHandled);
            if IsHandled then
                exit;

            ProdOrderLine.SetLoadFields("Item No.", "Variant Code", "Location Code");
            ProdOrderLine.Get(ProdOrderRoutingLine.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.");
            PlanningGetParameters.AtSKU(
              StockkeepingUnit,
              ProdOrderLine."Item No.",
              ProdOrderLine."Variant Code",
              ProdOrderLine."Location Code");
            repeat
                ProdOrderComponent.Validate("Location Code", StockkeepingUnit."Components at Location");
                ProdOrderComponent.Modify();
            until ProdOrderComponent.Next() = 0;

            if ShowMsg then
                Message(SuccessfullyUpdatedMsg);
        end;
    end;

    procedure GetSubcontractor(WorkCenterNo: Code[20]; var Vendor: Record Vendor): Boolean
    var
        WorkCenter: Record "Work Center";
        HasSubcontractor, IsHandled : Boolean;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit(false);

#endif
        OnBeforeGetSubcontractor(WorkCenterNo, Vendor, HasSubcontractor, IsHandled);//DO NOT DELETE
        if IsHandled then
            exit(HasSubcontractor);

        WorkCenter.SetLoadFields("Subcontractor No.");
        WorkCenter.Get(WorkCenterNo);
        if WorkCenter."Subcontractor No." <> '' then begin
            Vendor.SetLoadFields("Subc. Location Code");
            if not Vendor.Get(WorkCenter."Subcontractor No.") then
                Error(WorkCenterVendorDoesntExistErr, WorkCenter."Subcontractor No.", WorkCenter."No.");
            Vendor.TestField("Subc. Location Code");
            exit(true);
        end;
        exit(false);
    end;

    internal procedure GetSubcontractor(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var Vendor: Record Vendor): Boolean
    var
        HasSubcontractor: Boolean;
        IsHandled: Boolean;
        VendorNo: Code[20];
    begin
        OnBeforeGetRoutingLineSubcontractor(ProdOrderRoutingLine, Vendor, HasSubcontractor, IsHandled);
        if IsHandled then
            exit(HasSubcontractor);

        if (ProdOrderRoutingLine.Status = "Production Order Status"::Released) and not ProdOrderRoutingLine.IsTemporary() then begin
            VendorNo := GetPurchaseOperationVendorNo(ProdOrderRoutingLine);
            if VendorNo <> '' then begin
                Vendor.SetLoadFields("Subc. Location Code");
                Vendor.Get(VendorNo);
                Vendor.TestField("Subc. Location Code");
                exit(true);
            end;
        end;

        exit(GetSubcontractor(ProdOrderRoutingLine."No.", Vendor));
    end;

    local procedure GetPurchaseOperationVendorNo(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Code[20]
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.SetRange("Document Type", "Purchase Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        PurchaseLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
        PurchaseLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        PurchaseLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
        PurchaseLine.SetLoadFields("Buy-from Vendor No.");
        if PurchaseLine.FindFirst() then
            exit(PurchaseLine."Buy-from Vendor No.");

        // Full invoicing removes the order. The purchase wizard saves its vendor only on the selected operation.
        if ProdOrderRoutingLine."Vendor No. Subc. Price" = '' then
            exit('');
        if IsPurchaseCreatedOrder(ProdOrderRoutingLine) then
            exit(ProdOrderRoutingLine."Vendor No. Subc. Price");
        exit('');
    end;

    internal procedure SetPurchaseChangeQuantity(var RequisitionLine: Record "Requisition Line"; PurchaseLine: Record "Purchase Line")
    var
        Item: Record Item;
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
        AdditionalQuantity: Decimal;
        AdditionalQuantityBase: Decimal;
    begin
        // Carry Out Action validates the new quantity without changing the existing purchase unit.
        if RequisitionLine."Unit of Measure Code" <> PurchaseLine."Unit of Measure Code" then begin
            Item.Get(PurchaseLine."No.");
            AdditionalQuantityBase := UnitOfMeasureManagement.CalcBaseQty(
                Item."No.", RequisitionLine."Variant Code", RequisitionLine."Unit of Measure Code", RequisitionLine.Quantity,
                UnitOfMeasureManagement.GetQtyPerUnitOfMeasure(Item, RequisitionLine."Unit of Measure Code"), RequisitionLine."Qty. Rounding Precision (Base)");
            AdditionalQuantity := UnitOfMeasureManagement.CalcQtyFromBase(
                Item."No.", PurchaseLine."Variant Code", PurchaseLine."Unit of Measure Code", AdditionalQuantityBase,
                UnitOfMeasureManagement.GetQtyPerUnitOfMeasure(Item, PurchaseLine."Unit of Measure Code"));
            // Unit of Measure Code revalidates Quantity, so supply the converted total first.
            RequisitionLine.Quantity := PurchaseLine."Outstanding Quantity" + AdditionalQuantity;
            RequisitionLine."Qty. Rounding Precision" := PurchaseLine."Qty. Rounding Precision";
            RequisitionLine.Validate("Unit of Measure Code", PurchaseLine."Unit of Measure Code");
        end else
            RequisitionLine.Validate(Quantity, RequisitionLine.Quantity + PurchaseLine."Outstanding Quantity");
        RequisitionLine."Quantity (Base)" := 0;
    end;

    internal procedure IsPurchaseCreatedOrder(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Boolean
    var
        ProductionOrder: Record "Production Order";
    begin
        ProductionOrder.SetLoadFields("Created from Purch. Order");
        if ProductionOrder.Get(ProdOrderRoutingLine.Status, ProdOrderRoutingLine."Prod. Order No.") then
            exit(ProductionOrder."Created from Purch. Order");
        exit(false);
    end;

    internal procedure CheckSubcontractingWorkCenter(WorkCenterNo: Code[20])
    var
        WorkCenter: Record "Work Center";
    begin
        WorkCenter.SetLoadFields("Subcontractor No.", "Gen. Prod. Posting Group");
        WorkCenter.Get(WorkCenterNo);
        WorkCenter.TestField("Subcontractor No.");
        WorkCenter.TestField("Gen. Prod. Posting Group");
    end;

    internal procedure CheckProdNotBlockedForOutput(ItemNo: Code[20]; VariantCode: Code[20])
    var
        Item: Record Item;
        ItemVariant: Record "Item Variant";
    begin
        if ItemNo = '' then
            exit;

        Item.SetLoadFields("Production Blocked");
        Item.Get(ItemNo);
        if Item."Production Blocked" = Item."Production Blocked"::Output then
            Error(ProductionBlockedOutputItemErr, Item.TableCaption(), ItemNo, Item.FieldCaption("Production Blocked"), Item."Production Blocked");

        if VariantCode <> '' then begin
            ItemVariant.SetLoadFields("Production Blocked");
            ItemVariant.Get(ItemNo, VariantCode);
            if ItemVariant."Production Blocked" = ItemVariant."Production Blocked"::Output then
                Error(ProductionBlockedOutputItemVariantErr, VariantCode, Item.TableCaption(), ItemNo);
        end;
    end;

    internal procedure SetSubcontractingOrderDate(var RequisitionLine: Record "Requisition Line"; RoutingStartingDate: Date)
    var
        LeadTimeManagement: Codeunit "Lead-Time Management";
    begin
        RequisitionLine.Validate(
            "Order Date",
            LeadTimeManagement.GetPlannedStartingDate(
                RequisitionLine."No.", RequisitionLine."Location Code", RequisitionLine."Variant Code", RequisitionLine."Vendor No.",
                LeadTimeManagement.PurchaseLeadTime(
                    RequisitionLine."No.", RequisitionLine."Location Code", RequisitionLine."Variant Code", RequisitionLine."Vendor No."),
                RequisitionLine."Ref. Order Type"::Purchase, RoutingStartingDate));
    end;

    procedure UpdateSubcontractorPriceForRequisitionLine(var RequisitionLine: Record "Requisition Line")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if IsSubcontracting(RequisitionLine."Work Center No.") then
            RequisitionLine.UpdateSubcontractorPrice();
    end;

    procedure UpdateLinkedComponentsAfterRoutingTransfer(var ProdOrderLine: Record "Prod. Order Line"; var RoutingLine: Record "Routing Line"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    var
        WorkCenter: Record "Work Center";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if ProdOrderRoutingLine.Type <> "Capacity Type"::"Work Center" then
            exit;

        if ProdOrderRoutingLine."Routing Link Code" = '' then
            exit;

        WorkCenter.SetLoadFields("Subcontractor No.");
        WorkCenter.Get(RoutingLine."Work Center No.");
        if WorkCenter."Subcontractor No." = '' then
            exit;

        UpdLinkedComponents(ProdOrderRoutingLine, false);
    end;

    procedure UpdateComponentSupplyMethodForPlanningComponent(var PlanningComponent: Record "Planning Component")
    var
        PlanningRoutingLine: Record "Planning Routing Line";
        Vendor: Record Vendor;
        OrigLocationCode, VendorSubcontractingLocationCode : Code[10];
        OrigBinCode: Code[20];
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if PlanningComponent."Routing Link Code" = '' then
            exit;

        PlanningRoutingLine.SetRange("Worksheet Template Name", PlanningComponent."Worksheet Template Name");
        PlanningRoutingLine.SetRange("Worksheet Batch Name", PlanningComponent."Worksheet Batch Name");
        PlanningRoutingLine.SetRange("Worksheet Line No.", PlanningComponent."Worksheet Line No.");
        PlanningRoutingLine.SetRange("Routing Link Code", PlanningComponent."Routing Link Code");
        PlanningRoutingLine.SetRange(Type, "Capacity Type"::"Work Center");
        if not PlanningRoutingLine.IsEmpty() then begin
            PlanningRoutingLine.SetLoadFields("No.");
            PlanningRoutingLine.FindFirst();

            if not GetSubcontractor(PlanningRoutingLine."No.", Vendor) then
                Clear(Vendor);
            if PlanningComponent."Component Supply Method" in ["Component Supply Method"::"Consignment at Vendor", "Component Supply Method"::"Vendor-Supplied"] then
                VendorSubcontractingLocationCode := Vendor."Subc. Location Code";
            OrigLocationCode := PlanningComponent."Orig. Location Code";
            OrigBinCode := PlanningComponent."Orig. Bin Code";

            ChangeLocationOnPlanningComponent(PlanningComponent, VendorSubcontractingLocationCode, OrigLocationCode, OrigBinCode);

            PlanningComponent.Modify();
        end;
    end;

    procedure UpdateComponentSupplyMethodForProdOrderComponent(var ProdOrderComponent: Record "Prod. Order Component")
    var
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        PurchaseLine2: Record "Purchase Line";
        Vendor: Record Vendor;
        ProdOrderCompFound: Boolean;
        OrigLocationCode, VendorSubcontractingLocationCode : Code[10];
        OrigBinCode: Code[20];
        PurchOrderNo: Code[20];
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if ProdOrderComponent.IsTemporary() then
            exit;

        if ProdOrderComponent."Routing Link Code" = '' then
            exit;

        ProdOrderLine.SetLoadFields("Routing Reference No.", "Routing No.");
        ProdOrderLine.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.");

        ProdOrderRoutingLine.SetRange(Status, ProdOrderComponent.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProdOrderComponent."Prod. Order No.");
        ProdOrderRoutingLine.SetRange("Routing No.", ProdOrderLine."Routing No.");
        ProdOrderRoutingLine.SetRange("Routing Reference No.", ProdOrderLine."Routing Reference No.");
        ProdOrderRoutingLine.SetRange("Routing Link Code", ProdOrderComponent."Routing Link Code");
        ProdOrderRoutingLine.SetLoadFields("Prod. Order No.", Type, "No.", "Vendor No. Subc. Price");
        if FindComponentOperation(ProdOrderRoutingLine, ProdOrderComponent) then begin
            PurchaseLine.SetRange("Document Type", "Purchase Document Type"::Order);
            PurchaseLine.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
            PurchaseLine.SetLoadFields(SystemId);
            if PurchaseLine.FindSet() then
                repeat
                    if PurchOrderNo <> PurchaseLine."Document No." then begin
                        PurchOrderNo := PurchaseLine."Document No.";
                        PurchaseLine2.SetRange("Document Type", PurchaseLine."Document Type");
                        PurchaseLine2.SetRange("Document No.", PurchaseLine."Document No.");
                        PurchaseLine2.SetRange(Type, "Purchase Line Type"::Item);
                        PurchaseLine2.SetRange("No.", ProdOrderComponent."Item No.");
                        ProdOrderCompFound := not PurchaseLine2.IsEmpty();
                    end;
                until (PurchaseLine.Next() = 0) or ProdOrderCompFound;
            if ProdOrderCompFound then
                Error(PurchOrderExistErr, ProdOrderComponent."Item No.", PurchOrderNo, ProdOrderComponent.FieldCaption("Component Supply Method"));

            if ProdOrderRoutingLine.Type = "Capacity Type"::"Work Center" then begin
                if not GetSubcontractor(ProdOrderRoutingLine, Vendor) then
                    Clear(Vendor);

                VendorSubcontractingLocationCode := Vendor."Subc. Location Code";
                if not (ProdOrderComponent."Component Supply Method" in ["Component Supply Method"::"Consignment at Vendor", "Component Supply Method"::"Vendor-Supplied"]) then
                    Clear(VendorSubcontractingLocationCode);
                OrigLocationCode := ProdOrderComponent."Subc. Original Location Code";
                OrigBinCode := ProdOrderComponent."Subc. Orig. Bin Code";

                ChangeLocationOnProdOrderComponent(ProdOrderComponent, VendorSubcontractingLocationCode, OrigLocationCode, OrigBinCode);

                ProdOrderComponent.Modify();
            end;
        end;
    end;

    local procedure FindComponentOperation(var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ProdOrderComponent: Record "Prod. Order Component"): Boolean
    begin
        if ProdOrderRoutingLine.FindFirst() then
            exit(true);

        // A setup-generated component can carry the purchase link without a matching link on the item's routing.
        if ProdOrderComponent.Status <> "Production Order Status"::Released then
            exit(false);
        GetManufacturingSetup();
        if ProdOrderComponent."Routing Link Code" <> ManufacturingSetup."Subc. Rtng. Link Purch Prov" then
            exit(false);
        ProdOrderRoutingLine.SetRange("Routing Link Code");
        ProdOrderRoutingLine.SetFilter("Vendor No. Subc. Price", '<>%1', '');
        if not ProdOrderRoutingLine.FindFirst() then
            exit(false);
        exit(IsPurchaseCreatedOrder(ProdOrderRoutingLine));
    end;

    procedure UpdLinkedComponents(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ShowMsg: Boolean)
    var
        ProdOrderComponent: Record "Prod. Order Component";
        Vendor: Record Vendor;
        ConfirmManagement: Codeunit "Confirm Management";
        Subcontracting: Boolean;
        OrigLocationCode, VendorSubcontractingLocationCode : Code[10];
        OrigBinCode: Code[20];
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        ProdOrderComponent.SetRange(Status, ProdOrderRoutingLine.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderComponent.SetRange("Routing Link Code", ProdOrderRoutingLine."Routing Link Code");
        if ProdOrderComponent.FindSet() then begin
            if ProdOrderRoutingLine.Type = "Capacity Type"::"Work Center" then
                Subcontracting := GetSubcontractor(ProdOrderRoutingLine, Vendor);

            if Subcontracting then begin
                VendorSubcontractingLocationCode := Vendor."Subc. Location Code";
                if ShowMsg then
                    if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(RoutingLinkUpdConfQst, ProdOrderRoutingLine."Routing Link Code"), true) then
                        Error(UpdateIsCancelledErr);
                repeat
                    if not (ProdOrderComponent."Component Supply Method" in ["Component Supply Method"::"Consignment at Vendor", "Component Supply Method"::"Vendor-Supplied"]) then
                        Clear(VendorSubcontractingLocationCode);
                    OrigLocationCode := ProdOrderComponent."Subc. Original Location Code";
                    OrigBinCode := ProdOrderComponent."Subc. Orig. Bin Code";

                    ChangeLocationOnProdOrderComponent(ProdOrderComponent, VendorSubcontractingLocationCode, OrigLocationCode, OrigBinCode);

                    ProdOrderComponent.Modify();
                until ProdOrderComponent.Next() = 0;

                if ShowMsg then
                    Message(SuccessfullyUpdatedMsg);
            end;
        end;
    end;

    /// <summary>
    /// Gets the location code for production order components based on the setup field "Subc. Default Comp. Location".
    /// The location code is retrieved from the purchase line, company information, or manufacturing setup.
    /// </summary>
    /// <returns>The components location code.</returns>
    procedure GetComponentsLocationCode(PurchaseLine: Record "Purchase Line"): Code[10]
    var
        CompanyInformation: Record "Company Information";
        ComponentsLocationCode: Code[10];
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit('');

#endif
        GetManufacturingSetup();
        ManufacturingSetup.TestField("Subc. Default Comp. Location");

        case ManufacturingSetup."Subc. Default Comp. Location" of
            "Components at Location"::Purchase:
                begin
                    PurchaseLine.TestField("Location Code");
                    ComponentsLocationCode := PurchaseLine."Location Code";
                end;
            "Components at Location"::Company:
                begin
                    CompanyInformation.SetLoadFields("Location Code");
                    CompanyInformation.Get();
                    CompanyInformation.TestField("Location Code");
                    ComponentsLocationCode := CompanyInformation."Location Code";
                end;
            "Components at Location"::Manufacturing:
                begin
                    ManufacturingSetup.SetLoadFields("Components at Location");
                    ManufacturingSetup.Get();
                    ManufacturingSetup.TestField("Components at Location");
                    ComponentsLocationCode := ManufacturingSetup."Components at Location";
                end;
        end;

        exit(ComponentsLocationCode);
    end;

    internal procedure IsSubcontractingPurchaseDocument(PurchaseHeader: Record "Purchase Header"): Boolean
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetFilter("Prod. Order No.", '<>%1', '');
        PurchaseLine.SetFilter("Prod. Order Line No.", '<>%1', 0);
        exit(not PurchaseLine.IsEmpty());
    end;

    internal procedure IsSubcontractingPurchaseLine(PurchaseLine: Record "Purchase Line"): Boolean
    begin
        exit((PurchaseLine."Prod. Order No." <> '') and (PurchaseLine."Prod. Order Line No." <> 0));
    end;

    internal procedure IsPurchaseWizard() IsPurchase: Boolean
    begin
        OnIsPurchaseWizard(IsPurchase);
    end;

    [InternalEvent(false, false)]
    local procedure OnIsPurchaseWizard(var IsPurchase: Boolean)
    begin
    end;

    local procedure GetManufacturingSetup()
    begin
        if HasManufacturingSetup then
            exit;
        HasManufacturingSetup := ManufacturingSetup.Get();
    end;

    local procedure IsSubcontracting(WorkCenterNo: Code[20]): Boolean
    var
        WorkCenter: Record "Work Center";
    begin
        WorkCenter.SetLoadFields("Subcontractor No.");
        if WorkCenter.Get(WorkCenterNo) then
            exit(WorkCenter."Subcontractor No." <> '')
    end;

    [IntegrationEvent(false, false)]
    local procedure OnDelLocationLinkedComponentsOnBeforeUpdateComponentLocations(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var ProdOrderComponent: Record "Prod. Order Component"; var IsHandled: Boolean)
    begin
    end;

    [InternalEvent(false, false)]
    local procedure OnBeforeGetRoutingLineSubcontractor(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var Vendor: Record Vendor; var HasSubcontractor: Boolean; var IsHandled: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetSubcontractor(WorkCenterNo: Code[20]; var Vendor: Record Vendor; var HasSubcontractor: Boolean; var IsHandled: Boolean)
    begin
    end;
}
