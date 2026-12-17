// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Foundation.Enums;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Posting;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Warehouse.Document;

codeunit 20582 "Subc. WIP Consumer Guard"
{
    Access = Internal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Purchase Receipt Line", OnBeforeOnRun, '', false, false)]
    local procedure BeforeUndoReceipt(var PurchRcptLine: Record "Purch. Rcpt. Line"; var IsHandled: Boolean; var SkipTypeCheck: Boolean; var HideDialog: Boolean)
    var
        SelectedLine: Record "Purch. Rcpt. Line";
    begin
        SelectedLine.Copy(PurchRcptLine);
        if SelectedLine.FindSet() then
            repeat
                Manager.AssertReceiptCanReverse(SelectedLine);
            until SelectedLine.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Purchase Receipt Line", OnBeforeCheckPurchRcptLine, '', false, false)]
    local procedure BeforeCheckReceipt(var PurchRcptLine: Record "Purch. Rcpt. Line"; var IsHandled: Boolean; var TempItemLedgerEntry: Record "Item Ledger Entry" temporary)
    begin
        Manager.AssertReceiptCanReverse(PurchRcptLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Purchase Receipt Line", OnBeforeUpdateOrderLine, '', false, false)]
    local procedure BeforeReopenPurchase(var PurchRcptLine: Record "Purch. Rcpt. Line"; var IsHandled: Boolean)
    begin
        Manager.AssertReceiptCanReverse(PurchRcptLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Purchase Receipt Line", OnBeforeUpdateBlanketOrder, '', false, false)]
    local procedure BeforeReopenBlanket(var PurchRcptLine: Record "Purch. Rcpt. Line"; var IsHandled: Boolean)
    begin
        Manager.AssertReceiptCanReverse(PurchRcptLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Transfer Shipment", OnBeforeOnRun, '', false, false)]
    local procedure BeforeUndoShipment(var TransferShipmentLine: Record "Transfer Shipment Line"; var IsHandled: Boolean; var HideDialog: Boolean)
    var
        SelectedLine: Record "Transfer Shipment Line";
    begin
        SelectedLine.Copy(TransferShipmentLine);
        if SelectedLine.FindSet() then
            repeat
                Manager.AssertShipmentCanReverse(SelectedLine);
            until SelectedLine.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Undo Transfer Shipment", OnBeforeUpdateOrderLine, '', false, false)]
    local procedure BeforeReopenTransfer(var TransShptLine: Record "Transfer Shipment Line"; var IsHandled: Boolean)
    begin
        Manager.AssertShipmentCanReverse(TransShptLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Release Transfer Document", OnBeforeReleaseTransferDoc, '', false, false)]
    local procedure BeforeRelease(var TransferHeader: Record "Transfer Header")
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        if TransferLine.FindSet() then
            repeat
                Manager.PrepareTransferPosting(TransferLine);
            until TransferLine.Next() = 0;
        AssertTransferDocument(TransferHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Shipment", OnBeforeOnRun, '', false, false)]
    local procedure BeforeShipment(var TransferHeader: Record "Transfer Header"; var HideValidationDialog: Boolean; var SuppressCommit: Boolean; PreviewMode: Boolean; var IsHandled: Boolean)
    begin
        PrepareTransferPostingRows(TransferHeader, "Transfer Direction"::Outbound, false);
        AssertTransferPosting(TransferHeader, "Transfer Direction"::Outbound);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Receipt", OnBeforeRunWithCheck, '', false, false)]
    local procedure BeforeTransferReceipt(var TransferHeader: Record "Transfer Header")
    begin
        PrepareTransferPostingRows(TransferHeader, "Transfer Direction"::Inbound, false);
        AssertTransferPosting(TransferHeader, "Transfer Direction"::Inbound);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Receipt", OnBeforeOnRun, '', false, false)]
    local procedure BeforeReceiptEntry(var TransferHeader2: Record "Transfer Header"; var HideValidationDialog: Boolean; SuppressCommit: Boolean; PreviewMode: Boolean; var IsHandled: Boolean)
    begin
        PrepareTransferPostingRows(TransferHeader2, "Transfer Direction"::Inbound, false);
        AssertTransferPosting(TransferHeader2, "Transfer Direction"::Inbound);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Transfer", OnBeforeRunWithCheck, '', false, false)]
    local procedure BeforeDirectTransfer(var TransferHeader: Record "Transfer Header")
    begin
        PrepareTransferPostingRows(TransferHeader, "Transfer Direction"::Outbound, true);
        AssertDirectTransferPosting(TransferHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Shipment", OnBeforeRunWithCheckLine, '', false, false)]
    local procedure BeforeSelectedShipmentLine(TransferLine: Record "Transfer Line")
    begin
        Manager.AssertTransferCanOperate(TransferLine, 'post selected transfer shipment');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"TransferOrder-Post Receipt", OnBeforeRunWithCheckLine, '', false, false)]
    local procedure BeforeSelectedReceiptLine(TransferLine: Record "Transfer Line")
    begin
        Manager.AssertTransferCanOperate(TransferLine, 'post selected transfer receipt');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforePostPurchaseDoc, '', false, false)]
    local procedure BeforePurchase(var PurchaseHeader: Record "Purchase Header"; PreviewMode: Boolean; CommitIsSupressed: Boolean; var HideProgressWindow: Boolean; var ItemJnlPostLine: Codeunit "Item Jnl.-Post Line"; var IsHandled: Boolean)
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                Manager.PreparePurchasePosting(PurchaseLine);
                Manager.AssertPurchaseCanOperate(PurchaseLine, 'post purchase');
            until PurchaseLine.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforeRunWithCheck, '', false, false)]
    local procedure BeforeJournal(var ItemJournalLine: Record "Item Journal Line"; CalledFromAdjustment: Boolean; CalledFromInvtPutawayPick: Boolean; CalledFromApplicationWorksheet: Boolean; PostponeReservationHandling: Boolean; var IsHandled: Boolean)
    begin
        Manager.AssertJournalCanPost(ItemJournalLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforePostSplitJnlLine, '', false, false)]
    local procedure BeforeSplitJournal(var ItemJournalLine: Record "Item Journal Line")
    begin
        Manager.AssertJournalCanPost(ItemJournalLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforeRunPostWithReservation, '', false, false)]
    local procedure BeforeReservedJournal(var ItemJournalLine: Record "Item Journal Line"; var ReservationEntry: Record "Reservation Entry"; var ItemJournalLinePosted: Boolean; var IsHandled: Boolean)
    begin
        Manager.AssertJournalCanPost(ItemJournalLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforePostItem, '', false, false)]
    local procedure BeforePostItem(var ItemJournalLine: Record "Item Journal Line"; var IsHandled: Boolean; CalledFromAdjustment: Boolean; ItemRegister: Record "Item Register")
    begin
        Manager.AssertJournalCanPost(ItemJournalLine);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Transfer Line-Reserve", OnCreateReservationOnBeforeCheckSourceType, '', false, false)]
    local procedure BeforeFirstReservation(var TransferLine: Record "Transfer Line"; FromTrackingSpecification: Record "Tracking Specification"; var SkipCheck: Boolean)
    begin
        Manager.AssertTransferCanOperate(TransferLine, 'create transfer reservation');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Transfer Line-Reserve", OnBeforeCallItemTracking, '', false, false)]
    local procedure BeforeDirectTracking(var TransferLine: Record "Transfer Line")
    begin
        Manager.AssertTransferCanOperate(TransferLine, 'call transfer tracking');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse.-Post Shipment", OnBeforeRun, '', false, false)]
    local procedure BeforeWarehouseShipment(var WarehouseShipmentLine: Record "Warehouse Shipment Line"; var SuppressCommit: Boolean; PreviewMode: Boolean)
    var
        SelectedLine: Record "Warehouse Shipment Line";
    begin
        SelectedLine.Copy(WarehouseShipmentLine);
        SelectedLine.SetRange("No.", WarehouseShipmentLine."No.");
        SelectedLine.SetFilter("Qty. to Ship", '>0');
        if SelectedLine.FindSet() then
            repeat
                AssertWarehouseSource(SelectedLine."Source Type", SelectedLine."Source Subtype", SelectedLine."Source No.", SelectedLine."Source Line No.", "Transfer Direction"::Outbound);
            until SelectedLine.Next() = 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Whse.-Post Receipt", OnBeforeRun, '', false, false)]
    local procedure BeforeWarehouseReceipt(var WarehouseReceiptLine: Record "Warehouse Receipt Line"; var SuppressCommit: Boolean; PreviewMode: Boolean)
    var
        SelectedLine: Record "Warehouse Receipt Line";
    begin
        SelectedLine.Copy(WarehouseReceiptLine);
        SelectedLine.SetRange("No.", WarehouseReceiptLine."No.");
        SelectedLine.SetFilter("Qty. to Receive", '>0');
        if SelectedLine.FindSet() then
            repeat
                if SelectedLine."Source Type" = Database::"Transfer Line" then
                    AssertWarehouseReceiptTransfer(SelectedLine)
                else
                    Manager.AssertWarehouseSource(SelectedLine."Source Type", SelectedLine."Source Subtype", SelectedLine."Source No.", SelectedLine."Source Line No.");
            until SelectedLine.Next() = 0;
    end;

    local procedure AssertTransferDocument(TransferHeader: Record "Transfer Header")
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        if TransferLine.FindSet() then
            repeat
                Manager.AssertTransferCanOperate(TransferLine, 'release or post transfer');
            until TransferLine.Next() = 0;
    end;

    local procedure PrepareTransferPostingRows(TransferHeader: Record "Transfer Header"; Direction: Enum "Transfer Direction"; Direct: Boolean)
    var
        TransferLine: Record "Transfer Line";
    begin
        // Only real posting entries finalize physical drafts. Warehouse projection/assertions stay read-only.
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        if TransferLine.FindSet() then
            repeat
                if Direct or TransferLine."Transfer WIP Item" or
                   ((Direction = Direction::Outbound) and (TransferLine."Qty. to Ship" <> 0)) or
                   ((Direction = Direction::Inbound) and
                    ((TransferLine."Qty. to Receive" <> 0) or WillUpdateReceiptComponent(TransferHeader, TransferLine)))
                then
                    Manager.PrepareTransferPosting(TransferLine);
            until TransferLine.Next() = 0;
    end;

    local procedure AssertTransferPosting(TransferHeader: Record "Transfer Header"; Direction: Enum "Transfer Direction")
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        if TransferLine.FindSet() then
            repeat
                AssertTransferPostingLine(TransferHeader, TransferLine, Direction);
            until TransferLine.Next() = 0;
    end;

    local procedure AssertTransferPostingLine(TransferHeader: Record "Transfer Header"; TransferLine: Record "Transfer Line"; Direction: Enum "Transfer Direction")
    begin
        // Zero-quantity WIP copies can still create native ledger entries.
        if TransferLine."Transfer WIP Item" or
           ((Direction = Direction::Outbound) and (TransferLine."Qty. to Ship" <> 0)) or
           ((Direction = Direction::Inbound) and
            ((TransferLine."Qty. to Receive" <> 0) or WillUpdateReceiptComponent(TransferHeader, TransferLine)))
        then
            Manager.AssertTransferCanOperate(TransferLine, 'post selected transfer');
        if Direction = Direction::Inbound then
            TransferWIPPosting.AssertReceiptDerivedSources(TransferLine);
    end;

    local procedure AssertWarehouseReceiptTransfer(var SelectedLine: Record "Warehouse Receipt Line")
    var
        Header: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        TempProjectedLine: Record "Transfer Line" temporary;
        WarehouseSelection: Record "Warehouse Receipt Line";
        ReceiptPosting: Codeunit "TransferOrder-Post Receipt";
    begin
        Manager.AssertWarehouseSource(SelectedLine."Source Type", SelectedLine."Source Subtype", SelectedLine."Source No.", SelectedLine."Source Line No.");
        Header.Get(SelectedLine."Source No.");
        if Header.Status = Header.Status::Open then
            AssertTransferDocument(Header);
        if Header."Direct Transfer" then begin
            AssertDirectTransferPosting(Header);
            exit;
        end;

        WarehouseSelection.Copy(SelectedLine);
        WarehouseSelection.SetCurrentKey("No.", "Source Type", "Source Subtype", "Source No.", "Source Line No.");
        WarehouseSelection.SetRange("Source Type", SelectedLine."Source Type");
        WarehouseSelection.SetRange("Source Subtype", SelectedLine."Source Subtype");
        WarehouseSelection.SetRange("Source No.", SelectedLine."Source No.");
        TransferLine.SetRange("Document No.", Header."No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        if TransferLine.FindSet() then
            repeat
                ProjectWarehouseReceiptLine(TransferLine, WarehouseSelection, TempProjectedLine);
                // Quantity validation itself is guarded, including actual clearing of an unselected source.
                if TempProjectedLine."Qty. to Receive" <> TransferLine."Qty. to Receive" then
                    Manager.AssertTransferCanOperate(TempProjectedLine, 'apply warehouse receipt quantity');
                ReceiptPosting.CheckPostingLine(TempProjectedLine);
                AssertTransferPostingLine(Header, TempProjectedLine, "Transfer Direction"::Inbound);
            until TransferLine.Next() = 0;
    end;

    local procedure ProjectWarehouseReceiptLine(TransferLine: Record "Transfer Line"; var WarehouseSelection: Record "Warehouse Receipt Line"; var TempProjectedLine: Record "Transfer Line" temporary)
    var
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
        ReceiptQuantity: Decimal;
    begin
        TempProjectedLine := TransferLine;
        WarehouseSelection.SetRange("Source Line No.", TransferLine."Line No.");
        // Whse.-Post Receipt.InitSourceDocumentLines uses the first selected row, not a sum.
        if WarehouseSelection.FindFirst() then
            ReceiptQuantity := WarehouseSelection."Qty. to Receive";
        if ReceiptQuantity = TransferLine."Qty. to Receive" then
            exit;
        TempProjectedLine."Qty. to Receive" := ReceiptQuantity;
        TempProjectedLine."Qty. to Receive (Base)" :=
            UnitOfMeasureManagement.CalcBaseQty(
                TransferLine."Item No.", TransferLine."Variant Code", TransferLine."Unit of Measure Code",
                ReceiptQuantity, TransferLine."Qty. per Unit of Measure", TransferLine."Qty. Rounding Precision (Base)",
                TransferLine.FieldCaption("Qty. Rounding Precision"), TransferLine.FieldCaption("Qty. to Receive"),
                TransferLine.FieldCaption("Qty. to Receive (Base)"));
    end;

    local procedure WillUpdateReceiptComponent(TransferHeader: Record "Transfer Header"; TransferLine: Record "Transfer Line"): Boolean
    var
        Component: Record "Prod. Order Component";
    begin
        if (TransferLine."Subc. Prod. Order No." = '') or (TransferLine."Subc. Prod. Order Line No." = 0) or
           (TransferLine."Subc. Prod. Ord. Comp Line No." = 0)
        then
            exit(false);
        if not Component.Get(Component.Status::Released, TransferLine."Subc. Prod. Order No.",
             TransferLine."Subc. Prod. Order Line No.", TransferLine."Subc. Prod. Ord. Comp Line No.")
        then
            exit(false);
        exit(Component."Location Code" <> TransferHeader."Transfer-to Code");
    end;

    local procedure AssertDirectTransferPosting(TransferHeader: Record "Transfer Header")
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("Document No.", TransferHeader."No.");
        TransferLine.SetRange("Derived From Line No.", 0);
        // Direct posting also updates component/reservation state on its zero-quantity source rows.
        if TransferLine.FindSet() then
            repeat
                Manager.AssertTransferCanOperate(TransferLine, 'post direct transfer');
            until TransferLine.Next() = 0;
    end;

    local procedure AssertWarehouseSource(SourceType: Integer; SourceSubtype: Integer; SourceNo: Code[20]; SourceLineNo: Integer; Direction: Enum "Transfer Direction")
    var
        Header: Record "Transfer Header";
        ShipmentPosting: Codeunit "TransferOrder-Post Shipment";
        ReceiptPosting: Codeunit "TransferOrder-Post Receipt";
    begin
        Manager.AssertWarehouseSource(SourceType, SourceSubtype, SourceNo, SourceLineNo);
        if SourceType <> Database::"Transfer Line" then
            exit;
        Header.Get(SourceNo);
        if Header.Status = Header.Status::Open then
            AssertTransferDocument(Header);
        if Header."Direct Transfer" then
            AssertDirectTransferPosting(Header)
        else begin
            // Use the effective base selection, including country-specific posting work, before warehouse commits.
            if Direction = Direction::Outbound then
                ShipmentPosting.CheckPostingSelection(Header)
            else
                ReceiptPosting.CheckPostingSelection(Header);
            AssertTransferPosting(Header, Direction);
        end;
    end;

    var
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
        TransferWIPPosting: Codeunit "Subc. Transfer WIP Posting";
}
