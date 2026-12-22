// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Wizard;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Reflection;

codeunit 20583 "Subc. Prod. Def. Subscriber"
{
    EventSubscriberInstance = Manual;

    var
        SubcontractingPurchaseLine: Record "Purchase Line";
        ManufacturingSetup: Record "Manufacturing Setup";
        TempWizardRoutingLine: Record "Prod. Order Routing Line" temporary;
        PurchaseProvisionRoutingLine: Record "Prod. Order Routing Line";
        CreatedProdOrderNo: Code[20];
        ManufacturingSetupRead: Boolean;
        PurchaseVendorMatched: Boolean;
        PurchaseLineChangedErr: Label 'The purchase line has changed while the production definition wizard was open. Close the wizard and start again.';

    /// <summary>
    /// Sets the purchase line for subcontracting context. Must be called before BindSubscription.
    /// </summary>
    internal procedure SetSubcontractingPurchaseLine(PurchLine: Record "Purchase Line")
    begin
        SubcontractingPurchaseLine := PurchLine;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Subcontracting Management", 'OnIsPurchaseWizard', '', false, false)]
    local procedure OnIsPurchaseWizard(var IsPurchase: Boolean)
    begin
        IsPurchase := SubcontractingPurchaseLine."Document No." <> '';
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Def. Source Initializer", 'OnBeforeInitializeFromSource', '', false, false)]
    local procedure OnBeforeInitializeFromSource(var TempData: Codeunit "Prod. Definition Temp Data"; Source: Variant; var IsHandled: Boolean)
    var
        PurchLine: Record "Purchase Line";
        DataTypeManagement: Codeunit "Data Type Management";
        SourceRecRef: RecordRef;
    begin
        if not DataTypeManagement.GetRecordRef(Source, SourceRecRef) then
            exit;
        if SourceRecRef.Number <> Database::"Purchase Line" then
            exit;
        SourceRecRef.SetTable(PurchLine);
        TempData.SetGlobalSourceType("Prod. Definition Source"::PurchaseLine);
        ValidatePurchLineForWizard(PurchLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Def. Source Initializer", 'OnInitializeFromSource', '', false, false)]
    local procedure OnInitializeFromSource(var TempData: Codeunit "Prod. Definition Temp Data"; Source: Variant; var IsHandled: Boolean)
    var
        PurchLine: Record "Purchase Line";
        TempProdOrder: Record "Production Order" temporary;
        DataTypeManagement: Codeunit "Data Type Management";
        SourceRecRef: RecordRef;
        TempProdOrderNoLbl: Label 'TEMP-%1', Comment = '%1 = generated temporary production order identifier', Locked = true, MaxLength = 20;
    begin
        if TempData.GetGlobalSourceType() <> "Prod. Definition Source"::PurchaseLine then
            exit;
        if not DataTypeManagement.GetRecordRef(Source, SourceRecRef) then
            exit;
        if SourceRecRef.Number <> Database::"Purchase Line" then
            exit;
        SourceRecRef.SetTable(PurchLine);
        SubcontractingPurchaseLine := PurchLine;

        TempData.SetGlobalItemInfo(PurchLine."No.", PurchLine.Description);
        TempData.SetNewPurchLine(PurchLine);

        TempProdOrder.Init();
        TempProdOrder.Status := "Production Order Status"::Released;
        TempProdOrder."No." := CopyStr(StrSubstNo(TempProdOrderNoLbl, CopyStr(Format(CreateGuid()), 2, 10)), 1, MaxStrLen(TempProdOrder."No."));
        TempProdOrder."Source Type" := "Prod. Order Source Type"::Item;
        TempProdOrder.Validate("Source No.", PurchLine."No.");
        if PurchLine."Variant Code" <> '' then
            TempProdOrder.Validate("Variant Code", PurchLine."Variant Code");
        TempProdOrder.Validate("Due Date", PurchLine."Expected Receipt Date");
        TempProdOrder.Validate("Quantity", PurchLine."Quantity (Base)");
        TempProdOrder.Validate("Location Code", PurchLine."Location Code");
        TempProdOrder."Created from Purch. Order" := true;
        TempProdOrder.Insert();
        TempData.SetNewProdOrder(TempProdOrder);

        TempData.CreateTemporaryProdOrderLine();
        TempData.ClearTemporaryProductionTables();

        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Production Definition Manager", 'OnAfterPostWizardProcessing', '', false, false)]
    local procedure OnAfterPostWizardProcessing(var ProdOrder: Record "Production Order")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LockAndValidatePurchaseLine(PurchaseLine);
        UpdatePurchaseLineWithProdOrder(PurchaseLine, ProdOrder);
        HandleSubcontractingAfterUpdate(PurchaseLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Definition Temp Data", 'OnBeforeInsertDefaultTemporaryBOMLine', '', false, false)]
    local procedure OnBeforeInsertDefaultTemporaryBOMLine(var TempBOMLine: Record "Production BOM Line" temporary)
    begin
        GetManufacturingSetup();
        TempBOMLine."Component Supply Method" := "Component Supply Method"::"Consignment at Vendor";
        TempBOMLine."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
        if ManufacturingSetup."Def. Wiz. Comp Item No." <> '' then
            TempBOMLine."No." := ManufacturingSetup."Def. Wiz. Comp Item No.";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Definition Temp Data", 'OnAfterCreateTemporaryComponentFromBOMLine', '', false, false)]
    local procedure OnAfterCreateTemporaryComponentFromBOMLine(var TempProdOrderComponent: Record "Prod. Order Component" temporary; ProductionBOMLine: Record "Production BOM Line")
    var
        Vendor: Record Vendor;
        ProductionBOMHeader: Record "Production BOM Header";
        SubcontractingManagement: Codeunit "Subcontracting Management";
        IsTemporaryBOM: Boolean;
    begin
        TempProdOrderComponent."Component Supply Method" := ProductionBOMLine."Component Supply Method";
        TempProdOrderComponent."Subc. Original Location Code" := TempProdOrderComponent."Location Code";
        TempProdOrderComponent."Subc. Orig. Bin Code" := TempProdOrderComponent."Bin Code";

        GetManufacturingSetup();
        // The wizard initializes a default BOM even when an existing BOM will replace it.
        ProductionBOMHeader.SetLoadFields(SystemId);
        IsTemporaryBOM := not ProductionBOMHeader.Get(ProductionBOMLine."Production BOM No.");
        if IsTemporaryBOM and (TempProdOrderComponent."Component Supply Method" = "Component Supply Method"::"Consignment at Vendor") and
           (TempProdOrderComponent."Routing Link Code" = '')
        then
            ManufacturingSetup.TestField("Subc. Rtng. Link Purch Prov");

        if (TempProdOrderComponent."Routing Link Code" = ManufacturingSetup."Subc. Rtng. Link Purch Prov") and
           (TempProdOrderComponent."Component Supply Method" in
            ["Component Supply Method"::"Consignment at Vendor", "Component Supply Method"::"Vendor-Supplied", "Component Supply Method"::"Transfer to Vendor"])
        then begin
            TempProdOrderComponent."Subc. Original Location Code" := SubcontractingManagement.GetComponentsLocationCode(SubcontractingPurchaseLine);
            SubcontractingManagement.ValidateProdOrderCompLocationPreservingFlushingMethod(
                TempProdOrderComponent, TempProdOrderComponent."Subc. Original Location Code");
            TempProdOrderComponent."Subc. Orig. Bin Code" := TempProdOrderComponent."Bin Code";
        end;

        if TempProdOrderComponent."Component Supply Method" in ["Component Supply Method"::"Consignment at Vendor", "Component Supply Method"::"Vendor-Supplied"] then
            if GetTemporaryComponentVendor(TempProdOrderComponent, Vendor) then
                if Vendor."Subc. Location Code" <> '' then
                    SubcontractingManagement.ValidateProdOrderCompLocationPreservingFlushingMethod(TempProdOrderComponent, Vendor."Subc. Location Code");

        if IsTemporaryBOM then
            TempProdOrderComponent."Flushing Method" := ManufacturingSetup."Def. Wiz. Flushing Method";

        TempProdOrderComponent.Modify();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Definition Temp Data", 'OnAfterCreateTemporaryProdOrderRoutingLineFromRouting', '', false, false)]
    local procedure OnAfterCreateTemporaryProdOrderRoutingLineFromRouting(var TempProdOrderRoutingLine: Record "Prod. Order Routing Line" temporary; RoutingLine: Record "Routing Line")
    begin
        TempProdOrderRoutingLine."Standard Task Code" := RoutingLine."Standard Task Code";
        TempProdOrderRoutingLine."Transfer WIP Item" := RoutingLine."Transfer WIP Item";
        TempProdOrderRoutingLine."Transfer Description" := RoutingLine."Transfer Description";
        TempProdOrderRoutingLine."Transfer Description 2" := RoutingLine."Transfer Description 2";
        SelectTemporaryPurchaseOperation(TempProdOrderRoutingLine);
        TempProdOrderRoutingLine.Modify();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Direct Creator", 'OnBeforeInsertProdOrderComponentFromTemp', '', false, false)]
    local procedure OnBeforeInsertProdOrderComponentFromTemp(var ProdOrderComponent: Record "Prod. Order Component"; TempProdOrderComponent: Record "Prod. Order Component" temporary)
    begin
        ProdOrderComponent."Component Supply Method" := TempProdOrderComponent."Component Supply Method";
        ProdOrderComponent."Subc. Original Location Code" := TempProdOrderComponent."Subc. Original Location Code";
        ProdOrderComponent."Subc. Orig. Bin Code" := TempProdOrderComponent."Subc. Orig. Bin Code";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Direct Creator", 'OnBeforeModifyProdOrderRoutingLineFromTemp', '', false, false)]
    local procedure OnBeforeModifyProdOrderRoutingLineFromTemp(var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; TempProdOrderRoutingLine: Record "Prod. Order Routing Line" temporary)
    var
        SubcPriceManagement: Codeunit "Subc. Price Management";
    begin
        ProdOrderRoutingLine."Vendor No. Subc. Price" := TempProdOrderRoutingLine."Vendor No. Subc. Price";
        // The operation vendor also drives the worksheet and remains after the purchase is invoiced.
        ProdOrderRoutingLine."Subc. Subcontractor No." := TempProdOrderRoutingLine."Vendor No. Subc. Price";
        ProdOrderRoutingLine."Standard Task Code" := TempProdOrderRoutingLine."Standard Task Code";
        ProdOrderRoutingLine."Transfer WIP Item" := TempProdOrderRoutingLine."Transfer WIP Item";
        ProdOrderRoutingLine."Transfer Description" := TempProdOrderRoutingLine."Transfer Description";
        ProdOrderRoutingLine."Transfer Description 2" := TempProdOrderRoutingLine."Transfer Description 2";
        SubcPriceManagement.GetSubcPriceList(ProdOrderRoutingLine);
    end;

    [EventSubscriber(ObjectType::Page, Page::"Temp Prod. Order Comp. List", 'OnBeforeRestoreTransferLocation', '', false, false)]
    local procedure OnBeforeRestoreTransferLocation(var ProdOrderComponent: Record "Prod. Order Component")
    var
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        GetManufacturingSetup();
        if ProdOrderComponent."Routing Link Code" = ManufacturingSetup."Subc. Rtng. Link Purch Prov" then
            ProdOrderComponent."Subc. Original Location Code" := SubcontractingManagement.GetComponentsLocationCode(SubcontractingPurchaseLine);
    end;

    [EventSubscriber(ObjectType::Page, Page::"Temp Prod. Order Comp. List", 'OnValidateOnAfterSubcontractingTypeChangedToNonTransfer', '', false, false)]
    local procedure OnValidateOnAfterSubcontractingTypeChangedToNonTransfer(var ProdOrderComponent: Record "Prod. Order Component")
    var
        Vendor: Record Vendor;
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        if GetTemporaryComponentVendor(ProdOrderComponent, Vendor) then
            if Vendor."Subc. Location Code" <> '' then
                SubcontractingManagement.ValidateProdOrderCompLocationPreservingFlushingMethod(ProdOrderComponent, Vendor."Subc. Location Code");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Definition Temp Data", 'OnBeforeInsertDefaultRoutingOperation', '', false, false)]
    local procedure OnBeforeInsertDefaultRoutingOperation(var TempRoutingLine: Record "Routing Line" temporary)
    begin
        ApplyPurchaseRoutingDefaults(TempRoutingLine, GetDefaultVendorWorkCenter());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Definition Temp Data", 'OnAfterInitializeNewTemporaryRoutingInformation', '', false, false)]
    local procedure OnAfterInitializeNewTemporaryRoutingInformation(var TempRoutingHeader: Record "Routing Header" temporary; var TempRoutingLine: Record "Routing Line" temporary)
    var
        WorkCenterNo: Code[20];
    begin
        // With no common work center the wizard skips the default operation and its before-insert event.
        GetManufacturingSetup();
        if (ManufacturingSetup."Def. Wiz. Work Center No." <> '') or not TempRoutingLine.IsEmpty() then
            exit;
        WorkCenterNo := GetDefaultVendorWorkCenter();
        if WorkCenterNo = '' then
            exit;

        TempRoutingLine.Init();
        TempRoutingLine."Routing No." := TempRoutingHeader."No.";
        TempRoutingLine."Version Code" := '';
        TempRoutingLine."Operation No." := '10';
        TempRoutingLine.Type := "Capacity Type Routing"::"Work Center";
        ApplyPurchaseRoutingDefaults(TempRoutingLine, WorkCenterNo);
        TempRoutingLine.Insert();
    end;

    local procedure GetDefaultVendorWorkCenter(): Code[20]
    var
        Item: Record Item;
        StockkeepingUnit: Record "Stockkeeping Unit";
        Vendor: Record Vendor;
    begin
        Vendor.SetLoadFields("Subc. Work Center No.");
        Vendor.Get(SubcontractingPurchaseLine."Buy-from Vendor No.");
        if Vendor."Subc. Work Center No." = '' then
            exit('');

        // The manager initializes defaults before replacing them with the item or SKU routing.
        Item.SetLoadFields("Routing No.");
        Item.Get(SubcontractingPurchaseLine."No.");
        if Item."Routing No." <> '' then
            exit('');
        StockkeepingUnit.SetLoadFields("Routing No.");
        if StockkeepingUnit.Get(SubcontractingPurchaseLine."Location Code", Item."No.", SubcontractingPurchaseLine."Variant Code") then
            if StockkeepingUnit."Routing No." <> '' then
                exit('');
        exit(Vendor."Subc. Work Center No.");
    end;

    local procedure ApplyPurchaseRoutingDefaults(var TempRoutingLine: Record "Routing Line" temporary; WorkCenterNo: Code[20])
    begin
        GetManufacturingSetup();
        if WorkCenterNo <> '' then begin
            TempRoutingLine.Validate("No.", WorkCenterNo);
            TempRoutingLine.Validate("Work Center No.", WorkCenterNo);
        end;
        TempRoutingLine."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Subcontracting Management", 'OnBeforeGetRoutingLineSubcontractor', '', false, false)]
    local procedure OnBeforeGetRoutingLineSubcontractor(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var Vendor: Record Vendor; var HasSubcontractor: Boolean; var IsHandled: Boolean)
    begin
        if (CreatedProdOrderNo = '') or (ProdOrderRoutingLine."Prod. Order No." <> CreatedProdOrderNo) then
            exit;
        if (ProdOrderRoutingLine."Routing No." <> PurchaseProvisionRoutingLine."Routing No.") or
           (ProdOrderRoutingLine."Routing Reference No." <> PurchaseProvisionRoutingLine."Routing Reference No.") or
           (ProdOrderRoutingLine."Operation No." <> PurchaseProvisionRoutingLine."Operation No.")
        then
            exit;

        Vendor.Get(SubcontractingPurchaseLine."Buy-from Vendor No.");
        IsHandled := true;
        HasSubcontractor := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Subc. Calc. Prod. Order Ext.", 'OnAfterTransferSubcontractingFieldsBOMComponent', '', false, false)]
    local procedure OnAfterTransferSubcontractingFieldsBOMComponent(var ProductionBOMLine: Record "Production BOM Line"; var ProdOrderComponent: Record "Prod. Order Component")
    begin
        TransferSubcontractingFieldsBOMComponentForPurchaseProvision(ProdOrderComponent);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Direct Creator", OnConfigureProductionOrderFromTempOnBeforeModify, '', false, false)]
    local procedure OnConfigureProductionOrderFromTempOnBeforeModifySetCreatedFromPurch(var ProdOrder: Record "Production Order"; TempProdOrder: Record "Production Order" temporary)
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LockAndValidatePurchaseLine(PurchaseLine);
        CreatedProdOrderNo := ProdOrder."No.";
        UpdatePurchaseVendorOnTemporaryRoutingLines();
        ProdOrder."Created from Purch. Order" := true;
    end;


    [EventSubscriber(ObjectType::Page, Page::"Temp Prod. Ord. Rtng List", OnNewRecordEvent, '', false, false)]
    local procedure OnNewRecordEventInitializeSubcSetupFields(var Rec: Record "Prod. Order Routing Line")
    begin
        GetManufacturingSetup();
        Rec."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
    end;

    [EventSubscriber(ObjectType::Page, Page::"Temp BOM Lines", OnNewRecordEvent, '', false, false)]
    local procedure OnNewRecordEventInitializeBOMLineSubcSetupFields(var Rec: Record "Production BOM Line")
    begin
        GetManufacturingSetup();
        Rec."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
    end;

    [EventSubscriber(ObjectType::Page, Page::"Temp Prod. Order Comp. List", OnNewRecordEvent, '', false, false)]
    local procedure OnNewRecordEventInitializeProdOrderCompSubcSetupFields(var Rec: Record "Prod. Order Component")
    begin
        GetManufacturingSetup();
        Rec."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
    end;

    [EventSubscriber(ObjectType::Page, Page::"Temp Routing Lines", OnNewRecordEvent, '', false, false)]
    local procedure OnNewRecordEventInitializeRoutingLineSubcSetupFields(var Rec: Record "Routing Line")
    begin
        GetManufacturingSetup();
        Rec."Routing Link Code" := ManufacturingSetup."Subc. Rtng. Link Purch Prov";
    end;

    local procedure SelectTemporaryPurchaseOperation(var TempRoutingLine: Record "Prod. Order Routing Line" temporary)
    var
        WorkCenter: Record "Work Center";
    begin
        TempWizardRoutingLine.Copy(TempRoutingLine, true);
        TempWizardRoutingLine.Reset();
        // Navigating back and rebuilding the routing starts a new buffer, possibly with the same operation numbers.
        if TempWizardRoutingLine.Count() = 1 then begin
            Clear(PurchaseProvisionRoutingLine);
            PurchaseVendorMatched := false;
        end;

        TempRoutingLine."Vendor No. Subc. Price" := '';
        if PurchaseVendorMatched or (TempRoutingLine.Type <> "Capacity Type Routing"::"Work Center") then
            exit;
        WorkCenter.SetLoadFields("Subcontractor No.");
        if not WorkCenter.Get(TempRoutingLine."Work Center No.") then
            exit;
        if WorkCenter."Subcontractor No." = '' then
            exit;

        PurchaseVendorMatched := WorkCenter."Subcontractor No." = SubcontractingPurchaseLine."Buy-from Vendor No.";
        if PurchaseProvisionRoutingLine."Operation No." <> '' then begin
            if not PurchaseVendorMatched then
                exit;
            TempWizardRoutingLine.Get(PurchaseProvisionRoutingLine.RecordId());
            TempWizardRoutingLine."Vendor No. Subc. Price" := '';
            TempWizardRoutingLine.Modify();
        end;
        TempRoutingLine."Vendor No. Subc. Price" := SubcontractingPurchaseLine."Buy-from Vendor No.";
        PurchaseProvisionRoutingLine := TempRoutingLine;
    end;

    local procedure UpdatePurchaseVendorOnTemporaryRoutingLines()
    begin
        Clear(PurchaseProvisionRoutingLine);
        TempWizardRoutingLine.Reset();
        TempWizardRoutingLine.ModifyAll("Vendor No. Subc. Price", '');
        TempWizardRoutingLine.SetRange(Type, "Capacity Type Routing"::"Work Center");
        if FindRoutingLineForVendor(TempWizardRoutingLine, SubcontractingPurchaseLine."Buy-from Vendor No.") then begin
            TempWizardRoutingLine."Vendor No. Subc. Price" := SubcontractingPurchaseLine."Buy-from Vendor No.";
            TempWizardRoutingLine.Modify();
            PurchaseProvisionRoutingLine := TempWizardRoutingLine;
        end;
        TempWizardRoutingLine.Reset();
    end;

    local procedure GetTemporaryComponentVendor(ProdOrderComponent: Record "Prod. Order Component"; var Vendor: Record Vendor): Boolean
    var
        TempRoutingLine: Record "Prod. Order Routing Line" temporary;
        SubcontractingManagement: Codeunit "Subcontracting Management";
    begin
        if ProdOrderComponent."Routing Link Code" = '' then
            exit(false);
        TempRoutingLine.Copy(TempWizardRoutingLine, true);
        TempRoutingLine.SetRange("Routing Link Code", ProdOrderComponent."Routing Link Code");
        if not TempRoutingLine.FindFirst() then begin
            // A setup-generated BOM can use the purchase link even when the item's routing has no such operation.
            GetManufacturingSetup();
            if ProdOrderComponent."Routing Link Code" = ManufacturingSetup."Subc. Rtng. Link Purch Prov" then
                exit(Vendor.Get(SubcontractingPurchaseLine."Buy-from Vendor No."));
            exit(false);
        end;
        if TempRoutingLine.Type <> "Capacity Type Routing"::"Work Center" then
            exit(false);
        if TempRoutingLine."Vendor No. Subc. Price" <> '' then
            exit(Vendor.Get(TempRoutingLine."Vendor No. Subc. Price"));
        exit(SubcontractingManagement.GetSubcontractor(TempRoutingLine."No.", Vendor));
    end;

    local procedure LockAndValidatePurchaseLine(var PurchaseLine: Record "Purchase Line")
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.LockTable();
        PurchaseHeader.Get(SubcontractingPurchaseLine."Document Type", SubcontractingPurchaseLine."Document No.");
        PurchaseHeader.TestField(Status, "Purchase Document Status"::Open);
        PurchaseLine.LockTable();
        PurchaseLine.Get(SubcontractingPurchaseLine.RecordId());
        ValidatePurchLineForWizard(PurchaseLine);
        if PurchaseLine.SystemRowVersion <> SubcontractingPurchaseLine.SystemRowVersion then
            Error(PurchaseLineChangedErr);
    end;

    local procedure TransferSubcontractingFieldsBOMComponentForPurchaseProvision(var ProdOrderComponent: Record "Prod. Order Component")
    var
        SubcontractingManagement: Codeunit "Subcontracting Management";
        ComponentsLocationCode: Code[10];
    begin
        GetManufacturingSetup();
        if (ProdOrderComponent."Routing Link Code" <> ManufacturingSetup."Subc. Rtng. Link Purch Prov") or
           (ProdOrderComponent."Component Supply Method" <> "Component Supply Method"::"Transfer to Vendor")
        then
            exit;

        ComponentsLocationCode := SubcontractingManagement.GetComponentsLocationCode(SubcontractingPurchaseLine);
        SubcontractingManagement.ValidateProdOrderCompLocationPreservingFlushingMethod(ProdOrderComponent, ComponentsLocationCode);
        ProdOrderComponent."Subc. Original Location Code" := '';
    end;

    local procedure ValidatePurchLineForWizard(PurchaseLine: Record "Purchase Line")
    var
        Vendor: Record Vendor;
        ReservationEntriesErr: Label 'The purchase line has reservation or tracking entries. You cannot convert it to a subcontracting production order.';
    begin
        PurchaseLine.TestField("Document Type", "Purchase Document Type"::Order);
        PurchaseLine.TestField(Type, "Purchase Line Type"::Item);
        PurchaseLine.TestField("Prod. Order No.", '');
        PurchaseLine.TestField("Prod. Order Line No.", 0);
        PurchaseLine.TestField("Qty. Assigned", 0);
        PurchaseLine.TestField("Quantity Received", 0);
        PurchaseLine.TestField("Qty. Received (Base)", 0);
        PurchaseLine.TestField("Quantity Invoiced", 0);
        PurchaseLine.TestField("Qty. Invoiced (Base)", 0);
        PurchaseLine.TestField("Qty. Rcd. Not Invoiced", 0);
        PurchaseLine.TestField(Quantity);
        PurchaseLine.TestField("Location Code");
        PurchaseLine.TestField("Expected Receipt Date");
        PurchaseLine.TestField("Drop Shipment", false);
        PurchaseLine.TestField("Special Order", false);

        PurchaseLine.TestStatusOpen();
        if PurchaseLine.ReservEntryExist() then
            Error(ReservationEntriesErr);

        GetManufacturingSetup();
        ManufacturingSetup.TestField("Released Order Nos.");
        ManufacturingSetup.TestField("Production BOM Nos.");
        ManufacturingSetup.TestField("Routing Nos.");

        Vendor.Get(PurchaseLine."Buy-from Vendor No.");
        Vendor.CheckBlockedVendOnDocs(Vendor, false);
        Vendor.TestField("Subc. Location Code");
    end;

    local procedure UpdatePurchaseLineWithProdOrder(var PurchLine: Record "Purchase Line"; ProdOrder: Record "Production Order")
    var
        ProdOrderLine: Record "Prod. Order Line";
    begin
        PurchLine."Prod. Order No." := ProdOrder."No.";
        PurchLine."Qty. per Unit of Measure" := 0;
        PurchLine."Quantity (Base)" := 0;
        PurchLine."Qty. to Invoice (Base)" := 0;
        PurchLine."Qty. to Receive (Base)" := 0;
        PurchLine."Outstanding Qty. (Base)" := 0;

        ProdOrderLine.SetLoadFields("Routing No.");
        ProdOrderLine.SetRange(Status, ProdOrder.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProdOrder."No.");
        ProdOrderLine.SetRange("Item No.", PurchLine."No.");
        if ProdOrderLine.FindFirst() then
            PurchLine."Prod. Order Line No." := ProdOrderLine."Line No.";

        UpdatePurchLineWithRoutingInfo(PurchLine, ProdOrderLine);
        PurchLine.Modify(true);
    end;

    local procedure UpdatePurchLineWithRoutingInfo(var PurchLine: Record "Purchase Line"; var ProdOrderLine: Record "Prod. Order Line")
    var
        ProdOrderRtngLine: Record "Prod. Order Routing Line";
        SubcontractingManagement: Codeunit "Subcontracting Management";
        NoSubcontractingOperationErr: Label 'The routing must include a work center with a subcontractor.';
    begin
        if not FindRoutingLineForPurchaseVendor(ProdOrderRtngLine, ProdOrderLine, PurchLine."Buy-from Vendor No.") then
            Error(NoSubcontractingOperationErr);
        SubcontractingManagement.CheckSubcontractingWorkCenter(ProdOrderRtngLine."Work Center No.");
        UpdatePurchLineFromRoutingLine(PurchLine, ProdOrderRtngLine);
    end;

    local procedure FindRoutingLineForPurchaseVendor(var ProdOrderRtngLine: Record "Prod. Order Routing Line"; var ProdOrderLine: Record "Prod. Order Line"; VendorNo: Code[20]): Boolean
    begin
        ProdOrderRtngLine.SetLoadFields(
            "Work Center No.", "Operation No.", Description, "Routing No.", "Routing Reference No.", "Ending Date",
            "Vendor No. Subc. Price", "Standard Task Code", Type, "Unit Cost Calculation", "Direct Unit Cost",
            "Expected Operation Cost Amt.", "Expected Capacity Ovhd. Cost", "Run Time", "Setup Time");
        ProdOrderRtngLine.SetRange(Status, ProdOrderLine.Status);
        ProdOrderRtngLine.SetRange("Prod. Order No.", ProdOrderLine."Prod. Order No.");
        ProdOrderRtngLine.SetRange("Routing No.", ProdOrderLine."Routing No.");
        ProdOrderRtngLine.SetRange("Routing Reference No.", ProdOrderLine."Line No.");
        ProdOrderRtngLine.SetRange(Type, "Capacity Type Routing"::"Work Center");
        exit(FindRoutingLineForVendor(ProdOrderRtngLine, VendorNo));
    end;

    local procedure FindRoutingLineForVendor(var ProdOrderRtngLine: Record "Prod. Order Routing Line"; VendorNo: Code[20]): Boolean
    var
        FallbackRoutingLine: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
        FoundSubcontractor: Boolean;
    begin
        if not ProdOrderRtngLine.FindSet() then
            exit(false);

        WorkCenter.SetLoadFields("Subcontractor No.");
        repeat
            if WorkCenter.Get(ProdOrderRtngLine."Work Center No.") then begin
                if WorkCenter."Subcontractor No." = VendorNo then
                    exit(true);
                if (WorkCenter."Subcontractor No." <> '') and not FoundSubcontractor then begin
                    FallbackRoutingLine := ProdOrderRtngLine;
                    FoundSubcontractor := true;
                end;
            end;
        until ProdOrderRtngLine.Next() = 0;

        if FoundSubcontractor then
            ProdOrderRtngLine := FallbackRoutingLine;
        exit(FoundSubcontractor);
    end;

    local procedure UpdatePurchLineFromRoutingLine(var PurchLine: Record "Purchase Line"; ProdOrderRtngLine: Record "Prod. Order Routing Line")
    var
        SubPriceManagement: Codeunit "Subc. Price Management";
    begin
        PurchLine.Description := ProdOrderRtngLine.Description;
        PurchLine."Routing No." := ProdOrderRtngLine."Routing No.";
        PurchLine."Routing Reference No." := ProdOrderRtngLine."Routing Reference No.";
        PurchLine."Operation No." := ProdOrderRtngLine."Operation No.";
        PurchLine."Expected Receipt Date" := ProdOrderRtngLine."Ending Date";
        PurchLine.Validate("Work Center No.", ProdOrderRtngLine."Work Center No.");
        SubPriceManagement.GetSubcPriceForPurchLine(PurchLine, ProdOrderRtngLine);
        PurchLine.GetItemTranslation();
    end;

    local procedure HandleSubcontractingAfterUpdate(var PurchLine: Record "Purchase Line")
    var
        LastPurchaseLine: Record "Purchase Line";
        RequisitionLine: Record "Requisition Line";
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
        NextLineNo: Integer;
    begin
        RequisitionLine.Init();
        RequisitionLine."Prod. Order No." := PurchLine."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := PurchLine."Prod. Order Line No.";
        RequisitionLine."Operation No." := PurchLine."Operation No.";
        RequisitionLine."Routing No." := PurchLine."Routing No.";
        RequisitionLine."Routing Reference No." := PurchLine."Routing Reference No.";
        RequisitionLine."Vendor No." := PurchLine."Buy-from Vendor No.";

        SubcPurchaseOrderCreator.InsertProdDescriptionOnAfterInsertPurchOrderLine(PurchLine, RequisitionLine);

        LastPurchaseLine.SetRange("Document Type", PurchLine."Document Type");
        LastPurchaseLine.SetRange("Document No.", PurchLine."Document No.");
        LastPurchaseLine.SetLoadFields("Line No.");
        LastPurchaseLine.FindLast();
        NextLineNo := LastPurchaseLine."Line No.";
        SubcPurchaseOrderCreator.TransferSubcontractingProdOrderComp(PurchLine, RequisitionLine, NextLineNo);
    end;

    local procedure GetManufacturingSetup()
    begin
        if not ManufacturingSetupRead then begin
            ManufacturingSetup.SetLoadFields(
                "Subc. Rtng. Link Purch Prov",
                "Def. Wiz. Comp Item No.",
                "Def. Wiz. Flushing Method",
                "Released Order Nos.",
                "Production BOM Nos.",
                "Routing Nos.",
                "Def. Wiz. Work Center No.");
            ManufacturingSetup.Get();
            ManufacturingSetupRead := true;
        end;
    end;
}