// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Inventory.Counting.Journal;

using Microsoft.Inventory.Counting.Document;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Tracking;
using Microsoft.Warehouse.Structure;

/// <summary>
/// Calculates the quantity in a bin at a directed put-away and pick location that is reserved by pending negative
/// physical inventory differences. Physical Inventory Journal lines count while they exist; Physical Inventory Orders
/// count only after they are finished.
/// </summary>
codeunit 5890 "Phys. Invt. Pending Shortage"
{

    var
        CachedLocation: Record Location;

    [InherentPermissions(PermissionObjectType::TableData, Database::"Item Journal Line", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Phys. Invt. Order Header", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Phys. Invt. Order Line", 'r')]
    [InherentPermissions(PermissionObjectType::TableData, Database::"Reservation Entry", 'r')]
    procedure CalcBinContentShortageQtyBase(var BinContent: Record "Bin Content"; AllUnitsOfMeasure: Boolean): Decimal
    begin
        if (BinContent."Location Code" = '') or (BinContent."Bin Code" = '') or (BinContent."Item No." = '') then
            exit(0);
        if not IsDirectedLocation(BinContent."Location Code") then
            exit(0);

        exit(
            CalcItemJournalShortageQtyBase(BinContent, AllUnitsOfMeasure) +
            CalcPhysInvtOrderShortageQtyBase(BinContent));
    end;

    procedure GetItemJournalLineShortageQtyBase(ItemJournalLine: Record "Item Journal Line"): Decimal
    begin
        if not IsPendingShortageItemJournalLine(ItemJournalLine) then
            exit(0);
        exit(ItemJournalLine."Quantity (Base)");
    end;

    procedure GetPhysInvtOrderLineShortageQtyBase(PhysInvtOrderLine: Record "Phys. Invt. Order Line"): Decimal
    begin
        // A tracked line can have a shortage for one tracking identity offset by a gain for another, so its net entry type
        // doesn't identify the shortage.
        if (PhysInvtOrderLine."Bin Code" = '') or (PhysInvtOrderLine."Neg. Qty. (Base)" <= 0) then
            exit(0);
        if not IsDirectedLocation(PhysInvtOrderLine."Location Code") then
            exit(0);
        exit(PhysInvtOrderLine."Neg. Qty. (Base)");
    end;

    /// <summary>
    /// Gets the part of the pending shortage of a finished physical inventory order line that applies to a bin content,
    /// respecting the serial, lot, and package number filters of the bin content.
    /// </summary>
    [InherentPermissions(PermissionObjectType::TableData, Database::"Reservation Entry", 'r')]
    procedure GetPhysInvtOrderLineShortageQtyBase(PhysInvtOrderLine: Record "Phys. Invt. Order Line"; var BinContent: Record "Bin Content"): Decimal
    begin
        if GetPhysInvtOrderLineShortageQtyBase(PhysInvtOrderLine) = 0 then
            exit(0);
        exit(CalcOrderLineShortageQtyBase(PhysInvtOrderLine, BinContent, BinContent.TrackingFiltersExist()));
    end;

    local procedure IsPendingShortageItemJournalLine(ItemJournalLine: Record "Item Journal Line"): Boolean
    begin
        if not ItemJournalLine."Phys. Inventory" then
            exit(false);
        if ItemJournalLine."Entry Type" <> ItemJournalLine."Entry Type"::"Negative Adjmt." then
            exit(false);
        if (ItemJournalLine."Bin Code" = '') or (ItemJournalLine."Quantity (Base)" <= 0) then
            exit(false);
        exit(IsDirectedLocation(ItemJournalLine."Location Code"));
    end;

    local procedure CalcItemJournalShortageQtyBase(var BinContent: Record "Bin Content"; AllUnitsOfMeasure: Boolean) Result: Decimal
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        ItemJournalLine.ReadIsolation(IsolationLevel::ReadUncommitted);
        ItemJournalLine.SetCurrentKey("Entry Type", "Item No.", "Variant Code", "Location Code", "Bin Code", "Posting Date");
        ItemJournalLine.SetRange("Entry Type", ItemJournalLine."Entry Type"::"Negative Adjmt.");
        ItemJournalLine.SetRange("Item No.", BinContent."Item No.");
        ItemJournalLine.SetRange("Variant Code", BinContent."Variant Code");
        ItemJournalLine.SetRange("Location Code", BinContent."Location Code");
        ItemJournalLine.SetRange("Bin Code", BinContent."Bin Code");
        ItemJournalLine.SetRange("Phys. Inventory", true);
        ItemJournalLine.SetFilter("Quantity (Base)", '>0');
        if not AllUnitsOfMeasure then
            ItemJournalLine.SetRange("Unit of Measure Code", BinContent."Unit of Measure Code");

        if not BinContent.TrackingFiltersExist() then begin
            ItemJournalLine.CalcSums("Quantity (Base)");
            exit(ItemJournalLine."Quantity (Base)");
        end;

        ItemJournalLine.SetLoadFields("Journal Template Name", "Journal Batch Name", "Line No.", "Entry Type");
        if ItemJournalLine.FindSet() then
            repeat
                ReservationEntry.Reset();
                ReservationEntry.ReadIsolation(IsolationLevel::ReadUncommitted);
                ReservationEntry.SetSourceFilter(
                    Database::"Item Journal Line", ItemJournalLine."Entry Type".AsInteger(),
                    ItemJournalLine."Journal Template Name", ItemJournalLine."Line No.", true);
                ReservationEntry.SetSourceFilter(ItemJournalLine."Journal Batch Name", 0);
                SetTrackingFilterFromBinContent(ReservationEntry, BinContent);
                ReservationEntry.CalcSums("Quantity (Base)");
                Result += Abs(ReservationEntry."Quantity (Base)");
            until ItemJournalLine.Next() = 0;
    end;

    local procedure CalcPhysInvtOrderShortageQtyBase(var BinContent: Record "Bin Content") Result: Decimal
    var
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        TrackingFiltersExist: Boolean;
    begin
        // Orders count in the base unit, so a shortage can't be attributed to one warehouse unit of measure and
        // reduces the availability of every unit in the bin. The net entry type isn't filtered because a tracked
        // line can have a shortage for one tracking identity offset by a gain for another.
        PhysInvtOrderLine.ReadIsolation(IsolationLevel::ReadUncommitted);
        PhysInvtOrderLine.SetCurrentKey("Item No.", "Location Code", "Bin Code", "Variant Code", "Entry Type");
        PhysInvtOrderLine.SetRange("Item No.", BinContent."Item No.");
        PhysInvtOrderLine.SetRange("Variant Code", BinContent."Variant Code");
        PhysInvtOrderLine.SetRange("Location Code", BinContent."Location Code");
        PhysInvtOrderLine.SetRange("Bin Code", BinContent."Bin Code");
        PhysInvtOrderLine.SetFilter("Neg. Qty. (Base)", '>0');
        PhysInvtOrderLine.SetLoadFields("Document No.", "Line No.", "Neg. Qty. (Base)", "Use Item Tracking");
        if not PhysInvtOrderLine.FindSet() then
            exit(0);

        TrackingFiltersExist := BinContent.TrackingFiltersExist();
        repeat
            if IsFinishedOrder(PhysInvtOrderLine."Document No.") then
                Result += CalcOrderLineShortageQtyBase(PhysInvtOrderLine, BinContent, TrackingFiltersExist);
        until PhysInvtOrderLine.Next() = 0;
    end;

    local procedure CalcOrderLineShortageQtyBase(PhysInvtOrderLine: Record "Phys. Invt. Order Line"; var BinContent: Record "Bin Content"; TrackingFiltersExist: Boolean): Decimal
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        if not (TrackingFiltersExist and PhysInvtOrderLine."Use Item Tracking") then
            exit(PhysInvtOrderLine."Neg. Qty. (Base)");

        ReservationEntry.ReadIsolation(IsolationLevel::ReadUncommitted);
        ReservationEntry.SetSourceFilter(
            Database::"Phys. Invt. Order Line", 0, PhysInvtOrderLine."Document No.", PhysInvtOrderLine."Line No.", true);
        ReservationEntry.SetRange(Positive, false);
        SetTrackingFilterFromBinContent(ReservationEntry, BinContent);
        ReservationEntry.CalcSums("Quantity (Base)");
        exit(Abs(ReservationEntry."Quantity (Base)"));
    end;

    local procedure IsFinishedOrder(DocumentNo: Code[20]): Boolean
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
    begin
        PhysInvtOrderHeader.ReadIsolation(IsolationLevel::ReadUncommitted);
        PhysInvtOrderHeader.SetLoadFields(Status);
        if not PhysInvtOrderHeader.Get(DocumentNo) then
            exit(false);
        exit(PhysInvtOrderHeader.Status = PhysInvtOrderHeader.Status::Finished);
    end;

    local procedure SetTrackingFilterFromBinContent(var ReservationEntry: Record "Reservation Entry"; var BinContent: Record "Bin Content")
    begin
        if BinContent.GetFilter("Serial No. Filter") <> '' then
            ReservationEntry.SetFilter("Serial No.", BinContent.GetFilter("Serial No. Filter"));
        if BinContent.GetFilter("Lot No. Filter") <> '' then
            ReservationEntry.SetFilter("Lot No.", BinContent.GetFilter("Lot No. Filter"));
        if BinContent.GetFilter("Package No. Filter") <> '' then
            ReservationEntry.SetFilter("Package No.", BinContent.GetFilter("Package No. Filter"));
    end;

    local procedure IsDirectedLocation(LocationCode: Code[10]): Boolean
    begin
        if LocationCode = '' then
            exit(false);
        if CachedLocation.Code <> LocationCode then begin
            CachedLocation.SetLoadFields("Directed Put-away and Pick");
            if not CachedLocation.Get(LocationCode) then begin
                Clear(CachedLocation);
                exit(false);
            end;
        end;
        exit(CachedLocation."Directed Put-away and Pick");
    end;
}
