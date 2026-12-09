// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Foundation.Enums;
using Microsoft.Foundation.NoSeries;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Warehouse.Document;

codeunit 20541 "Subc. Transfer WIP Posting"
{

    Permissions = TableData "Subcontractor WIP Ledger Entry" = RIMD;

    var
#if not CLEAN28
#pragma warning disable AL0432
        SubcFeatureFlagHandler: Codeunit "Subc. Feature Flag Handler";
#pragma warning restore AL0432
#endif
        WIPLedgEntryNo: Integer;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Header", OnUpdateTransLinesOnAfterUpdateFromDirectTransfer, '', false, false)]
    local procedure OnUpdateTransLinesOnAfterUpdateFromDirectTransfer(var TransferLine: Record "Transfer Line"; TempTransferLine: Record "Transfer Line")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TempTransferLine."Transfer WIP Item" then begin
            if not TransferLine."Transfer WIP Item" then
                TransferLine.Validate("Transfer WIP Item", TempTransferLine."Transfer WIP Item");
            TransferLine.UpdateDescriptions();
        end;
        ReceiptSource.SetRange("Supply Lot ID", SubcontractorWIPLedgerEntry."Supply Lot ID");
        ReceiptSource.SetFilter("Receipt Application ID", '<>%1', EmptyGuid);
        if ReceiptSource.FindFirst() then begin
            SubcontractorWIPLedgerEntry."Receipt Application ID" := ReceiptSource."Receipt Application ID";
            SubcontractorWIPLedgerEntry."Purchase Receipt No." := ReceiptSource."Purchase Receipt No.";
            SubcontractorWIPLedgerEntry."Purchase Receipt Line No." := ReceiptSource."Purchase Receipt Line No.";
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Header", OnBeforeValidateEvent, "Direct Transfer", false, false)]
    local procedure UpdateTransferRoutesOnBeforeUpdateTransLines(var Rec: Record "Transfer Header"; var xRec: Record "Transfer Header"; CurrFieldNo: Integer)
    var
        TransferRoute: Record "Transfer Route";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if not Rec."Direct Transfer" and xRec."Direct Transfer" then
            TransferRoute.GetTransferRoute(
                              Rec."Transfer-from Code", Rec."Transfer-to Code", Rec."In-Transit Code",
                              Rec."Shipping Agent Code", Rec."Shipping Agent Service Code");
    end;


    [EventSubscriber(ObjectType::Table, Database::"Transfer Line", OnBeforeValidateQuantityShipIsBalanced, '', false, false)]
    local procedure HandleWipTransferOnBeforeValidateQuantityShipIsBalanced(var TransferLine: Record "Transfer Line"; xTransferLine: Record "Transfer Line"; var IsHandled: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TransferLine."Transfer WIP Item" then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Line", OnBeforeValidateQuantityReceiveIsBalanced, '', false, false)]
    local procedure HandleWipTransferOnBeforeValidateQuantityReceiveIsBalanced(var TransferLine: Record "Transfer Line"; xTransferLine: Record "Transfer Line"; var IsHandled: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TransferLine."Transfer WIP Item" then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Shipment", OnBeforeCheckItemInInventory, '', false, false)]
    local procedure HandleWipTransferOnBeforeCheckItemInInventory(TransferLine: Record "Transfer Line"; var IsHandled: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TransferLine."Transfer WIP Item" then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Receipt", OnBeforePostItemJnlLine, '', false, false)]
    local procedure HandleWipTransferOnBeforePostItemJnlLine(var TransferReceiptHeader: Record "Transfer Receipt Header"; var IsHandled: Boolean; TransferReceiptLine: Record "Transfer Receipt Line")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TransferReceiptLine."Transfer WIP Item" then
            IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Check Line", OnBeforeCheckEmptyQuantity, '', false, false)]
    local procedure HandleWipTransferOnBeforeCheckEmptyQuantity(ItemJnlLine: Record "Item Journal Line"; var IsHandled: Boolean)
    var
        TransferLine: Record "Transfer Line";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if ItemJnlLine."Order Type" <> "Inventory Order Type"::Transfer then
            exit;
        TransferLine.SetLoadFields("Transfer WIP Item");
        if not TransferLine.Get(ItemJnlLine."Order No.", ItemJnlLine."Order Line No.") then
            exit;
        if not TransferLine."Transfer WIP Item" then
            exit;
        IsHandled := true;
    end;

    ///Sets the transfer line number on direct-transfer WIP journal lines for empty-quantity validation.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Transfer", OnPostItemJnlLineBeforeItemJnlPostLineRunWithCheck, '', false, false)]
    local procedure HandleWipTransferOnPostItemJnlLineBeforeItemJnlPostLineRunWithCheck(var ItemJournalLine: Record "Item Journal Line"; TransferLine: Record "Transfer Line"; DirectTransHeader: Record "Direct Trans. Header"; DirectTransLine: Record "Direct Trans. Line"; CommitIsSuppressed: Boolean; PreviewMode: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if not TransferLine."Transfer WIP Item" then
            exit;

        ItemJournalLine."Order Line No." := TransferLine."Line No.";
    end;


    [EventSubscriber(ObjectType::Table, Database::"Transfer Shipment Line", OnAfterCopyFromTransferLine, '', false, false)]
    local procedure HandleWipTransferShipmentLineOnAfterCopyFromTransferLine(var TransferShipmentLine: Record "Transfer Shipment Line"; TransferLine: Record "Transfer Line")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        TransferShipmentLine."Transfer WIP Item" := TransferLine."Transfer WIP Item";
        TransferShipmentLine."Subc. WIP State" := TransferLine."Subc. WIP State";
        TransferShipmentLine."Subc. State Tracked" := TransferLine."Subc. State Tracked";
        TransferShipmentLine."Subc. WIP Lineage ID" := TransferLine."Subc. WIP Lineage ID";
        TransferShipmentLine."Subc. Supply Lot ID" := TransferLine."Subc. Supply Lot ID";
        TransferShipmentLine."Subc. Source Position No." := TransferLine."Subc. Source Position No.";
        CreateWIPLedgerEntryForShipment(TransferShipmentLine, TransferLine);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Receipt Line", OnAfterCopyFromTransferLine, '', false, false)]
    local procedure HandleWipTransferReceiptLineOnAfterCopyFromTransferLine(var TransferReceiptLine: Record "Transfer Receipt Line"; TransferLine: Record "Transfer Line")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        TransferReceiptLine."Transfer WIP Item" := TransferLine."Transfer WIP Item";
        TransferReceiptLine."Subc. WIP State" := TransferLine."Subc. WIP State";
        TransferReceiptLine."Subc. State Tracked" := TransferLine."Subc. State Tracked";
        TransferReceiptLine."Subc. WIP Lineage ID" := TransferLine."Subc. WIP Lineage ID";
        TransferReceiptLine."Subc. Supply Lot ID" := TransferLine."Subc. Supply Lot ID";
        TransferReceiptLine."Subc. Source Position No." := TransferLine."Subc. Source Position No.";
        CreateWIPLedgerEntryForReceive(TransferReceiptLine, TransferLine);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Direct Trans. Line", OnAfterCopyFromTransferLine, '', false, false)]
    local procedure HandleWipDirectTransLineOnAfterCopyFromTransferLine(var DirectTransLine: Record "Direct Trans. Line"; TransferLine: Record "Transfer Line")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        DirectTransLine."Transfer WIP Item" := TransferLine."Transfer WIP Item";
        DirectTransLine."Subc. WIP State" := TransferLine."Subc. WIP State";
        DirectTransLine."Subc. State Tracked" := TransferLine."Subc. State Tracked";
        DirectTransLine."Subc. WIP Lineage ID" := TransferLine."Subc. WIP Lineage ID";
        DirectTransLine."Subc. Supply Lot ID" := TransferLine."Subc. Supply Lot ID";
        DirectTransLine."Subc. Source Position No." := TransferLine."Subc. Source Position No.";
        CreateWIPLedgerEntryForDirectTransfer(DirectTransLine, TransferLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Transfer Shipment", OnNoItemLedgerEntriesCheckIsNeeded, '', false, false)]
    local procedure HandleWipTransferOnNoItemLedgerEntriesCheckIsNeeded(TransShptLine: Record "Transfer Shipment Line"; var NoCheckNeeded: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TransShptLine."Transfer WIP Item" then
            NoCheckNeeded := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Line", OnBeforeShowReservation, '', false, false)]
    local procedure HandleWipTransferOnBeforeShowReservation(var TransferLine: Record "Transfer Line"; var IsHandled: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        TransferLine.TestField("Transfer WIP Item", false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Reservation Management", OnSetReservSource, '', false, false)]
    local procedure HandleWipTransferOnSetReservSource(var Sender: Codeunit "Reservation Management"; SourceRecRef: RecordRef; var ReservEntry: Record "Reservation Entry"; Direction: Enum "Transfer Direction"; var RefOrderType: Enum "Requisition Ref. Order Type"; var PlanningLineOrigin: Enum "Planning Line Origin Type"; Positive: Boolean)
    var
        TransferLine: Record "Transfer Line";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if SourceRecRef.Number = Database::"Transfer Line" then begin
            SourceRecRef.SetTable(TransferLine);
            if TransferLine."Transfer WIP Item" then
                TransferLine.CheckForExistingReservationsOrItemTracking();
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Line", OnBeforeOpenItemTrackingLines, '', false, false)]
    local procedure HandleWipTransferOnBeforeOpenItemTrackingLines(var TransferLine: Record "Transfer Line"; var IsHandled: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        TransferLine.TestField("Transfer WIP Item", false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Transfer Warehouse Mgt.", OnBeforeCheckIfTransLine2ReceiptLine, '', false, false)]
    local procedure HandleWipTransferOnBeforeCheckIfTransLine2ReceiptLine(var TransferLine: Record "Transfer Line"; var IsHandled: Boolean; var ReturnValue: Boolean)
    var
        Location: Record Location;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if TransferLine."Transfer WIP Item" then begin
            TransferLine.CalcFields("Whse. Inbnd. Otsdg. Qty");
            if Location.GetLocationSetup(TransferLine."Transfer-to Code", Location) then
                if Location."Use As In-Transit" then begin
                    IsHandled := true;
                    ReturnValue := false;
                    exit;
                end;
            IsHandled := true;
            ReturnValue := (TransferLine."Qty. in Transit" > TransferLine."Whse. Inbnd. Otsdg. Qty");
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Transfer Warehouse Mgt.", OnTransLine2ReceiptLineOnAfterInitNewLine, '', false, false)]
    local procedure HandleWipTransferOnTransLine2ReceiptLineOnAfterInitNewLine(var WarehouseReceiptLine: Record "Warehouse Receipt Line"; WarehouseReceiptHeader: Record "Warehouse Receipt Header"; TransferLine: Record "Transfer Line"; var QtyOnRcptLineSet: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        WarehouseReceiptLine."Transfer WIP Item" := TransferLine."Transfer WIP Item";
        if WarehouseReceiptLine."Transfer WIP Item" then begin
            WarehouseReceiptLine.Validate("Qty. Received", TransferLine."Quantity Received");
            TransferLine.CalcFields("Whse. Inbnd. Otsdg. Qty");
            WarehouseReceiptLine.Quantity := TransferLine."Quantity Received" + TransferLine."Qty. in Transit" - TransferLine."Whse. Inbnd. Otsdg. Qty";
            WarehouseReceiptLine."Qty. (Base)" := 0;
            WarehouseReceiptLine.InitOutstandingQtys();
            QtyOnRcptLineSet := true;
        end;
    end;

    local procedure CreateWIPLedgerEntryForShipment(var TransferShipmentLine: Record "Transfer Shipment Line"; TransferLine: Record "Transfer Line")
    begin
        if not TransferShipmentLine."Transfer WIP Item" then
            exit;

        if IsUsedAsSubcontractingLocation(TransferLine."Transfer-from Code") then
            CreateAndInsertWIPLedgerEntry(
                TransferLine,
                "WIP Ledger Entry Type"::"Negative Adjustment",
                TransferLine."Transfer-from Code",
                false,
                true,
                -TransferLine.CalcBaseQty(TransferShipmentLine.Quantity),
                TransferShipmentLine."Document No.",
                 TransferShipmentLine."Line No.");

        if TransferLine."In-Transit Code" <> '' then
            CreateAndInsertWIPLedgerEntry(
                TransferLine,
                "WIP Ledger Entry Type"::"Positive Adjustment",
                TransferLine."In-Transit Code",
                true,
                true,
                TransferLine.CalcBaseQty(TransferShipmentLine.Quantity),
                TransferShipmentLine."Document No.",
                TransferShipmentLine."Line No.");
    end;

    local procedure CreateWIPLedgerEntryForReceive(var TransferReceiptLine: Record "Transfer Receipt Line"; TransferLine: Record "Transfer Line")
    begin
        if not TransferReceiptLine."Transfer WIP Item" then
            exit;

        if TransferLine."In-Transit Code" <> '' then
            CreateAndInsertWIPLedgerEntry(
                TransferLine,
                "WIP Ledger Entry Type"::"Negative Adjustment",
                TransferLine."In-Transit Code",
                true,
                 false,
                -TransferLine.CalcBaseQty(TransferReceiptLine.Quantity),
                TransferReceiptLine."Document No.",
                TransferReceiptLine."Line No.");

        if IsUsedAsSubcontractingLocation(TransferLine."Transfer-to Code") then
            CreateAndInsertWIPLedgerEntry(
                TransferLine,
                "WIP Ledger Entry Type"::"Positive Adjustment",
                TransferLine."Transfer-to Code",
                false,
                false,
                TransferLine.CalcBaseQty(TransferReceiptLine.Quantity),
                TransferReceiptLine."Document No.",
                TransferReceiptLine."Line No.");
    end;

    local procedure CreateWIPLedgerEntryForDirectTransfer(var DirectTransLine: Record "Direct Trans. Line"; TransferLine: Record "Transfer Line")
    begin
        if not DirectTransLine."Transfer WIP Item" then
            exit;

        if IsUsedAsSubcontractingLocation(TransferLine."Transfer-from Code") then
            CreateAndInsertWIPLedgerEntry(
                TransferLine,
                "WIP Ledger Entry Type"::"Negative Adjustment",
                TransferLine."Transfer-from Code",
                false,
                true,
                -TransferLine.CalcBaseQty(DirectTransLine.Quantity),
                DirectTransLine."Document No.",
                DirectTransLine."Line No.");

        if IsUsedAsSubcontractingLocation(TransferLine."Transfer-to Code") then
            CreateAndInsertWIPLedgerEntry(
                TransferLine,
                "WIP Ledger Entry Type"::"Positive Adjustment",
                TransferLine."Transfer-to Code",
                false,
                false,
                TransferLine.CalcBaseQty(DirectTransLine.Quantity),
                DirectTransLine."Document No.",
                DirectTransLine."Line No.");
    end;

    local procedure CreateAndInsertWIPLedgerEntry(var TransferLine: Record "Transfer Line"; EntryType: Enum "WIP Ledger Entry Type"; LocationCode: Code[10]; InTransit: Boolean; IsShipment: Boolean; QuantityBase: Decimal; DocumentNo: Code[20]; DocumentLineNo: Integer)
    var
        TransferHeader: Record "Transfer Header";
        SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        Availability: Codeunit "Subc. WIP Availability";
        ReceiptSource: Record "Subcontractor WIP Ledger Entry";
        ProductionLine: Record "Prod. Order Line";
    begin
        TransferHeader.SetLoadFields("Posting Date");
        TransferHeader.Get(TransferLine."Document No.");

        InitWIPItemLedgerEntry(SubcontractorWIPLedgerEntry, TransferHeader."Posting Date");
        SubcontractorWIPLedgerEntry."Entry Type" := EntryType;
        SubcontractorWIPLedgerEntry."Location Code" := LocationCode;
        SubcontractorWIPLedgerEntry."In Transit" := InTransit;
        AssignFieldsFromTransferLine(SubcontractorWIPLedgerEntry, TransferLine, IsShipment);
        if TransferLine."Subc. State Tracked" then begin
            ProductionLine.LockTable();
            ProductionLine.Get(ProductionLine.Status::Released, TransferLine."Subc. Prod. Order No.", TransferLine."Subc. Prod. Order Line No.");
            SubcontractorWIPLedgerEntry."State Tracked" := true;
            SubcontractorWIPLedgerEntry."Lineage ID" := TransferLine."Subc. WIP Lineage ID";
            SubcontractorWIPLedgerEntry."WIP State" := TransferLine."Subc. WIP State";
            SubcontractorWIPLedgerEntry."Supply Lot ID" := TransferLine."Subc. Supply Lot ID";
            if IsNullGuid(SubcontractorWIPLedgerEntry."Supply Lot ID") then begin
                TransferLine."Subc. Supply Lot ID" := CreateGuid();
                TransferLine.Modify();
                SubcontractorWIPLedgerEntry."Supply Lot ID" := TransferLine."Subc. Supply Lot ID";
            end;
            Availability.EnsurePosition(SubcontractorWIPLedgerEntry);
            if SubcontractorWIPLedgerEntry."WIP State" = SubcontractorWIPLedgerEntry."WIP State"::Processed then begin
                ReceiptSource.SetRange("Lineage ID", SubcontractorWIPLedgerEntry."Lineage ID");
                ReceiptSource.SetRange("Receipt Application ID", SubcontractorWIPLedgerEntry."Supply Lot ID");
                ReceiptSource.SetRange("State Tracked", true);
                ReceiptSource.SetRange("WIP State", ReceiptSource."WIP State"::Processed);
                if ReceiptSource.FindFirst() then begin
                    SubcontractorWIPLedgerEntry."Purchase Receipt No." := ReceiptSource."Purchase Receipt No.";
                    SubcontractorWIPLedgerEntry."Purchase Receipt Line No." := ReceiptSource."Purchase Receipt Line No.";
                    SubcontractorWIPLedgerEntry."Receipt Application ID" := ReceiptSource."Receipt Application ID";
                end;
            end;
            if (QuantityBase < 0) and not InTransit then
                Availability.CheckQuantity(SubcontractorWIPLedgerEntry."Source Position No.", SubcontractorWIPLedgerEntry."WIP State",
                    SubcontractorWIPLedgerEntry."Supply Lot ID", -QuantityBase, TransferLine."Document No.", TransferLine."Line No.");
        end;
        SubcontractorWIPLedgerEntry."Quantity (Base)" := QuantityBase;
        AssignSourceDocument(SubcontractorWIPLedgerEntry, "WIP Document Type"::"Transfer Order", DocumentNo, DocumentLineNo);
        InsertWIPItemLedgerEntry(SubcontractorWIPLedgerEntry);
    end;

    internal procedure CreateAdjustmentWIPEntriesOnFinishProdOrder(ProductionOrder: Record "Production Order"; PostingDate: Date)
    var
        SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        ProductionLine: Record "Prod. Order Line";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        ProductionLine.LockTable();
        ProductionLine.SetRange(Status, ProductionOrder.Status);
        ProductionLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        // Acquire every production-line lock before balancing WIP positions.
        if ProductionLine.FindSet(true) then
            repeat
            until ProductionLine.Next() = 0;
        SubcontractorWIPLedgerEntry.SetProductionOrderFilter(ProductionOrder, false);
        SearchForAllWIPLedgerEntryCombinationAndCreateAdjustmentEntryToBalanceTheQuantities(SubcontractorWIPLedgerEntry, PostingDate);
    end;

    local procedure SearchForAllWIPLedgerEntryCombinationAndCreateAdjustmentEntryToBalanceTheQuantities(var FilteredWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry"; PostingDate: Date)
    var
        LastWIPEntry: Record "Subcontractor WIP Ledger Entry";
        IsFirstEntry: Boolean;
        TotalQty: Decimal;
        StateEntry: Record "Subcontractor WIP Ledger Entry";
        Seen: Dictionary of [Text, Boolean];
        GroupKey: Text;
        Availability: Codeunit "Subc. WIP Availability";
        OpenTransferErr: Label 'Complete or cancel the open WIP transfers before finishing the production order.';
    begin
        StateEntry.CopyFilters(FilteredWIPLedgerEntry);
        StateEntry.SetRange("State Tracked", true);
        if StateEntry.FindSet() then
            repeat
                GroupKey := Format(StateEntry."Source Position No.") + '/' + Format(StateEntry."WIP State".AsInteger()) + '/' + Format(StateEntry."Supply Lot ID");
                if not Seen.ContainsKey(GroupKey) then begin
                    Seen.Add(GroupKey, true);
                    Availability.LockPosition(StateEntry."Source Position No.");
                    if Availability.OpenClaim(StateEntry."Source Position No.", StateEntry."WIP State", StateEntry."Supply Lot ID", '', 0) <> 0 then
                        Error(OpenTransferErr);
                    LastWIPEntry.Reset();
                    LastWIPEntry.SetRange("Source Position No.", StateEntry."Source Position No.");
                    LastWIPEntry.SetRange("WIP State", StateEntry."WIP State");
                    LastWIPEntry.SetRange("Supply Lot ID", StateEntry."Supply Lot ID");
                    LastWIPEntry.CalcSums("Quantity (Base)");
                    if LastWIPEntry."Quantity (Base)" <> 0 then
                        CreateAdjustmentWIPEntry(StateEntry, PostingDate, LastWIPEntry."Quantity (Base)");
                end;
            until StateEntry.Next() = 0;
        FilteredWIPLedgerEntry.SetRange("State Tracked", false);
        IsFirstEntry := true;
        TotalQty := 0;

        FilteredWIPLedgerEntry.SetCurrentKey("Prod. Order No.", "Prod. Order Status", "Prod. Order Line No.", "Routing Reference No.", "Routing No.", "Operation No.", "Location Code", "Item No.", "Variant Code");
        if not FilteredWIPLedgerEntry.FindSet() then
            exit;

        repeat
            if not IsFirstEntry then
                if (FilteredWIPLedgerEntry."Prod. Order Line No." <> LastWIPEntry."Prod. Order Line No.") or
                   (FilteredWIPLedgerEntry."Routing Reference No." <> LastWIPEntry."Routing Reference No.") or
                   (FilteredWIPLedgerEntry."Routing No." <> LastWIPEntry."Routing No.") or
                   (FilteredWIPLedgerEntry."Operation No." <> LastWIPEntry."Operation No.") or
                   (FilteredWIPLedgerEntry."Location Code" <> LastWIPEntry."Location Code") or
                   (FilteredWIPLedgerEntry."Item No." <> LastWIPEntry."Item No.") or
                   (FilteredWIPLedgerEntry."Variant Code" <> LastWIPEntry."Variant Code")
                then begin
                    if TotalQty <> 0 then
                        CreateAdjustmentWIPEntry(LastWIPEntry, PostingDate, TotalQty);
                    TotalQty := 0;
                end;

            TotalQty += FilteredWIPLedgerEntry."Quantity (Base)";
            LastWIPEntry := FilteredWIPLedgerEntry;
            IsFirstEntry := false;
        until FilteredWIPLedgerEntry.Next() = 0;

        if TotalQty <> 0 then
            CreateAdjustmentWIPEntry(LastWIPEntry, PostingDate, TotalQty);
    end;

    local procedure CreateAdjustmentWIPEntry(TemplateWIPEntry: Record "Subcontractor WIP Ledger Entry"; PostingDate: Date; TotalQty: Decimal)
    var
        AdjustmentEntry: Record "Subcontractor WIP Ledger Entry";
    begin
        InitWIPItemLedgerEntry(AdjustmentEntry, PostingDate);
        AdjustmentEntry."Item No." := TemplateWIPEntry."Item No.";
        AdjustmentEntry."Variant Code" := TemplateWIPEntry."Variant Code";
        AdjustmentEntry."Base Unit of Measure" := TemplateWIPEntry."Base Unit of Measure";
        AdjustmentEntry."Location Code" := TemplateWIPEntry."Location Code";
        AdjustmentEntry."Prod. Order Status" := TemplateWIPEntry."Prod. Order Status";
        AdjustmentEntry."Prod. Order No." := TemplateWIPEntry."Prod. Order No.";
        AdjustmentEntry."Prod. Order Line No." := TemplateWIPEntry."Prod. Order Line No.";
        AdjustmentEntry."Routing No." := TemplateWIPEntry."Routing No.";
        AdjustmentEntry."Routing Reference No." := TemplateWIPEntry."Routing Reference No.";
        AdjustmentEntry."Operation No." := TemplateWIPEntry."Operation No.";
        AdjustmentEntry."Work Center No." := TemplateWIPEntry."Work Center No.";
        AdjustmentEntry.Description := TemplateWIPEntry.Description;
        AdjustmentEntry."Description 2" := TemplateWIPEntry."Description 2";
        AdjustmentEntry."In Transit" := TemplateWIPEntry."In Transit";
        AdjustmentEntry."State Tracked" := TemplateWIPEntry."State Tracked";
        AdjustmentEntry."WIP State" := TemplateWIPEntry."WIP State";
        AdjustmentEntry."Lineage ID" := TemplateWIPEntry."Lineage ID";
        AdjustmentEntry."Source Position No." := TemplateWIPEntry."Source Position No.";
        AdjustmentEntry."Supply Lot ID" := TemplateWIPEntry."Supply Lot ID";
        AdjustmentEntry."Purchase Receipt No." := TemplateWIPEntry."Purchase Receipt No.";
        AdjustmentEntry."Purchase Receipt Line No." := TemplateWIPEntry."Purchase Receipt Line No.";
        AdjustmentEntry."Receipt Application ID" := TemplateWIPEntry."Receipt Application ID";
        AdjustmentEntry."Quantity (Base)" := -TotalQty;
        if TotalQty > 0 then
            AdjustmentEntry."Entry Type" := "WIP Ledger Entry Type"::"Negative Adjustment"
        else
            AdjustmentEntry."Entry Type" := "WIP Ledger Entry Type"::"Positive Adjustment";
        AdjustmentEntry."Document Type" := "WIP Document Type"::"Adjustment (Finish Prod Order)";
        AdjustmentEntry."Document No." := TemplateWIPEntry."Prod. Order No.";
        InsertWIPItemLedgerEntry(AdjustmentEntry);
    end;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Subcontractor WIP Ledger Entry", 'r')]
    local procedure ValidateSequenceNo(LedgEntryNo: Integer; xLedgEntryNo: Integer; TableNo: Integer)
    var
        SequenceNoMgt: Codeunit "Sequence No. Mgt.";
    begin
        if LedgEntryNo = xLedgEntryNo then
            exit;
        SequenceNoMgt.ValidateSeqNo(TableNo);
    end;

    local procedure InitWIPItemLedgerEntry(var SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry"; PostingDate: Date)
    begin
        SubcontractorWIPLedgerEntry.Init();
        SubcontractorWIPLedgerEntry."Posting Date" := PostingDate;
    end;

    local procedure AssignFieldsFromTransferLine(var SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry"; var TransferLine: Record "Transfer Line"; IsShipment: Boolean)
    var
        Item: Record Item;
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        SubcontractorWIPLedgerEntry."Item No." := TransferLine."Item No.";
        Item.SetLoadFields("Base Unit of Measure");
        Item.Get(TransferLine."Item No.");
        SubcontractorWIPLedgerEntry."Base Unit of Measure" := Item."Base Unit of Measure";
        SubcontractorWIPLedgerEntry."Prod. Order Status" := "Production Order Status"::Released;
        SubcontractorWIPLedgerEntry."Variant Code" := TransferLine."Variant Code";
        SubcontractorWIPLedgerEntry."Prod. Order No." := TransferLine."Subc. Prod. Order No.";
        SubcontractorWIPLedgerEntry."Prod. Order Line No." := TransferLine."Subc. Prod. Order Line No.";
        SubcontractorWIPLedgerEntry."Routing No." := TransferLine."Subc. Routing No.";
        SubcontractorWIPLedgerEntry."Routing Reference No." := TransferLine."Subc. Routing Reference No.";
        SubcontractorWIPLedgerEntry."Operation No." := TransferLine."Subc. Operation No.";
        SubcontractorWIPLedgerEntry."Work Center No." := TransferLine."Subc. Work Center No.";
        if IsShipment and not (SubcontractorWIPLedgerEntry."In Transit") then
            if TransferLine."Prev. Operation No." <> '' then begin
                SubcontractorWIPLedgerEntry."Operation No." := TransferLine."Prev. Operation No.";
                ProdOrderRoutingLine.SetLoadFields("Work Center No.");
                ProdOrderRoutingLine.Get(
                    SubcontractorWIPLedgerEntry."Prod. Order Status", SubcontractorWIPLedgerEntry."Prod. Order No.",
                    SubcontractorWIPLedgerEntry."Routing Reference No.", SubcontractorWIPLedgerEntry."Routing No.",
                    SubcontractorWIPLedgerEntry."Operation No.");
                SubcontractorWIPLedgerEntry."Work Center No." := ProdOrderRoutingLine."Work Center No.";
            end;
        SubcontractorWIPLedgerEntry.Description := TransferLine.Description;
        SubcontractorWIPLedgerEntry."Description 2" := TransferLine."Description 2";
    end;

    local procedure AssignSourceDocument(var SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry"; WIPDocumentType: Enum "WIP Document Type"; DocumentNo: Code[20]; DocumentLineNo: Integer)
    begin
        SubcontractorWIPLedgerEntry."Document Type" := WIPDocumentType;
        SubcontractorWIPLedgerEntry."Document No." := DocumentNo;
        SubcontractorWIPLedgerEntry."Document Line No." := DocumentLineNo;
    end;

    local procedure InsertWIPItemLedgerEntry(var SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry")
    var
        xWIPLedgEntryNo: Integer;
    begin
        if SubcontractorWIPLedgerEntry."Quantity (Base)" = 0 then
            exit;

        WIPLedgEntryNo := SubcontractorWIPLedgerEntry.GetNextEntryNo();
        SubcontractorWIPLedgerEntry."Entry No." := WIPLedgEntryNo;

        xWIPLedgEntryNo := WIPLedgEntryNo;
        OnBeforeInsertWIPLedgerEntry(SubcontractorWIPLedgerEntry, WIPLedgEntryNo);
        ValidateSequenceNo(WIPLedgEntryNo, xWIPLedgEntryNo, Database::"Subcontractor WIP Ledger Entry");
        SubcontractorWIPLedgerEntry.Insert();
    end;

    local procedure IsUsedAsSubcontractingLocation(LocationCode: Code[10]): Boolean
    var
        Vendor: Record Vendor;
    begin
        Vendor.SetCurrentKey("Subc. Location Code");
        Vendor.SetRange("Subc. Location Code", LocationCode);
        exit(not Vendor.IsEmpty());
    end;

    [IntegrationEvent(false, false)]
    local procedure OnBeforeInsertWIPLedgerEntry(var SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry"; var WIPLedgEntryNo: Integer)
    begin
    end;
}
