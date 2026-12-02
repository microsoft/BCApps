// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Upgrade;

using Microsoft.Inventory.Counting.Document;
using Microsoft.Inventory.Counting.History;
using Microsoft.Inventory.Counting.Recording;
using Microsoft.Inventory.Document;
using Microsoft.Inventory.History;
using Microsoft.Inventory.Journal;
using Microsoft.Warehouse.Ledger;
using Microsoft.Warehouse.Structure;
using System.Environment;
using System.Upgrade;

/// <summary>
/// Populates the Zone Code fields added for direct item-journal posting to warehouse zones.
/// Open lines are populated from their bin. Posted lines are populated only when linked warehouse entries
/// establish a single zone. Allow Item Journal stays turned off for all existing zones.
/// </summary>
codeunit 104064 "Upg. Zone Item Journal"
{
    Subtype = Upgrade;
    Permissions = tabledata "Invt. Receipt Line" = rm,
                  tabledata "Invt. Shipment Line" = rm,
                  tabledata "Pstd. Phys. Invt. Order Line" = rm,
                  tabledata "Pstd. Phys. Invt. Record Line" = rm;

    trigger OnUpgradePerCompany()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            exit;
        if UpgradeTag.HasUpgradeTag(GetZoneItemJournalUpgradeTag()) then
            exit;

        UpdateOpenLines();
        UpdatePostedLines();

        UpgradeTag.SetUpgradeTag(GetZoneItemJournalUpgradeTag());
    end;

    local procedure UpdateOpenLines()
    var
        ItemJournalLine: Record "Item Journal Line";
        InvtDocumentLine: Record "Invt. Document Line";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ZoneCode: Code[10];
        NewZoneCode: Code[10];
    begin
        ItemJournalLine.SetLoadFields("Location Code", "Bin Code", "New Location Code", "New Bin Code", "Zone Code", "New Zone Code");
        ItemJournalLine.SetFilter("Bin Code", '<>%1', '');
        if ItemJournalLine.FindSet(true) then
            repeat
                ZoneCode := GetBinZoneCode(ItemJournalLine."Location Code", ItemJournalLine."Bin Code");
                if (ZoneCode <> '') and (ItemJournalLine."Zone Code" = '') then begin
                    ItemJournalLine."Zone Code" := ZoneCode;
                    ItemJournalLine.Modify(false);
                end;
            until ItemJournalLine.Next() = 0;

        ItemJournalLine.Reset();
        ItemJournalLine.SetLoadFields("New Location Code", "New Bin Code", "New Zone Code");
        ItemJournalLine.SetFilter("New Bin Code", '<>%1', '');
        if ItemJournalLine.FindSet(true) then
            repeat
                NewZoneCode := GetBinZoneCode(ItemJournalLine."New Location Code", ItemJournalLine."New Bin Code");
                if (NewZoneCode <> '') and (ItemJournalLine."New Zone Code" = '') then begin
                    ItemJournalLine."New Zone Code" := NewZoneCode;
                    ItemJournalLine.Modify(false);
                end;
            until ItemJournalLine.Next() = 0;

        InvtDocumentLine.SetLoadFields("Location Code", "Bin Code", "Zone Code");
        InvtDocumentLine.SetFilter("Bin Code", '<>%1', '');
        if InvtDocumentLine.FindSet(true) then
            repeat
                ZoneCode := GetBinZoneCode(InvtDocumentLine."Location Code", InvtDocumentLine."Bin Code");
                if (ZoneCode <> '') and (InvtDocumentLine."Zone Code" = '') then begin
                    InvtDocumentLine."Zone Code" := ZoneCode;
                    InvtDocumentLine.Modify(false);
                end;
            until InvtDocumentLine.Next() = 0;

        PhysInvtOrderLine.SetLoadFields("Location Code", "Bin Code", "Zone Code");
        PhysInvtOrderLine.SetFilter("Bin Code", '<>%1', '');
        if PhysInvtOrderLine.FindSet(true) then
            repeat
                ZoneCode := GetBinZoneCode(PhysInvtOrderLine."Location Code", PhysInvtOrderLine."Bin Code");
                if (ZoneCode <> '') and (PhysInvtOrderLine."Zone Code" = '') then begin
                    PhysInvtOrderLine."Zone Code" := ZoneCode;
                    PhysInvtOrderLine.Modify(false);
                end;
            until PhysInvtOrderLine.Next() = 0;

        PhysInvtRecordLine.SetLoadFields("Location Code", "Bin Code", "Zone Code");
        PhysInvtRecordLine.SetFilter("Bin Code", '<>%1', '');
        if PhysInvtRecordLine.FindSet(true) then
            repeat
                ZoneCode := GetBinZoneCode(PhysInvtRecordLine."Location Code", PhysInvtRecordLine."Bin Code");
                if (ZoneCode <> '') and (PhysInvtRecordLine."Zone Code" = '') then begin
                    PhysInvtRecordLine."Zone Code" := ZoneCode;
                    PhysInvtRecordLine.Modify(false);
                end;
            until PhysInvtRecordLine.Next() = 0;
    end;

    local procedure UpdatePostedLines()
    var
        InvtReceiptLine: Record "Invt. Receipt Line";
        InvtShipmentLine: Record "Invt. Shipment Line";
        PstdPhysInvtOrderLine: Record "Pstd. Phys. Invt. Order Line";
        PstdPhysInvtRecordLine: Record "Pstd. Phys. Invt. Record Line";
        ZoneCode: Code[10];
    begin
        InvtReceiptLine.SetLoadFields("Document No.", "Item No.", "Variant Code", "Location Code", "Bin Code", "Zone Code");
        InvtReceiptLine.SetFilter("Bin Code", '<>%1', '');
        if InvtReceiptLine.FindSet(true) then
            repeat
                if InvtReceiptLine."Zone Code" = '' then
                    if FindHistoricalZoneCode(
                        InvtReceiptLine."Document No.", InvtReceiptLine."Item No.", InvtReceiptLine."Variant Code",
                        InvtReceiptLine."Location Code", InvtReceiptLine."Bin Code", ZoneCode)
                    then begin
                        InvtReceiptLine."Zone Code" := ZoneCode;
                        InvtReceiptLine.Modify(false);
                    end;
            until InvtReceiptLine.Next() = 0;

        InvtShipmentLine.SetLoadFields("Document No.", "Item No.", "Variant Code", "Location Code", "Bin Code", "Zone Code");
        InvtShipmentLine.SetFilter("Bin Code", '<>%1', '');
        if InvtShipmentLine.FindSet(true) then
            repeat
                if InvtShipmentLine."Zone Code" = '' then
                    if FindHistoricalZoneCode(
                        InvtShipmentLine."Document No.", InvtShipmentLine."Item No.", InvtShipmentLine."Variant Code",
                        InvtShipmentLine."Location Code", InvtShipmentLine."Bin Code", ZoneCode)
                    then begin
                        InvtShipmentLine."Zone Code" := ZoneCode;
                        InvtShipmentLine.Modify(false);
                    end;
            until InvtShipmentLine.Next() = 0;

        PstdPhysInvtOrderLine.SetLoadFields("Document No.", "Item No.", "Variant Code", "Location Code", "Bin Code", "Zone Code");
        PstdPhysInvtOrderLine.SetFilter("Bin Code", '<>%1', '');
        if PstdPhysInvtOrderLine.FindSet(true) then
            repeat
                if PstdPhysInvtOrderLine."Zone Code" = '' then
                    if FindHistoricalZoneCode(
                        PstdPhysInvtOrderLine."Document No.", PstdPhysInvtOrderLine."Item No.", PstdPhysInvtOrderLine."Variant Code",
                        PstdPhysInvtOrderLine."Location Code", PstdPhysInvtOrderLine."Bin Code", ZoneCode)
                    then begin
                        PstdPhysInvtOrderLine."Zone Code" := ZoneCode;
                        PstdPhysInvtOrderLine.Modify(false);
                    end;
            until PstdPhysInvtOrderLine.Next() = 0;

        PstdPhysInvtRecordLine.SetLoadFields("Order No.", "Item No.", "Variant Code", "Location Code", "Bin Code", "Zone Code");
        PstdPhysInvtRecordLine.SetFilter("Bin Code", '<>%1', '');
        if PstdPhysInvtRecordLine.FindSet(true) then
            repeat
                if PstdPhysInvtRecordLine."Zone Code" = '' then
                    if FindHistoricalZoneCode(
                        PstdPhysInvtRecordLine."Order No.", PstdPhysInvtRecordLine."Item No.", PstdPhysInvtRecordLine."Variant Code",
                        PstdPhysInvtRecordLine."Location Code", PstdPhysInvtRecordLine."Bin Code", ZoneCode)
                    then begin
                        PstdPhysInvtRecordLine."Zone Code" := ZoneCode;
                        PstdPhysInvtRecordLine.Modify(false);
                    end;
            until PstdPhysInvtRecordLine.Next() = 0;
    end;

    local procedure GetBinZoneCode(LocationCode: Code[10]; BinCode: Code[20]): Code[10]
    var
        Bin: Record Bin;
    begin
        if (LocationCode = '') or (BinCode = '') then
            exit('');
        Bin.SetLoadFields("Zone Code");
        if Bin.Get(LocationCode, BinCode) then
            exit(Bin."Zone Code");
        exit('');
    end;

    local procedure FindHistoricalZoneCode(PostedDocumentNo: Code[20]; ItemNo: Code[20]; VariantCode: Code[10]; LocationCode: Code[10]; BinCode: Code[20]; var ZoneCode: Code[10]): Boolean
    var
        WarehouseEntry: Record "Warehouse Entry";
    begin
        // The bin's current zone isn't evidence of its zone at posting; use only the warehouse entries registered by the posting.
        ZoneCode := '';
        if PostedDocumentNo = '' then
            exit(false);
        WarehouseEntry.SetLoadFields("Zone Code");
        WarehouseEntry.SetRange("Reference No.", PostedDocumentNo);
        WarehouseEntry.SetRange("Item No.", ItemNo);
        WarehouseEntry.SetRange("Variant Code", VariantCode);
        WarehouseEntry.SetRange("Location Code", LocationCode);
        WarehouseEntry.SetRange("Bin Code", BinCode);
        if not WarehouseEntry.FindFirst() then
            exit(false);
        if WarehouseEntry."Zone Code" = '' then
            exit(false);

        ZoneCode := WarehouseEntry."Zone Code";
        WarehouseEntry.SetFilter("Zone Code", '<>%1', ZoneCode);
        if not WarehouseEntry.IsEmpty() then begin
            ZoneCode := '';
            exit(false);
        end;
        exit(true);
    end;

    internal procedure GetZoneItemJournalUpgradeTag(): Code[250]
    begin
        exit('MS-348232-ZoneItemJournalZoneCodeFields-20261202');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetZoneItemJournalUpgradeTag());
    end;
}
