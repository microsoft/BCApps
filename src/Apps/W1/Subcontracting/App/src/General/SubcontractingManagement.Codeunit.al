// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Finance.Currency;
using Microsoft.Foundation.Company;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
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
        WIPSelectionChangedErr: Label 'The selected operation %1 of production order %2 has changed. Reopen the order and try again.', Comment = '%1 = operation number, %2 = production order number';
        WIPSelectionMustBeTemporaryErr: Label 'The WIP selection buffers must be temporary.';
        SuggestionItemChangedErr: Label 'The production item or variant for operation %1 of production order %2 has changed. Recalculate the subcontracting worksheet and try again.', Comment = '%1 = operation number, %2 = production order number';
        WIPSourceEvidenceErr: Label 'Cannot verify WIP availability for operation %1 of production order %2 at location %3, document %4. Retain the source documents and reconcile the WIP evidence before creating another transfer.', Comment = '%1 = source operation, %2 = production order, %3 = source location, %4 = evidence document';
        WIPCoverageEvidenceErr: Label 'Cannot attribute WIP coverage for operation %1 of production order %2 at location %3. Reconcile the posted transfer evidence before creating another transfer.', Comment = '%1 = destination operation, %2 = production order, %3 = source location';

    internal procedure CheckNewSubcontractingPurchase(RequisitionLine: Record "Requisition Line")
    var
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
        ReqLineExtension: Codeunit "Subc. Req.Line Extension";
    begin
#if not CLEAN28
#pragma warning disable AL0432
        if not SubcFeatureFlagHandler.IsSubcontractingEnabled() then
#pragma warning restore AL0432
            exit;
#endif
        if not ReqLineExtension.IsProductionSuggestion(RequisitionLine) then
            exit;
        ProductionLine.ReadIsolation := IsolationLevel::UpdLock;
        ProductionLine.Get(ProductionLine.Status::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Prod. Order Line No.");
        CheckSubcontractingSuggestionIdentity(RequisitionLine, ProductionLine);
        ProductionLine.TestField("Routing No.", RequisitionLine."Routing No.");
        ProductionLine.TestField("Routing Reference No.", RequisitionLine."Routing Reference No.");
        Routing.ReadIsolation := IsolationLevel::UpdLock;
        Routing.Get(Routing.Status::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Routing Reference No.", RequisitionLine."Routing No.", RequisitionLine."Operation No.");
        Routing.TestField(Type, Routing.Type::"Work Center");
        Routing.TestField("No.", RequisitionLine."Work Center No.");
        Routing.TestField("Work Center No.", RequisitionLine."Work Center No.");
        WorkCenter.ReadIsolation := IsolationLevel::UpdLock;
        WorkCenter.Get(Routing."No.");
        WorkCenter.TestField("Subcontractor No.");
    end;

    internal procedure CheckSubcontractingSuggestionIdentity(RequisitionLine: Record "Requisition Line"; ProductionLine: Record "Prod. Order Line")
    begin
        if (RequisitionLine."No." <> ProductionLine."Item No.") or
           (RequisitionLine."Variant Code" <> ProductionLine."Variant Code")
        then
            Error(SuggestionItemChangedErr, RequisitionLine."Operation No.", RequisitionLine."Prod. Order No.");
    end;

    internal procedure ProtectOperationChange(var Routing: Record "Prod. Order Routing Line")
    var
        ProductionLine: Record "Prod. Order Line";
        LockedRouting: Record "Prod. Order Routing Line";
    begin
        ProductionLine.ReadIsolation := IsolationLevel::UpdLock;
        ProductionLine.SetCurrentKey(Status, "Prod. Order No.", "Line No.");
        ProductionLine.SetRange(Status, Routing.Status);
        ProductionLine.SetRange("Prod. Order No.", Routing."Prod. Order No.");
        ProductionLine.SetRange("Routing No.", Routing."Routing No.");
        ProductionLine.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        if not ProductionLine.FindSet() then
            Error(WIPSelectionChangedErr, Routing."Operation No.", Routing."Prod. Order No.");
        repeat
            ProductionLine.TestField("Routing Reference No.", Routing."Routing Reference No.");
        until ProductionLine.Next() = 0;
        LockedRouting.ReadIsolation := IsolationLevel::UpdLock;
        LockedRouting.Get(Routing.Status, Routing."Prod. Order No.", Routing."Routing Reference No.", Routing."Routing No.", Routing."Operation No.");
        if LockedRouting.SystemRowVersion <> Routing.SystemRowVersion then
            Error(WIPSelectionChangedErr, Routing."Operation No.", Routing."Prod. Order No.");
        Routing := LockedRouting;
    end;

    internal procedure RememberWIPSelection(PurchaseLine: Record "Purchase Line"; var TempPurchaseLine: Record "Purchase Line" temporary; var SourceVersions: Dictionary of [Text, BigInteger])
    begin
        SourceVersions.Add(Format(PurchaseLine.RecordId), PurchaseLine.SystemRowVersion);
        TempPurchaseLine := PurchaseLine;
        TempPurchaseLine.Insert();
    end;

    internal procedure ProtectWIPSelection(var TempPurchaseLine: Record "Purchase Line" temporary; var TempProductionLine: Record "Prod. Order Line" temporary; var TempRouting: Record "Prod. Order Routing Line" temporary; var SourceVersions: Dictionary of [Text, BigInteger])
    var
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SelectionError: ErrorInfo;
    begin
        if not TempPurchaseLine.IsTemporary() or not TempProductionLine.IsTemporary() or not TempRouting.IsTemporary() then begin
            SelectionError := ErrorInfo.Create(WIPSelectionMustBeTemporaryErr);
            SelectionError.ErrorType(ErrorType::Internal);
            Error(SelectionError);
        end;
        TempProductionLine.Reset();
        TempProductionLine.DeleteAll();
        TempRouting.Reset();
        TempRouting.DeleteAll();
        ProductionLine.ReadIsolation := IsolationLevel::ReadCommitted;
        Routing.ReadIsolation := IsolationLevel::ReadCommitted;
        TempPurchaseLine.Reset();
        if TempPurchaseLine.FindSet() then
            repeat
                if ProductionLine.Get(ProductionLine.Status::Released, TempPurchaseLine."Prod. Order No.", TempPurchaseLine."Prod. Order Line No.") then begin
                    if not TempProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.") then begin
                        SourceVersions.Add(Format(ProductionLine.RecordId), ProductionLine.SystemRowVersion);
                        TempProductionLine := ProductionLine;
                        TempProductionLine.Insert();
                    end;
                    if Routing.Get(Routing.Status::Released, TempPurchaseLine."Prod. Order No.", TempPurchaseLine."Routing Reference No.", TempPurchaseLine."Routing No.", TempPurchaseLine."Operation No.") then
                        if not TempRouting.Get(Routing.Status, Routing."Prod. Order No.", Routing."Routing Reference No.", Routing."Routing No.", Routing."Operation No.") then begin
                            SourceVersions.Add(Format(Routing.RecordId), Routing.SystemRowVersion);
                            TempRouting := Routing;
                            TempRouting.Insert();
                        end;
                end;
            until TempPurchaseLine.Next() = 0;

        // Take actual update-intent reads of every existing production key before any dependent protected scan.
        ProductionLine.ReadIsolation := IsolationLevel::UpdLock;
        TempProductionLine.SetCurrentKey(Status, "Prod. Order No.", "Line No.");
        if TempProductionLine.FindSet() then
            repeat
                ProductionLine.Get(TempProductionLine.Status, TempProductionLine."Prod. Order No.", TempProductionLine."Line No.");
                if ProductionLine.SystemRowVersion <> SourceVersions.Get(Format(ProductionLine.RecordId)) then
                    Error(WIPSelectionChangedErr, '', TempProductionLine."Prod. Order No.");
            until TempProductionLine.Next() = 0;
        Routing.ReadIsolation := IsolationLevel::UpdLock;
        TempRouting.SetCurrentKey(Status, "Prod. Order No.", "Routing Reference No.", "Routing No.", "Operation No.");
        if TempRouting.FindSet() then
            repeat
                Routing.Get(TempRouting.Status, TempRouting."Prod. Order No.", TempRouting."Routing Reference No.", TempRouting."Routing No.", TempRouting."Operation No.");
                if Routing.SystemRowVersion <> SourceVersions.Get(Format(Routing.RecordId)) then
                    Error(WIPSelectionChangedErr, TempRouting."Operation No.", TempRouting."Prod. Order No.");
            until TempRouting.Next() = 0;
        PurchaseLine.ReadIsolation := IsolationLevel::UpdLock;
        if TempPurchaseLine.FindSet() then
            repeat
                PurchaseLine.Get(TempPurchaseLine."Document Type", TempPurchaseLine."Document No.", TempPurchaseLine."Line No.");
                if PurchaseLine.SystemRowVersion <> SourceVersions.Get(Format(PurchaseLine.RecordId)) then
                    Error(WIPSelectionChangedErr, TempPurchaseLine."Operation No.", TempPurchaseLine."Prod. Order No.");
                if TempProductionLine.Get(TempProductionLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.") then begin
                    if (PurchaseLine."No." <> TempProductionLine."Item No.") or
                       (PurchaseLine."Variant Code" <> TempProductionLine."Variant Code")
                    then
                        Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
                    TempProductionLine.TestField("Routing No.", PurchaseLine."Routing No.");
                    TempProductionLine.TestField("Routing Reference No.", PurchaseLine."Routing Reference No.");
                    if not TempRouting.Get(TempRouting.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.") then
                        Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
                end;
            until TempPurchaseLine.Next() = 0;
    end;

    internal procedure CheckWIPSelection(PurchaseLine: Record "Purchase Line"; var TempPurchaseLine: Record "Purchase Line" temporary; var TempProductionLine: Record "Prod. Order Line" temporary; var TempRouting: Record "Prod. Order Routing Line" temporary; SourceVersions: Dictionary of [Text, BigInteger])
    var
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
    begin
        if not TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then
            Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
        if PurchaseLine.SystemRowVersion <> SourceVersions.Get(Format(PurchaseLine.RecordId)) then
            Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
        if not TempProductionLine.Get(TempProductionLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.") then
            exit;
        ProductionLine.ReadIsolation := IsolationLevel::UpdLock;
        ProductionLine.Get(TempProductionLine.Status, TempProductionLine."Prod. Order No.", TempProductionLine."Line No.");
        if (PurchaseLine."No." <> ProductionLine."Item No.") or
           (PurchaseLine."Variant Code" <> ProductionLine."Variant Code")
        then
            Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
        Routing.ReadIsolation := IsolationLevel::UpdLock;
        Routing.Get(Routing.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        TempRouting.Get(Routing.Status, Routing."Prod. Order No.", Routing."Routing Reference No.", Routing."Routing No.", Routing."Operation No.");
        if (ProductionLine.SystemRowVersion <> SourceVersions.Get(Format(ProductionLine.RecordId))) or
           (Routing.SystemRowVersion <> SourceVersions.Get(Format(Routing.RecordId)))
        then
            Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
    end;

    internal procedure CheckWIPSelectedKeys(var TempPurchaseLine: Record "Purchase Line" temporary; SelectionViews: List of [Text]; SourceVersions: Dictionary of [Text, BigInteger])
    var
        PurchaseLine: Record "Purchase Line";
        View: Text;
        SelectedCount: Integer;
    begin
        foreach View in SelectionViews do begin
            PurchaseLine.Reset();
            PurchaseLine.SetView(View);
            PurchaseLine.ReadIsolation := IsolationLevel::UpdLock;
            if PurchaseLine.FindSet() then
                repeat
                    if not TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then
                        Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
                    if PurchaseLine.SystemRowVersion <> SourceVersions.Get(Format(PurchaseLine.RecordId)) then
                        Error(WIPSelectionChangedErr, PurchaseLine."Operation No.", PurchaseLine."Prod. Order No.");
                    SelectedCount += 1;
                until PurchaseLine.Next() = 0;
        end;
        TempPurchaseLine.Reset();
        if SelectedCount <> TempPurchaseLine.Count() then
            Error(WIPSelectionChangedErr, '', '');
    end;

    internal procedure FilterWIPSourceIdentity(var Entry: Record "Subcontractor WIP Ledger Entry"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line")
    begin
        Entry.Reset();
        Entry.ReadIsolation := IsolationLevel::UpdLock;
        Entry.SetProductionOrderRoutingFilter(Routing, true);
        Entry.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        Entry.SetRange("Item No.", ProductionLine."Item No.");
        Entry.SetRange("Variant Code", ProductionLine."Variant Code");
    end;

    internal procedure FilterWIPTransferSourceIdentity(var Line: Record "Transfer Line"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line")
    begin
        Line.ReadIsolation := IsolationLevel::UpdLock;
        Line.SetRange("Subc. Prod. Order No.", ProductionLine."Prod. Order No.");
        Line.SetRange("Subc. Prod. Order Line No.", ProductionLine."Line No.");
        Line.SetRange("Subc. Routing No.", Routing."Routing No.");
        Line.SetRange("Subc. Routing Reference No.", Routing."Routing Reference No.");
        Line.SetRange("Item No.", ProductionLine."Item No.");
        Line.SetRange("Variant Code", ProductionLine."Variant Code");
        Line.SetRange("Transfer WIP Item", true);
    end;

    internal procedure WIPQuantityBase(ProductionLine: Record "Prod. Order Line"; UOMCode: Code[10]; Quantity: Decimal): Decimal
    var
        Item: Record Item;
        UOMManagement: Codeunit "Unit of Measure Management";
    begin
        Item.Get(ProductionLine."Item No.");
        exit(UOMManagement.CalcBaseQty(Quantity, UOMManagement.GetQtyPerUnitOfMeasure(Item, UOMCode)));
    end;

    internal procedure GetWIPSourceCommitment(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; SourceOperation: Code[10]; SourceLocation: Code[10]; PurchaseLine: Record "Purchase Line"; ExcludeOwnForward: Boolean): Decimal
    var
        Line: Record "Transfer Line";
        Total: Decimal;
    begin
        FilterWIPTransferSourceIdentity(Line, ProductionLine, Routing);
        Line.SetRange("Derived From Line No.", 0);
        Line.SetRange("Transfer-from Code", SourceLocation);
        Line.SetRange("Subc. Return Order", false);
        Line.SetRange("Prev. Operation No.", SourceOperation);
        if Line.FindSet() then
            repeat
                if not ExcludeOwnForward or (Line."Subc. Purch. Order No." <> PurchaseLine."Document No.") or
                   (Line."Subc. Purch. Order Line No." <> PurchaseLine."Line No.")
                then
                    Total += WIPQuantityBase(ProductionLine, Line."Unit of Measure Code", Line.Quantity - Line."Quantity Shipped");
            until Line.Next() = 0;
        Line.SetRange("Subc. Return Order", true);
        Line.SetRange("Prev. Operation No.");
        Line.SetRange("Subc. Operation No.", SourceOperation);
        if Line.FindSet() then
            repeat
                Total += WIPQuantityBase(ProductionLine, Line."Unit of Measure Code", Line.Quantity - Line."Quantity Shipped");
            until Line.Next() = 0;
        exit(Total);
    end;

    internal procedure RoundWIPPlanQuantity(ProductionLine: Record "Prod. Order Line"; UOMCode: Code[10]; RequestedBase: Decimal; PhysicalCap: Decimal; SourceOperation: Code[10]; SourceLocation: Code[10]; var ActualBase: Decimal): Decimal
    var
        Item: Record Item;
        ItemUOM: Record "Item Unit of Measure";
        UOMManagement: Codeunit "Unit of Measure Management";
        Factor, DocumentQuantity : Decimal;
    begin
        Item.Get(ProductionLine."Item No.");
        ItemUOM.ReadIsolation := IsolationLevel::UpdLock;
        if UOMCode <> '' then
            ItemUOM.Get(Item."No.", UOMCode);
        Factor := UOMManagement.GetQtyPerUnitOfMeasure(Item, UOMCode);
        if Factor <> 0 then
            DocumentQuantity := UOMManagement.RoundQty(RequestedBase / Factor, ItemUOM."Qty. Rounding Precision")
        else
            DocumentQuantity := UOMManagement.RoundQty(RequestedBase, ItemUOM."Qty. Rounding Precision");
        ActualBase := UOMManagement.CalcBaseQty(DocumentQuantity, Factor);
        if ActualBase > PhysicalCap then
            Error(WIPSourceEvidenceErr, SourceOperation, ProductionLine."Prod. Order No.", SourceLocation, '');
        exit(DocumentQuantity);
    end;

    internal procedure GetWIPReturnOwnedQuantity(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; PurchaseLine: Record "Purchase Line"; LocationCode: Code[10]): Decimal
    var
        NetByPredecessor: Dictionary of [Code[10], Decimal];
    begin
        exit(GetWIPOwnedQuantity(ProductionLine, Routing, PurchaseLine, LocationCode, true, NetByPredecessor, ''));
    end;

    internal procedure GetWIPOwnedQuantity(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; PurchaseLine: Record "Purchase Line"; LocationCode: Code[10]; ForReturn: Boolean; var NetByPredecessor: Dictionary of [Code[10], Decimal]; EvidenceLocation: Code[10]): Decimal
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
        TempReplay, TempOwnedEntry, TempPendingSpend: Record "Subcontractor WIP Ledger Entry" temporary;
        OwnerLine: Record "Purchase Line";
        Item: Record Item;
        TempReceipt: Record "Transfer Receipt Line" temporary;
        TempShipment: Record "Transfer Shipment Line" temporary;
        TempDirectLine: Record "Direct Trans. Line" temporary;
        TempDirectHeader: Record "Direct Trans. Header" temporary;
        Balances: Dictionary of [Text, Decimal];
        OwnerKeys: Dictionary of [Integer, Text];
        UOMFactors: Dictionary of [Code[10], Decimal];
        OwnerKey, SelectedKey : Text;
        OwnedQuantity, LegacyQuantity : Decimal;
        IsForwardSpend, HasUnmatchedReturns : Boolean;
    begin
        FilterWIPSourceIdentity(Entry, ProductionLine, Routing);
        Entry.SetCurrentKey("Entry No.");
        Entry.SetRange("In Transit", false);
        Entry.SetRange("Location Code", LocationCode);
        Entry.SetFilter("Quantity (Base)", '<>0');
        if not Entry.FindSet() then
            exit(0);

        Item.Get(ProductionLine."Item No.");
        LoadWIPOwnershipEvidence(ProductionLine, Routing, LocationCode, TempReceipt, TempShipment, TempDirectLine, TempDirectHeader);
        // Match the posted debits first so a return without a ledger entry is replayed exactly once.
        repeat
            if not ForReturn and (Entry."Document Type" = Entry."Document Type"::"Transfer Order") and
               (Entry."Document No." = '') and (Entry."Document Line No." = 0) and (Entry."Quantity (Base)" > 0)
            then begin
                LegacyQuantity += Entry."Quantity (Base)";
                continue;
            end;

            TempReplay := Entry;
            TempReplay.Insert();
            if (Entry."Document Type" in [Entry."Document Type"::"Adjustment (Manual)", Entry."Document Type"::"Adjustment (Finish Prod Order)"]) and
               (Entry."Entry Type" = Entry."Entry Type"::"Negative Adjustment") and (Entry."Quantity (Base)" < 0)
            then
                continue;

            if not GetWIPPostedOwner(Entry, Item, TempReceipt, TempShipment, TempDirectLine, TempDirectHeader, UOMFactors, OwnerLine, IsForwardSpend) then
                Error(WIPSourceEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", LocationCode, Entry."Document No.");
            if not IsForwardSpend then
                OwnerKeys.Add(Entry."Entry No.", Format(OwnerLine.RecordId));
        until Entry.Next() = 0;

        // Documentless legacy balances can cover a sole demand, but never prove return ownership.
        if LegacyQuantity > 0 then begin
            if not TempReplay.IsEmpty() or (NetByPredecessor.Count() > 1) or not IsOnlyWIPPurchaseLine(PurchaseLine) then
                Error(WIPSourceEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", LocationCode, '');
            exit(LegacyQuantity);
        end;

        StageMissingWIPSuccessorDebits(ProductionLine, Routing, LocationCode, TempShipment, TempReplay, Item, UOMFactors);
        TempShipment.SetRange("Subc. Return Order", true);
        TempShipment.SetRange("Subc. Operation No.", Routing."Operation No.");
        TempDirectLine.SetRange("Transfer-from Code", LocationCode);
        TempDirectLine.SetRange("Operation No.", Routing."Operation No.");
        HasUnmatchedReturns := not TempShipment.IsEmpty() or not TempDirectLine.IsEmpty();
        SelectedKey := Format(PurchaseLine.RecordId);
        TempReplay.FindSet();
        repeat
            if HasUnmatchedReturns then
                ApplyUnmatchedWIPReturns(TempReplay, Item, TempShipment, TempDirectLine, TempDirectHeader, Balances, TempPendingSpend, UOMFactors, TempReplay.SystemCreatedAt);
            if OwnerKeys.Get(TempReplay."Entry No.", OwnerKey) then begin
                if (NetByPredecessor.Count() > 1) and (OwnerKey = SelectedKey) and (TempReplay."Quantity (Base)" > 0) then begin
                    // An exhausted batch cannot cover a later replenishment.
                    if not Balances.Get(SelectedKey, OwnedQuantity) or (OwnedQuantity = 0) then
                        TempOwnedEntry.DeleteAll();
                    TempOwnedEntry := TempReplay;
                    TempOwnedEntry.Insert();
                end;
                ApplyWIPOwnerEntry(TempReplay, OwnerKey, Balances, TempPendingSpend);
            end else
                ApplyWIPSpend(TempReplay, Balances, TempPendingSpend);
        until TempReplay.Next() = 0;
        if HasUnmatchedReturns then
            ApplyUnmatchedWIPReturns(TempReplay, Item, TempShipment, TempDirectLine, TempDirectHeader, Balances, TempPendingSpend, UOMFactors, 0DT);
        if TempPendingSpend."Quantity (Base)" <> 0 then
            Error(WIPSourceEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", LocationCode, TempPendingSpend."Document No.");
        TempDirectLine.Reset();
        if ForReturn then
            CheckWIPForwardCommitment(ProductionLine, Routing, PurchaseLine, LocationCode, Balances);
        if not Balances.Get(SelectedKey, OwnedQuantity) then
            OwnedQuantity := 0;
        if (OwnedQuantity > 0) and (NetByPredecessor.Count() > 1) then
            AttributeDestinationNet(ProductionLine, Routing, LocationCode, EvidenceLocation, OwnedQuantity, TempOwnedEntry, TempReceipt, TempDirectLine, TempDirectHeader, NetByPredecessor, Item, UOMFactors);
        exit(OwnedQuantity);
    end;

    local procedure IsOnlyWIPPurchaseLine(PurchaseLine: Record "Purchase Line"): Boolean
    var
        OtherLine: Record "Purchase Line";
    begin
        OtherLine.ReadIsolation := IsolationLevel::UpdLock;
        OtherLine.SetRange("Document Type", PurchaseLine."Document Type");
        OtherLine.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        OtherLine.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        OtherLine.SetRange("Routing No.", PurchaseLine."Routing No.");
        OtherLine.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        OtherLine.SetRange("Operation No.", PurchaseLine."Operation No.");
        OtherLine.SetRange("No.", PurchaseLine."No.");
        OtherLine.SetRange("Variant Code", PurchaseLine."Variant Code");
        exit(OtherLine.Count() = 1);
    end;

    local procedure CheckWIPForwardCommitment(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; PurchaseLine: Record "Purchase Line"; LocationCode: Code[10]; Balances: Dictionary of [Text, Decimal])
    var
        ForwardLine: Record "Transfer Line";
        OwnerKey: Text;
        OwnerCount: Integer;
    begin
        foreach OwnerKey in Balances.Keys() do
            if Balances.Get(OwnerKey) > 0 then
                OwnerCount += 1;
        if OwnerCount <= 1 then
            exit;
        // An unposted successor transfer does not identify which purchase's stock it reserves.
        FilterWIPTransferSourceIdentity(ForwardLine, ProductionLine, Routing);
        ForwardLine.SetRange("Transfer-from Code", LocationCode);
        ForwardLine.SetRange("Derived From Line No.", 0);
        ForwardLine.SetRange("Subc. Return Order", false);
        ForwardLine.SetRange("Prev. Operation No.", Routing."Operation No.");
        ForwardLine.SetFilter("Outstanding Quantity", '>0');
        if not ForwardLine.IsEmpty() then
            Error(WIPSourceEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", LocationCode, PurchaseLine."Document No.");
    end;

    local procedure LoadWIPOwnershipEvidence(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; LocationCode: Code[10]; var TempReceipt: Record "Transfer Receipt Line" temporary; var TempShipment: Record "Transfer Shipment Line" temporary; var TempDirectLine: Record "Direct Trans. Line" temporary; var TempDirectHeader: Record "Direct Trans. Header" temporary)
    var
        Receipt: Record "Transfer Receipt Line";
        Shipment: Record "Transfer Shipment Line";
        DirectLine: Record "Direct Trans. Line";
    begin
        Receipt.ReadIsolation := IsolationLevel::ReadCommitted;
        Receipt.SetRange("Subc. Prod. Order No.", ProductionLine."Prod. Order No.");
        Receipt.SetRange("Subc. Prod. Order Line No.", ProductionLine."Line No.");
        Receipt.SetRange("Subc. Routing No.", Routing."Routing No.");
        Receipt.SetRange("Subc. Routing Reference No.", Routing."Routing Reference No.");
        Receipt.SetRange("Item No.", ProductionLine."Item No.");
        Receipt.SetRange("Variant Code", ProductionLine."Variant Code");
        Receipt.SetRange("Transfer WIP Item", true);
        Receipt.SetRange("Transfer-to Code", LocationCode);
        if Receipt.FindSet() then
            repeat
                TempReceipt := Receipt;
                TempReceipt.Insert();
            until Receipt.Next() = 0;
        FilterWIPShipments(Shipment, ProductionLine, Routing);
        Shipment.SetRange("Transfer-from Code", LocationCode);
        if Shipment.FindSet() then
            repeat
                TempShipment := Shipment;
                TempShipment.Insert();
            until Shipment.Next() = 0;
        DirectLine.ReadIsolation := IsolationLevel::ReadCommitted;
        DirectLine.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        DirectLine.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        DirectLine.SetRange("Routing No.", Routing."Routing No.");
        DirectLine.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        DirectLine.SetRange("Item No.", ProductionLine."Item No.");
        DirectLine.SetRange("Variant Code", ProductionLine."Variant Code");
        DirectLine.SetRange("Transfer WIP Item", true);
        DirectLine.FilterGroup(-1);
        DirectLine.SetRange("Transfer-from Code", LocationCode);
        DirectLine.SetRange("Transfer-to Code", LocationCode);
        DirectLine.FilterGroup(0);
        if DirectLine.FindSet() then
            repeat
                LoadWIPDirectHeader(TempDirectHeader, DirectLine."Document No.", ProductionLine, Routing."Operation No.", LocationCode);
                TempDirectLine := DirectLine;
                TempDirectLine.Insert();
            until DirectLine.Next() = 0;
    end;

    local procedure FilterWIPShipments(var Shipment: Record "Transfer Shipment Line"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line")
    begin
        Shipment.ReadIsolation := IsolationLevel::ReadCommitted;
        Shipment.SetRange("Subc. Prod. Order No.", ProductionLine."Prod. Order No.");
        Shipment.SetRange("Subc. Prod. Order Line No.", ProductionLine."Line No.");
        Shipment.SetRange("Subc. Routing No.", Routing."Routing No.");
        Shipment.SetRange("Subc. Routing Reference No.", Routing."Routing Reference No.");
        Shipment.SetRange("Item No.", ProductionLine."Item No.");
        Shipment.SetRange("Variant Code", ProductionLine."Variant Code");
        Shipment.SetRange("Transfer WIP Item", true);
    end;

    local procedure StageMissingWIPSuccessorDebits(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; LocationCode: Code[10]; var TempShipment: Record "Transfer Shipment Line" temporary; var TempReplay: Record "Subcontractor WIP Ledger Entry" temporary; Item: Record Item; var UOMFactors: Dictionary of [Code[10], Decimal])
    var
        Line: Record "Transfer Line";
        TempLine: Record "Transfer Line" temporary;
        Transit: Record "Subcontractor WIP Ledger Entry";
        TempTransit: Record "Subcontractor WIP Ledger Entry" temporary;
        PreviousOperation: Code[10];
    begin
        TempShipment.SetRange("Subc. Return Order", false);
        if TempShipment.IsEmpty() then
            exit;

        // An unregistered source can still ship. Only the surviving transfer identifies the source operation.
        FilterWIPTransferSourceIdentity(Line, ProductionLine, Routing);
        Line.SetRange("Transfer-from Code", LocationCode);
        Line.SetRange("Subc. Return Order", false);
        Line.SetRange("Prev. Operation No.", Routing."Operation No.");
        if not Line.FindSet() then
            exit;
        repeat
            TempLine := Line;
            TempLine.Insert();
        until Line.Next() = 0;

        // Use the shipment's transit entry number to replay the missing spend in posting order.
        FilterWIPSourceIdentity(Transit, ProductionLine, Routing);
        Transit.SetRange("Operation No.");
        Transit.SetRange("Document Type", Transit."Document Type"::"Transfer Order");
        Transit.SetRange("In Transit", true);
        Transit.SetFilter("Quantity (Base)", '>0');
        if Transit.FindSet() then
            repeat
                if TempShipment.Get(Transit."Document No.", Transit."Document Line No.") then begin
                    TempTransit := Transit;
                    TempTransit.Insert();
                end;
            until Transit.Next() = 0;

        TempShipment.FindSet();
        repeat
            if TryGetWIPTransferSource(TempLine, ProductionLine, Routing, LocationCode, TempShipment."Transfer Order No.",
                 TempShipment."Trans. Order Line No.", TempShipment."Derived Trans. Order Line No.", TempShipment."Subc. Operation No.", PreviousOperation)
            then begin
                TempTransit.SetRange("Document No.", TempShipment."Document No.");
                TempTransit.SetRange("Document Line No.", TempShipment."Line No.");
                if not TempTransit.FindFirst() or (TempTransit.Count() <> 1) or
                   (TempTransit."Operation No." <> TempShipment."Subc. Operation No.") or
                   (TempTransit."Quantity (Base)" <> WIPPostedQuantityBase(Item, TempShipment."Unit of Measure Code", TempShipment.Quantity, UOMFactors))
                then
                    Error(WIPSourceEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", LocationCode, TempShipment."Document No.");
                TempReplay := TempTransit;
                TempReplay."Operation No." := PreviousOperation;
                TempReplay."Location Code" := LocationCode;
                TempReplay."In Transit" := false;
                TempReplay."Quantity (Base)" := -TempTransit."Quantity (Base)";
                TempReplay.Insert();
            end;
        until TempShipment.Next() = 0;
    end;

    local procedure ApplyWIPOwnerEntry(Entry: Record "Subcontractor WIP Ledger Entry"; OwnerKey: Text; var Balances: Dictionary of [Text, Decimal]; var TempPendingSpend: Record "Subcontractor WIP Ledger Entry" temporary)
    var
        Balance: Decimal;
    begin
        if not Balances.Get(OwnerKey, Balance) then
            Balance := 0;
        Balance += Entry."Quantity (Base)";
        if Balance < 0 then
            Error(WIPSourceEvidenceErr, Entry."Operation No.", Entry."Prod. Order No.", Entry."Location Code", Entry."Document No.");
        Balances.Set(OwnerKey, Balance);
        if (Entry."Quantity (Base)" < 0) and (TempPendingSpend."Quantity (Base)" <> 0) then
            ReconcileMixedWIPSpend(Balances, TempPendingSpend);
    end;

    local procedure ApplyWIPSpend(Entry: Record "Subcontractor WIP Ledger Entry"; var Balances: Dictionary of [Text, Decimal]; var TempPendingSpend: Record "Subcontractor WIP Ledger Entry" temporary)
    var
        OwnerKey, OnlyOwner : Text;
        OwnerCount: Integer;
        IsFinishCleanup: Boolean;
    begin
        IsFinishCleanup := Entry."Document Type" = Entry."Document Type"::"Adjustment (Finish Prod Order)";
        foreach OwnerKey in Balances.Keys() do
            if Balances.Get(OwnerKey) > 0 then begin
                OnlyOwner := OwnerKey;
                OwnerCount += 1;
            end;
        if not IsFinishCleanup and (OwnerCount = 1) and (TempPendingSpend."Quantity (Base)" = 0) then begin
            ApplyWIPOwnerEntry(Entry, OnlyOwner, Balances, TempPendingSpend);
            exit;
        end;
        if (OwnerCount = 0) or (Entry."Document Type" = Entry."Document Type"::"Adjustment (Manual)") then
            Error(WIPSourceEvidenceErr, Entry."Operation No.", Entry."Prod. Order No.", Entry."Location Code", Entry."Document No.");

        // Never assign a partial successor spend to an arbitrary purchase. Keep the first ambiguous document for diagnostics.
        if TempPendingSpend."Quantity (Base)" = 0 then
            TempPendingSpend := Entry
        else
            TempPendingSpend."Quantity (Base)" += Entry."Quantity (Base)";
        ReconcileMixedWIPSpend(Balances, TempPendingSpend);
        // Finish cleanup must close the entire operation/location balance, even across purchases.
        if IsFinishCleanup and (TempPendingSpend."Quantity (Base)" <> 0) then
            Error(WIPSourceEvidenceErr, Entry."Operation No.", Entry."Prod. Order No.", Entry."Location Code", Entry."Document No.");
    end;

    local procedure ReconcileMixedWIPSpend(var Balances: Dictionary of [Text, Decimal]; var TempPendingSpend: Record "Subcontractor WIP Ledger Entry" temporary)
    var
        Balance, Remaining : Decimal;
    begin
        Remaining := TempPendingSpend."Quantity (Base)";
        foreach Balance in Balances.Values() do
            Remaining += Balance;
        if Remaining < 0 then
            Error(WIPSourceEvidenceErr, TempPendingSpend."Operation No.", TempPendingSpend."Prod. Order No.", TempPendingSpend."Location Code", TempPendingSpend."Document No.");
        if Remaining = 0 then begin
            Clear(Balances);
            Clear(TempPendingSpend);
        end;
    end;

    local procedure GetWIPPostedOwner(Entry: Record "Subcontractor WIP Ledger Entry"; Item: Record Item; var TempReceipt: Record "Transfer Receipt Line" temporary; var TempShipment: Record "Transfer Shipment Line" temporary; var TempDirectLine: Record "Direct Trans. Line" temporary; var TempDirectHeader: Record "Direct Trans. Header" temporary; var UOMFactors: Dictionary of [Code[10], Decimal]; var OwnerLine: Record "Purchase Line"; var IsForwardSpend: Boolean): Boolean
    var
        ValidIdentity: Boolean;
        QuantityBase: Decimal;
    begin
        Clear(OwnerLine);
        OwnerLine."Document Type" := OwnerLine."Document Type"::Order;
        IsForwardSpend := false;
        if Entry."Document Type" <> Entry."Document Type"::"Transfer Order" then
            exit(false);
        if (Entry."Quantity (Base)" > 0) and TempReceipt.Get(Entry."Document No.", Entry."Document Line No.") then begin
            if TempDirectLine.Get(Entry."Document No.", Entry."Document Line No.") then
                exit(false);
            OwnerLine."Document No." := TempReceipt."Subc. Purch. Order No.";
            OwnerLine."Line No." := TempReceipt."Subc. Purch. Order Line No.";
            ValidIdentity := not TempReceipt."Subc. Return Order" and (TempReceipt."Subc. Operation No." = Entry."Operation No.");
            QuantityBase := WIPPostedQuantityBase(Item, TempReceipt."Unit of Measure Code", TempReceipt.Quantity, UOMFactors);
        end else
            if (Entry."Quantity (Base)" < 0) and TempShipment.Get(Entry."Document No.", Entry."Document Line No.") then begin
                if TempDirectLine.Get(Entry."Document No.", Entry."Document Line No.") then
                    exit(false);
                OwnerLine."Document No." := TempShipment."Subc. Purch. Order No.";
                OwnerLine."Line No." := TempShipment."Subc. Purch. Order Line No.";
                IsForwardSpend := not TempShipment."Subc. Return Order";
                ValidIdentity := IsForwardSpend or (TempShipment."Subc. Operation No." = Entry."Operation No.");
                QuantityBase := WIPPostedQuantityBase(Item, TempShipment."Unit of Measure Code", TempShipment.Quantity, UOMFactors);
                TempShipment.Delete();
            end else begin
                if not TempDirectLine.Get(Entry."Document No.", Entry."Document Line No.") then
                    exit(false);
                TempDirectHeader.Get(TempDirectLine."Document No.");
                OwnerLine."Document No." := TempDirectLine."Subcontr. Purch. Order No.";
                OwnerLine."Line No." := TempDirectLine."Subcontr. PO Line No.";
                IsForwardSpend := (Entry."Quantity (Base)" < 0) and not TempDirectHeader."Return Order";
                ValidIdentity := IsForwardSpend or (TempDirectLine."Operation No." = Entry."Operation No.");
                if Entry."Quantity (Base)" > 0 then
                    ValidIdentity := ValidIdentity and not TempDirectHeader."Return Order" and (TempDirectLine."Transfer-to Code" = Entry."Location Code")
                else
                    ValidIdentity := ValidIdentity and (TempDirectLine."Transfer-from Code" = Entry."Location Code");
                QuantityBase := WIPPostedQuantityBase(Item, TempDirectLine."Unit of Measure Code", TempDirectLine.Quantity, UOMFactors);
                if Entry."Quantity (Base)" < 0 then
                    TempDirectLine.Delete();
            end;
        exit(ValidIdentity and (OwnerLine."Document No." <> '') and (OwnerLine."Line No." <> 0) and (QuantityBase = Abs(Entry."Quantity (Base)")));
    end;

    local procedure ApplyUnmatchedWIPReturns(TempDebit: Record "Subcontractor WIP Ledger Entry" temporary; Item: Record Item; var TempShipment: Record "Transfer Shipment Line" temporary; var TempDirectLine: Record "Direct Trans. Line" temporary; var TempDirectHeader: Record "Direct Trans. Header" temporary; var Balances: Dictionary of [Text, Decimal]; var TempPendingSpend: Record "Subcontractor WIP Ledger Entry" temporary; var UOMFactors: Dictionary of [Code[10], Decimal]; Before: DateTime)
    var
        Owner: Record "Purchase Line";
    begin
        // Posting after a location is unregistered leaves a posted return but no ledger debit.
        TempShipment.SetRange(SystemCreatedAt);
        TempDirectLine.SetRange(SystemCreatedAt);
        if Before <> 0DT then begin
            TempShipment.SetFilter(SystemCreatedAt, '<%1', Before);
            TempDirectLine.SetFilter(SystemCreatedAt, '<%1', Before);
        end;
        Owner."Document Type" := Owner."Document Type"::Order;
        if TempShipment.FindSet() then
            repeat
                Owner."Document No." := TempShipment."Subc. Purch. Order No.";
                Owner."Line No." := TempShipment."Subc. Purch. Order Line No.";
                TempDebit."Document No." := TempShipment."Document No.";
                TempDebit."Quantity (Base)" := -WIPPostedQuantityBase(Item, TempShipment."Unit of Measure Code", TempShipment.Quantity, UOMFactors);
                ApplyWIPOwnerEntry(TempDebit, Format(Owner.RecordId), Balances, TempPendingSpend);
                TempShipment.Delete();
            until TempShipment.Next() = 0;
        if TempDirectLine.FindSet() then
            repeat
                TempDirectHeader.Get(TempDirectLine."Document No.");
                if TempDirectHeader."Return Order" then begin
                    Owner."Document No." := TempDirectLine."Subcontr. Purch. Order No.";
                    Owner."Line No." := TempDirectLine."Subcontr. PO Line No.";
                    TempDebit."Document No." := TempDirectLine."Document No.";
                    TempDebit."Quantity (Base)" := -WIPPostedQuantityBase(Item, TempDirectLine."Unit of Measure Code", TempDirectLine.Quantity, UOMFactors);
                    ApplyWIPOwnerEntry(TempDebit, Format(Owner.RecordId), Balances, TempPendingSpend);
                    TempDirectLine.Delete();
                end;
            until TempDirectLine.Next() = 0;
    end;

    local procedure WIPPostedQuantityBase(Item: Record Item; UOMCode: Code[10]; Quantity: Decimal; var UOMFactors: Dictionary of [Code[10], Decimal]): Decimal
    var
        UOMManagement: Codeunit "Unit of Measure Management";
        Factor: Decimal;
    begin
        if not UOMFactors.Get(UOMCode, Factor) then begin
            Factor := UOMManagement.GetQtyPerUnitOfMeasure(Item, UOMCode);
            UOMFactors.Add(UOMCode, Factor);
        end;
        exit(UOMManagement.CalcBaseQty(Quantity, Factor));
    end;

    local procedure AttributeDestinationNet(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; Destination: Code[10]; EvidenceLocation: Code[10]; OwnedQuantity: Decimal; var TempOwnedEntry: Record "Subcontractor WIP Ledger Entry" temporary; var TempReceipt: Record "Transfer Receipt Line" temporary; var TempDirectLine: Record "Direct Trans. Line" temporary; var TempDirectHeader: Record "Direct Trans. Header" temporary; var NetByPredecessor: Dictionary of [Code[10], Decimal]; Item: Record Item; var UOMFactors: Dictionary of [Code[10], Decimal])
    var
        TempShipment: Record "Transfer Shipment Line" temporary;
        TempDebit: Record "Subcontractor WIP Ledger Entry" temporary;
        TempLine: Record "Transfer Line" temporary;
        PreviousOperation: Code[10];
    begin
        // A reduction of this owner's stock cannot be assigned to an arbitrary predecessor.
        TempOwnedEntry.CalcSums("Quantity (Base)");
        if TempOwnedEntry."Quantity (Base)" <> OwnedQuantity then
            Error(WIPCoverageEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", EvidenceLocation);

        LoadWIPPredecessorEvidence(ProductionLine, Routing, Destination, TempShipment, TempDebit, TempLine, Item, UOMFactors);
        TempOwnedEntry.FindSet();
        repeat
            if not ResolveDestinationPredecessor(ProductionLine, Routing, TempOwnedEntry, TempReceipt, TempDirectLine, TempDirectHeader,
                 TempShipment, TempDebit, TempLine, PreviousOperation) or not NetByPredecessor.ContainsKey(PreviousOperation) or
               ((TempOwnedEntry."Prev. Operation No." <> '') and (TempOwnedEntry."Prev. Operation No." <> PreviousOperation))
            then
                Error(WIPCoverageEvidenceErr, Routing."Operation No.", ProductionLine."Prod. Order No.", EvidenceLocation);
            NetByPredecessor.Set(PreviousOperation, NetByPredecessor.Get(PreviousOperation) + TempOwnedEntry."Quantity (Base)");
        until TempOwnedEntry.Next() = 0;
    end;

    local procedure LoadWIPPredecessorEvidence(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; Destination: Code[10]; var TempShipment: Record "Transfer Shipment Line" temporary; var TempDebit: Record "Subcontractor WIP Ledger Entry" temporary; var TempLine: Record "Transfer Line" temporary; Item: Record Item; var UOMFactors: Dictionary of [Code[10], Decimal])
    var
        Shipment: Record "Transfer Shipment Line";
        Debit: Record "Subcontractor WIP Ledger Entry";
        Line: Record "Transfer Line";
    begin
        FilterWIPShipments(Shipment, ProductionLine, Routing);
        Shipment.SetRange("Subc. Operation No.", Routing."Operation No.");
        Shipment.SetRange("Transfer-to Code", Destination);
        if Shipment.FindSet() then
            repeat
                TempShipment := Shipment;
                // WIP does not store a usable base quantity on the posted transfer line.
                TempShipment."Quantity (Base)" := WIPPostedQuantityBase(Item, Shipment."Unit of Measure Code", Shipment.Quantity, UOMFactors);
                TempShipment.Insert();
            until Shipment.Next() = 0;
        FilterWIPSourceIdentity(Debit, ProductionLine, Routing);
        Debit.SetRange("Operation No.");
        Debit.SetRange("Document Type", Debit."Document Type"::"Transfer Order");
        Debit.SetRange("In Transit", false);
        Debit.SetFilter("Quantity (Base)", '<0');
        if Debit.FindSet() then
            repeat
                TempDebit := Debit;
                TempDebit.Insert();
            until Debit.Next() = 0;
        FilterWIPTransferSourceIdentity(Line, ProductionLine, Routing);
        Line.SetRange("Subc. Operation No.", Routing."Operation No.");
        Line.SetRange("Subc. Return Order", false);
        if Line.FindSet() then
            repeat
                TempLine := Line;
                TempLine.Insert();
            until Line.Next() = 0;
    end;

    local procedure ResolveDestinationPredecessor(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; Entry: Record "Subcontractor WIP Ledger Entry"; var TempReceipt: Record "Transfer Receipt Line" temporary; var TempDirectLine: Record "Direct Trans. Line" temporary; var TempDirectHeader: Record "Direct Trans. Header" temporary; var TempShipment: Record "Transfer Shipment Line" temporary; var TempDebit: Record "Subcontractor WIP Ledger Entry" temporary; var TempLine: Record "Transfer Line" temporary; var PreviousOperation: Code[10]): Boolean
    var
        Debited, Resolved : Boolean;
        FoundOperation: Code[10];
    begin
        // Ownership replay already checked document uniqueness, operation, destination and quantity.
        if TempReceipt.Get(Entry."Document No.", Entry."Document Line No.") then begin
            TempShipment.Reset();
            TempShipment.SetRange("Transfer Order No.", TempReceipt."Transfer Order No.");
            TempShipment.SetRange("Derived Trans. Order Line No.", TempReceipt."Line No.");
            if TempShipment.IsEmpty() then begin
                TempShipment.SetRange("Derived Trans. Order Line No.");
                TempShipment.SetRange("Trans. Order Line No.", TempReceipt."Line No.");
            end;
            TempShipment.SetRange("Transfer-from Code", TempReceipt."Transfer-from Code");
            TempShipment.SetRange("Subc. Purch. Order No.", TempReceipt."Subc. Purch. Order No.");
            TempShipment.SetRange("Subc. Purch. Order Line No.", TempReceipt."Subc. Purch. Order Line No.");
            if TempShipment.FindSet() then
                repeat
                    if not ResolveWIPPostedSource(TempDebit, TempLine, ProductionLine, Routing, TempShipment."Transfer-from Code",
                         TempShipment."Document No.", TempShipment."Line No.", TempShipment."Transfer Order No.",
                         TempShipment."Trans. Order Line No.", TempShipment."Derived Trans. Order Line No.",
                         TempShipment."Subc. Operation No.", TempShipment."Subc. Return Order", TempShipment."Quantity (Base)", Entry."Prev. Operation No.", FoundOperation, Debited)
                    then
                        exit(false);
                    if Resolved and (FoundOperation <> PreviousOperation) then
                        exit(false);
                    PreviousOperation := FoundOperation;
                    Resolved := true;
                until TempShipment.Next() = 0;
            exit(Resolved);
        end;
        TempDirectLine.Get(Entry."Document No.", Entry."Document Line No.");
        TempDirectHeader.Get(TempDirectLine."Document No.");
        exit(ResolveWIPPostedSource(TempDebit, TempLine, ProductionLine, Routing, TempDirectLine."Transfer-from Code",
             TempDirectLine."Document No.", TempDirectLine."Line No.", TempDirectHeader."Transfer Order No.",
             TempDirectLine."Line No.", 0, TempDirectLine."Operation No.", TempDirectHeader."Return Order",
             Entry."Quantity (Base)", Entry."Prev. Operation No.", PreviousOperation, Debited));
    end;

    internal procedure CheckWIPSourceEvidence(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; SourceOperation: Code[10]; SourceLocation: Code[10]): Decimal
    var
        Shipment, ReceiptShipment : Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        Evidence, Debit : Record "Subcontractor WIP Ledger Entry";
        Line: Record "Transfer Line";
        DirectLine: Record "Direct Trans. Line";
        TempDirectHeader: Record "Direct Trans. Header" temporary;
        VerifiedShipmentKeys: Dictionary of [Text, Boolean];
        PreviousOperation: Code[10];
        FirstSourceEntryNo: Integer;
        Debited: Boolean;
        MissingDebit, QuantityBase : Decimal;
    begin
        Receipt.ReadIsolation := IsolationLevel::ReadCommitted;
        ReceiptShipment.ReadIsolation := IsolationLevel::ReadCommitted;
        FilterWIPShipments(Shipment, ProductionLine, Routing);
        DirectLine.ReadIsolation := IsolationLevel::ReadCommitted;
        FilterWIPSourceIdentity(Debit, ProductionLine, Routing);
        FilterWIPTransferSourceIdentity(Line, ProductionLine, Routing);
        Receipt.SetRange("Subc. Prod. Order No.", ProductionLine."Prod. Order No.");
        Receipt.SetRange("Subc. Prod. Order Line No.", ProductionLine."Line No.");
        Receipt.SetRange("Subc. Routing No.", Routing."Routing No.");
        Receipt.SetRange("Subc. Routing Reference No.", Routing."Routing Reference No.");
        Receipt.SetRange("Item No.", ProductionLine."Item No.");
        Receipt.SetRange("Variant Code", ProductionLine."Variant Code");
        Receipt.SetRange("Transfer WIP Item", true);
        Receipt.SetRange("Transfer-from Code", SourceLocation);
        if Receipt.FindSet() then
            repeat
                ReceiptShipment.Reset();
                ReceiptShipment.ReadIsolation := IsolationLevel::ReadCommitted;
                ReceiptShipment.SetRange("Transfer Order No.", Receipt."Transfer Order No.");
                ReceiptShipment.SetRange("Subc. Prod. Order No.", ProductionLine."Prod. Order No.");
                ReceiptShipment.SetRange("Subc. Prod. Order Line No.", ProductionLine."Line No.");
                ReceiptShipment.SetRange("Subc. Routing No.", Routing."Routing No.");
                ReceiptShipment.SetRange("Subc. Routing Reference No.", Routing."Routing Reference No.");
                ReceiptShipment.SetRange("Subc. Operation No.", Receipt."Subc. Operation No.");
                ReceiptShipment.SetRange("Transfer WIP Item", true);
                ReceiptShipment.SetRange("Transfer-from Code", SourceLocation);
                ReceiptShipment.SetRange("Item No.", Receipt."Item No.");
                ReceiptShipment.SetRange("Variant Code", Receipt."Variant Code");
                ReceiptShipment.SetRange("Derived Trans. Order Line No.", Receipt."Line No.");
                if ReceiptShipment.IsEmpty() then begin
                    ReceiptShipment.SetRange("Derived Trans. Order Line No.");
                    ReceiptShipment.SetRange("Trans. Order Line No.", Receipt."Line No.");
                    if ReceiptShipment.IsEmpty() then
                        Error(WIPSourceEvidenceErr, SourceOperation, ProductionLine."Prod. Order No.", SourceLocation, Receipt."Document No.");
                end;
            until Receipt.Next() = 0;
        FilterWIPSourceIdentity(Evidence, ProductionLine, Routing);
        Evidence.SetCurrentKey("Entry No.");
        Evidence.SetRange("Operation No.", SourceOperation);
        Evidence.SetRange("Location Code", SourceLocation);
        Evidence.SetRange("In Transit", false);
        Evidence.SetFilter("Quantity (Base)", '>0');
        if Evidence.FindFirst() then begin
            // Earlier receipts cannot spend stock that has not yet reached this source.
            FirstSourceEntryNo := Evidence."Entry No.";
            Evidence.SetFilter("Entry No.", '>%1', FirstSourceEntryNo);
            Evidence.SetFilter("Operation No.", '<>%1', SourceOperation);
            Evidence.SetRange("Location Code");
            Evidence.SetRange("Document Type", Evidence."Document Type"::"Transfer Order");
            if Evidence.FindSet() then
                repeat
                    if not Receipt.Get(Evidence."Document No.", Evidence."Document Line No.") then
                        if not DirectLine.Get(Evidence."Document No.", Evidence."Document Line No.") then
                            if not CanVerifyWIPReceiptEvidence(ProductionLine, Routing, Evidence, FirstSourceEntryNo, VerifiedShipmentKeys) then
                                Error(WIPSourceEvidenceErr, SourceOperation, ProductionLine."Prod. Order No.", SourceLocation, Evidence."Document No.");
                until Evidence.Next() = 0;
        end;
        Shipment.SetRange("Transfer-from Code", SourceLocation);
        if Shipment.FindSet() then
            repeat
                QuantityBase := WIPQuantityBase(ProductionLine, Shipment."Unit of Measure Code", Shipment.Quantity);
                if QuantityBase <> 0 then begin
                    if not ResolveWIPPostedSource(Debit, Line, ProductionLine, Routing, SourceLocation,
                         Shipment."Document No.", Shipment."Line No.", Shipment."Transfer Order No.",
                         Shipment."Trans. Order Line No.", Shipment."Derived Trans. Order Line No.",
                         Shipment."Subc. Operation No.", Shipment."Subc. Return Order", QuantityBase, '', PreviousOperation, Debited)
                    then
                        Error(WIPSourceEvidenceErr, SourceOperation, ProductionLine."Prod. Order No.", SourceLocation, Shipment."Document No.");
                    if (PreviousOperation = SourceOperation) and not Debited then
                        MissingDebit += QuantityBase;
                end;
            until Shipment.Next() = 0;
        DirectLine.Reset();
        DirectLine.ReadIsolation := IsolationLevel::ReadCommitted;
        DirectLine.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        DirectLine.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        DirectLine.SetRange("Routing No.", Routing."Routing No.");
        DirectLine.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        DirectLine.SetRange("Item No.", ProductionLine."Item No.");
        DirectLine.SetRange("Variant Code", ProductionLine."Variant Code");
        DirectLine.SetRange("Transfer WIP Item", true);
        DirectLine.SetRange("Transfer-from Code", SourceLocation);
        if DirectLine.FindSet() then
            repeat
                QuantityBase := WIPQuantityBase(ProductionLine, DirectLine."Unit of Measure Code", DirectLine.Quantity);
                if QuantityBase <> 0 then begin
                    LoadWIPDirectHeader(TempDirectHeader, DirectLine."Document No.", ProductionLine, SourceOperation, SourceLocation);
                    if not ResolveWIPPostedSource(Debit, Line, ProductionLine, Routing, SourceLocation,
                         DirectLine."Document No.", DirectLine."Line No.", TempDirectHeader."Transfer Order No.",
                         DirectLine."Line No.", 0, DirectLine."Operation No.", TempDirectHeader."Return Order",
                         QuantityBase, '', PreviousOperation, Debited)
                    then
                        Error(WIPSourceEvidenceErr, SourceOperation, ProductionLine."Prod. Order No.", SourceLocation, DirectLine."Document No.");
                    if (PreviousOperation = SourceOperation) and not Debited then
                        MissingDebit += QuantityBase;
                end;
            until DirectLine.Next() = 0;
        exit(MissingDebit);
    end;

    local procedure CanVerifyWIPReceiptEvidence(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; Evidence: Record "Subcontractor WIP Ledger Entry"; FirstSourceEntryNo: Integer; var VerifiedShipmentKeys: Dictionary of [Text, Boolean]): Boolean
    var
        ReceiptTransit, ShipmentTransit : Record "Subcontractor WIP Ledger Entry";
        Shipment: Record "Transfer Shipment Line";
        ShipmentKey: Text;
    begin
        FilterWIPSourceIdentity(ReceiptTransit, ProductionLine, Routing);
        ReceiptTransit.SetRange("Operation No.", Evidence."Operation No.");
        ReceiptTransit.SetRange("Document Type", Evidence."Document Type");
        ReceiptTransit.SetRange("Document No.", Evidence."Document No.");
        ReceiptTransit.SetRange("Document Line No.", Evidence."Document Line No.");
        ReceiptTransit.SetRange("In Transit", true);
        ReceiptTransit.SetFilter("Quantity (Base)", '<0');
        if not ReceiptTransit.FindFirst() then
            exit(false);
        if (ReceiptTransit.Count() <> 1) or
           (ReceiptTransit."Quantity (Base)" <> -Evidence."Quantity (Base)") or
           (ReceiptTransit."Entry No." >= Evidence."Entry No.")
        then
            exit(false);

        // Check every possible shipment in this receipt's transit scope, not just an intact sibling.
        ShipmentTransit.CopyFilters(ReceiptTransit);
        ShipmentTransit.SetCurrentKey("Entry No.");
        ShipmentTransit.SetRange("Document No.");
        ShipmentTransit.SetRange("Document Line No.");
        ShipmentTransit.SetRange("Location Code", ReceiptTransit."Location Code");
        ShipmentTransit.SetFilter("Quantity (Base)", '>0');
        ShipmentTransit.SetFilter("Entry No.", '>%1&<%2', FirstSourceEntryNo, ReceiptTransit."Entry No.");
        ShipmentTransit.ReadIsolation := IsolationLevel::UpdLock;
        Shipment.ReadIsolation := IsolationLevel::ReadCommitted;
        if ShipmentTransit.FindSet() then
            repeat
                Shipment."Document No." := ShipmentTransit."Document No.";
                Shipment."Line No." := ShipmentTransit."Document Line No.";
                ShipmentKey := Format(Shipment.RecordId);
                if not VerifiedShipmentKeys.ContainsKey(ShipmentKey) then begin
                    if not Shipment.Get(ShipmentTransit."Document No.", ShipmentTransit."Document Line No.") then
                        exit(false);
                    VerifiedShipmentKeys.Add(ShipmentKey, true);
                end;
            until ShipmentTransit.Next() = 0;
        exit(true);
    end;

    local procedure LoadWIPDirectHeader(var TempDirectHeader: Record "Direct Trans. Header" temporary; DocumentNo: Code[20]; ProductionLine: Record "Prod. Order Line"; OperationNo: Code[10]; LocationCode: Code[10])
    var
        DirectHeader: Record "Direct Trans. Header";
    begin
        if TempDirectHeader.Get(DocumentNo) then
            exit;
        // Historical direct lines do not carry the transfer's return direction.
        DirectHeader.ReadIsolation := IsolationLevel::ReadCommitted;
        DirectHeader.SetLoadFields("Transfer Order No.", "Return Order");
        if not DirectHeader.Get(DocumentNo) then
            Error(WIPSourceEvidenceErr, OperationNo, ProductionLine."Prod. Order No.", LocationCode, DocumentNo);
        TempDirectHeader := DirectHeader;
        TempDirectHeader.Insert();
    end;

    local procedure ResolveWIPPostedSource(var Debit: Record "Subcontractor WIP Ledger Entry"; var Line: Record "Transfer Line"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; SourceLocation: Code[10]; DocumentNo: Code[20]; DocumentLineNo: Integer; TransferOrderNo: Code[20]; OriginalLineNo: Integer; DerivedLineNo: Integer; CurrentOperation: Code[10]; IsReturn: Boolean; QuantityBase: Decimal; CompanyOperation: Code[10]; var PreviousOperation: Code[10]; var Debited: Boolean): Boolean
    begin
        Clear(PreviousOperation);
        Debited := false;
        Debit.SetRange("Operation No.");
        Debit.SetRange("Document Type", Debit."Document Type"::"Transfer Order");
        Debit.SetRange("Document No.", DocumentNo);
        Debit.SetRange("Document Line No.", DocumentLineNo);
        Debit.SetRange("Location Code", SourceLocation);
        Debit.SetRange("In Transit", false);
        Debit.SetFilter("Quantity (Base)", '<0');
        if Debit.FindFirst() then begin
            if (Debit.Count() <> 1) or (Debit."Quantity (Base)" <> -QuantityBase) then
                exit(false);
            // Older direct conversions could lose the predecessor and debit the receiving operation instead.
            if not IsReturn and (Debit."Operation No." = CurrentOperation) and (SourceLocation <> ProductionLine."Location Code") then
                exit(false);
            PreviousOperation := Debit."Operation No.";
            Debited := true;
            exit(true);
        end;
        if IsReturn then begin
            PreviousOperation := CurrentOperation;
            exit(true);
        end;
        if TryGetWIPTransferSource(Line, ProductionLine, Routing, SourceLocation, TransferOrderNo, OriginalLineNo, DerivedLineNo, CurrentOperation, PreviousOperation) then
            exit(true);
        // A company shipment has no WIP debit. Use the operation captured on receipt, never today's vendor setup.
        if (SourceLocation = ProductionLine."Location Code") and (CompanyOperation <> '') then begin
            PreviousOperation := CompanyOperation;
            exit(true);
        end;
        exit(false);
    end;

    local procedure TryGetWIPTransferSource(var Line: Record "Transfer Line"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; SourceLocation: Code[10]; TransferOrderNo: Code[20]; OriginalLineNo: Integer; DerivedLineNo: Integer; CurrentOperation: Code[10]; var PreviousOperation: Code[10]): Boolean
    begin
        if Line.Get(TransferOrderNo, OriginalLineNo) then
            if MatchesWIPPostedIdentity(Line, ProductionLine, Routing, CurrentOperation) and
               (Line."Transfer-from Code" = SourceLocation)
            then begin
                PreviousOperation := Line."Prev. Operation No.";
                exit(true);
            end;
        if DerivedLineNo <> 0 then
            if Line.Get(TransferOrderNo, DerivedLineNo) then
                if MatchesWIPPostedIdentity(Line, ProductionLine, Routing, CurrentOperation) and
                   (Line."Derived From Line No." = OriginalLineNo) and
                   (Line."Transfer-from Code" = SourceLocation)
                then begin
                    PreviousOperation := Line."Prev. Operation No.";
                    exit(true);
                end;
        exit(false);
    end;

    local procedure MatchesWIPPostedIdentity(Line: Record "Transfer Line"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; CurrentOperation: Code[10]): Boolean
    begin
        exit(Line."Transfer WIP Item" and not Line."Subc. Return Order" and
             (Line."Subc. Prod. Order No." = ProductionLine."Prod. Order No.") and
             (Line."Subc. Prod. Order Line No." = ProductionLine."Line No.") and
             (Line."Subc. Routing No." = Routing."Routing No.") and
             (Line."Subc. Routing Reference No." = Routing."Routing Reference No.") and
             (Line."Subc. Operation No." = CurrentOperation) and
             (Line."Item No." = ProductionLine."Item No.") and (Line."Variant Code" = ProductionLine."Variant Code"));
    end;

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

    internal procedure ValidateOutboundTransferLocation(var ProdOrderComponent: Record "Prod. Order Component"; var TransferLine: Record "Transfer Line")
    var
        OriginalFlushingMethod: Enum "Flushing Method";
    begin
        if not CanApplyDestinationFlushingMethod(ProdOrderComponent, TransferLine."Transfer-to Code") then begin
            ValidateProdOrderCompLocationPreservingFlushingMethod(ProdOrderComponent, TransferLine."Transfer-to Code");
            exit;
        end;

        OriginalFlushingMethod := ProdOrderComponent."Flushing Method";
        ProdOrderComponent.Validate("Location Code", TransferLine."Transfer-to Code");
        if ProdOrderComponent."Flushing Method" <> OriginalFlushingMethod then begin
            TransferLine."Subc. Original Flushing Method" := OriginalFlushingMethod;
            TransferLine."Subc. Applied Flushing Method" := ProdOrderComponent."Flushing Method";
        end;
    end;

    internal procedure RestoreOutboundFlushingMethod(var ProdOrderComponent: Record "Prod. Order Component"; TransferLine: Record "Transfer Line")
    begin
        // Equal values mean no automatic change was recorded, including on pre-upgrade lines.
        if TransferLine."Subc. Original Flushing Method" = TransferLine."Subc. Applied Flushing Method" then
            exit;
        if (ProdOrderComponent."Location Code" <> TransferLine."Transfer-to Code") or
           (ProdOrderComponent."Flushing Method" <> TransferLine."Subc. Applied Flushing Method")
        then
            exit;
        if not HasConsumptionHistory(ProdOrderComponent) then
            ProdOrderComponent.Validate("Flushing Method", TransferLine."Subc. Original Flushing Method");
    end;

    local procedure CanApplyDestinationFlushingMethod(ProdOrderComponent: Record "Prod. Order Component"; NewLocationCode: Code[10]): Boolean
    var
        SourceSKU: Record "Stockkeeping Unit";
        PlanningGetParameters: Codeunit "Planning-Get Parameters";
    begin
        if ProdOrderComponent."Location Code" = NewLocationCode then
            exit(false);

        PlanningGetParameters.AtSKU(SourceSKU, ProdOrderComponent."Item No.", ProdOrderComponent."Variant Code", ProdOrderComponent."Location Code");
        if ProdOrderComponent."Flushing Method" <> SourceSKU."Flushing Method" then
            exit(false);

        exit(not HasConsumptionHistory(ProdOrderComponent));
    end;

    local procedure HasConsumptionHistory(ProdOrderComponent: Record "Prod. Order Component"): Boolean
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        // Match the component's flushing validation: even reversed consumption counts as history.
        ItemLedgerEntry.SetRange("Order Type", ItemLedgerEntry."Order Type"::Production);
        ItemLedgerEntry.SetRange("Order No.", ProdOrderComponent."Prod. Order No.");
        ItemLedgerEntry.SetRange("Order Line No.", ProdOrderComponent."Prod. Order Line No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Consumption);
        ItemLedgerEntry.SetRange("Prod. Order Comp. Line No.", ProdOrderComponent."Line No.");
        if ProdOrderComponent."Line No." = 0 then
            ItemLedgerEntry.SetRange("Item No.", ProdOrderComponent."Item No.");
        exit(not ItemLedgerEntry.IsEmpty());
    end;

    internal procedure ValidateProdOrderCompLocationPreservingFlushingMethod(var ProdOrderComponent: Record "Prod. Order Component"; NewLocationCode: Code[10])
    var
        SubcCompFlushPreservation: Codeunit "Subc. Comp. Flush Preservation";
        PreservedFlushingMethod: Enum "Flushing Method";
        PreservedLocationCode: Code[10];
        PreservedBinCode: Code[20];
    begin
        PreservedFlushingMethod := ProdOrderComponent."Flushing Method";
        PreservedLocationCode := ProdOrderComponent."Location Code";
        PreservedBinCode := ProdOrderComponent."Bin Code";

        // Only eligible outbound moves adopt defaults. On other moves even transiently validating
        // a Backward default can fail after consumption, before the stored method can be restored.
        if not ProdOrderComponent.IsTemporary() then begin
            SubcCompFlushPreservation.SetTarget(ProdOrderComponent.RecordId(), NewLocationCode);
            BindSubscription(SubcCompFlushPreservation);
        end;
        ProdOrderComponent.Validate("Location Code", NewLocationCode);
        if not ProdOrderComponent.IsTemporary() then
            UnbindSubscription(SubcCompFlushPreservation);

        if ProdOrderComponent."Flushing Method" <> PreservedFlushingMethod then
            ProdOrderComponent."Flushing Method" := PreservedFlushingMethod;

        if ProdOrderComponent."Location Code" <> PreservedLocationCode then
            ProdOrderComponent.GetDefaultBin()
        else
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

    internal procedure GetOperationSubcontractor(ProdOrderRoutingLine: Record "Prod. Order Routing Line"; var Vendor: Record Vendor): Boolean
    var
        WorkCenter: Record "Work Center";
    begin
        if (ProdOrderRoutingLine.Type <> ProdOrderRoutingLine.Type::"Work Center") or (ProdOrderRoutingLine."No." = '') then
            exit(false);
        WorkCenter.SetLoadFields("Subcontractor No.");
        WorkCenter.Get(ProdOrderRoutingLine."No.");
        if WorkCenter."Subcontractor No." = '' then
            exit(false);
        if ProdOrderRoutingLine."Subc. Subcontractor No." = '' then
            exit(GetSubcontractor(ProdOrderRoutingLine."No.", Vendor));
        Vendor.Get(ProdOrderRoutingLine."Subc. Subcontractor No.");
        Vendor.TestField("Subc. Location Code");
        exit(true);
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
        if ProdOrderComponent.IsTemporary() or (ProdOrderComponent."Routing Link Code" = '') then
            exit;

        ProdOrderLine.SetLoadFields("Routing Reference No.", "Routing No.");
        ProdOrderLine.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.");

        ProdOrderRoutingLine.SetRange(Status, ProdOrderComponent.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProdOrderComponent."Prod. Order No.");
        ProdOrderRoutingLine.SetRange("Routing No.", ProdOrderLine."Routing No.");
        ProdOrderRoutingLine.SetRange("Routing Reference No.", ProdOrderLine."Routing Reference No.");
        ProdOrderRoutingLine.SetRange("Routing Link Code", ProdOrderComponent."Routing Link Code");
        ProdOrderRoutingLine.SetLoadFields("Prod. Order No.", Type, "No.", "Subc. Subcontractor No.");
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
                if not GetOperationSubcontractor(ProdOrderRoutingLine, Vendor) then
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

        // A generated component can use the purchase link even when the item's routing does not.
        if ProdOrderComponent.Status <> "Production Order Status"::Released then
            exit(false);
        GetManufacturingSetup();
        if ProdOrderComponent."Routing Link Code" <> ManufacturingSetup."Subc. Rtng. Link Purch Prov" then
            exit(false);
        ProdOrderRoutingLine.SetRange("Routing Link Code");
        ProdOrderRoutingLine.SetFilter("Subc. Subcontractor No.", '<>%1', '');
        ProdOrderRoutingLine.AddLoadFields("Vendor No. Subc. Price");
        if not ProdOrderRoutingLine.FindSet() then
            exit(false);
        repeat
            if IsPurchaseWizardOperation(ProdOrderRoutingLine) then
                exit(true);
        until ProdOrderRoutingLine.Next() = 0;
        exit(false);
    end;

    internal procedure SetPurchaseChangeQuantity(var RequisitionLine: Record "Requisition Line"; PurchaseLine: Record "Purchase Line")
    var
        Currency: Record Currency;
        SubcPriceManagement: Codeunit "Subc. Price Management";
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
        AdditionalQuantityBase: Decimal;
        ProductionUnitFactor: Decimal;
        PurchaseQuantity: Decimal;
        PurchaseUnitFactor: Decimal;
        RoundingPrecision: Decimal;
        PurchaseIncrementErr: Label 'The production demand for item %1 cannot be ordered in increments of %2 %3. Adjust the demand before updating purchase order %4.', Comment = '%1 = item number, %2 = quantity rounding precision, %3 = purchase unit, %4 = purchase order number';
    begin
        if RequisitionLine."Unit of Measure Code" <> PurchaseLine."Unit of Measure Code" then begin
            ProductionUnitFactor := RequisitionLine.GetQuantityForUOM();
            AdditionalQuantityBase := RequisitionLine.Quantity * ProductionUnitFactor;
            PurchaseUnitFactor := PurchaseLine.GetQuantityPerUOM();
            RoundingPrecision := PurchaseLine."Qty. Rounding Precision";
            if RoundingPrecision = 0 then
                RoundingPrecision := UnitOfMeasureManagement.QtyRndPrecision();

            // Carry-out changes only Quantity. Reject even a small shortage that would round away in the purchase unit.
            PurchaseQuantity := Round(PurchaseLine."Outstanding Quantity" + AdditionalQuantityBase / PurchaseUnitFactor, RoundingPrecision);
            if (PurchaseQuantity - PurchaseLine."Outstanding Quantity") * PurchaseUnitFactor <> AdditionalQuantityBase then
                Error(PurchaseIncrementErr, PurchaseLine."No.", RoundingPrecision, PurchaseLine."Unit of Measure Code", PurchaseLine."Document No.");

            // Express the fallback cost per purchase unit before validation looks for a matching price.
            SubcPriceManagement.ConvertPriceToUOM(
                PurchaseLine."Unit of Measure Code", PurchaseUnitFactor, RequisitionLine."Unit of Measure Code",
                ProductionUnitFactor, RequisitionLine."Direct Unit Cost", RequisitionLine."Direct Unit Cost");
            Currency.Initialize(RequisitionLine."Currency Code");
            RequisitionLine."Direct Unit Cost" := Round(RequisitionLine."Direct Unit Cost", Currency."Unit-Amount Rounding Precision");
            RequisitionLine.Quantity := PurchaseQuantity;
            RequisitionLine."Qty. Rounding Precision" := PurchaseLine."Qty. Rounding Precision";
            RequisitionLine.Validate("Unit of Measure Code", PurchaseLine."Unit of Measure Code");
        end else
            RequisitionLine.Validate(Quantity, RequisitionLine.Quantity + PurchaseLine."Outstanding Quantity");
        RequisitionLine."Quantity (Base)" := 0;
    end;

    internal procedure IsPurchaseWizardOperation(ProdOrderRoutingLine: Record "Prod. Order Routing Line"): Boolean
    var
        ProductionOrder: Record "Production Order";
    begin
        if (ProdOrderRoutingLine."Subc. Subcontractor No." = '') or
           (ProdOrderRoutingLine."Vendor No. Subc. Price" <> ProdOrderRoutingLine."Subc. Subcontractor No.")
        then
            exit(false);
        ProductionOrder.SetLoadFields("Created from Purch. Order");
        if ProductionOrder.Get(ProdOrderRoutingLine.Status, ProdOrderRoutingLine."Prod. Order No.") then
            exit(ProductionOrder."Created from Purch. Order");
        exit(false);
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
                Subcontracting := GetOperationSubcontractor(ProdOrderRoutingLine, Vendor);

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

    [IntegrationEvent(false, false)]
    local procedure OnBeforeGetSubcontractor(WorkCenterNo: Code[20]; var Vendor: Record Vendor; var HasSubcontractor: Boolean; var IsHandled: Boolean)
    begin
    end;
}
