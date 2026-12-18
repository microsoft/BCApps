// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.Attachment;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Costing;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Item.Catalog;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Utilities;
using System.Utilities;

codeunit 20557 "Subc. Purchase Order Creator"
{
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        CreatedPurchaseHeader: Record "Purchase Header";
        PageManagement: Codeunit "Page Management";
        UnitofMeasureManagement: Codeunit "Unit of Measure Management";
        SubcontractingManagement: Codeunit "Subcontracting Management";
#if not CLEAN28
#pragma warning disable AL0432
        SubcFeatureFlagHandler: Codeunit "Subc. Feature Flag Handler";
#pragma warning restore AL0432
#endif
        HasManufacturingSetup: Boolean;
        PurchOrderCreatedSingularTxt: Label 'A purchase order was created.\\Do you want to view it?';
        PurchOrderCreatedPluralTxt: Label '%1 purchase orders were created.\\Do you want to view them?', Comment = '%1 = number of purchase orders created';
        PurchOrderAlreadyCreatedQst: Label 'Purchase orders have already been created.\\Do you want to view them?';
        CreationOfSubcontractingOrderIsNotAllowedErr: Label 'You cannot create Subcontracting Order, because the Production Order %1 is not released.', Comment = '%1=Production Order No.';
        BlankLocationConfirmQst: Label 'One or more Prod. Order Components with Component Supply Method Transfer to Vendor have a blank Location Code. Without a Location Code, you will not be able to create a transfer order to send the components to the subcontractor.\\Do you want to create the Subcontracting Order anyway?';
        SameAsSubcLocConfirmQst: Label 'One or more Prod. Order Components with Component Supply Method Transfer to Vendor have Location Code %1, which is the same as the Subcontracting Location Code of vendor %2. A transfer order cannot be created from and to the same location.\\Do you want to create the Subcontracting Order anyway?', Comment = '%1=Component Location Code, %2=Vendor No.';
        NotEnoughSpaceErr: Label 'There is not enough space to insert the subcontracting info line.';

    procedure CreateSubcontractingPurchaseOrderFromRoutingLine(ProdOrderRoutingLine: Record "Prod. Order Routing Line") NoOfCreatedPurchOrder: Integer
    var
        ProdOrderLine: Record "Prod. Order Line";
        BaseQtyToPurch: Decimal;
        QtyToPurch: Decimal;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit(0);

#endif
        GetManufacturingSetup();
        ManufacturingSetup.TestField("Subcontracting Template Name");
        ManufacturingSetup.TestField("Subcontracting Batch Name");

        if not CheckProdOrderRtngLine(ProdOrderRoutingLine, ProdOrderLine) then
            exit(0);

        if not CheckProdOrderComponentLines(ProdOrderRoutingLine) then
            exit;

        ProdOrderLine.SetLoadFields("Quantity (Base)", "Scrap %", "Qty. per Unit of Measure", "Item No.", "Variant Code", "Unit of Measure Code", "Total Exp. Oper. Output (Qty.)", "Location Code", "Bin Code");
        ProdOrderLine.FindSet();
        repeat
            BaseQtyToPurch := GetBaseQtyToPurchase(ProdOrderRoutingLine, ProdOrderLine);
            QtyToPurch := Round(BaseQtyToPurch / ProdOrderLine."Qty. per Unit of Measure", UnitofMeasureManagement.QtyRndPrecision());
            if QtyToPurch > 0 then begin
                SubcontractingManagement.CheckProdNotBlockedForOutput(ProdOrderLine."Item No.", ProdOrderLine."Variant Code");
                CreateSubcontractingPurchase(ProdOrderRoutingLine,
                  ProdOrderLine,
                  QtyToPurch,
                  NoOfCreatedPurchOrder);
            end;
        until ProdOrderLine.Next() = 0;

        exit(NoOfCreatedPurchOrder);
    end;

    procedure InsertProdDescriptionOnAfterInsertPurchOrderLine(PurchOrderLine: Record "Purchase Line"; var RequisitionLine: Record "Requisition Line")
    var
        ProdOrderLine: Record "Prod. Order Line";
        PurchaseLine: Record "Purchase Line";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        GetManufacturingSetup();

        if not HasManufacturingSetup then
            exit;

        if not ManufacturingSetup."Create Prod. Order Info Line" then
            exit;

        if (RequisitionLine."Prod. Order No." <> '') and
           (RequisitionLine."Prod. Order Line No." <> 0) and
              (RequisitionLine."Operation No." <> '')
        then begin
            ProdOrderLine.SetLoadFields(Description, "Description 2");
            ProdOrderLine.Get("Production Order Status"::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Prod. Order Line No.");

            PurchaseLine.Init();
            PurchaseLine."Line No." := GetLineNoBeforeInsertedLineNo(PurchOrderLine);
            PurchaseLine."Document Type" := PurchOrderLine."Document Type";
            PurchaseLine."Document No." := PurchOrderLine."Document No.";
            PurchaseLine.Type := "Purchase Line Type"::" ";
            PurchaseLine.Description := ProdOrderLine.Description;
            PurchaseLine."Description 2" := ProdOrderLine."Description 2";

            PurchaseLine.Insert();
        end;
    end;

    /// <summary>
    /// Inserts the subcontracting production order comments as purchase order lines.
    /// </summary>
    /// <param name="PurchOrderLine">The purchase order line to attach the comments to.</param>
    /// <param name="RequisitionLine">The requisition line for the subcontracting production order routing line.</param>
    /// <param name="NextLineNo">The next purchase order line number, which is updated for each inserted comment.</param>
    internal procedure InsertSubcontractingProdOrderComments(PurchOrderLine: Record "Purchase Line"; RequisitionLine: Record "Requisition Line"; var NextLineNo: Integer)
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        ProdOrderRoutingComment: Record "Subc. Prod. Rtng. Comment";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        if (RequisitionLine."Prod. Order No." = '') or
           (RequisitionLine."Operation No." = '') or
              (RequisitionLine."Routing No." = '')
        then
            exit;

        if not ProdOrderRoutingLine.Get(
            "Production Order Status"::Released, RequisitionLine."Prod. Order No.",
            RequisitionLine."Routing Reference No.", RequisitionLine."Routing No.", RequisitionLine."Operation No.")
        then
            exit;

        WorkCenter.SetLoadFields("Subcontractor No.");
        if not WorkCenter.Get(ProdOrderRoutingLine."Work Center No.") then
            exit;
        if WorkCenter."Subcontractor No." = '' then
            exit;

        ProdOrderRoutingComment.SetRange(Status, ProdOrderRoutingLine.Status);
        ProdOrderRoutingComment.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        ProdOrderRoutingComment.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderRoutingComment.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        ProdOrderRoutingComment.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
        if ProdOrderRoutingComment.FindSet() then
            repeat
                PurchaseLine.Init();
                PurchaseLine."Document Type" := PurchOrderLine."Document Type";
                PurchaseLine."Document No." := PurchOrderLine."Document No.";
                NextLineNo += 10000;
                PurchaseLine."Line No." := NextLineNo;
                PurchaseLine.Type := "Purchase Line Type"::" ";
                PurchaseLine."Attached to Line No." := PurchOrderLine."Line No.";
                PurchaseLine.Description := ProdOrderRoutingComment.Description;
                PurchaseLine."Description 2" := ProdOrderRoutingComment."Description 2";
                PurchaseLine.Insert();
            until ProdOrderRoutingComment.Next() = 0;
    end;

    /// <summary>
    /// Transfers the subcontracting production order line attachments to the purchase order line.
    /// </summary>
    /// <param name="PurchOrderLine">The purchase order line to copy the attachments to.</param>
    /// <param name="RequisitionLine">The requisition line for the subcontracting production order line.</param>
    internal procedure TransferSubcontractingProdOrderLineAttachments(PurchOrderLine: Record "Purchase Line"; RequisitionLine: Record "Requisition Line")
    var
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
        DocumentAttachmentMgmt: Codeunit "Document Attachment Mgmt";
    begin
        if PurchOrderLine.Type <> PurchOrderLine.Type::Item then
            exit;
        if (RequisitionLine."Prod. Order No." = '') or
           (RequisitionLine."Prod. Order Line No." = 0) or
              (RequisitionLine."Operation No." = '')
        then
            exit;
        ProdOrderRoutingLine.SetLoadFields("Work Center No.");
        if not ProdOrderRoutingLine.Get(
            "Production Order Status"::Released, RequisitionLine."Prod. Order No.",
            RequisitionLine."Routing Reference No.", RequisitionLine."Routing No.", RequisitionLine."Operation No.")
        then
            exit;
        WorkCenter.SetLoadFields("Subcontractor No.");
        if not WorkCenter.Get(ProdOrderRoutingLine."Work Center No.") then
            exit;
        if WorkCenter."Subcontractor No." = '' then
            exit;
        if not ProdOrderLine.Get(
            "Production Order Status"::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Prod. Order Line No.")
        then
            exit;

        DocumentAttachmentMgmt.CopyAttachments(ProdOrderLine, PurchOrderLine);
    end;

    procedure TransferSubcontractingProdOrderComp(var PurchaseLine: Record "Purchase Line"; var RequisitionLine: Record "Requisition Line"; var NextLineNo: Integer)
    var
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseHeader: Record "Purchase Header";
        Purchasing: Record Purchasing;
        WorkCenter: Record "Work Center";
        DimensionManagement: Codeunit DimensionManagement;
        ProvenanceMgt: Codeunit "Subc. WIP Provenance Mgt.";
        SubContractorWorkCenterNo: Code[20];
        DimensionSetIDArr: array[10] of Integer;
    begin
        ProvenanceMgt.AssertRequisitionProducer(RequisitionLine);
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        GetManufacturingSetup();
        ProdOrderRoutingLine.SetLoadFields("Work Center No.", Status, "Prod. Order No.", "Routing Link Code");
        if ProdOrderRoutingLine.Get("Production Order Status"::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Routing Reference No.", RequisitionLine."Routing No.", RequisitionLine."Operation No.") then begin
            WorkCenter.SetLoadFields("Subcontractor No.");
            if WorkCenter.Get(ProdOrderRoutingLine."Work Center No.") then begin
                SubContractorWorkCenterNo := WorkCenter."No.";
                OnBeforeHandleProdOrderRtngWorkCenterWithSubcontractor(SubContractorWorkCenterNo);
                if SubContractorWorkCenterNo <> '' then begin
                    PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
                    ProdOrderComponent.SetRange(Status, ProdOrderRoutingLine.Status);
                    ProdOrderComponent.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
                    ProdOrderComponent.SetRange("Prod. Order Line No.", RequisitionLine."Prod. Order Line No.");
                    ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Vendor-Supplied");
                    ProdOrderComponent.SetRange("Routing Link Code", ProdOrderRoutingLine."Routing Link Code");
                    if ProdOrderComponent.FindSet() then
                        repeat
                            InitPurchOrderLine(PurchaseLine, PurchaseHeader, RequisitionLine, ProdOrderComponent, NextLineNo);

                            PurchaseLine."Drop Shipment" := RequisitionLine."Sales Order Line No." <> 0;

                            if Purchasing.Get(RequisitionLine."Purchasing Code") then
                                if PurchaseLine."Special Order" then begin
                                    PurchaseLine."Special Order Sales No." := RequisitionLine."Sales Order No.";
                                    PurchaseLine."Special Order Sales Line No." := RequisitionLine."Sales Order Line No.";
                                    PurchaseLine."Special Order" := true;
                                    PurchaseLine."Drop Shipment" := false;
                                    PurchaseLine."Sales Order No." := '';
                                    PurchaseLine."Sales Order Line No." := 0;
                                    PurchaseLine.UpdateUnitCost();
                                end;

                            DimensionSetIDArr[1] := ProdOrderComponent."Dimension Set ID";
                            DimensionSetIDArr[2] := PurchaseLine."Dimension Set ID";
                            PurchaseLine."Dimension Set ID" :=
                                DimensionManagement.GetCombinedDimensionSetID(
                                    DimensionSetIDArr, PurchaseLine."Shortcut Dimension 1 Code", PurchaseLine."Shortcut Dimension 2 Code");

                            PurchaseLine."Subc. Prod. Order No." := ProdOrderRoutingLine."Prod. Order No.";
                            PurchaseLine."Subc. Prod. Order Line No." := RequisitionLine."Prod. Order Line No.";
                            PurchaseLine."Subc. Prod. Comp. Line No." := ProdOrderComponent."Line No.";
                            PurchaseLine."Subc. Routing No." := ProdOrderRoutingLine."Routing No.";
                            PurchaseLine."Subc. Rtng Reference No." := ProdOrderRoutingLine."Routing Reference No.";
                            PurchaseLine."Subc. Operation No." := ProdOrderRoutingLine."Operation No.";
                            PurchaseLine."Subc. Work Center No." := ProdOrderRoutingLine."Work Center No.";

                            PurchaseLine.Insert();
                            ProvenanceMgt.CertifyRequisitionComponent(PurchaseLine, RequisitionLine, ProdOrderComponent);
                        until ProdOrderComponent.Next() = 0;
                end;
            end
        end;
    end;

    /// <summary>
    /// Aligns purchase dates on the first synchronization, then recalculates only when the component due date changes.
    /// Preserves the component due date as the expected receipt date after standard calendar scheduling.
    /// </summary>
    internal procedure SetVendorSuppliedComponentPurchaseDates(var PurchaseLine: Record "Purchase Line"; ProdOrderComponent: Record "Prod. Order Component"): Boolean
    begin
        if PurchaseLine."Subc. Comp. Date Initialized" and
           (PurchaseLine."Subc. Last Comp. Due Date" = ProdOrderComponent."Due Date")
        then
            exit(false);

        if ProdOrderComponent."Due Date" <> 0D then begin
            // A stale promise suppresses standard backward calculation of the order date.
            PurchaseLine."Promised Receipt Date" := 0D;
            PurchaseLine.Validate("Expected Receipt Date", ProdOrderComponent."Due Date");
            if PurchaseLine."Requested Receipt Date" <> PurchaseLine."Planned Receipt Date" then
                PurchaseLine."Requested Receipt Date" := PurchaseLine."Planned Receipt Date";
            // Standard forward scheduling can move a nonworking component due date to a later working day.
            PurchaseLine."Expected Receipt Date" := ProdOrderComponent."Due Date";
        end;
        PurchaseLine."Subc. Last Comp. Due Date" := ProdOrderComponent."Due Date";
        PurchaseLine."Subc. Comp. Date Initialized" := true;
        exit(true);
    end;

    /// <summary>
    /// Opens the subcontracting purchase order(s) marked during the current CreateSubcontractingOrdersForRoutingLineSelection call on this instance. Does nothing if no purchase order was marked (for example when called directly).
    /// </summary>
    /// <param name="ProdOrderNo">The production order the subcontracting orders were created for.</param>
    /// <param name="NoOfCreatedPurchOrder">The number of Carry Out runs performed during creation.</param>
    procedure ShowCreatedPurchaseOrder(ProdOrderNo: Code[20]; NoOfCreatedPurchOrder: Integer)
    var
        InstructionMgt: Codeunit "Instruction Mgt.";
        SubcNotificationMgmt: Codeunit "Subc. Notification Mgmt.";
        NoOfMarkedPurchaseOrders: Integer;
        IsHandled: Boolean;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        OnBeforeShowCreatedPurchaseOrder(ProdOrderNo, NoOfCreatedPurchOrder, IsHandled);
        if IsHandled then
            exit;

        CreatedPurchaseHeader.MarkedOnly(true);
        NoOfMarkedPurchaseOrders := CreatedPurchaseHeader.Count();
        if NoOfMarkedPurchaseOrders = 0 then
            exit;

        if InstructionMgt.IsEnabled(SubcNotificationMgmt.GetShowCreatedSubContPurchOrderCode()) then
            if InstructionMgt.ShowConfirm(GetPurchOrderCreatedMessage(NoOfMarkedPurchaseOrders), SubcNotificationMgmt.GetShowCreatedSubContPurchOrderCode()) and
                GuiAllowed()
            then
                if NoOfMarkedPurchaseOrders > 1 then
                    PageManagement.PageRunList(CreatedPurchaseHeader)
                else
                    if CreatedPurchaseHeader.FindFirst() then
                        PageManagement.PageRun(CreatedPurchaseHeader);

        CreatedPurchaseHeader.MarkedOnly(false);
    end;

    local procedure GetPurchOrderCreatedMessage(NoOfCreatedPurchOrder: Integer): Text
    begin
        if NoOfCreatedPurchOrder > 1 then
            exit(StrSubstNo(PurchOrderCreatedPluralTxt, NoOfCreatedPurchOrder));
        exit(PurchOrderCreatedSingularTxt);
    end;

    local procedure CheckProdOrderRtngLine(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var ProdOrderLine: Record "Prod. Order Line"): Boolean
    begin
        if ProdOrderRoutingLine.Status <> "Production Order Status"::Released then
            Error(CreationOfSubcontractingOrderIsNotAllowedErr, ProdOrderRoutingLine."Prod. Order No.");

        ProdOrderLine.SetCurrentKey(Status, "Prod. Order No.", "Routing No.", "Routing Reference No.");
        ProdOrderLine.SetRange(Status, ProdOrderRoutingLine.Status);
        ProdOrderLine.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        ProdOrderLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        ProdOrderLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderLine.SetFilter("Remaining Quantity", '<>%1', 0);
        if ProdOrderLine.IsEmpty() then
            exit(false);

        SubcontractingManagement.CheckSubcontractingWorkCenter(ProdOrderRoutingLine."Work Center No.");
        exit(true);
    end;

    internal procedure ShowExistingPurchaseOrdersForRoutingLines(var ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    var
        PurchaseLine: Record "Purchase Line";
        ConfirmManagement: Codeunit "Confirm Management";
        ExistingPOFound: Boolean;
        ProdOrderNo: Code[20];
    begin
        if not ProdOrderRoutingLine.FindSet() then
            exit;

        ProdOrderNo := ProdOrderRoutingLine."Prod. Order No.";
        repeat
            PurchaseLine.SetCurrentKey("Document Type", Type, "Prod. Order No.");
            PurchaseLine.SetRange("Document Type", "Purchase Document Type"::Order);
            PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
            PurchaseLine.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
            PurchaseLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
            PurchaseLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
            PurchaseLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
            if not PurchaseLine.IsEmpty() then
                ExistingPOFound := true;
        until (ProdOrderRoutingLine.Next() = 0) or ExistingPOFound;

        if not ExistingPOFound then
            exit;

        if not ConfirmManagement.GetResponseOrDefault(PurchOrderAlreadyCreatedQst, false) then
            exit;

        PurchaseLine.Reset();
        PurchaseLine.SetCurrentKey("Document Type", Type, "Prod. Order No.");
        PurchaseLine.SetRange("Document Type", "Purchase Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProdOrderNo);
        PageManagement.PageRun(PurchaseLine);
    end;

    internal procedure CreateSubcontractingOrdersForRoutingLineSelection(var ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Integer
    var
        NoOfCreatedPurchOrder: Integer;
    begin
        CreatedPurchaseHeader.Reset();
        CreatedPurchaseHeader.ClearMarks();
        ProdOrderRoutingLine.SetRange(Type, "Capacity Type"::"Work Center");
        ShowExistingPurchaseOrdersForRoutingLines(ProdOrderRoutingLine);
        if ProdOrderRoutingLine.FindSet() then
            repeat
                NoOfCreatedPurchOrder += CreateSubcontractingPurchaseOrderFromRoutingLine(ProdOrderRoutingLine);
            until ProdOrderRoutingLine.Next() = 0;
        exit(NoOfCreatedPurchOrder);
    end;

    local procedure CheckProdOrderComponentLines(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Boolean
    var
        ProdOrderComponent: Record "Prod. Order Component";
        WorkCenter: Record "Work Center";
        Vendor: Record Vendor;
        ConfirmManagement: Codeunit "Confirm Management";
    begin
        WorkCenter.SetLoadFields("Subcontractor No.");
        WorkCenter.Get(ProdOrderRoutingLine."Work Center No.");

        Vendor.SetLoadFields("Subc. Location Code");
        if not Vendor.Get(WorkCenter."Subcontractor No.") then
            exit(true);

        ProdOrderComponent.SetRange(Status, ProdOrderRoutingLine.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProdOrderRoutingLine."Prod. Order No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", ProdOrderRoutingLine."Routing Reference No.");
        ProdOrderComponent.SetRange("Routing Link Code", ProdOrderRoutingLine."Routing Link Code");
        ProdOrderComponent.SetRange("Component Supply Method", "Component Supply Method"::"Transfer to Vendor");

        ProdOrderComponent.SetRange("Location Code", '');
        if not ProdOrderComponent.IsEmpty() then
            if not ConfirmManagement.GetResponseOrDefault(BlankLocationConfirmQst, true) then
                exit(false);

        if Vendor."Subc. Location Code" <> '' then begin
            ProdOrderComponent.SetRange("Location Code", Vendor."Subc. Location Code");
            if not ProdOrderComponent.IsEmpty() then
                if not ConfirmManagement.GetResponseOrDefault(StrSubstNo(SameAsSubcLocConfirmQst, Vendor."Subc. Location Code", Vendor."No."), true) then
                    exit(false);
        end;

        exit(true);
    end;

    local procedure CreateSubcontractingPurchase(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ProdOrderLine: Record "Prod. Order Line"; QtyToPurch: Decimal; var NoOfCreatedPurchOrder: Integer)
    var
        RequisitionLine: Record "Requisition Line";
        CarryOutActionMsgReq: Report "Carry Out Action Msg. - Req.";
        ExistingPurchaseOrderNos: List of [Code[20]];
    begin
        ProdOrderLine.CalcFields("Total Exp. Oper. Output (Qty.)");

        RequisitionLine.SetRange("Worksheet Template Name", ManufacturingSetup."Subcontracting Template Name");
        RequisitionLine.SetRange("Journal Batch Name", ManufacturingSetup."Subcontracting Batch Name");
        FilterReqLineWithProdOrderAndRtngLine(RequisitionLine, ProdOrderLine, ProdOrderRoutingLine);
        if RequisitionLine.FindFirst() then
            RequisitionLine.Delete();

        InsertReqWkshLine(ProdOrderRoutingLine, ProdOrderLine, ManufacturingSetup."Subcontracting Template Name", ManufacturingSetup."Subcontracting Batch Name", QtyToPurch);

        if RequisitionLine.FindFirst() then begin
            CollectExistingSubcPurchaseOrderNos(ProdOrderLine, ProdOrderRoutingLine, ExistingPurchaseOrderNos);
            CarryOutActionMsgReq.UseRequestPage(false);
            CarryOutActionMsgReq.SetReqWkshLine(RequisitionLine);
            CarryOutActionMsgReq.SetHideDialog(true);
            CarryOutActionMsgReq.RunModal();
            Clear(CarryOutActionMsgReq);
            NoOfCreatedPurchOrder += 1;
            MarkNewlyCreatedSubcPurchaseOrder(ProdOrderLine, ProdOrderRoutingLine, ExistingPurchaseOrderNos);
        end;
    end;

    local procedure CollectExistingSubcPurchaseOrderNos(ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var ExistingPurchaseOrderNos: List of [Code[20]])
    var
        PurchaseLine: Record "Purchase Line";
    begin
        FilterSubcPurchaseLineForRoutingLine(PurchaseLine, ProdOrderLine, ProdOrderRoutingLine);
        if PurchaseLine.FindSet() then
            repeat
                if not ExistingPurchaseOrderNos.Contains(PurchaseLine."Document No.") then
                    ExistingPurchaseOrderNos.Add(PurchaseLine."Document No.");
            until PurchaseLine.Next() = 0;
    end;

    local procedure MarkNewlyCreatedSubcPurchaseOrder(ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ExistingPurchaseOrderNos: List of [Code[20]])
    var
        PurchaseLine: Record "Purchase Line";
        MarkedPurchaseOrderNos: List of [Code[20]];
    begin
        FilterSubcPurchaseLineForRoutingLine(PurchaseLine, ProdOrderLine, ProdOrderRoutingLine);
        if PurchaseLine.FindSet() then
            repeat
                if (not ExistingPurchaseOrderNos.Contains(PurchaseLine."Document No.")) and
                   (not MarkedPurchaseOrderNos.Contains(PurchaseLine."Document No."))
                then
                    if CreatedPurchaseHeader.Get("Purchase Document Type"::Order, PurchaseLine."Document No.") then begin
                        CreatedPurchaseHeader.Mark(true);
                        MarkedPurchaseOrderNos.Add(PurchaseLine."Document No.");
                    end;
            until PurchaseLine.Next() = 0;

        if MarkedPurchaseOrderNos.Count() > 0 then
            exit;

        // Carry Out updated an existing open purchase order instead of creating a new one;
        // mark it so the confirmation prompt can still open the affected order.
        if PurchaseLine.FindSet() then
            repeat
                if not MarkedPurchaseOrderNos.Contains(PurchaseLine."Document No.") then
                    if CreatedPurchaseHeader.Get("Purchase Document Type"::Order, PurchaseLine."Document No.") then begin
                        CreatedPurchaseHeader.Mark(true);
                        MarkedPurchaseOrderNos.Add(PurchaseLine."Document No.");
                    end;
            until PurchaseLine.Next() = 0;
    end;

    local procedure FilterSubcPurchaseLineForRoutingLine(var PurchaseLine: Record "Purchase Line"; ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        PurchaseLine.Reset();
        PurchaseLine.SetCurrentKey("Prod. Order No.", "Prod. Order Line No.", "Routing No.", "Operation No.");
        PurchaseLine.SetRange("Document Type", "Purchase Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProdOrderLine."Prod. Order No.");
        PurchaseLine.SetRange("Prod. Order Line No.", ProdOrderLine."Line No.");
        PurchaseLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        PurchaseLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
        PurchaseLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
        PurchaseLine.SetRange("Planning Flexibility", "Reservation Planning Flexibility"::Unlimited);
        PurchaseLine.SetRange("Quantity Received", 0);
        PurchaseLine.SetLoadFields("Document No.");
    end;

    local procedure FilterReqLineWithProdOrderAndRtngLine(var RequisitionLine: Record "Requisition Line"; ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line")
    begin
        RequisitionLine.SetRange("Prod. Order No.", ProdOrderLine."Prod. Order No.");
        RequisitionLine.SetRange("Prod. Order Line No.", ProdOrderLine."Line No.");

        RequisitionLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        RequisitionLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
        RequisitionLine.SetRange("Work Center No.", ProdOrderRoutingLine."Work Center No.");
        RequisitionLine.SetRange("Routing Reference No.", ProdOrderRoutingLine."Routing Reference No.");
    end;

    local procedure GetBaseQtyToPurchase(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ProdOrderLine: Record "Prod. Order Line") BaseQuantityToPurch: Decimal
    var
        MfgCostCalculationMgt: Codeunit "Mfg. Cost Calculation Mgt.";
        ActOutputQtyBase: Decimal;
        OutputQtyBaseOnPurchOrder: Decimal;
        QtyAdjdForRoutingScrap: Decimal;
        QtyAdjForBomScrap: Decimal;
    begin
        QtyAdjForBomScrap := MfgCostCalculationMgt.CalcQtyAdjdForBOMScrap(ProdOrderLine."Quantity (Base)", ProdOrderLine."Scrap %");

        QtyAdjdForRoutingScrap := MfgCostCalculationMgt.CalcQtyAdjdForRoutingScrap(QtyAdjForBomScrap, ProdOrderRoutingLine."Scrap Factor % (Accumulated)", ProdOrderRoutingLine."Fixed Scrap Qty. (Accum.)");

        OutputQtyBaseOnPurchOrder := MfgCostCalculationMgt.CalcOutputQtyBaseOnPurchOrder(ProdOrderLine, ProdOrderRoutingLine);

        ActOutputQtyBase := MfgCostCalculationMgt.CalcActOutputQtyBase(ProdOrderLine, ProdOrderRoutingLine);

        BaseQuantityToPurch := QtyAdjdForRoutingScrap - (OutputQtyBaseOnPurchOrder + ActOutputQtyBase);

        exit(BaseQuantityToPurch);
    end;

    local procedure GetManufacturingSetup()
    begin
        if HasManufacturingSetup then
            exit;
        HasManufacturingSetup := ManufacturingSetup.Get();
    end;

    local procedure GetLineNoBeforeInsertedLineNo(PurchaseLine: Record "Purchase Line") BeforeLineNo: Integer
    var
        ToPurchaseLine: Record "Purchase Line";
        LineSpacing: Integer;
    begin
        ToPurchaseLine.Reset();
        ToPurchaseLine.SetRange("Document Type", PurchaseLine."Document Type");
        ToPurchaseLine.SetRange("Document No.", PurchaseLine."Document No.");
        ToPurchaseLine := PurchaseLine;
#pragma warning disable AA0181
        if ToPurchaseLine.Find('<') then begin
#pragma warning restore AA0181
            LineSpacing :=
              (PurchaseLine."Line No." - ToPurchaseLine."Line No.") div 2;
            if LineSpacing = 0 then
                Error(NotEnoughSpaceErr);
        end else
            LineSpacing := 5000;

        BeforeLineNo := PurchaseLine."Line No." - LineSpacing;
    end;

    local procedure GetNextReqLineNo(RequisitionLine: Record "Requisition Line"): Integer
    var
        RequisitionLine2: Record "Requisition Line";
        NextLineNo: Integer;
    begin
        RequisitionLine2.SetRange("Worksheet Template Name", RequisitionLine."Worksheet Template Name");
        RequisitionLine2.SetRange("Journal Batch Name", RequisitionLine."Journal Batch Name");
        RequisitionLine2.SetLoadFields("Line No.");
        if RequisitionLine2.FindLast() then
            NextLineNo := RequisitionLine2."Line No." + 10000
        else
            NextLineNo += 10000;
        exit(NextLineNo);
    end;

    local procedure InitPurchOrderLine(var PurchaseLine: Record "Purchase Line"; PurchaseHeader: Record "Purchase Header"; RequisitionLine: Record "Requisition Line"; ProdOrderComponent: Record "Prod. Order Component"; var NextLineNo: Integer)
    var
        Item: Record Item;
    begin
        GetManufacturingSetup();

        Item.SetLoadFields("Item Category Code");
        Item.Get(ProdOrderComponent."Item No.");

        PurchaseLine.Init();
        PurchaseLine.BlockDynamicTracking(true);
        PurchaseLine."Document Type" := "Purchase Document Type"::Order;
        PurchaseLine."Buy-from Vendor No." := RequisitionLine."Vendor No.";
        PurchaseLine."Document No." := PurchaseHeader."No.";
        NextLineNo := NextLineNo + 10000;
        PurchaseLine."Line No." := NextLineNo;

        PurchaseLine.Validate(Type, "Purchase Line Type"::Item);

        PurchaseLine.Validate("No.", ProdOrderComponent."Item No.");

        PurchaseLine.Validate("Variant Code", ProdOrderComponent."Variant Code");

        PurchaseLine.Validate("Location Code", ProdOrderComponent."Location Code");
        if ProdOrderComponent."Bin Code" <> '' then
            PurchaseLine.Validate("Bin Code", ProdOrderComponent."Bin Code");
        PurchaseLine.Validate("Unit of Measure Code", ProdOrderComponent."Unit of Measure Code");
        PurchaseLine."Qty. per Unit of Measure" := ProdOrderComponent."Qty. per Unit of Measure";

        PurchaseLine.Validate(Quantity, ProdOrderComponent."Remaining Quantity");

        if ManufacturingSetup."Component Direct Unit Cost" <> ManufacturingSetup."Component Direct Unit Cost"::Standard then begin
            if PurchaseHeader."Prices Including VAT" then
                PurchaseLine.Validate("Direct Unit Cost", ProdOrderComponent."Direct Unit Cost" * (1 + PurchaseLine."VAT %" / 100))
            else
                PurchaseLine.Validate("Direct Unit Cost", ProdOrderComponent."Direct Unit Cost");
            PurchaseLine.Validate("Line Discount %", RequisitionLine."Line Discount %");
        end;

        PurchaseLine.Description := ProdOrderComponent.Description;
        PurchaseLine."Description 2" := ProdOrderComponent."Description 2";

        PurchaseLine."Sales Order No." := RequisitionLine."Sales Order No.";
        PurchaseLine."Sales Order Line No." := RequisitionLine."Sales Order Line No.";

        PurchaseLine."Item Category Code" := Item."Item Category Code";
        PurchaseLine.Validate("Purchasing Code", RequisitionLine."Purchasing Code");

        SetVendorSuppliedComponentPurchaseDates(PurchaseLine, ProdOrderComponent);
    end;

    local procedure InsertReqWkshLine(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; ProdOrderLine: Record "Prod. Order Line"; ReqWkshTemplateName: Code[10]; WkshName: Code[10]; QtyToPurch: Decimal)
    var
        GeneralLedgerSetup: Record "General Ledger Setup";
        PurchaseLine: Record "Purchase Line";
        RequisitionLine: Record "Requisition Line";
        WorkCenter: Record "Work Center";
    begin
        WorkCenter.SetLoadFields("Subcontractor No.", "Unit Cost Calculation", "Location Code", "Open Shop Floor Bin Code");
        WorkCenter.Get(ProdOrderRoutingLine."Work Center No.");
        RequisitionLine.GetProdOrderLine(ProdOrderLine);

        ProdOrderLine.CalcFields("Total Exp. Oper. Output (Qty.)");

        RequisitionLine.SetSubcontracting(true);
        RequisitionLine.BlockDynamicTracking(true);

        RequisitionLine.Init();
        RequisitionLine."Worksheet Template Name" := ReqWkshTemplateName;
        RequisitionLine."Journal Batch Name" := WkshName;

        RequisitionLine."Line No." := GetNextReqLineNo(RequisitionLine);

        RequisitionLine.Validate(Type, "Requisition Line Type"::Item);
        RequisitionLine.Validate("No.", ProdOrderLine."Item No.");
        RequisitionLine.Validate("Variant Code", ProdOrderLine."Variant Code");
        RequisitionLine.Validate("Unit of Measure Code", ProdOrderLine."Unit of Measure Code");
        RequisitionLine.Validate(Quantity, QtyToPurch);

        GeneralLedgerSetup.Get();
        if RequisitionLine.Quantity <> 0 then begin
            if WorkCenter."Unit Cost Calculation" = "Unit Cost Calculation Type"::Units then
                RequisitionLine.Validate("Direct Unit Cost",
                    Round(
                        ProdOrderRoutingLine."Direct Unit Cost" * ProdOrderLine."Qty. per Unit of Measure",
                        GeneralLedgerSetup."Unit-Amount Rounding Precision"))
            else
                RequisitionLine.Validate("Direct Unit Cost",
                    Round(
                        (ProdOrderRoutingLine."Expected Operation Cost Amt." - ProdOrderRoutingLine."Expected Capacity Ovhd. Cost") /
                        ProdOrderLine."Total Exp. Oper. Output (Qty.)",
                        GeneralLedgerSetup."Unit-Amount Rounding Precision"))
        end else
            RequisitionLine.Validate("Direct Unit Cost", 0);

        RequisitionLine."Qty. per Unit of Measure" := 0;
        RequisitionLine."Quantity (Base)" := 0;
        RequisitionLine."Qty. Rounding Precision" := ProdOrderLine."Qty. Rounding Precision";
        RequisitionLine."Qty. Rounding Precision (Base)" := ProdOrderLine."Qty. Rounding Precision (Base)";
        RequisitionLine."Prod. Order No." := ProdOrderLine."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProdOrderLine."Line No.";
        RequisitionLine."Due Date" := ProdOrderRoutingLine."Ending Date";
        RequisitionLine."Requester ID" := CopyStr(UserId(), 1, MaxStrLen(RequisitionLine."Requester ID"));

        RequisitionLine."Location Code" := ProdOrderLine."Location Code";
        RequisitionLine."Bin Code" := ProdOrderLine."Bin Code";

        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Operation No." := ProdOrderRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := ProdOrderRoutingLine."Work Center No.";
        RequisitionLine."Variant Code" := ProdOrderLine."Variant Code";

        RequisitionLine.Validate("Vendor No.", WorkCenter."Subcontractor No.");
        SubcontractingManagement.SetSubcontractingOrderDate(RequisitionLine, ProdOrderRoutingLine."Starting Date");

        RequisitionLine.Description := ProdOrderRoutingLine.Description;
        RequisitionLine."Description 2" := ProdOrderRoutingLine."Description 2";
        RequisitionLine.Validate("Subc. Standard Task Code", ProdOrderRoutingLine."Standard Task Code");
        SetVendorItemNo(RequisitionLine);

        if PurchLineExists(PurchaseLine, ProdOrderLine, ProdOrderRoutingLine) then begin
            RequisitionLine.Validate(Quantity, RequisitionLine.Quantity + PurchaseLine."Outstanding Quantity");
            RequisitionLine."Quantity (Base)" := 0;
            RequisitionLine."Replenishment System" := "Replenishment System"::Purchase;

            RequisitionLine."Ref. Order No." := PurchaseLine."Document No.";
            RequisitionLine."Ref. Order Type" := RequisitionLine."Ref. Order Type"::Purchase;
            RequisitionLine."Ref. Line No." := PurchaseLine."Line No.";

            if PurchaseLine."Expected Receipt Date" = RequisitionLine."Due Date" then
                RequisitionLine."Action Message" := "Action Message Type"::"Change Qty."
            else
                RequisitionLine."Action Message" := "Action Message Type"::"Resched. & Chg. Qty.";
            RequisitionLine."Accept Action Message" := true;
        end else begin
            RequisitionLine."Replenishment System" := "Replenishment System"::"Prod. Order";
            RequisitionLine."Ref. Order Type" := RequisitionLine."Ref. Order Type"::Purchase;
            RequisitionLine."Action Message" := "Action Message Type"::New;
            RequisitionLine."Accept Action Message" := true;
        end;

        if RequisitionLine."Action Message" = "Action Message Type"::New then
            RequisitionLine.GetDimFromProdOrderLine(ProdOrderLine, true)
        else
            RequisitionLine.GetDimFromRefOrderLine(true);

        RequisitionLine.Insert();
    end;

    local procedure SetVendorItemNo(var RequisitionLine: Record "Requisition Line")
    var
        Item: Record Item;
        ItemVendor: Record "Item Vendor";
    begin
        if RequisitionLine."No." = '' then
            exit;

        if Item."No." <> RequisitionLine."No." then begin
            Item.SetLoadFields("No.");
            Item.Get(RequisitionLine."No.");
        end;

        ItemVendor.Init();
        ItemVendor."Vendor No." := RequisitionLine."Vendor No.";
        ItemVendor."Variant Code" := RequisitionLine."Variant Code";
        Item.FindItemVend(ItemVendor, RequisitionLine."Location Code");
        RequisitionLine.Validate("Vendor Item No.", ItemVendor."Vendor Item No.");
    end;

    local procedure PurchLineExists(var PurchaseLine: Record "Purchase Line"; ProdOrderLine: Record "Prod. Order Line"; ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Boolean
    begin
        PurchaseLine.SetCurrentKey("Prod. Order No.", "Prod. Order Line No.", "Routing No.", "Operation No.");
        PurchaseLine.SetRange("Prod. Order No.", ProdOrderLine."Prod. Order No.");
        PurchaseLine.SetRange("Prod. Order Line No.", ProdOrderLine."Line No.");
        PurchaseLine.SetRange("Routing No.", ProdOrderRoutingLine."Routing No.");
        PurchaseLine.SetRange("Operation No.", ProdOrderRoutingLine."Operation No.");
        PurchaseLine.SetRange("Document Type", "Purchase Document Type"::Order);
        PurchaseLine.SetRange(Type, "Purchase Line Type"::Item);
        PurchaseLine.SetRange("Planning Flexibility", "Reservation Planning Flexibility"::Unlimited);
        PurchaseLine.SetRange("Quantity Received", 0);
        exit(PurchaseLine.FindFirst());
    end;

    [InternalEvent(false, false)]
    local procedure OnBeforeHandleProdOrderRtngWorkCenterWithSubcontractor(var SubContractorWorkCenterNo: Code[20])
    begin
    end;

    [InternalEvent(false, false)]
    local procedure OnBeforeShowCreatedPurchaseOrder(ProdOrderNo: Code[20]; NoOfCreatedPurchOrder: Integer; var IsHandled: Boolean)
    begin
    end;
}