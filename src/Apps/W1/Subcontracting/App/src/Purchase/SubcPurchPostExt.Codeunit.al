// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Foundation.Enums;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Posting;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
codeunit 20535 "Subc. Purch. Post Ext"
{
    var
#if not CLEAN28
#pragma warning disable AL0432
        SubcFeatureFlagHandler: Codeunit "Subc. Feature Flag Handler";
#pragma warning restore AL0432
#endif
        CancelNotSupportedErr: Label 'You cannot cancel or correct posted purchase invoice %1 because it contains item charges assigned to a subcontracting order receipt.\Use the ''Create Corrective Credit Memo'' action to create a credit memo for this invoice.', Comment = '%1 = Posted Purchase Invoice No.';
        SeparateInvoiceReversalNotSupportedErr: Label 'You cannot automatically reverse this posted purchase invoice because it contains lines copied from a subcontracting order receipt.';
        SeparateInvoiceReversalNotSupportedTitleLbl: Label 'Posted purchase invoice cannot be reversed';
        SeparateInvoiceReversalNotSupportedDetailedMsg: Label 'Cancel, Correct, and Create Corrective Credit Memo are not supported for purchase invoices created from subcontracting receipt lines.';
        ShowPostedPurchaseInvoiceLbl: Label 'Show Posted Purchase Invoice';
        ItemChargeAgainstUndoneRcptErr: Label 'You cannot post the item charge because it is assigned to subcontracting receipt %1, line %2, which has been undone.\Remove the item charge assignment from the undone receipt line.', Comment = '%1 = Posted Receipt No., %2 = Posted Receipt Line No.';
        ReceiptCapacityQuantityErr: Label 'The uninvoiced capacity quantity for subcontracting receipt %1, line %2, is less than the quantity to invoice.', Comment = '%1 = Posted Receipt No., %2 = Posted Receipt Line No.';

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Matched Order Line Mgmt.", OnGetPurchaseOrderLinesOnAfterSetPurchaseLineOrderFilters, '', false, false)]
    local procedure ExcludeSubcontractingLinesOnGetPurchaseOrderLines(var PurchaseLineOrder: Record "Purchase Line"; PurchaseHeaderInvoice: Record "Purchase Header")
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        PurchaseLineOrder.SetRange("Prod. Order No.", '');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Purch. Invoice", OnAfterTestCorrectInvoiceIsAllowed, '', false, false)]
    local procedure BlockCancelIfHasSubcontractingItemChargeValueEntry(var PurchInvHeader: Record "Purch. Inv. Header"; Cancelling: Boolean)
    var
        ValueEntry: Record "Value Entry";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PurchInvHeader."No.");
        ValueEntry.SetFilter("Item Charge No.", '<>%1', '');
        ValueEntry.SetFilter("Capacity Ledger Entry No.", '<>%1', 0);
        if ValueEntry.IsEmpty() then
            exit;

        Error(CancelNotSupportedErr, PurchInvHeader."No.");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Purch. Invoice", OnBeforeTestIfInvoiceIsPaid, '', false, false)]
    local procedure BlockSeparateSubcontractingInvoiceReversalBeforeLineValidation(var PurchInvHeader: Record "Purch. Inv. Header"; var IsHandled: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        CheckSeparateSubcontractingInvoiceReversalIsSupported(PurchInvHeader);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Correct Posted Purch. Invoice", OnBeforeCreateCopyDocument, '', false, false)]
    local procedure BlockSeparateSubcontractingInvoiceCopy(var PurchInvHeader: Record "Purch. Inv. Header"; var PurchaseHeader: Record "Purchase Header"; DocumentType: Enum "Purchase Document Type"; SkipCopyFromDescription: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        CheckSeparateSubcontractingInvoiceReversalIsSupported(PurchInvHeader);
    end;

    local procedure CheckSeparateSubcontractingInvoiceReversalIsSupported(PurchInvHeader: Record "Purch. Inv. Header")
    var
        ValueEntry: Record "Value Entry";
    begin
        if PurchInvHeader."Pre-Assigned No." = '' then
            exit;
        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PurchInvHeader."No.");
        ValueEntry.SetRange("Item Ledger Entry No.", 0);
        ValueEntry.SetFilter("Capacity Ledger Entry No.", '<>%1', 0);
        ValueEntry.SetRange("Item Charge No.", '');
        if ValueEntry.IsEmpty() then
            exit;

        Error(CreateSeparateInvoiceReversalNotSupportedErrorInfo(PurchInvHeader));
    end;

    local procedure CreateSeparateInvoiceReversalNotSupportedErrorInfo(PurchInvHeader: Record "Purch. Inv. Header") ReversalNotSupportedErrorInfo: ErrorInfo
    begin
        ReversalNotSupportedErrorInfo.Title := SeparateInvoiceReversalNotSupportedTitleLbl;
        ReversalNotSupportedErrorInfo.Message := SeparateInvoiceReversalNotSupportedErr;
        ReversalNotSupportedErrorInfo.DetailedMessage := SeparateInvoiceReversalNotSupportedDetailedMsg;
        ReversalNotSupportedErrorInfo.DataClassification := DataClassification::SystemMetadata;
        ReversalNotSupportedErrorInfo.ErrorType := ErrorType::Client;
        ReversalNotSupportedErrorInfo.RecordId := PurchInvHeader.RecordId;
        ReversalNotSupportedErrorInfo.PageNo := Page::"Posted Purchase Invoice";
        ReversalNotSupportedErrorInfo.AddNavigationAction(ShowPostedPurchaseInvoiceLbl);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Tracking Management", OnBeforeCopyHandledItemTrkgToPurchLine, '', false, false)]
    local procedure SkipPhysicalTrackingForSubcontractingReceipt(FromPurchLine: Record "Purchase Line"; var ToPurchLine: Record "Purchase Line"; CheckLineQty: Boolean; var IsHandled: Boolean)
    var
        PurchRcptLine: Record "Purch. Rcpt. Line";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        PurchRcptLine.SetLoadFields("No.", "Prod. Order No.", "Routing Reference No.", "Routing No.", "Operation No.");
        if not PurchRcptLine.Get(ToPurchLine."Receipt No.", ToPurchLine."Receipt Line No.") then
            exit;
        if not PurchRcptLineHasProdOrder(PurchRcptLine) then
            exit;
        if not ItemIsTracked(PurchRcptLine."No.") then
            exit;
        // The invoice costs capacity; output tracking remains on the posted production output.
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforeItemJnlPostLine, '', false, false)]
    local procedure "Purch.-Post_OnBeforeItemJnlPostLine"(var ItemJournalLine: Record "Item Journal Line"; TempItemChargeAssignmentPurch: Record "Item Charge Assignment (Purch)" temporary)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        FillItemJnlLineForSubcontractingItemCharge(ItemJournalLine, TempItemChargeAssignmentPurch);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Mfg. Purch.-Post", OnAfterPostItemJnlLineCopyProdOrder, '', false, false)]
    local procedure MfgPurchPostOnAfterPostItemJnlLineCopyProdOrder(var ItemJnlLine: Record "Item Journal Line"; PurchLine: Record "Purchase Line")
    var
        PurchRcptLine: Record "Purch. Rcpt. Line";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        PurchRcptLine.SetLoadFields("Order No.", "Order Line No.", "Operation No.", "No.");
        if PurchRcptLine.Get(PurchLine."Receipt No.", PurchLine."Receipt Line No.") then begin
            SetSubcontractingPurchaseIdentity(ItemJnlLine, PurchRcptLine);
            if (PurchLine."Document Type" = PurchLine."Document Type"::Invoice) and
               PurchRcptLineHasProdOrder(PurchRcptLine) and ItemIsTracked(PurchRcptLine."No.") and
               PurchRcptLineIsLastOperation(PurchRcptLine)
            then begin
                ItemJnlLine."Subc. Purch. Rcpt. Line Id" := PurchRcptLine.SystemId;
                ItemJnlLine."Item Shpt. Entry No." := 0;
            end;
        end else begin
            ItemJnlLine."Subc. Purch. Order No." := PurchLine."Document No.";
            ItemJnlLine."Subc. Purch. Order Line No." := PurchLine."Line No.";
            ItemJnlLine."Subc. Operation No." := PurchLine."Operation No.";
        end;
    end;

    local procedure SetSubcontractingPurchaseIdentity(var ItemJnlLine: Record "Item Journal Line"; PurchRcptLine: Record "Purch. Rcpt. Line")
    begin
        ItemJnlLine."Subc. Purch. Order No." := PurchRcptLine."Order No.";
        ItemJnlLine."Subc. Purch. Order Line No." := PurchRcptLine."Order Line No.";
        ItemJnlLine."Subc. Operation No." := PurchRcptLine."Operation No.";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforeRunWithCheck, '', false, false)]
    local procedure InvoiceTrackedReceiptCapacity(var ItemJournalLine: Record "Item Journal Line"; var IsHandled: Boolean; var Sender: Codeunit "Item Jnl.-Post Line")
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        SplitItemJournalLine: Record "Item Journal Line";
        RemainingQuantity: Decimal;
        QuantityToInvoice: Decimal;
        RemainingAmount: Decimal;
        RemainingAmountACY: Decimal;
        RemainingDiscountAmount: Decimal;
    begin
        if IsHandled or IsNullGuid(ItemJournalLine."Subc. Purch. Rcpt. Line Id") or
           (ItemJournalLine."Item Shpt. Entry No." <> 0)
        then
            exit;

        PurchRcptLine.GetBySystemId(ItemJournalLine."Subc. Purch. Rcpt. Line Id");
        ItemJournalLine.TestField(Subcontracting, true);
        ItemJournalLine.TestField("Item No.", PurchRcptLine."No.");
        ItemJournalLine.TestField("Order No.", PurchRcptLine."Prod. Order No.");
        ItemJournalLine.TestField("Order Line No.", PurchRcptLine."Prod. Order Line No.");
        ItemJournalLine.TestField("Operation No.", PurchRcptLine."Operation No.");
        ItemJournalLine.TestField("Quantity (Base)", 0);
        ItemJournalLine.TestField("Output Quantity", 0);
        ItemJournalLine.TestField("Invoiced Qty. (Base)");
        ItemJournalLine.TestField("Qty. per Unit of Measure");
        PurchRcptLine.TestField(Correction, false);

        CapacityLedgerEntry.SetRange("Document No.", PurchRcptLine."Document No.");
        CapacityLedgerEntry.SetRange("Order Type", CapacityLedgerEntry."Order Type"::Production);
        CapacityLedgerEntry.SetRange("Order No.", PurchRcptLine."Prod. Order No.");
        CapacityLedgerEntry.SetRange("Order Line No.", PurchRcptLine."Prod. Order Line No.");
        // These identity checks refine the indexed receipt-document lookup.
#pragma warning disable AA0210
        CapacityLedgerEntry.SetRange("Routing No.", PurchRcptLine."Routing No.");
        CapacityLedgerEntry.SetRange("Routing Reference No.", PurchRcptLine."Routing Reference No.");
        CapacityLedgerEntry.SetRange("Operation No.", PurchRcptLine."Operation No.");
        CapacityLedgerEntry.SetRange("Work Center No.", PurchRcptLine."Work Center No.");
        CapacityLedgerEntry.SetRange("Subc. Purch. Order No.", PurchRcptLine."Order No.");
        CapacityLedgerEntry.SetRange("Subc. Purch. Order Line No.", PurchRcptLine."Order Line No.");
#pragma warning restore AA0210
        CapacityLedgerEntry.SetRange("Item No.", PurchRcptLine."No.");
        CapacityLedgerEntry.LockTable();
        CapacityLedgerEntry.CalcSums(Quantity, "Invoiced Quantity");
        RemainingQuantity := ItemJournalLine."Invoiced Qty. (Base)";
        if (RemainingQuantity < 0) or
           (CapacityLedgerEntry.Quantity - CapacityLedgerEntry."Invoiced Quantity" < RemainingQuantity)
        then
            Error(ReceiptCapacityQuantityErr, PurchRcptLine."Document No.", PurchRcptLine."Line No.");

        RemainingAmount := ItemJournalLine.Amount;
        RemainingAmountACY := ItemJournalLine."Amount (ACY)";
        RemainingDiscountAmount := ItemJournalLine."Discount Amount";
        CapacityLedgerEntry.FindSet(true);
        repeat
            QuantityToInvoice := CapacityLedgerEntry.Quantity - CapacityLedgerEntry."Invoiced Quantity";
            if QuantityToInvoice > 0 then begin
                if QuantityToInvoice > RemainingQuantity then
                    QuantityToInvoice := RemainingQuantity;
                SplitItemJournalLine := ItemJournalLine;
                SplitItemJournalLine."Item Shpt. Entry No." := CapacityLedgerEntry."Entry No.";
                SplitItemJournalLine."Invoiced Qty. (Base)" := QuantityToInvoice;
                SplitItemJournalLine."Invoiced Quantity" := QuantityToInvoice / ItemJournalLine."Qty. per Unit of Measure";
                SplitItemJournalLine.Amount := Round(RemainingAmount * QuantityToInvoice / RemainingQuantity);
                SplitItemJournalLine."Amount (ACY)" := Round(RemainingAmountACY * QuantityToInvoice / RemainingQuantity);
                SplitItemJournalLine."Discount Amount" := Round(RemainingDiscountAmount * QuantityToInvoice / RemainingQuantity);
                RemainingAmount -= SplitItemJournalLine.Amount;
                RemainingAmountACY -= SplitItemJournalLine."Amount (ACY)";
                RemainingDiscountAmount -= SplitItemJournalLine."Discount Amount";
                RemainingQuantity -= QuantityToInvoice;
                Sender.RunWithCheck(SplitItemJournalLine);
            end;
        until (CapacityLedgerEntry.Next() = 0) or (RemainingQuantity = 0);
        if RemainingQuantity <> 0 then
            Error(ReceiptCapacityQuantityErr, PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        ItemJournalLine."Item Shpt. Entry No." := SplitItemJournalLine."Item Shpt. Entry No.";
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforeCalcDirAndIndirCostAmts, '', false, false)]
    local procedure UseAllocatedInvoiceAmountForTrackedReceipt(var ItemJournalLine: Record "Item Journal Line"; var DirCostAmt: Decimal; var IndirCostAmt: Decimal; CapQty: Decimal; var IsHandled: Boolean)
    begin
        if IsHandled or IsNullGuid(ItemJournalLine."Subc. Purch. Rcpt. Line Id") then
            exit;

        // Keep the invoice amount exact when its quantity is split across capacity entries.
        DirCostAmt := ItemJournalLine.Amount;
        IndirCostAmt := Round(DirCostAmt * ItemJournalLine."Indirect Cost %" / 100 + CapQty * ItemJournalLine."Overhead Rate");
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnPostItemChargePerRcptOnAfterCalcDistributeCharge, '', false, false)]
    local procedure "Purch.-Post_OnPostItemChargePerRcptOnAfterCalcDistributeCharge"(PurchHeader: Record "Purchase Header"; PurchLine: Record "Purchase Line"; var PurchRcptLine: Record "Purch. Rcpt. Line"; var TempItemLedgEntry: Record "Item Ledger Entry" temporary; var DistributeCharge: Boolean)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        SetQuantityBaseOnSubcontractingServiceLine(PurchLine, PurchRcptLine);
    end;

    ///Preserves receipt context for subcontracting item charges, except tracked last-operation receipts that use base item-ledger handling.
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforePostItemChargePerRcpt, '', false, false)]
    local procedure StorePurchRcptLineForItemCharge(PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var TempItemChargeAssgntPurch: Record "Item Charge Assignment (Purch)" temporary; var IsHandled: Boolean)
    var
        PurchRcptLine: Record "Purch. Rcpt. Line";
        SubcSessionState: Codeunit "Subc. Session State";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        SubcSessionState.ClearAllDictionariesForKey('PurchRcptLineForItemCharge');
        if not PurchRcptLine.Get(TempItemChargeAssgntPurch."Applies-to Doc. No.", TempItemChargeAssgntPurch."Applies-to Doc. Line No.") then
            exit;
        if not PurchRcptLineHasProdOrder(PurchRcptLine) then
            exit;
        if PurchRcptLineIsLastOperation(PurchRcptLine) and ItemIsTracked(PurchRcptLine."No.") then
            exit;
        SubcSessionState.SetRecordID('PurchRcptLineForItemCharge', PurchRcptLine.RecordId);
    end;

    local procedure ItemIsTracked(ItemNo: Code[20]): Boolean
    var
        Item: Record Item;
    begin
        Item.SetLoadFields("Item Tracking Code");
        if not Item.Get(ItemNo) then
            exit(false);
        exit(Item."Item Tracking Code" <> '');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnBeforeUpdatePurchLineDimSetIDFromAppliedEntry, '', false, false)]
    local procedure UpdatePurchLineDimSetIDFromCapLedgEntryForNonLastOperations(var PurchaseLineToPost: Record "Purchase Line"; var PurchaseLine: Record "Purchase Line"; var IsHandled: Boolean)
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        SubcSessionState: Codeunit "Subc. Session State";
        StoredRecordID: RecordId;
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if PurchaseLineToPost."Appl.-to Item Entry" = 0 then
            exit;
        SubcSessionState.GetRecordID('PurchRcptLineForItemCharge', StoredRecordID);
        SubcSessionState.ClearAllDictionariesForKey('PurchRcptLineForItemCharge');
        if StoredRecordID.TableNo() = 0 then
            exit;
        PurchRcptLine.SetLoadFields("Item Rcpt. Entry No.");
        PurchRcptLine.Get(StoredRecordID);
        if PurchRcptLine."Item Rcpt. Entry No." <> PurchaseLineToPost."Appl.-to Item Entry" then
            exit;
        CapacityLedgerEntry.SetLoadFields("Dimension Set ID");
        if CapacityLedgerEntry.Get(PurchaseLineToPost."Appl.-to Item Entry") then
            PurchaseLineToPost."Dimension Set ID" := CapacityLedgerEntry."Dimension Set ID";
        IsHandled := true;
    end;

    local procedure FillItemJnlLineForSubcontractingItemCharge(var ItemJournalLine: Record "Item Journal Line"; TempItemChargeAssignmentPurch: Record "Item Charge Assignment (Purch)" temporary)
    var
        PurchRcptLine: Record "Purch. Rcpt. Line";
    begin
        if ItemJournalLine."Item Charge No." = '' then
            exit;
        if not PurchRcptLine.Get(TempItemChargeAssignmentPurch."Applies-to Doc. No.", TempItemChargeAssignmentPurch."Applies-to Doc. Line No.") then
            exit;
        if not PurchRcptLineHasProdOrder(PurchRcptLine) then
            exit;
        if PurchRcptLine.Correction then
            Error(ItemChargeAgainstUndoneRcptErr, PurchRcptLine."Document No.", PurchRcptLine."Line No.");

        CopySubcontractingProdOrderFieldsToItemJnlLine(ItemJournalLine, PurchRcptLine);
    end;

    local procedure SetQuantityBaseOnSubcontractingServiceLine(PurchaseLine: Record "Purchase Line"; var PurchRcptLine: Record "Purch. Rcpt. Line")
    var
        UnitofMeasureManagement: Codeunit "Unit of Measure Management";
    begin
        if PurchRcptLine."Quantity (Base)" = 0 then
            if PurchRcptLineHasProdOrder(PurchRcptLine) then
                PurchRcptLine."Quantity (Base)" := UnitofMeasureManagement.CalcBaseQty(
                        PurchRcptLine."No.", PurchRcptLine."Variant Code", PurchRcptLine."Unit of Measure Code", PurchRcptLine.Quantity, PurchRcptLine."Qty. per Unit of Measure", PurchaseLine."Qty. Rounding Precision (Base)");
    end;

    local procedure PurchRcptLineHasProdOrder(PurchRcptLine: Record "Purch. Rcpt. Line") HasProdOrder: Boolean
    begin
        HasProdOrder := (PurchRcptLine."Prod. Order No." <> '') and
                            (PurchRcptLine."Routing No." <> '') and
                            (PurchRcptLine."Operation No." <> '');
        exit(HasProdOrder);
    end;

    local procedure CopySubcontractingProdOrderFieldsToItemJnlLine(var ItemJournalLine: Record "Item Journal Line"; PurchRcptLine: Record "Purch. Rcpt. Line")
    var
        Item: Record Item;
    begin
        Item.SetLoadFields("Inventory Posting Group", "Item Tracking Code");
        Item.Get(ItemJournalLine."Item No.");
        ItemJournalLine."Inventory Posting Group" := Item."Inventory Posting Group";
        ItemJournalLine."Subc. Item Charge Assign." := true;
        if PurchRcptLineIsLastOperation(PurchRcptLine) then begin
            if Item."Item Tracking Code" <> '' then begin
                ItemJournalLine.Subcontracting := false;
                ItemJournalLine."Entry Type" := "Item Ledger Entry Type"::Purchase;
            end else begin
                ItemJournalLine.Subcontracting := true;
                ItemJournalLine."Order Type" := "Inventory Order Type"::Production;
                ItemJournalLine."Order No." := PurchRcptLine."Prod. Order No.";
                ItemJournalLine."Order Line No." := PurchRcptLine."Prod. Order Line No.";
                ItemJournalLine."Entry Type" := "Item Ledger Entry Type"::Output;
                ItemJournalLine.Type := "Capacity Type Journal"::"Work Center";
                ItemJournalLine."No." := PurchRcptLine."Subc. Work Center No.";
                ItemJournalLine."Routing No." := PurchRcptLine."Routing No.";
                ItemJournalLine."Routing Reference No." := PurchRcptLine."Routing Reference No.";
                ItemJournalLine."Operation No." := PurchRcptLine."Operation No.";
                ItemJournalLine."Work Center No." := PurchRcptLine."Work Center No.";
                ItemJournalLine."Unit Cost Calculation" := ItemJournalLine."Unit Cost Calculation"::Units;
            end;
            exit;
        end;

        ItemJournalLine.Subcontracting := true;
        ItemJournalLine."Order Type" := "Inventory Order Type"::Production;
        ItemJournalLine."Order No." := PurchRcptLine."Prod. Order No.";
        ItemJournalLine."Order Line No." := PurchRcptLine."Prod. Order Line No.";
        ItemJournalLine."Entry Type" := "Item Ledger Entry Type"::Output;
        ItemJournalLine.Type := "Capacity Type Journal"::"Work Center";
        ItemJournalLine."No." := PurchRcptLine."Subc. Work Center No.";
        ItemJournalLine."Routing No." := PurchRcptLine."Routing No.";
        ItemJournalLine."Routing Reference No." := PurchRcptLine."Routing Reference No.";
        ItemJournalLine."Operation No." := PurchRcptLine."Operation No.";
        ItemJournalLine."Work Center No." := PurchRcptLine."Work Center No.";
        ItemJournalLine."Unit Cost Calculation" := ItemJournalLine."Unit Cost Calculation"::Units;
    end;

    local procedure PurchRcptLineIsLastOperation(PurchRcptLine: Record "Purch. Rcpt. Line"): Boolean
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        ProdOrderRoutingLine.SetLoadFields("Next Operation No.");
        if ProdOrderRoutingLine.Get("Production Order Status"::Released, PurchRcptLine."Prod. Order No.", PurchRcptLine."Routing Reference No.", PurchRcptLine."Routing No.", PurchRcptLine."Operation No.") then
            exit(ProdOrderRoutingLine."Next Operation No." = '');
        if ProdOrderRoutingLine.Get("Production Order Status"::Finished, PurchRcptLine."Prod. Order No.", PurchRcptLine."Routing Reference No.", PurchRcptLine."Routing No.", PurchRcptLine."Operation No.") then
            exit(ProdOrderRoutingLine."Next Operation No." = '');
        exit(false);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Purch.-Post", OnPostItemJnlLineOnAfterPostItemJnlLineJobConsumption, '', false, false)]
    local procedure ProcessLastOperationWarehouseTracking_OnPostItemJnlLineOnAfterPostItemJnlLineJobConsumption(var ItemJournalLine: Record "Item Journal Line"; PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; OriginalItemJnlLine: Record "Item Journal Line"; var TempReservationEntry: Record "Reservation Entry" temporary; var TrackingSpecification: Record "Tracking Specification" temporary; QtyToBeInvoiced: Decimal; QtyToBeReceived: Decimal; var PostJobConsumptionBeforePurch: Boolean; var ItemJnlPostLine: Codeunit "Item Jnl.-Post Line"; var TempWhseTrackingSpecification: Record "Tracking Specification" temporary)
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if PurchaseLine."Subc. Purchase Line Type" = "Subc. Purchase Line Type"::LastOperation then
            CreateTempWhseSplitSpecificationForLastOperationSubcontracting(PurchaseLine, ItemJnlPostLine, TrackingSpecification, TempWhseTrackingSpecification);
    end;

    local procedure CreateTempWhseSplitSpecificationForLastOperationSubcontracting(PurchLine: Record "Purchase Line"; var ItemJnlPostLine: Codeunit "Item Jnl.-Post Line"; var TempHandlingSpecification: Record "Tracking Specification" temporary; var TempWhseSplitSpecification: Record "Tracking Specification" temporary)
    begin
        if ItemJnlPostLine.CollectTrackingSpecification(TempHandlingSpecification) then begin
            TempWhseSplitSpecification.Reset();
            TempWhseSplitSpecification.DeleteAll();
            if TempHandlingSpecification.FindSet() then
                repeat
                    TempWhseSplitSpecification := TempHandlingSpecification;
                    TempWhseSplitSpecification."Source Type" := DATABASE::"Purchase Line";
                    TempWhseSplitSpecification."Source Subtype" := PurchLine."Document Type".AsInteger();
                    TempWhseSplitSpecification."Source ID" := PurchLine."Document No.";
                    TempWhseSplitSpecification."Source Ref. No." := PurchLine."Line No.";
                    TempWhseSplitSpecification.Insert();
                until TempHandlingSpecification.Next() = 0;
        end;
    end;

}
