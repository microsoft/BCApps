#if not CLEAN28
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Setup;

using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using System.Apps;
using System.Environment.Configuration;

codeunit 99008501 "Legacy Subc. Feature Handler"
{
    ObsoleteReason = 'Legacy Subcontracting will be discontinued, environments should move to the Subcontracting App.';
    ObsoleteState = Pending;
    ObsoleteTag = '28.0';

    var
        ITMigrationAppIdTok: Label '6d51d1f2-2b87-4e3a-bf5e-c27682fa0320', Locked = true;
        SubcontractingAppIdTok: Label '1f32a50d-0057-4b95-b5df-cc04d7e89470', Locked = true;
        SubcontractingAppInstalledErr: Label 'Cannot activate legacy subcontracting while the Subcontracting app is installed. Use the Subcontracting app features instead.';
        OpenSubcontractingTransfersExistErr: Label 'There are still open transfer orders with WIP Items. All subcontracting transfer orders must be completed before disabling Legacy Subcontracting.';
        OpenWIPPurchaseOrdersExistErr: Label 'There are still open purchase orders with WIP Items. All purchase orders with WIP Items must be completed before disabling Legacy Subcontracting.';
        InstallSubcontractingAppQst: Label 'The Subcontracting app is required to disable Legacy Subcontracting. Do you want to install it now?';
        InstallITMigrationAppQst: Label 'The IT Subcontracting Migration app is needed to migrate your data. Do you want to install it now?';
        SubcontractingAppRequiredErr: Label 'Install the Subcontracting app before disabling Legacy Subcontracting, then retry outside this transaction.';
        ITMigrationAppRequiredErr: Label 'Install the IT Subcontracting Migration app before disabling Legacy Subcontracting, then retry outside this transaction.';
        LegacyStateChangedErr: Label 'Legacy Subcontracting setup or data changed during the disable operation. Retry the operation.';
        LegacyWIPJournalErr: Label 'Resolve legacy WIP item journal %1/%2/%3 before disabling Legacy Subcontracting. The old WIP posting work cannot be converted to native balances.', Comment = '%1 = template, %2 = batch, %3 = line';

    /// <summary>
    /// Returns whether Legacy Subcontracting is enabled in Manufacturing Setup.
    /// </summary>
    internal procedure IsLegacySubcontractingEnabled(): Boolean
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        if not ManufacturingSetup.Get() then
            exit(false);
        exit(ManufacturingSetup."Legacy Subcontracting");
    end;

    /// <summary>
    /// Checks whether Legacy Subcontracting can be disabled and raises an error if the preconditions are not met.
    /// When a required app is missing, it offers to install it inline.
    /// </summary>
    procedure CheckCanDisableLegacySubcontracting()
    begin
        CanDisableLegacySubcontracting();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    procedure AssertCanDisableLegacySubcontracting()
    begin
        AssertNoOpenLegacyWork();
        if not IsSubcontractingAppInstalled() then
            Error(SubcontractingAppRequiredErr);
        if DatabaseHasLegacySubcontractingData() then
            if not IsITMigrationAppInstalled() then
                Error(ITMigrationAppRequiredErr);
        OnAfterAssertCanDisableLegacySubcontracting();
    end;

    /// <summary>
    /// Checks whether Legacy Subcontracting can be disabled and raises an error if the preconditions are not met.
    /// When a required app is missing, it offers to install it inline and returns false so the caller does not disable
    /// Legacy Subcontracting - after the install completes and the session reloads, the user runs the disable action again
    /// (installing one app per run until both are present and migration proceeds).
    /// Returns true only when all prerequisites are met and disabling Legacy Subcontracting can proceed.
    /// </summary>
    internal procedure CanDisableLegacySubcontracting(): Boolean
    begin
        AssertNoOpenLegacyWork();

        if not IsSubcontractingAppInstalled() then begin
            OfferToInstallApp(SubcontractingAppIdTok, InstallSubcontractingAppQst);
            exit(false);
        end;

        if DatabaseHasLegacySubcontractingData() then
            if not IsITMigrationAppInstalled() then begin
                OfferToInstallApp(ITMigrationAppIdTok, InstallITMigrationAppQst);
                exit(false);
            end;

        OnAfterCanDisableLegacySubcontracting();
        exit(true);
    end;

    local procedure AssertNoOpenLegacyWork()
    begin
        AssertNoLegacyWIPJournals();
        if OpenWIPTransfersExist() then
            Error(OpenSubcontractingTransfersExistErr);
        if OpenWIPPurchaseLinesExist() then
            Error(OpenWIPPurchaseOrdersExistErr);
    end;

    /// <summary>
    /// Offers to install a required app inline. If the user accepts, the app is installed and the session is scheduled to reload.
    /// </summary>
    local procedure OfferToInstallApp(AppId: Text; InstallQst: Text)
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        if Confirm(InstallQst, true) then
            ExtensionManagement.InstallMarketplaceExtension(AppId);
    end;

    /// <summary>
    /// Checks whether Legacy Subcontracting can be enabled and raises an error if the preconditions are not met.
    /// </summary>
    procedure CheckCanEnableLegacySubcontracting()
    begin
        if IsSubcontractingAppInstalled() then
            Error(SubcontractingAppInstalledErr);
    end;

    /// <summary>
    /// Returns whether legacy mapping or historical WIP assessment is required.
    /// </summary>
    internal procedure DatabaseHasLegacySubcontractingData(): Boolean
    var
        PlanningRoutingLine: Record "Planning Routing Line";
        ProdOrderComponent: Record "Prod. Order Component";
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        WorkCenter: Record "Work Center";
    begin
        if TransientLegacyDataExists() then
            exit(true);
        if ReceiptAssessmentCandidatesExist() then
            exit(true);
        if LegacyItemLedgerReferencesExist() then
            exit(true);
        if Task2HistoryExists() then
            exit(true);
        if SubcontractingPurchaseOrdersExist() then
            exit(true);

        if SubcontractingTransferOrdersExist() then
            exit(true);

        if LegacyCapacityHistoryExists() then
            exit(true);

        if OpenWIPTransfersExist() then
            exit(true);

        if OpenWIPPurchaseLinesExist() then
            exit(true);

        if SubcontractingPricesExist() then
            exit(true);

        if WIPItemProdOrderRoutingLinesExist() then
            exit(true);

        if WIPItemRoutingLinesExist() then
            exit(true);

        // Legacy source evidence, not ordinary routing links or populated new destinations, establishes ownership.
        ProdOrderComponent.SetFilter("Original Location", '<>%1', '');
        if not ProdOrderComponent.IsEmpty() then
            exit(true);
        PlanningRoutingLine.SetRange("WIP Item", true);
        if not PlanningRoutingLine.IsEmpty() then
            exit(true);
        Vendor.SetFilter("Subcontracting Location Code", '<>%1', '');
        if not Vendor.IsEmpty() then
            exit(true);
        PurchaseHeader.SetFilter("Subcontracting Location Code", '<>%1', '');
        if not PurchaseHeader.IsEmpty() then
            exit(true);
        WorkCenter.SetFilter("Subcontractor No.", '<>%1', '');
        if not WorkCenter.IsEmpty() then
            exit(true);

        exit(false);
    end;

    local procedure AssertNoLegacyWIPJournals()
    var
        Journal: Record "Item Journal Line";
    begin
        if Journal.FindSet() then
            repeat
                if Journal."WIP Item" or (Journal."WIP Quantity" <> 0) then
                    Error(LegacyWIPJournalErr, Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
            until Journal.Next() = 0;
    end;

    local procedure TransientLegacyDataExists(): Boolean
    var
        Journal: Record "Item Journal Line";
        Requisition: Record "Requisition Line";
    begin
        if Journal.FindSet() then
            repeat
                if Journal."WIP Item" or (Journal."WIP Quantity" <> 0) or
                   (Journal."Subcontr. Purch. Order No." <> '') or (Journal."Subcontr. Purch. Order Line" <> 0) or
                   (Journal."Prod. Order No." <> '') or (Journal."Prod. Order Line No." <> 0)
                then
                    exit(true);
            until Journal.Next() = 0;
        if Requisition.FindSet() then
            repeat
                if Requisition."WIP Item" or (Requisition."Standard Task Code" <> '') or
                   ((Requisition."Base UM Qty/Pricelist UM Qty" <> 0) and (Requisition."Base UM Qty/Pricelist UM Qty" <> 1)) or
                   ((Requisition."Pricelist UM Qty/Base UM Qty" <> 0) and (Requisition."Pricelist UM Qty/Base UM Qty" <> 1)) or
                   (Requisition."UoM for Pricelist" <> '') or (Requisition."Pricelist Cost" <> 0)
                then
                    exit(true);
            until Requisition.Next() = 0;
        exit(false);
    end;

    internal procedure ReceiptAssessmentCandidatesExist(): Boolean
    var
        Receipt: Record "Purch. Rcpt. Line";
    begin
        Receipt.SetRange(Type, Receipt.Type::Item);
        if Receipt.FindSet() then
            repeat
                if (Receipt."Prod. Order No." <> '') or (Receipt."Prod. Order Line No." <> 0) or
                   (Receipt."Routing Reference No." <> 0) or (Receipt."Routing No." <> '') or
                   (Receipt."Operation No." <> '') or (Receipt."Work Center No." <> '')
                then
                    exit(true);
            until Receipt.Next() = 0;
        exit(false);
    end;

    internal procedure MigrateData()
    begin
        OnMigrationSubcontractingData();
    end;

    internal procedure SetLegacySubcontracting(var ManufacturingSetup: Record "Manufacturing Setup"; Enabled: Boolean)
    var
        HadMigrationData: Boolean;
    begin
        if ManufacturingSetup."Legacy Subcontracting" = Enabled then
            exit;

        if not Enabled then begin
            if not CanDisableLegacySubcontracting() then
                exit;
            HadMigrationData := DatabaseHasLegacySubcontractingData();
            if HadMigrationData then
                MigrateData();
        end else
            CheckCanEnableLegacySubcontracting();

        ManufacturingSetup.LockTable();
        ManufacturingSetup.Get();
        if not Enabled then begin
            if not ManufacturingSetup."Legacy Subcontracting" then
                Error(LegacyStateChangedErr);
            AssertCanDisableLegacySubcontracting();
            if not HadMigrationData then
                if DatabaseHasLegacySubcontractingData() then
                    Error(LegacyStateChangedErr);
        end;
        ManufacturingSetup."Legacy Subcontracting" := Enabled;
        ManufacturingSetup.Modify(true);

        RefreshApplicationAreaSetup();
        RestartSession();
    end;

    local procedure RefreshApplicationAreaSetup()
    var
        ExperienceTierSetup: Record "Experience Tier Setup";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
        ExperienceTier: Text;
    begin
        if ApplicationAreaMgmtFacade.GetExperienceTierCurrentCompany(ExperienceTier) then
            if ExperienceTier = ExperienceTierSetup.FieldCaption(Custom) then
                exit;

        ApplicationAreaMgmtFacade.RefreshExperienceTierCurrentCompany();
    end;

    local procedure IsSubcontractingAppInstalled() Result: Boolean
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        Result := ExtensionManagement.IsInstalledByAppId(SubcontractingAppIdTok);
        OnCheckIsSubcontractingAppInstalled(Result);
        exit(Result);
    end;

    local procedure IsITMigrationAppInstalled() Result: Boolean
    var
        ExtensionManagement: Codeunit "Extension Management";
    begin
        Result := ExtensionManagement.IsInstalledByAppId(ITMigrationAppIdTok);
        OnCheckIsITMigrationAppInstalled(Result);
        exit(Result);
    end;

    local procedure OpenWIPTransfersExist(): Boolean
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("WIP Item", true);
        TransferLine.SetFilter("WIP Outstanding Qty.", '<>%1', 0);
        exit(not TransferLine.IsEmpty());
    end;

    local procedure SubcontractingPurchaseOrdersExist(): Boolean
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetFilter("Prod. Order No.", '<>%1', '');
        PurchaseLine.SetFilter("Operation No.", '<>%1', '');
        if PurchaseLine.FindSet() then
            repeat
                if PurchaseLine."WIP Item" or (PurchaseLine."Pricelist Cost" <> 0) or
                   (PurchaseLine."UoM for Pricelist" <> '') or
                   ((PurchaseLine."Base UM Qty/Pricelist UM Qty" <> 0) and (PurchaseLine."Base UM Qty/Pricelist UM Qty" <> 1)) or
                   ((PurchaseLine."Pricelist UM Qty/Base UM Qty" <> 0) and (PurchaseLine."Pricelist UM Qty/Base UM Qty" <> 1))
                then
                    exit(true);
            until PurchaseLine.Next() = 0;
        // Witness-owned purchases are already covered by the original ledger/transfer predicates.
        exit(false);
    end;

    local procedure SubcontractingTransferOrdersExist(): Boolean
    var
        TransferLine: Record "Transfer Line";
    begin
        if TransferLine.FindSet() then
            repeat
                if (TransferLine."Subcontr. Purch. Order No." <> '') or (TransferLine."Subcontr. Purch. Order Line" <> 0) or
                   (TransferLine."Prod. Order No." <> '') or (TransferLine."Prod. Order Line No." <> 0) or
                   (TransferLine."Prod. Order Comp. Line No." <> 0) or (TransferLine."Routing No." <> '') or
                   (TransferLine."Routing Reference No." <> 0) or (TransferLine."Work Center No." <> '') or
                   (TransferLine."Operation No." <> '') or TransferLine."Return Order" or TransferLine."WIP Item"
                then
                    exit(true);
            until TransferLine.Next() = 0;
        exit(false);
    end;

    local procedure Task2HistoryExists(): Boolean
    var
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        Archive: Record "Purchase Line Archive";
        ArchiveHeader: Record "Purchase Header Archive";
    begin
        if Shipment.FindSet() then
            repeat
                if (Shipment."Subcontr. Purch. Order No." <> '') or (Shipment."Subcontr. Purch. Order Line" <> 0) or
                   (Shipment."Prod. Order No." <> '') or (Shipment."Prod. Order Line No." <> 0) or
                   (Shipment."Prod. Order Comp. Line No." <> 0) or (Shipment."Routing No." <> '') or
                   (Shipment."Routing Reference No." <> 0) or (Shipment."Work Center No." <> '') or
                   (Shipment."Operation No." <> '') or Shipment."Return Order" or Shipment."WIP Item"
                then
                    exit(true);
            until Shipment.Next() = 0;
        if Receipt.FindSet() then
            repeat
                if (Receipt."Subcontr. Purch. Order No." <> '') or (Receipt."Subcontr. Purch. Order Line" <> 0) or
                   (Receipt."Prod. Order No." <> '') or (Receipt."Prod. Order Line No." <> 0) or
                   (Receipt."Prod. Order Comp. Line No." <> 0) or Receipt."Return Order"
                then
                    exit(true);
            until Receipt.Next() = 0;
        Archive.SetRange("Document Type", Archive."Document Type"::Order);
        Archive.SetFilter("Prod. Order No.", '<>%1', '');
        Archive.SetFilter("Operation No.", '<>%1', '');
        if Archive.FindSet() then
            repeat
                if Archive."WIP Item" or (Archive."Pricelist Cost" <> 0) or
                   (Archive."UoM for Pricelist" <> '') or
                   ((Archive."Base UM Qty/Pricelist UM Qty" <> 0) and (Archive."Base UM Qty/Pricelist UM Qty" <> 1)) or
                   ((Archive."Pricelist UM Qty/Base UM Qty" <> 0) and (Archive."Pricelist UM Qty/Base UM Qty" <> 1))
                then
                    exit(true);
            until Archive.Next() = 0;
        ArchiveHeader.SetFilter("Subcontracting Location Code", '<>%1', '');
        exit(not ArchiveHeader.IsEmpty());
    end;

    local procedure OpenWIPPurchaseLinesExist(): Boolean
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("WIP Item", true);
        PurchaseLine.SetFilter("Outstanding Quantity", '<>%1', 0);
        exit(not PurchaseLine.IsEmpty());
    end;

#if not CLEAN28
    local procedure LegacyItemLedgerReferencesExist(): Boolean
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        if ItemLedgerEntry.FindSet() then
            repeat
                if (ItemLedgerEntry."Subcontr. Purch. Order No." <> '') or
                   (ItemLedgerEntry."Subcontr. Purch. Order Line" <> 0) or
                   (ItemLedgerEntry."Prod. Order No." <> '') or
                   (ItemLedgerEntry."Prod. Order Line No." <> 0)
                then
                    exit(true);
            until ItemLedgerEntry.Next() = 0;
        exit(false);
    end;

    local procedure LegacyCapacityHistoryExists(): Boolean
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
    begin
        if CapacityLedgerEntry.FindSet() then
            repeat
                if (CapacityLedgerEntry."Subcontractor No." <> '') or
                   (CapacityLedgerEntry."Subcontr. Purch. Order No." <> '') or
                   (CapacityLedgerEntry."Subcontr. Purch. Order Line" <> 0) or
                   (CapacityLedgerEntry."WIP Item Qty." <> 0)
                then
                    exit(true);
            until CapacityLedgerEntry.Next() = 0;
        exit(false);
    end;

    local procedure SubcontractingPricesExist(): Boolean
    var
        SubcontractingPrice: Record "Subcontractor Prices";
    begin
        exit(not SubcontractingPrice.IsEmpty());
    end;
#endif

    local procedure WIPItemProdOrderRoutingLinesExist(): Boolean
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        ProdOrderRoutingLine.SetRange("WIP Item", true);
        exit(not ProdOrderRoutingLine.IsEmpty());
    end;

    local procedure WIPItemRoutingLinesExist(): Boolean
    var
        RoutingLine: Record "Routing Line";
    begin
        RoutingLine.SetRange("WIP Item", true);
        exit(not RoutingLine.IsEmpty());
    end;

    internal procedure RestartSession()
    var
        SessionSetting: SessionSettings;
    begin
        SessionSetting.Init();
        SessionSetting.RequestSessionUpdate(false);
    end;

    [InternalEvent(false)]
    local procedure OnCheckIsITMigrationAppInstalled(var Result: Boolean)
    begin
    end;

    [InternalEvent(false)]
    local procedure OnCheckIsSubcontractingAppInstalled(var Result: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterAssertCanDisableLegacySubcontracting()
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterCanDisableLegacySubcontracting()
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnMigrationSubcontractingData()
    begin
    end;
}
#endif
