#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration;

using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;

codeunit 149952 "IT Subc. WIP Capture"
{
    Access = Internal;
    Permissions = tabledata "Purch. Rcpt. Line" = r,
                  tabledata "Purchase Header" = r,
                  tabledata "Purchase Line" = r,
                  tabledata "Purchase Header Archive" = r,
                  tabledata "Purchase Line Archive" = r,
                  tabledata "Production Order" = r,
                  tabledata "Prod. Order Line" = r,
                  tabledata "Prod. Order Component" = r,
                  tabledata "Prod. Order Routing Line" = r,
                  tabledata "Work Center" = r,
                  tabledata "Capacity Ledger Entry" = r,
                  tabledata "Item Ledger Entry" = r,
                  tabledata "Transfer Line" = r,
                  tabledata "Transfer Shipment Line" = r,
                  tabledata "Transfer Receipt Line" = r,
                  tabledata "Item Journal Line" = r,
                  tabledata "Requisition Line" = r,
                  tabledata "Planning Routing Line" = r,
                  tabledata "Manufacturing Setup" = r,
                  tabledata "Subc. WIP Record Provenance" = r,
                  tabledata "Subc. WIP Operation State" = r,
                  tabledata "Subc. WIP Provenance Setup" = r;
    ObsoleteState = Pending;
    ObsoleteReason = 'The legacy subcontracting feature is being deprecated.';
    ObsoleteTag = '30.0';

    internal procedure CaptureOriginals()
    var
        Receipts: Record "Purch. Rcpt. Line";
        Headers: Record "Purchase Header";
        Lines: Record "Purchase Line";
        Archives: Record "Purchase Line Archive";
        ArchiveHeaders: Record "Purchase Header Archive";
        Production: Record "Production Order";
        ProductionLines: Record "Prod. Order Line";
        ProductionComponents: Record "Prod. Order Component";
        Routings: Record "Prod. Order Routing Line";
        Capacity: Record "Capacity Ledger Entry";
        TransferReceipts: Record "Transfer Receipt Line";
        Journals: Record "Item Journal Line";
        Planning: Record "Planning Routing Line";
        Requisition: Record "Requisition Line";
        Certificates: Record "Subc. WIP Record Provenance";
        Operations: Record "Subc. WIP Operation State";
        WorkCenters: Record "Work Center";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if Frozen then
            Error(LifecycleErr);
        LockSources();
        CaptureCompany := CompanyName();
        GenerationID := CreateGuid();
        if Setup.Get('') then begin
            if (Setup."Policy Version" <> 1) or not (Setup.State in [Setup.State::Capturing, Setup.State::Complete]) then
                Error(LifecycleErr);
            GenerationID := Setup."Generation ID";
            AlreadyComplete := Setup.State = Setup.State::Complete;
        end;
        if Receipts.FindSet() then
            repeat
                TempOriginalReceipts := Receipts;
                TempOriginalReceipts.Insert(false, true);
            until Receipts.Next() = 0;
        if Headers.FindSet() then
            repeat
                TempOriginalHeaders := Headers;
                TempOriginalHeaders.Insert(false, true);
            until Headers.Next() = 0;
        if Lines.FindSet() then
            repeat
                TempOriginalLines := Lines;
                TempOriginalLines.Insert(false, true);
            until Lines.Next() = 0;
        if Archives.FindSet() then
            repeat
                TempOriginalArchives := Archives;
                TempOriginalArchives.Insert(false, true);
            until Archives.Next() = 0;
        if ArchiveHeaders.FindSet() then
            repeat
                TempOriginalArchiveHeaders := ArchiveHeaders;
                TempOriginalArchiveHeaders.Insert(false, true);
            until ArchiveHeaders.Next() = 0;
        if Production.FindSet() then
            repeat
                TempOriginalProduction := Production;
                TempOriginalProduction.Insert(false, true);
            until Production.Next() = 0;
        if ProductionLines.FindSet() then
            repeat
                TempOriginalProductionLines := ProductionLines;
                TempOriginalProductionLines.Insert(false, true);
            until ProductionLines.Next() = 0;
        if ProductionComponents.FindSet() then
            repeat
                TempOriginalComponents := ProductionComponents;
                TempOriginalComponents.Insert(false, true);
            until ProductionComponents.Next() = 0;
        if WorkCenters.FindSet() then
            repeat
                TempOriginalWorkCenters := WorkCenters;
                TempOriginalWorkCenters.Insert(false, true);
            until WorkCenters.Next() = 0;
        Routings.SetAutoCalcFields("Posted Output Quantity", "Posted Scrap Quantity", "Posted Run Time", "Posted Setup Time");
        if Routings.FindSet() then
            repeat
                RoutingActivity.Add(Routings.SystemId,
                    (Routings."Posted Output Quantity" <> 0) or (Routings."Posted Scrap Quantity" <> 0) or
                    (Routings."Posted Run Time" <> 0) or (Routings."Posted Setup Time" <> 0));
                TempOriginalRoutings := Routings;
                TempOriginalRoutings.Insert(false, true);
            until Routings.Next() = 0;
        if Capacity.FindSet() then
            repeat
                TempOriginalCapacity := Capacity;
                TempOriginalCapacity.Insert(false, true);
            until Capacity.Next() = 0;
        CapturePurchaseWitnesses();
        if TransferReceipts.FindSet() then
            repeat
                TempOriginalTransferReceipts := TransferReceipts;
                TempOriginalTransferReceipts.Insert(false, true);
            until TransferReceipts.Next() = 0;
        if Journals.FindSet() then
            repeat
                TempOriginalJournals := Journals;
                TempOriginalJournals.Insert(false, true);
            until Journals.Next() = 0;
        if Planning.FindSet() then
            repeat
                TempOriginalPlanning := Planning;
                TempOriginalPlanning.Insert(false, true);
            until Planning.Next() = 0;
        if Requisition.FindSet() then
            repeat
                TempOriginalRequisition := Requisition;
                TempOriginalRequisition.Insert(false, true);
            until Requisition.Next() = 0;
        if Certificates.FindSet() then
            repeat
                TempOriginalCertificates := Certificates;
                TempOriginalCertificates.Insert(false, true);
            until Certificates.Next() = 0;
        if Operations.FindSet() then
            repeat
                TempOriginalOperations := Operations;
                TempOriginalOperations.Insert(false, true);
                if (Operations."Generation ID" <> GenerationID) or (Operations."Policy Version" <> 1) then
                    RaiseVerificationError(CoverageErr);
                TempExpectedOperations := Operations;
                TempExpectedOperations.Insert(false, true);
            until Operations.Next() = 0;
        CaptureDocuments();
        CaptureReceipts();
        PlanCapabilityRoots();
        CaptureExecution();
        CaptureUnusedCapability();
        TempOriginalCertificates.Reset();
        if TempOriginalCertificates.FindSet() then
            repeat
                if not TempExpectedRecords.Get(TempOriginalCertificates."Table ID", TempOriginalCertificates."Record SystemId") then begin
                    if (TempOriginalCertificates."Generation ID" <> GenerationID) or (TempOriginalCertificates."Policy Version" <> 1) then
                        RaiseVerificationError(CoverageErr);
                    TempExpectedRecords := TempOriginalCertificates;
                    TempExpectedRecords.Insert(false, true);
                end;
            until TempOriginalCertificates.Next() = 0;
        FreezeTombstones();
        FreezeProductionHeaders();
        Frozen := true;
    end;

    local procedure FreezeTombstones()
    var
        TempCertificate: Record "Subc. WIP Record Provenance" temporary;
        TempSource: Record "Purchase Line" temporary;
    begin
        TempCertificate.Copy(TempOriginalCertificates, true);
        TempSource.Copy(TempOriginalLines, true);
        TempCertificate.SetRange("Table ID", Database::"Purchase Line");
        if TempCertificate.FindSet() then
            repeat
                if not TempSource.GetBySystemId(TempCertificate."Record SystemId") then begin
                    TempExpectedTombstones := TempCertificate;
                    TempExpectedTombstones.Insert(false, true);
                    Manager.AssertCapturedTombstone(TempExpectedTombstones, TempExpectedRecords);
                end;
            until TempCertificate.Next() = 0;
    end;

    local procedure FreezeProductionHeaders()
    begin
        // Expand identity coverage only after all evidence/operation selection has finished.
        // ExpectedRoots also drives selection during capture; ordinary identities are not evidence.
        TempOriginalProduction.Reset();
        if TempOriginalProduction.FindSet() then
            repeat
                TempExpectedProduction := TempOriginalProduction;
                TempExpectedProduction."Subc. WIP Provenance Root" := PlanRoot(TempOriginalProduction);
                TempExpectedProduction.Insert(false, true);
            until TempOriginalProduction.Next() = 0;
    end;

    internal procedure LockSources()
    var
        Setup: Record "Manufacturing Setup";
        ProvenanceSetup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.LockTable();
        Setup.Get();
        if not Setup."Legacy Subcontracting" then
            Error(LifecycleErr);
        LockLiveSources();
        ProvenanceSetup.LockTable();
    end;

    local procedure LockLiveSources()
    var
        Production: Record "Production Order";
        ProductionLines: Record "Prod. Order Line";
        ProductionComponents: Record "Prod. Order Component";
        Routings: Record "Prod. Order Routing Line";
        Headers: Record "Purchase Header";
        Lines: Record "Purchase Line";
        Archives: Record "Purchase Line Archive";
        ArchiveHeaders: Record "Purchase Header Archive";
        Transfers: Record "Transfer Line";
        Shipments: Record "Transfer Shipment Line";
        TransferReceipts: Record "Transfer Receipt Line";
        Receipts: Record "Purch. Rcpt. Line";
        Capacity: Record "Capacity Ledger Entry";
        Inventory: Record "Item Ledger Entry";
        Journals: Record "Item Journal Line";
        Planning: Record "Planning Routing Line";
        Requisition: Record "Requisition Line";
        Certificates: Record "Subc. WIP Record Provenance";
        Operations: Record "Subc. WIP Operation State";
        WorkCenter: Record "Work Center";
    begin
        Production.LockTable();
        ProductionLines.LockTable();
        ProductionComponents.LockTable();
        Routings.LockTable();
        WorkCenter.LockTable();
        Headers.LockTable();
        Lines.LockTable();
        ArchiveHeaders.LockTable();
        Archives.LockTable();
        Transfers.LockTable();
        Shipments.LockTable();
        TransferReceipts.LockTable();
        Receipts.LockTable();
        Capacity.LockTable();
        Inventory.LockTable();
        Journals.LockTable();
        Planning.LockTable();
        Requisition.LockTable();
        Certificates.LockTable();
        Operations.LockTable();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure BeginPersistence()
    var
        Setup: Record "Manufacturing Setup";
    begin
        RequireFrozen();
        if Started then
            Error(LifecycleErr);
        if AlreadyComplete then
            // An unchanged retry verifies the same closed generation; it cannot start or extend capture.
            Manager.VerifyMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones)
        else begin
            Setup.LockTable();
            Setup.Get();
            if Setup."Legacy Subcontracting" then
                Manager.AuthorizeLegacyCapture(GenerationID);
            Manager.BeginMigration(GenerationID);
        end;
        Started := true;
    end;

    internal procedure PlanTransientMappings()
    var
        Migration: Codeunit "IT Subc. Migration";
        MapOperation: Boolean;
    begin
        RequireFrozen();
        if Started or TransientsPlanned then
            Error(LifecycleErr);
        TempOriginalJournals.Reset();
        if TempOriginalJournals.FindSet() then
            repeat
                Migration.PlanItemJournalLine(TempOriginalJournals, TempMappedJournals, MapOperation);
                TempMappedJournals.Insert(false, true);
            until TempOriginalJournals.Next() = 0;
        TempOriginalPlanning.Reset();
        if TempOriginalPlanning.FindSet() then
            repeat
                Migration.PlanPlanningRoutingLine(TempOriginalPlanning, TempMappedPlanning);
                TempMappedPlanning.Insert(false, true);
            until TempOriginalPlanning.Next() = 0;
        TempOriginalRequisition.Reset();
        if TempOriginalRequisition.FindSet() then
            repeat
                Migration.PlanRequisitionLine(TempOriginalRequisition, TempMappedRequisition);
                TempMappedRequisition.Insert(false, true);
            until TempOriginalRequisition.Next() = 0;
        TransientsPlanned := true;
    end;

    internal procedure PlanTask2Mappings()
    var
        TempChild: Record "Purchase Line Archive" temporary;
    begin
        RequireFrozen();
        if Started or Task2Planned then
            Error(LifecycleErr);
        // Identity transitions are planned from typed originals, never from converted live records.
        TempOriginalTransfers.Reset();
        if TempOriginalTransfers.FindSet() then
            repeat
                if IsLegacyTransferLine(TempOriginalTransfers) then begin
                    TempExpectedRecords.Get(Database::"Transfer Line", TempOriginalTransfers.SystemId);
                    SetTuple(TempExpectedRecords, TempOriginalTransfers."Prod. Order No.", TempOriginalTransfers."Prod. Order Line No.",
                        TempOriginalTransfers."Routing Reference No.", TempOriginalTransfers."Routing No.", TempOriginalTransfers."Operation No.",
                        TempOriginalTransfers."Item No.", TempOriginalTransfers."Variant Code", TempOriginalTransfers."Work Center No.");
                    TempExpectedRecords."Source Operation No." := TempOriginalTransfers."Prev. Operation No.";
                    if TempOriginalTransfers."Return Order" and TempOriginalTransfers."WIP Item" then
                        TempExpectedRecords."Source Operation No." := TempOriginalTransfers."Operation No.";
                    TempExpectedRecords.Modify(false);
                end;
            until TempOriginalTransfers.Next() = 0;
        TempOriginalShipments.Reset();
        if TempOriginalShipments.FindSet() then
            repeat
                TempMappedShipments := TempOriginalShipments;
                if IsLegacyShipment(TempOriginalShipments) then begin
                    TempExpectedRecords.Get(Database::"Transfer Shipment Line", TempOriginalShipments.SystemId);
                    TempMappedShipments."Subc. Purch. Order No." := TempOriginalShipments."Subcontr. Purch. Order No.";
                    TempMappedShipments."Subc. Purch. Order Line No." := TempOriginalShipments."Subcontr. Purch. Order Line";
                    TempMappedShipments."Subc. Prod. Order No." := TempOriginalShipments."Prod. Order No.";
                    TempMappedShipments."Subc. Prod. Order Line No." := TempOriginalShipments."Prod. Order Line No.";
                    TempMappedShipments."Subc. Prod. Ord. Comp Line No." := TempOriginalShipments."Prod. Order Comp. Line No.";
                    TempMappedShipments."Subc. Routing No." := TempOriginalShipments."Routing No.";
                    TempMappedShipments."Subc. Routing Reference No." := TempOriginalShipments."Routing Reference No.";
                    TempMappedShipments."Subc. Operation No." := TempOriginalShipments."Operation No.";
                    TempMappedShipments."Subc. Work Center No." := TempOriginalShipments."Work Center No.";
                    TempMappedShipments."Subc. Return Order" := TempOriginalShipments."Return Order";
                    TempMappedShipments."Transfer WIP Item" := TempOriginalShipments."WIP Item";
                    SetTuple(TempExpectedRecords, TempOriginalShipments."Prod. Order No.", TempOriginalShipments."Prod. Order Line No.",
                        TempOriginalShipments."Routing Reference No.", TempOriginalShipments."Routing No.", TempOriginalShipments."Operation No.",
                        TempOriginalShipments."Item No.", TempOriginalShipments."Variant Code", TempOriginalShipments."Work Center No.");
                    TempExpectedRecords.Modify(false);
                end;
                TempMappedShipments.Insert(false, true);
            until TempOriginalShipments.Next() = 0;
        TempOriginalTransferReceipts.Reset();
        if TempOriginalTransferReceipts.FindSet() then
            repeat
                TempMappedTransferReceipts := TempOriginalTransferReceipts;
                if IsLegacyReceipt(TempOriginalTransferReceipts) then begin
                    TempExpectedRecords.Get(Database::"Transfer Receipt Line", TempOriginalTransferReceipts.SystemId);
                    TempMappedTransferReceipts."Subc. Purch. Order No." := TempOriginalTransferReceipts."Subcontr. Purch. Order No.";
                    TempMappedTransferReceipts."Subc. Purch. Order Line No." := TempOriginalTransferReceipts."Subcontr. Purch. Order Line";
                    TempMappedTransferReceipts."Subc. Prod. Order No." := TempOriginalTransferReceipts."Prod. Order No.";
                    TempMappedTransferReceipts."Subc. Prod. Order Line No." := TempOriginalTransferReceipts."Prod. Order Line No.";
                    TempMappedTransferReceipts."Subc. Prod. Ord. Comp Line No." := TempOriginalTransferReceipts."Prod. Order Comp. Line No.";
                    TempMappedTransferReceipts."Subc. Return Order" := TempOriginalTransferReceipts."Return Order";
                    // The receipt has no original routing/work-center/operation/WIP source.
                    TempExpectedRecords."Prod. Order No." := TempOriginalTransferReceipts."Prod. Order No.";
                    TempExpectedRecords."Prod. Order Line No." := TempOriginalTransferReceipts."Prod. Order Line No.";
                    TempExpectedRecords.Modify(false);
                end;
                TempMappedTransferReceipts.Insert(false, true);
            until TempOriginalTransferReceipts.Next() = 0;
        TempOriginalArchives.Reset();
        if TempOriginalArchives.FindSet() then
            repeat
                TempMappedArchives := TempOriginalArchives;
                if (TempOriginalArchives."Document Type" = TempOriginalArchives."Document Type"::Order) and
                   (TempOriginalArchives."Prod. Order No." <> '') and (TempOriginalArchives."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(TempOriginalArchives)
                then begin
                    TempMappedArchives."Subc. Purchase Line Type" := AssertClassification(
                        TempOriginalArchives."Prod. Order No.", TempOriginalArchives."Prod. Order Line No.",
                        TempOriginalArchives."Routing Reference No.", TempOriginalArchives."Routing No.", TempOriginalArchives."Operation No.",
                        Format(TempOriginalArchives.RecordId));
                    TempMappedArchives."Transfer WIP Item" := TempOriginalArchives."WIP Item";
                end;
                TempMappedArchives.Insert(false, true);
            until TempOriginalArchives.Next() = 0;
        TempChild.Copy(TempOriginalArchives, true);
        TempOriginalArchiveHeaders.Reset();
        if TempOriginalArchiveHeaders.FindSet() then
            repeat
                TempMappedArchiveHeaders := TempOriginalArchiveHeaders;
                TempChild.Reset();
                TempChild.SetRange("Document Type", TempOriginalArchiveHeaders."Document Type");
                TempChild.SetRange("Document No.", TempOriginalArchiveHeaders."No.");
                TempChild.SetRange("Doc. No. Occurrence", TempOriginalArchiveHeaders."Doc. No. Occurrence");
                TempChild.SetRange("Version No.", TempOriginalArchiveHeaders."Version No.");
                TempChild.SetFilter("Prod. Order No.", '<>%1', '');
                TempChild.SetFilter("Operation No.", '<>%1', '');
                if (TempOriginalArchiveHeaders."Subcontracting Location Code" <> '') or
                   ((TempOriginalArchiveHeaders."Document Type" = TempOriginalArchiveHeaders."Document Type"::Order) and HasLegacyArchiveChild(TempChild))
                then
                    TempMappedArchiveHeaders."Subc. Location Code" := TempOriginalArchiveHeaders."Subcontracting Location Code";
                TempMappedArchiveHeaders.Insert(false, true);
            until TempOriginalArchiveHeaders.Next() = 0;
        Task2Planned := true;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure Persist()
    begin
        RequireStarted();
        if AlreadyComplete then begin
            Manager.VerifyMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones);
            exit;
        end;
        TempExpectedRoots.Reset();
        if TempExpectedRoots.FindSet() then
            repeat
                TempOriginalProduction.Get(TempExpectedRoots.Status, TempExpectedRoots."No.");
                Manager.PersistCapturedRoot(GenerationID, TempOriginalProduction, TempExpectedRoots."Subc. WIP Provenance Root");
            until TempExpectedRoots.Next() = 0;
        TempExpectedRecords.Reset();
        if TempExpectedRecords.FindSet() then
            repeat
                if not TempExpectedTombstones.Get(TempExpectedRecords."Table ID", TempExpectedRecords."Record SystemId") then
                    Manager.PersistCapturedRecord(TempExpectedRecords);
            until TempExpectedRecords.Next() = 0;
        TempExpectedOperations.Reset();
        if TempExpectedOperations.FindSet() then
            repeat
                Manager.PersistCapturedOperation(TempExpectedOperations);
            until TempExpectedOperations.Next() = 0;
    end;

    internal procedure Verify()
    var
        Receipts: Record "Purch. Rcpt. Line";
    begin
        RequireStarted();
        // Re-enumeration detects omitted/inserted candidates, independently of certificate counts.
        if Receipts.FindSet() then
            repeat
                if IsReceiptCandidate(Receipts) then
                    if not TempExpectedRecords.Get(Database::"Purch. Rcpt. Line", Receipts.SystemId) then
                        RaiseVerificationError(CoverageErr);
            until Receipts.Next() = 0;
        VerifyUnchanged(TempOriginalReceipts);
        if Task2Planned then begin
            VerifyUnchanged(TempMappedArchives);
            VerifyUnchanged(TempMappedArchiveHeaders);
        end else begin
            VerifyUnchanged(TempOriginalArchives);
            VerifyUnchanged(TempOriginalArchiveHeaders);
        end;
        VerifyUnchanged(TempOriginalProductionLines);
        VerifyUnchanged(TempOriginalWorkCenters);
        if Task2Planned then begin
            VerifyUnchanged(TempMappedShipments);
            VerifyUnchanged(TempMappedTransferReceipts);
        end else begin
            VerifyUnchanged(TempOriginalShipments);
            VerifyUnchanged(TempOriginalTransferReceipts);
        end;
        if TransientsPlanned then begin
            VerifyUnchanged(TempMappedJournals);
            VerifyUnchanged(TempMappedPlanning);
            VerifyUnchanged(TempMappedRequisition);
        end else begin
            VerifyUnchanged(TempOriginalJournals);
            VerifyUnchanged(TempOriginalPlanning);
            VerifyUnchanged(TempOriginalRequisition);
        end;
        Manager.VerifyMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones);
        VerifyUnchanged(TempExpectedProduction);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure Complete()
    begin
        Verify();
        Manager.CompleteMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones);
        Started := false;
    end;

    local procedure CaptureDocuments()
    var
        TempCertificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        TempOriginalLines.Reset();
        if TempOriginalLines.FindSet() then
            repeat
                if (TempOriginalLines."Document Type" = TempOriginalLines."Document Type"::Order) and
                   (TempOriginalLines."Prod. Order No." <> '') and (TempOriginalLines."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(TempOriginalLines)
                then begin
                    AssertClassification(TempOriginalLines."Prod. Order No.", TempOriginalLines."Prod. Order Line No.",
                        TempOriginalLines."Routing Reference No.", TempOriginalLines."Routing No.", TempOriginalLines."Operation No.",
                        Format(TempOriginalLines.RecordId));
                    InitCertificate(TempCertificate, Database::"Purchase Line", TempOriginalLines.SystemId,
                        TempOriginalLines."Document No.", TempOriginalLines."Line No.");
                    TempCertificate."Document Type" := TempOriginalLines."Document Type".AsInteger();
                    SetTuple(TempCertificate, TempOriginalLines."Prod. Order No.", TempOriginalLines."Prod. Order Line No.",
                        TempOriginalLines."Routing Reference No.", TempOriginalLines."Routing No.", TempOriginalLines."Operation No.",
                        TempOriginalLines."No.", TempOriginalLines."Variant Code", TempOriginalLines."Work Center No.");
                    SetLegacyState(TempCertificate, TempOriginalLines."WIP Item", 'PURCHASE-ORIGINAL');
                    TempCertificate."Root ID" := ResolveLivePurchaseRoot(TempOriginalLines, TempCertificate);
                    FinishCertificate(TempCertificate, TempOriginalLines.SystemCreatedAt);
                    if (TempOriginalLines."Quantity Received" <> 0) and
                       not HasReceiptForPurchase(TempOriginalLines."Document No.", TempOriginalLines."Line No.")
                    then
                        AddOperation(TempCertificate, true, false, true, 'PURCHASE-RECEIVED-NO-OUTPUT');
                end;
            until TempOriginalLines.Next() = 0;
        TempOriginalArchives.Reset();
        if TempOriginalArchives.FindSet() then
            repeat
                if (TempOriginalArchives."Document Type" = TempOriginalArchives."Document Type"::Order) and
                   (TempOriginalArchives."Prod. Order No." <> '') and (TempOriginalArchives."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(TempOriginalArchives)
                then begin
                    AssertClassification(TempOriginalArchives."Prod. Order No.", TempOriginalArchives."Prod. Order Line No.",
                        TempOriginalArchives."Routing Reference No.", TempOriginalArchives."Routing No.", TempOriginalArchives."Operation No.",
                        Format(TempOriginalArchives.RecordId));
                    InitCertificate(TempCertificate, Database::"Purchase Line Archive", TempOriginalArchives.SystemId,
                        TempOriginalArchives."Document No.", TempOriginalArchives."Line No.");
                    TempCertificate."Document Type" := TempOriginalArchives."Document Type".AsInteger();
                    TempCertificate."Doc. No. Occurrence" := TempOriginalArchives."Doc. No. Occurrence";
                    TempCertificate."Version No." := TempOriginalArchives."Version No.";
                    SetTuple(TempCertificate, TempOriginalArchives."Prod. Order No.", TempOriginalArchives."Prod. Order Line No.",
                        TempOriginalArchives."Routing Reference No.", TempOriginalArchives."Routing No.", TempOriginalArchives."Operation No.",
                        TempOriginalArchives."No.", TempOriginalArchives."Variant Code", TempOriginalArchives."Work Center No.");
                    SetLegacyState(TempCertificate, TempOriginalArchives."WIP Item", 'ARCHIVE-ORIGINAL');
                    FinishCertificate(TempCertificate, TempOriginalArchives.SystemCreatedAt);
                    if (TempOriginalArchives."Quantity Received" <> 0) and
                       not HasReceiptForPurchase(TempOriginalArchives."Document No.", TempOriginalArchives."Line No.")
                    then
                        AddOperation(TempCertificate, true, false, true, 'ARCHIVE-RECEIVED-NO-OUTPUT');
                end;
            until TempOriginalArchives.Next() = 0;
        CaptureTransfers();
    end;

    internal procedure CheckClassification()
    var
        Line: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
    begin
        CapturePurchaseWitnesses();
        if ProductionLine.FindSet() then
            repeat
                TempOriginalProductionLines := ProductionLine;
                TempOriginalProductionLines.Insert(false, true);
            until ProductionLine.Next() = 0;
        if Routing.FindSet() then
            repeat
                TempOriginalRoutings := Routing;
                TempOriginalRoutings.Insert(false, true);
            until Routing.Next() = 0;
        Line.SetRange("Document Type", Line."Document Type"::Order);
        Line.SetFilter("Prod. Order No.", '<>%1', '');
        Line.SetFilter("Operation No.", '<>%1', '');
        if Line.FindSet() then
            repeat
                if HasLegacyPurchaseEvidence(Line) then
                    AssertClassification(Line."Prod. Order No.", Line."Prod. Order Line No.", Line."Routing Reference No.",
                        Line."Routing No.", Line."Operation No.", Format(Line.RecordId));
            until Line.Next() = 0;
        Archive.SetRange("Document Type", Archive."Document Type"::Order);
        Archive.SetFilter("Prod. Order No.", '<>%1', '');
        Archive.SetFilter("Operation No.", '<>%1', '');
        if Archive.FindSet() then
            repeat
                if HasLegacyPurchaseEvidence(Archive) then
                    AssertClassification(Archive."Prod. Order No.", Archive."Prod. Order Line No.", Archive."Routing Reference No.",
                        Archive."Routing No.", Archive."Operation No.", Format(Archive.RecordId));
            until Archive.Next() = 0;
    end;

    local procedure CapturePurchaseWitnesses()
    var
        Inventory: Record "Item Ledger Entry";
        Transfers: Record "Transfer Line";
        Shipments: Record "Transfer Shipment Line";
    begin
        if Inventory.FindSet() then
            repeat
                TempOriginalInventory := Inventory;
                TempOriginalInventory.Insert(false, true);
            until Inventory.Next() = 0;
        if Transfers.FindSet() then
            repeat
                TempOriginalTransfers := Transfers;
                TempOriginalTransfers.Insert(false, true);
            until Transfers.Next() = 0;
        if Shipments.FindSet() then
            repeat
                TempOriginalShipments := Shipments;
                TempOriginalShipments.Insert(false, true);
            until Shipments.Next() = 0;
    end;

    local procedure HasLegacyArchiveChild(var TempChild: Record "Purchase Line Archive" temporary): Boolean
    begin
        if TempChild.FindSet() then
            repeat
                if HasLegacyPurchaseEvidence(TempChild) then
                    exit(true);
            until TempChild.Next() = 0;
        exit(false);
    end;

    local procedure HasReceiptForPurchase(DocumentNo: Code[20]; LineNo: Integer): Boolean
    var
        TempReceipt: Record "Purch. Rcpt. Line" temporary;
        TempOutput: Record "Capacity Ledger Entry" temporary;
    begin
        TempReceipt.Copy(TempOriginalReceipts, true);
        TempOutput.Copy(TempOriginalCapacity, true);
        TempReceipt.SetRange("Order No.", DocumentNo);
        TempReceipt.SetRange("Order Line No.", LineNo);
        if TempReceipt.FindSet() then
            repeat
                TempOutput.Reset();
                FilterOutput(TempOutput, TempReceipt);
                if not TempOutput.IsEmpty() then
                    exit(true);
            until TempReceipt.Next() = 0;
        exit(false);
    end;

    local procedure ResolveLivePurchaseRoot(Source: Record "Purchase Line"; Certificate: Record "Subc. WIP Record Provenance"): Guid
    var
        TempReceipt: Record "Purch. Rcpt. Line" temporary;
        TempHeader: Record "Purchase Header" temporary;
        TempOutput: Record "Capacity Ledger Entry" temporary;
    begin
        TempReceipt.Copy(TempOriginalReceipts, true);
        TempHeader.Copy(TempOriginalHeaders, true);
        TempOutput.Copy(TempOriginalCapacity, true);
        if not TempHeader.Get(Source."Document Type", Source."Document No.") then
            exit(ResolveRoot(Certificate, Source.SystemCreatedAt));
        TempReceipt.SetRange("Order No.", Source."Document No.");
        TempReceipt.SetRange("Order Line No.", Source."Line No.");
        if TempReceipt.FindSet() then
            repeat
                if SourceMatchesReceipt(Source, TempHeader, TempReceipt) and
                   (Source.SystemCreatedAt <> 0DT) and (TempHeader.SystemCreatedAt <> 0DT) and
                   (Source.SystemCreatedAt <= TempReceipt.SystemCreatedAt) and (TempHeader.SystemCreatedAt <= TempReceipt.SystemCreatedAt) and
                   HasOriginalProduction(Certificate, TempReceipt.SystemCreatedAt)
                then begin
                    TempOutput.Reset();
                    FilterOutput(TempOutput, TempReceipt);
                    if not TempOutput.IsEmpty() then
                        exit(ResolveRoot(Certificate, TempReceipt.SystemCreatedAt));
                end;
            until TempReceipt.Next() = 0;
        exit(ResolveRoot(Certificate, Source.SystemCreatedAt));
    end;

    local procedure CaptureTransfers()
    var
        TempCertificate: Record "Subc. WIP Record Provenance" temporary;
        TempWitness: Record "Subc. WIP Record Provenance" temporary;
        Executed: Boolean;
    begin
        TempOriginalTransfers.Reset();
        if TempOriginalTransfers.FindSet() then
            repeat
                if IsLegacyTransferLine(TempOriginalTransfers) then begin
                    InitCertificate(TempCertificate, Database::"Transfer Line", TempOriginalTransfers.SystemId,
                        TempOriginalTransfers."Document No.", TempOriginalTransfers."Line No.");
                    SetTuple(TempCertificate, TempOriginalTransfers."Subc. Prod. Order No.", TempOriginalTransfers."Subc. Prod. Order Line No.",
                        TempOriginalTransfers."Subc. Routing Reference No.", TempOriginalTransfers."Subc. Routing No.", TempOriginalTransfers."Subc. Operation No.",
                        TempOriginalTransfers."Item No.", TempOriginalTransfers."Variant Code", TempOriginalTransfers."Subc. Work Center No.");
                    TempCertificate."Source Operation No." := TempOriginalTransfers."Prev. Operation No.";
                    if TempOriginalTransfers."Subc. Return Order" and TempOriginalTransfers."Transfer WIP Item" then
                        TempCertificate."Source Operation No." := TempOriginalTransfers."Subc. Operation No.";
                    SetLegacyState(TempCertificate, TempOriginalTransfers."WIP Item", 'TRANSFER-ORIGINAL');
                    TempWitness := TempCertificate;
                    SetTuple(TempWitness, TempOriginalTransfers."Prod. Order No.", TempOriginalTransfers."Prod. Order Line No.",
                        TempOriginalTransfers."Routing Reference No.", TempOriginalTransfers."Routing No.", TempOriginalTransfers."Operation No.",
                        TempOriginalTransfers."Item No.", TempOriginalTransfers."Variant Code", TempOriginalTransfers."Work Center No.");
                    if not IsPurchaseOnlyStock(TempOriginalTransfers, TempWitness, TempCertificate) then
                        TempWitness."Root ID" := ResolveRoot(TempWitness, TempOriginalTransfers.SystemCreatedAt);
                    // Physical ORIGINAL identity and original legacy lineage are different facts.
                    // Freeze the lineage now; later reference planning must not replace its root.
                    TempCertificate."Root ID" := TempWitness."Root ID";
                    AssertRetainedTransferRoot(TempCertificate, TempWitness, TempOriginalTransfers.SystemCreatedAt);
                    FinishCertificate(TempCertificate, TempOriginalTransfers.SystemCreatedAt);
                    Executed := (TempOriginalTransfers."Quantity Shipped" <> 0) or (TempOriginalTransfers."Quantity Received" <> 0);
                    AddOperation(TempWitness, Executed, TempOriginalTransfers."WIP Item",
                        TempOriginalTransfers."WIP Item" and not Executed, 'TRANSFER-ORIGINAL');
                    if not HasOriginalProduction(TempWitness, TempOriginalTransfers.SystemCreatedAt) then
                        CaptureUnlocatedWitness(TempWitness, TempOriginalTransfers.SystemCreatedAt, Executed, 'TRANSFER-IDENTITY-UNCERTAIN');
                end;
            until TempOriginalTransfers.Next() = 0;
        TempOriginalShipments.Reset();
        if TempOriginalShipments.FindSet() then
            repeat
                if IsLegacyShipment(TempOriginalShipments) then begin
                    InitCertificate(TempCertificate, Database::"Transfer Shipment Line", TempOriginalShipments.SystemId,
                        TempOriginalShipments."Document No.", TempOriginalShipments."Line No.");
                    SetTuple(TempCertificate, TempOriginalShipments."Subc. Prod. Order No.", TempOriginalShipments."Subc. Prod. Order Line No.",
                        TempOriginalShipments."Subc. Routing Reference No.", TempOriginalShipments."Subc. Routing No.", TempOriginalShipments."Subc. Operation No.",
                        TempOriginalShipments."Item No.", TempOriginalShipments."Variant Code", TempOriginalShipments."Subc. Work Center No.");
                    SetLegacyState(TempCertificate, TempOriginalShipments."WIP Item", 'SHIPMENT-ORIGINAL');
                    TempWitness := TempCertificate;
                    SetTuple(TempWitness, TempOriginalShipments."Prod. Order No.", TempOriginalShipments."Prod. Order Line No.",
                        TempOriginalShipments."Routing Reference No.", TempOriginalShipments."Routing No.", TempOriginalShipments."Operation No.",
                        TempOriginalShipments."Item No.", TempOriginalShipments."Variant Code", TempOriginalShipments."Work Center No.");
                    if not IsPurchaseOnlyStock(TempOriginalShipments, TempWitness, TempCertificate) then
                        TempWitness."Root ID" := ResolveRoot(TempWitness, TempOriginalShipments.SystemCreatedAt);
                    TempCertificate."Root ID" := TempWitness."Root ID";
                    AssertRetainedTransferRoot(TempCertificate, TempWitness, TempOriginalShipments.SystemCreatedAt);
                    FinishCertificate(TempCertificate, TempOriginalShipments.SystemCreatedAt);
                    AddOperation(TempWitness, TempOriginalShipments.Quantity <> 0, TempOriginalShipments."WIP Item",
                        false, 'SHIPMENT-EXECUTION');
                    if not HasOriginalProduction(TempWitness, TempOriginalShipments.SystemCreatedAt) then
                        CaptureUnlocatedWitness(TempWitness, TempOriginalShipments.SystemCreatedAt,
                            TempOriginalShipments.Quantity <> 0, 'SHIPMENT-IDENTITY-UNCERTAIN');
                end;
            until TempOriginalShipments.Next() = 0;
        TempOriginalTransferReceipts.Reset();
        if TempOriginalTransferReceipts.FindSet() then
            repeat
                if IsLegacyReceipt(TempOriginalTransferReceipts) then begin
                    InitCertificate(TempCertificate, Database::"Transfer Receipt Line", TempOriginalTransferReceipts.SystemId,
                        TempOriginalTransferReceipts."Document No.", TempOriginalTransferReceipts."Line No.");
                    SetTuple(TempCertificate, TempOriginalTransferReceipts."Subc. Prod. Order No.", TempOriginalTransferReceipts."Subc. Prod. Order Line No.",
                        TempOriginalTransferReceipts."Subc. Routing Reference No.", TempOriginalTransferReceipts."Subc. Routing No.",
                        TempOriginalTransferReceipts."Subc. Operation No.", TempOriginalTransferReceipts."Item No.",
                        TempOriginalTransferReceipts."Variant Code", TempOriginalTransferReceipts."Subc. Work Center No.");
                    TempCertificate."Evidence Code" := 'TRANSFER-RCPT-NO-OP';
                    FinishCertificate(TempCertificate, TempOriginalTransferReceipts.SystemCreatedAt);
                    TempWitness := TempCertificate;
                    SetTuple(TempWitness, TempOriginalTransferReceipts."Prod. Order No.", TempOriginalTransferReceipts."Prod. Order Line No.",
                        0, '', '', TempOriginalTransferReceipts."Item No.", TempOriginalTransferReceipts."Variant Code", '');
                    CaptureUnlocatedWitness(TempWitness, TempOriginalTransferReceipts.SystemCreatedAt,
                        TempOriginalTransferReceipts.Quantity <> 0, 'TRANSFER-RCPT-NO-OP');
                end;
            until TempOriginalTransferReceipts.Next() = 0;
    end;

    // A purchase reference alone is not a production operation. Keep the record certificate,
    // but do not invent a detached root for ordinary stock. Partial production evidence still fails closed.
    local procedure IsPurchaseOnlyStock(Line: Record "Transfer Line"; Witness: Record "Subc. WIP Record Provenance"; Certificate: Record "Subc. WIP Record Provenance"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') and (Line."Subcontr. Purch. Order Line" > 0) and
            (Line."Prod. Order Comp. Line No." = 0) and (Line."Subc. Prod. Ord. Comp Line No." = 0) and
            (Line."Prev. Operation No." = '') and not Line."WIP Item" and not Line."Return Order" and
            not Line."Transfer WIP Item" and not Line."Subc. Return Order" and
            not HasProductionTuple(Witness) and not HasProductionTuple(Certificate));
    end;

    local procedure IsPurchaseOnlyStock(Line: Record "Transfer Shipment Line"; Witness: Record "Subc. WIP Record Provenance"; Certificate: Record "Subc. WIP Record Provenance"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') and (Line."Subcontr. Purch. Order Line" > 0) and
            (Line."Prod. Order Comp. Line No." = 0) and (Line."Subc. Prod. Ord. Comp Line No." = 0) and
            not Line."WIP Item" and not Line."Return Order" and not Line."Transfer WIP Item" and not Line."Subc. Return Order" and
            not HasProductionTuple(Witness) and not HasProductionTuple(Certificate));
    end;

    local procedure HasProductionTuple(Identity: Record "Subc. WIP Record Provenance"): Boolean
    begin
        exit((Identity."Prod. Order No." <> '') or (Identity."Prod. Order Line No." <> 0) or
            (Identity."Routing No." <> '') or (Identity."Routing Reference No." <> 0) or
            (Identity."Operation No." <> '') or (Identity."Work Center No." <> ''));
    end;

    local procedure IsLegacyTransferLine(Line: Record "Transfer Line"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') or (Line."Subcontr. Purch. Order Line" <> 0) or
            (Line."Prod. Order No." <> '') or (Line."Prod. Order Line No." <> 0) or
            (Line."Prod. Order Comp. Line No." <> 0) or (Line."Routing No." <> '') or
            (Line."Routing Reference No." <> 0) or (Line."Work Center No." <> '') or
            (Line."Operation No." <> '') or Line."Return Order" or Line."WIP Item");
    end;

    local procedure AssertRetainedTransferRoot(Certificate: Record "Subc. WIP Record Provenance"; Witness: Record "Subc. WIP Record Provenance"; CreatedAt: DateTime)
    var
        TempRetained: Record "Subc. WIP Record Provenance" temporary;
    begin
        // A retained certificate cannot detach newly mapped references from a proven original root.
        if not HasOriginalProduction(Witness, CreatedAt) then
            exit;
        TempRetained.Copy(TempOriginalCertificates, true);
        if TempRetained.Get(Certificate."Table ID", Certificate."Record SystemId") then
            if TempRetained."Root ID" <> Witness."Root ID" then
                Error(RetainedConflictErr, Certificate."Table ID", Certificate."Record SystemId");
    end;

    local procedure IsLegacyShipment(Line: Record "Transfer Shipment Line"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') or (Line."Subcontr. Purch. Order Line" <> 0) or
            (Line."Prod. Order No." <> '') or (Line."Prod. Order Line No." <> 0) or
            (Line."Prod. Order Comp. Line No." <> 0) or (Line."Routing No." <> '') or
            (Line."Routing Reference No." <> 0) or (Line."Work Center No." <> '') or
            (Line."Operation No." <> '') or Line."Return Order" or Line."WIP Item");
    end;

    local procedure IsLegacyReceipt(Line: Record "Transfer Receipt Line"): Boolean
    begin
        exit((Line."Subcontr. Purch. Order No." <> '') or (Line."Subcontr. Purch. Order Line" <> 0) or
            (Line."Prod. Order No." <> '') or (Line."Prod. Order Line No." <> 0) or
            (Line."Prod. Order Comp. Line No." <> 0) or Line."Return Order");
    end;

    local procedure CaptureReceipts()
    var
        TempCertificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        TempOriginalReceipts.Reset();
        if TempOriginalReceipts.FindSet() then
            repeat
                if IsReceiptCandidate(TempOriginalReceipts) then begin
                    InitCertificate(TempCertificate, Database::"Purch. Rcpt. Line", TempOriginalReceipts.SystemId,
                        TempOriginalReceipts."Document No.", TempOriginalReceipts."Line No.");
                    SetTuple(TempCertificate, TempOriginalReceipts."Prod. Order No.", TempOriginalReceipts."Prod. Order Line No.",
                        TempOriginalReceipts."Routing Reference No.", TempOriginalReceipts."Routing No.", TempOriginalReceipts."Operation No.",
                        TempOriginalReceipts."No.", TempOriginalReceipts."Variant Code", TempOriginalReceipts."Work Center No.");
                    TempCertificate."Root ID" := ResolveRoot(TempCertificate, TempOriginalReceipts.SystemCreatedAt);
                    if not TryRetainOriginalReceipt(TempCertificate) then
                        TempCertificate."Evidence Code" := ResolveReceipt(TempOriginalReceipts, TempCertificate);
                    FinishCertificate(TempCertificate, TempOriginalReceipts.SystemCreatedAt);
                    AddOperation(TempCertificate, TempOriginalReceipts.Quantity <> 0,
                        TempCertificate."Evidence State" = TempCertificate."Evidence State"::LegacyWIP,
                        TempCertificate."Evidence State" = TempCertificate."Evidence State"::Unproven, TempCertificate."Evidence Code");
                    if TempCertificate."Evidence State" = TempCertificate."Evidence State"::Unproven then
                        CaptureUnlocatedWitness(TempCertificate, TempOriginalReceipts.SystemCreatedAt,
                            TempOriginalReceipts.Quantity <> 0, TempCertificate."Evidence Code");
                end;
            until TempOriginalReceipts.Next() = 0;
    end;

    local procedure TryRetainOriginalReceipt(var TempCertificate: Record "Subc. WIP Record Provenance" temporary): Boolean
    var
        TempRetained: Record "Subc. WIP Record Provenance" temporary;
        TempRoot: Record "Production Order" temporary;
    begin
        TempRetained.Copy(TempOriginalCertificates, true);
        TempRoot.Copy(TempExpectedRoots, true);
        if not TempRetained.Get(TempCertificate."Table ID", TempCertificate."Record SystemId") then
            exit(false);
        if (TempRetained."Policy Version" <> 1) or (TempRetained."Generation ID" <> GenerationID) or
           not SameIdentity(TempRetained, TempCertificate) or RetainedReceiptContradicts(TempRetained)
        then
            Error(RetainedConflictErr, TempCertificate."Table ID", TempCertificate."Record SystemId");
        TempRoot.SetRange("Subc. WIP Provenance Root", TempCertificate."Root ID");
        if not TempRoot.IsEmpty() and (TempRetained."Root ID" <> TempCertificate."Root ID") then
            Error(RetainedConflictErr, TempCertificate."Table ID", TempCertificate."Record SystemId");
        TempCertificate := TempRetained;
        exit(true);
    end;

    local procedure IsReceiptCandidate(Receipt: Record "Purch. Rcpt. Line"): Boolean
    begin
        exit((Receipt.Type = Receipt.Type::Item) and
            ((Receipt."Prod. Order No." <> '') or (Receipt."Prod. Order Line No." <> 0) or
             (Receipt."Routing Reference No." <> 0) or (Receipt."Routing No." <> '') or
             (Receipt."Operation No." <> '') or (Receipt."Work Center No." <> '')));
    end;

    local procedure ResolveReceipt(Receipt: Record "Purch. Rcpt. Line"; var Certificate: Record "Subc. WIP Record Provenance"): Code[30]
    var
        TempSource: Record "Purchase Line" temporary;
        TempHeader: Record "Purchase Header" temporary;
        TempOutput: Record "Capacity Ledger Entry" temporary;
    begin
        if (Receipt."Order No." = '') or (Receipt."Order Line No." = 0) or
           (Receipt."Prod. Order No." = '') or (Receipt."Prod. Order Line No." = 0) or
           (Receipt."Routing No." = '') or (Receipt."Operation No." = '') or (Receipt."Work Center No." = '')
        then
            exit('RCPT-PARTIAL-IDENTITY');
        if Receipt.Correction then
            exit('RCPT-CORRECTION-HISTORY');
        TempSource.Copy(TempOriginalLines, true);
        TempHeader.Copy(TempOriginalHeaders, true);
        if not TempSource.Get(TempSource."Document Type"::Order, Receipt."Order No.", Receipt."Order Line No.") then
            exit('RCPT-NO-LIVE-SOURCE');
        if not TempHeader.Get(TempHeader."Document Type"::Order, Receipt."Order No.") then
            exit('RCPT-NO-LIVE-HEADER');
        if (Receipt.SystemCreatedAt = 0DT) or (TempSource.SystemCreatedAt = 0DT) or (TempHeader.SystemCreatedAt = 0DT) then
            exit('RCPT-NO-CREATION-PROOF');
        if (TempSource.SystemCreatedAt > Receipt.SystemCreatedAt) or (TempHeader.SystemCreatedAt > Receipt.SystemCreatedAt) then
            exit('RCPT-SOURCE-AFTER-RECEIPT');
        if not SourceMatchesReceipt(TempSource, TempHeader, Receipt) then
            exit('RCPT-SOURCE-TUPLE-CONFLICT');
        if not HasOriginalProduction(Certificate, Receipt.SystemCreatedAt) then
            exit('RCPT-PRODUCTION-INCARNATION');
        if not HasOriginalReceiptOperation(Certificate, Receipt) then
            exit('RCPT-OPERATION-VENDOR-CONFLICT');
        if HasArchiveConflict(TempSource, Receipt) then
            exit('RCPT-ARCHIVE-CONFLICT');
        if HasWIPOwnershipConflict(TempSource) then
            exit('RCPT-LEGACY-FLAG-CONFLICT');
        if not HasLegacyLineOrMovementEvidence(TempSource, TempOriginalInventory, TempOriginalShipments, TempOriginalTransfers) then
            exit('RCPT-NO-LEGACY-PROOF');
        if HasCompetingReceipt(Receipt) then
            exit('RCPT-OUTPUT-OWNERSHIP');
        TempOutput.Copy(TempOriginalCapacity, true);
        if not FilterOutput(TempOutput, Receipt) then
            exit('RCPT-NO-INVENTORY-OUTPUT');
        if not TempOutput.FindFirst() then
            exit('RCPT-NO-MATCHING-OUTPUT');
        if HasOutputConflict(TempOutput, Receipt, TempSource."WIP Item") then
            exit('RCPT-OUTPUT-CONFLICT');
        if not AllInventoryOutputPresent(TempOutput, Receipt) then
            exit('RCPT-NO-INVENTORY-OUTPUT');
        Certificate."Witness Table ID" := Database::"Capacity Ledger Entry";
        Certificate."Witness SystemId" := TempOutput.SystemId;
        Certificate."Parent Table ID" := Database::"Purchase Line";
        Certificate."Parent SystemId" := TempSource.SystemId;
        if TempSource."WIP Item" then begin
            Certificate."Evidence State" := Certificate."Evidence State"::LegacyWIP;
            exit('RCPT-LIVE-WIP');
        end;

        Certificate."Evidence State" := Certificate."Evidence State"::LegacyNonWIP;
        exit('RCPT-LIVE-NONWIP');
    end;

    local procedure HasWIPOwnershipConflict(Source: Record "Purchase Line"): Boolean
    var
        TempShipment: Record "Transfer Shipment Line" temporary;
        TempTransfer: Record "Transfer Line" temporary;
    begin
        if Source."WIP Item" then
            exit(false);
        TempShipment.Copy(TempOriginalShipments, true);
        TempShipment.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        TempShipment.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        TempShipment.SetRange("WIP Item", true);
        if not TempShipment.IsEmpty() then
            exit(true);
        TempTransfer.Copy(TempOriginalTransfers, true);
        TempTransfer.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        TempTransfer.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        TempTransfer.SetRange("WIP Item", true);
        exit(not TempTransfer.IsEmpty());
    end;

    local procedure HasOriginalReceiptOperation(Certificate: Record "Subc. WIP Record Provenance"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempHeader: Record "Production Order" temporary;
        TempLine: Record "Prod. Order Line" temporary;
        TempRouting: Record "Prod. Order Routing Line" temporary;
        TempWorkCenter: Record "Work Center" temporary;
    begin
        TempHeader.Copy(TempOriginalProduction, true);
        TempLine.Copy(TempOriginalProductionLines, true);
        TempRouting.Copy(TempOriginalRoutings, true);
        TempWorkCenter.Copy(TempOriginalWorkCenters, true);
        TempHeader.SetFilter(Status, '%1|%2', TempHeader.Status::Released, TempHeader.Status::Finished);
        TempHeader.SetRange("No.", Certificate."Prod. Order No.");
        if TempHeader.FindSet() then
            repeat
                if (TempHeader.SystemCreatedAt <> 0DT) and (TempHeader.SystemCreatedAt <= Receipt.SystemCreatedAt) then
                    if TempLine.Get(TempHeader.Status, TempHeader."No.", Certificate."Prod. Order Line No.") then
                        if (TempLine.SystemCreatedAt <> 0DT) and (TempLine.SystemCreatedAt <= Receipt.SystemCreatedAt) then
                            if TempRouting.Get(TempHeader.Status, TempHeader."No.", Certificate."Routing Reference No.",
                                Certificate."Routing No.", Certificate."Operation No.")
                            then
                                if (TempRouting.SystemCreatedAt <> 0DT) and (TempRouting.SystemCreatedAt <= Receipt.SystemCreatedAt) and
                                   (TempRouting.Type = TempRouting.Type::"Work Center") and (TempRouting."No." = Certificate."Work Center No.")
                                then
                                    if TempWorkCenter.Get(Certificate."Work Center No.") then
                                        exit((TempWorkCenter.SystemCreatedAt <> 0DT) and
                                            (TempWorkCenter.SystemCreatedAt <= Receipt.SystemCreatedAt) and
                                            (TempWorkCenter."Subcontractor No." = Receipt."Buy-from Vendor No."));
            until TempHeader.Next() = 0;
        exit(false);
    end;

    local procedure HasInventoryOutput(Output: Record "Capacity Ledger Entry"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempInventory: Record "Item Ledger Entry" temporary;
    begin
        if not Output."Last Output Line" then
            exit(true);
        if Output."Item Register No." = 0 then
            exit(false);
        TempInventory.Copy(TempOriginalInventory, true);
        TempInventory.SetRange("Order Type", TempInventory."Order Type"::Production);
        TempInventory.SetRange("Order No.", Receipt."Prod. Order No.");
        TempInventory.SetRange("Order Line No.", Receipt."Prod. Order Line No.");
        TempInventory.SetRange("Entry Type", TempInventory."Entry Type"::Output);
        TempInventory.SetRange("Item Register No.", Output."Item Register No.");
        if TempInventory.FindSet() then
            repeat
                if InventoryMatchesReceipt(TempInventory, Receipt) then
                    exit(true);
            until TempInventory.Next() = 0;
        exit(false);
    end;

    local procedure SourceMatchesReceipt(Source: Record "Purchase Line"; Header: Record "Purchase Header"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    begin
        exit(PurchaseLineMatchesReceipt(Source, Receipt) and
            (Header."Buy-from Vendor No." = Receipt."Buy-from Vendor No."));
    end;

    local procedure PurchaseLineMatchesReceipt(Source: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    begin
        exit((Source."Document Type" = Source."Document Type"::Order) and
            (Source."Document No." = Receipt."Order No.") and (Source."Line No." = Receipt."Order Line No.") and
            (Source.Type = Source.Type::Item) and (Source."No." = Receipt."No.") and
            (Source."Variant Code" = Receipt."Variant Code") and
            (Source."Buy-from Vendor No." = Receipt."Buy-from Vendor No.") and
            (Source."Prod. Order No." = Receipt."Prod. Order No.") and
            (Source."Prod. Order Line No." = Receipt."Prod. Order Line No.") and
            (Source."Routing Reference No." = Receipt."Routing Reference No.") and
            (Source."Routing No." = Receipt."Routing No.") and (Source."Operation No." = Receipt."Operation No.") and
            (Source."Work Center No." = Receipt."Work Center No."));
    end;

    local procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line"): Boolean
    begin
        exit(HasLegacyPurchaseEvidence(Source, TempOriginalInventory, TempOriginalShipments, TempOriginalTransfers));
    end;

    local procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line Archive"): Boolean
    begin
        exit(HasLegacyPurchaseEvidence(Source, TempOriginalInventory, TempOriginalShipments, TempOriginalTransfers));
    end;

    internal procedure HasLegacyPurchaseEvidence(Archive: Record "Purchase Line Archive"; var TempInventorySource: Record "Item Ledger Entry" temporary; var TempShipmentSource: Record "Transfer Shipment Line" temporary; var TempTransferSource: Record "Transfer Line" temporary): Boolean
    var
        Source: Record "Purchase Line";
        ArchivedHeader: Record "Purchase Header Archive";
    begin
        Source."Document Type" := Archive."Document Type";
        Source."Document No." := Archive."Document No.";
        Source."Line No." := Archive."Line No.";
        Source."Prod. Order No." := Archive."Prod. Order No.";
        Source."Prod. Order Line No." := Archive."Prod. Order Line No.";
        Source."Routing Reference No." := Archive."Routing Reference No.";
        Source."Routing No." := Archive."Routing No.";
        Source."Operation No." := Archive."Operation No.";
        Source."Work Center No." := Archive."Work Center No.";
        Source."No." := Archive."No.";
        Source."Variant Code" := Archive."Variant Code";
        Source."WIP Item" := Archive."WIP Item";
        Source."Pricelist Cost" := Archive."Pricelist Cost";
        Source."UoM for Pricelist" := Archive."UoM for Pricelist";
        Source."Base UM Qty/Pricelist UM Qty" := Archive."Base UM Qty/Pricelist UM Qty";
        Source."Pricelist UM Qty/Base UM Qty" := Archive."Pricelist UM Qty/Base UM Qty";
        Source."Buy-from Vendor No." := Archive."Buy-from Vendor No.";
        if HasLegacyLineOrMovementEvidence(Source, TempInventorySource, TempShipmentSource, TempTransferSource) then
            exit(true);

        // A live header can belong to a later occurrence of the same order.
        if (Archive."Document Type" <> Archive."Document Type"::Order) or (Archive.Type <> Archive.Type::Item) or
           (Archive."Quantity Received" <> 0) or (Archive."Outstanding Quantity" = 0) or
           (Archive."Subc. Purchase Line Type" <> Archive."Subc. Purchase Line Type"::None) or Archive."Transfer WIP Item"
        then
            exit(false);
        if not ArchivedHeader.Get(Archive."Document Type", Archive."Document No.", Archive."Doc. No. Occurrence", Archive."Version No.") then
            exit(false);
        if ArchivedHeader."Subcontracting Location Code" = '' then
            exit(false);
        AssertRoutingCostOperation(Source, ArchivedHeader."Buy-from Vendor No.", Format(Archive.RecordId), true);
        exit(true);
    end;

    internal procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line"; var TempInventorySource: Record "Item Ledger Entry" temporary; var TempShipmentSource: Record "Transfer Shipment Line" temporary; var TempTransferSource: Record "Transfer Line" temporary): Boolean
    begin
        if HasLegacyLineOrMovementEvidence(Source, TempInventorySource, TempShipmentSource, TempTransferSource) then
            exit(true);
        exit(IsUnpostedLegacyOperation(Source));
    end;

    local procedure IsUnpostedLegacyOperation(Source: Record "Purchase Line"): Boolean
    var
        Header: Record "Purchase Header";
    begin
        // Routing-cost orders can have neutral price ratios. Never use a live header to claim an archive or posted history.
        if (Source."Document Type" <> Source."Document Type"::Order) or (Source.Type <> Source.Type::Item) or
           (Source."Quantity Received" <> 0) or (Source."Outstanding Quantity" = 0) or
           (Source."Subc. Purchase Line Type" <> Source."Subc. Purchase Line Type"::None) or Source."Transfer WIP Item"
        then
            exit(false);
        if not Header.Get(Source."Document Type", Source."Document No.") then
            exit(false);
        if Header."Subcontracting Location Code" = '' then
            exit(false);

        AssertRoutingCostOperation(Source, Header."Buy-from Vendor No.", Format(Source.RecordId), false);
        exit(true);
    end;

    local procedure AssertRoutingCostOperation(Source: Record "Purchase Line"; VendorNo: Code[20]; OriginalKey: Text; Archived: Boolean)
    var
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
    begin
        if not ProductionLine.Get(ProductionLine.Status::Released, Source."Prod. Order No.", Source."Prod. Order Line No.") then begin
            if not Archived then
                Error(ClassificationErr, OriginalKey);
            if not ProductionLine.Get(ProductionLine.Status::Finished, Source."Prod. Order No.", Source."Prod. Order Line No.") then
                Error(ClassificationErr, OriginalKey);
        end;
        if not Routing.Get(ProductionLine.Status, Source."Prod. Order No.", Source."Routing Reference No.", Source."Routing No.", Source."Operation No.") then
            Error(ClassificationErr, OriginalKey);
        if not WorkCenter.Get(Source."Work Center No.") then
            Error(ClassificationErr, OriginalKey);
        if (ProductionLine."Item No." <> Source."No.") or (ProductionLine."Variant Code" <> Source."Variant Code") or
           (ProductionLine."Routing No." <> Source."Routing No.") or (ProductionLine."Routing Reference No." <> Source."Routing Reference No.") or
           (Routing.Type <> Routing.Type::"Work Center") or (Routing."No." <> WorkCenter."No.") or Routing."WIP Item" or
           (WorkCenter."Subcontractor No." = '') or (WorkCenter."Subcontractor No." <> Source."Buy-from Vendor No.") or
           (VendorNo <> Source."Buy-from Vendor No.")
        then
            Error(ClassificationErr, OriginalKey);
    end;

    local procedure HasLegacyLineOrMovementEvidence(Source: Record "Purchase Line"; var TempInventorySource: Record "Item Ledger Entry" temporary; var TempShipmentSource: Record "Transfer Shipment Line" temporary; var TempTransferSource: Record "Transfer Line" temporary): Boolean
    var
        TempInventory: Record "Item Ledger Entry" temporary;
        TempShipment: Record "Transfer Shipment Line" temporary;
        TempTransfer: Record "Transfer Line" temporary;
    begin
        if Source."WIP Item" or (Source."Pricelist Cost" <> 0) or (Source."UoM for Pricelist" <> '') or
           ((Source."Base UM Qty/Pricelist UM Qty" <> 0) and (Source."Base UM Qty/Pricelist UM Qty" <> 1)) or
           ((Source."Pricelist UM Qty/Base UM Qty" <> 0) and (Source."Pricelist UM Qty/Base UM Qty" <> 1))
        then
            exit(true);
        TempShipment.Copy(TempShipmentSource, true);
        TempShipment.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        TempShipment.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        TempShipment.SetRange("Prod. Order No.", Source."Prod. Order No.");
        TempShipment.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        TempShipment.SetRange("Routing Reference No.", Source."Routing Reference No.");
        TempShipment.SetRange("Routing No.", Source."Routing No.");
        TempShipment.SetRange("Operation No.", Source."Operation No.");
        TempShipment.SetRange("Item No.", Source."No.");
        TempShipment.SetRange("Variant Code", Source."Variant Code");
        TempShipment.SetRange("Work Center No.", Source."Work Center No.");
        if not TempShipment.IsEmpty() then
            exit(true);
        TempTransfer.Copy(TempTransferSource, true);
        TempTransfer.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        TempTransfer.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        TempTransfer.SetRange("Prod. Order No.", Source."Prod. Order No.");
        TempTransfer.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        TempTransfer.SetRange("Routing Reference No.", Source."Routing Reference No.");
        TempTransfer.SetRange("Routing No.", Source."Routing No.");
        TempTransfer.SetRange("Operation No.", Source."Operation No.");
        TempTransfer.SetRange("Item No.", Source."No.");
        TempTransfer.SetRange("Variant Code", Source."Variant Code");
        TempTransfer.SetRange("Work Center No.", Source."Work Center No.");
        if not TempTransfer.IsEmpty() then
            exit(true);

        // Inventory has no legacy operation key. Use it only when all matching versions agree.
        TempInventory.Copy(TempInventorySource, true);
        TempInventory.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        TempInventory.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        TempInventory.SetRange("Prod. Order No.", Source."Prod. Order No.");
        TempInventory.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        TempInventory.SetRange("Item No.", Source."No.");
        TempInventory.SetRange("Variant Code", Source."Variant Code");
        if TempInventory.IsEmpty() then
            exit(false);
        AssertUniqueInventoryOperation(Source);
        exit(true);
    end;

    local procedure AssertUniqueInventoryOperation(Source: Record "Purchase Line")
    var
        CurrentLine: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
    begin
        if CurrentLine.Get(Source."Document Type", Source."Document No.", Source."Line No.") then
            if (CurrentLine."Prod. Order No." = Source."Prod. Order No.") and (CurrentLine."Prod. Order Line No." = Source."Prod. Order Line No.") and
               (CurrentLine."No." = Source."No.") and (CurrentLine."Variant Code" = Source."Variant Code") and
               ((CurrentLine."Routing No." <> Source."Routing No.") or (CurrentLine."Routing Reference No." <> Source."Routing Reference No.") or
                (CurrentLine."Operation No." <> Source."Operation No.") or (CurrentLine."Work Center No." <> Source."Work Center No.") or
                (CurrentLine."Buy-from Vendor No." <> Source."Buy-from Vendor No."))
            then
                Error(ClassificationErr, CurrentLine.RecordId);

        Archive.SetRange("Document Type", Source."Document Type");
        Archive.SetRange("Document No.", Source."Document No.");
        Archive.SetRange("Line No.", Source."Line No.");
        Archive.SetRange("Prod. Order No.", Source."Prod. Order No.");
        Archive.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        Archive.SetRange("No.", Source."No.");
        Archive.SetRange("Variant Code", Source."Variant Code");
        if Archive.FindSet() then
            repeat
                if (Archive."Routing No." <> Source."Routing No.") or (Archive."Routing Reference No." <> Source."Routing Reference No.") or
                   (Archive."Operation No." <> Source."Operation No.") or (Archive."Work Center No." <> Source."Work Center No.") or
                   (Archive."Buy-from Vendor No." <> Source."Buy-from Vendor No.")
                then
                    Error(ClassificationErr, Archive.RecordId);
            until Archive.Next() = 0;
    end;

    local procedure HasArchiveConflict(Source: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempArchive: Record "Purchase Line Archive" temporary;
    begin
        TempArchive.Copy(TempOriginalArchives, true);
        TempArchive.SetRange("Document Type", Source."Document Type");
        TempArchive.SetRange("Document No.", Source."Document No.");
        TempArchive.SetRange("Line No.", Source."Line No.");
        if TempArchive.FindSet() then
            repeat
                if (TempArchive.SystemCreatedAt = 0DT) or (TempArchive."WIP Item" <> Source."WIP Item") or
                   (TempArchive."No." <> Receipt."No.") or (TempArchive."Variant Code" <> Receipt."Variant Code") or
                   (TempArchive."Buy-from Vendor No." <> Receipt."Buy-from Vendor No.") or
                   (TempArchive."Prod. Order No." <> Receipt."Prod. Order No.") or
                   (TempArchive."Prod. Order Line No." <> Receipt."Prod. Order Line No.") or
                   (TempArchive."Routing Reference No." <> Receipt."Routing Reference No.") or
                   (TempArchive."Routing No." <> Receipt."Routing No.") or (TempArchive."Operation No." <> Receipt."Operation No.") or
                   (TempArchive."Work Center No." <> Receipt."Work Center No.")
                then
                    exit(true);
            until TempArchive.Next() = 0;
        exit(false);
    end;

    local procedure GetReceiptCapacity(Receipt: Record "Purch. Rcpt. Line"; var TempCapacity: Record "Capacity Ledger Entry" temporary): Boolean
    begin
        // Item Jnl.-Post Line returns the capacity entry number for subcontracting.
        // Entry numbers overlap across ledgers, so require the complete receipt tuple.
        if Receipt."Item Rcpt. Entry No." = 0 then
            exit(false);
        TempCapacity.Copy(TempOriginalCapacity, true);
        TempCapacity.Reset();
        FilterOutputTuple(TempCapacity, Receipt);
        TempCapacity.SetRange("Entry No.", Receipt."Item Rcpt. Entry No.");
        exit(TempCapacity.FindFirst());
    end;

    local procedure FilterOutput(var TempOutput: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempInventory: Record "Item Ledger Entry" temporary;
        TempReceiptCapacity: Record "Capacity Ledger Entry" temporary;
    begin
        FilterOutputTuple(TempOutput, Receipt);
        if GetReceiptCapacity(Receipt, TempReceiptCapacity) then begin
            TempOutput.SetRange("Item Register No.", TempReceiptCapacity."Item Register No.");
            exit(true);
        end;
        if Receipt."Item Rcpt. Entry No." <> 0 then begin
            TempInventory.Copy(TempOriginalInventory, true);
            if TempInventory.Get(Receipt."Item Rcpt. Entry No.") then begin
                // Non-final operations have no later inventory check to reject an unrelated register.
                if not InventoryMatchesReceipt(TempInventory, Receipt) then begin
                    TempOutput.SetRange("Entry No.", -1);
                    exit(false);
                end;
                TempOutput.SetRange("Item Register No.", TempInventory."Item Register No.");
            end else
                TempOutput.SetRange("Entry No.", -1);
        end;
        exit(true);
    end;

    local procedure FilterOutputTuple(var TempOutput: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line")
    begin
        TempOutput.SetRange("Order Type", TempOutput."Order Type"::Production);
        TempOutput.SetRange("Order No.", Receipt."Prod. Order No.");
        TempOutput.SetRange("Order Line No.", Receipt."Prod. Order Line No.");
        TempOutput.SetRange("Routing Reference No.", Receipt."Routing Reference No.");
        TempOutput.SetRange("Routing No.", Receipt."Routing No.");
        TempOutput.SetRange("Operation No.", Receipt."Operation No.");
        TempOutput.SetRange("Work Center No.", Receipt."Work Center No.");
        TempOutput.SetRange("Document No.", Receipt."Document No.");
        TempOutput.SetRange("Posting Date", Receipt."Posting Date");
        TempOutput.SetRange("Item No.", Receipt."No.");
        TempOutput.SetRange("Variant Code", Receipt."Variant Code");
        TempOutput.SetRange(Subcontracting, true);
        if Receipt.Quantity > 0 then
            TempOutput.SetFilter("Output Quantity", '>0')
        else
            if Receipt.Quantity < 0 then
                TempOutput.SetFilter("Output Quantity", '<0')
            else
                TempOutput.SetRange("Entry No.", -1);
    end;

    local procedure HasOutputConflict(var TempOutput: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line"; SourceWIP: Boolean): Boolean
    var
        TempCandidate: Record "Capacity Ledger Entry" temporary;
    begin
        TempCandidate.Copy(TempOriginalCapacity, true);
        TempCandidate.CopyFilters(TempOutput);
        if TempCandidate.FindSet() then
            repeat
                if ((TempCandidate."Subcontr. Purch. Order No." <> '') and
                    (TempCandidate."Subcontr. Purch. Order No." <> Receipt."Order No.")) or
                   ((TempCandidate."Subcontr. Purch. Order Line" <> 0) and
                    (TempCandidate."Subcontr. Purch. Order Line" <> Receipt."Order Line No.")) or
                   ((TempCandidate."Subcontractor No." <> '') and
                    (TempCandidate."Subcontractor No." <> Receipt."Buy-from Vendor No.")) or
                   (not SourceWIP and (TempCandidate."WIP Item Qty." <> 0))
                then
                    exit(true);
            until TempCandidate.Next() = 0;
        exit(false);
    end;

    local procedure AllInventoryOutputPresent(var TempOutput: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempCandidate: Record "Capacity Ledger Entry" temporary;
    begin
        TempCandidate.Copy(TempOriginalCapacity, true);
        TempCandidate.CopyFilters(TempOutput);
        if TempCandidate.FindSet() then
            repeat
                if not HasInventoryOutput(TempCandidate, Receipt) then
                    exit(false);
            until TempCandidate.Next() = 0;
        exit(true);
    end;

    local procedure HasCompetingReceipt(Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempCandidate: Record "Purch. Rcpt. Line" temporary;
        TempOwnInventory: Record "Item Ledger Entry" temporary;
        TempOtherInventory: Record "Item Ledger Entry" temporary;
    begin
        TempCandidate.Copy(TempOriginalReceipts, true);
        TempCandidate.SetRange(Type, TempCandidate.Type::Item);
        TempCandidate.SetRange("Document No.", Receipt."Document No.");
        TempCandidate.SetRange("Posting Date", Receipt."Posting Date");
        TempCandidate.SetRange("Prod. Order No.", Receipt."Prod. Order No.");
        TempCandidate.SetRange("Prod. Order Line No.", Receipt."Prod. Order Line No.");
        TempCandidate.SetRange("Routing Reference No.", Receipt."Routing Reference No.");
        TempCandidate.SetRange("Routing No.", Receipt."Routing No.");
        TempCandidate.SetRange("Operation No.", Receipt."Operation No.");
        TempCandidate.SetRange("Work Center No.", Receipt."Work Center No.");
        TempCandidate.SetRange("No.", Receipt."No.");
        TempCandidate.SetRange("Variant Code", Receipt."Variant Code");
        if Receipt.Quantity > 0 then
            TempCandidate.SetFilter(Quantity, '>0')
        else
            TempCandidate.SetFilter(Quantity, '<0');
        TempOwnInventory.Copy(TempOriginalInventory, true);
        TempOtherInventory.Copy(TempOriginalInventory, true);
        if TempCandidate.FindSet() then
            repeat
                if TempCandidate.SystemId <> Receipt.SystemId then begin
                    if not TempOwnInventory.Get(Receipt."Item Rcpt. Entry No.") then
                        exit(true);
                    if not TempOtherInventory.Get(TempCandidate."Item Rcpt. Entry No.") then
                        exit(true);
                    if not InventoryMatchesReceipt(TempOwnInventory, Receipt) or
                       not InventoryMatchesReceipt(TempOtherInventory, TempCandidate) or
                       (TempOwnInventory."Item Register No." = TempOtherInventory."Item Register No.")
                    then
                        exit(true);
                end;
            until TempCandidate.Next() = 0;
        exit(false);
    end;

    local procedure InventoryMatchesReceipt(Inventory: Record "Item Ledger Entry"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        TempReceiptCapacity: Record "Capacity Ledger Entry" temporary;
        MatchesProductionOutput: Boolean;
    begin
        if GetReceiptCapacity(Receipt, TempReceiptCapacity) then begin
            if Inventory."Item Register No." <> TempReceiptCapacity."Item Register No." then
                exit(false);
            MatchesProductionOutput := Inventory."Document No." = Receipt."Prod. Order No.";
        end;
        // A legacy receipt can reference inventory directly even when the capacity entry has the same number.
        if not MatchesProductionOutput then
            if (Inventory."Document No." <> Receipt."Document No.") or
               ((Receipt."Item Rcpt. Entry No." <> 0) and (Inventory."Entry No." <> Receipt."Item Rcpt. Entry No."))
            then
                exit(false);
        exit((Inventory."Item Register No." <> 0) and
            (Inventory."Order Type" = Inventory."Order Type"::Production) and
            (Inventory."Order No." = Receipt."Prod. Order No.") and (Inventory."Order Line No." = Receipt."Prod. Order Line No.") and
            (Inventory."Entry Type" = Inventory."Entry Type"::Output) and
            (Inventory."Item No." = Receipt."No.") and (Inventory."Variant Code" = Receipt."Variant Code") and
            (Inventory."Source Type" = Inventory."Source Type"::Vendor) and (Inventory."Source No." = Receipt."Buy-from Vendor No.") and
            (Inventory."Posting Date" = Receipt."Posting Date") and
            (((Inventory.Quantity > 0) and (Receipt.Quantity > 0)) or ((Inventory.Quantity < 0) and (Receipt.Quantity < 0))));
    end;

    local procedure InitCertificate(var TempCertificate: Record "Subc. WIP Record Provenance" temporary; TableID: Integer; RecordSystemId: Guid; DocumentNo: Code[20]; LineNo: Integer)
    begin
        Clear(TempCertificate);
        TempCertificate."Table ID" := TableID;
        TempCertificate."Record SystemId" := RecordSystemId;
        TempCertificate."Generation ID" := GenerationID;
        TempCertificate."Policy Version" := 1;
        TempCertificate."Document No." := DocumentNo;
        TempCertificate."Document Line No." := LineNo;
        TempCertificate."Evidence State" := TempCertificate."Evidence State"::Unproven;
    end;

    local procedure SetTuple(var Certificate: Record "Subc. WIP Record Provenance"; ProductionNo: Code[20]; LineNo: Integer; RoutingReference: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; ItemNo: Code[20]; VariantCode: Code[10]; WorkCenterNo: Code[20])
    begin
        Certificate."Prod. Order No." := ProductionNo;
        Certificate."Prod. Order Line No." := LineNo;
        Certificate."Routing Reference No." := RoutingReference;
        Certificate."Routing No." := RoutingNo;
        Certificate."Operation No." := OperationNo;
        Certificate."Item No." := ItemNo;
        Certificate."Variant Code" := VariantCode;
        Certificate."Work Center No." := WorkCenterNo;
    end;

    local procedure SetLegacyState(var Certificate: Record "Subc. WIP Record Provenance"; WIP: Boolean; Reason: Code[30])
    begin
        if WIP then
            Certificate."Evidence State" := Certificate."Evidence State"::LegacyWIP
        else
            Certificate."Evidence State" := Certificate."Evidence State"::LegacyNonWIP;
        Certificate."Evidence Code" := Reason;
        Certificate."Witness Table ID" := Certificate."Table ID";
        Certificate."Witness SystemId" := Certificate."Record SystemId";
    end;

    local procedure FinishCertificate(var TempCertificate: Record "Subc. WIP Record Provenance" temporary; CreatedAt: DateTime)
    var
        TempRetained: Record "Subc. WIP Record Provenance" temporary;
    begin
        if IsNullGuid(TempCertificate."Root ID") and (TempCertificate."Prod. Order No." <> '') then
            TempCertificate."Root ID" := ResolveRoot(TempCertificate, CreatedAt);
        TempRetained.Copy(TempOriginalCertificates, true);
        if TempRetained.Get(TempCertificate."Table ID", TempCertificate."Record SystemId") then begin
            if (TempRetained."Policy Version" <> 1) or (TempRetained."Generation ID" <> GenerationID) then
                RaiseVerificationError(CoverageErr);
            if SameIdentity(TempRetained, TempCertificate) and not RetainedReceiptContradicts(TempRetained) and
               (TempCertificate."Evidence State" = TempRetained."Evidence State")
            then
                TempCertificate := TempRetained
            else
                Error(RetainedConflictErr, TempCertificate."Table ID", TempCertificate."Record SystemId");
        end;
        TempExpectedRecords := TempCertificate;
        TempExpectedRecords.Insert(false);
    end;

    local procedure RetainedReceiptContradicts(Retained: Record "Subc. WIP Record Provenance"): Boolean
    var
        TempReceipt: Record "Purch. Rcpt. Line" temporary;
        TempReceiptCapacity: Record "Capacity Ledger Entry" temporary;
        TempCapacity: Record "Capacity Ledger Entry" temporary;
        TempWitness: Record "Capacity Ledger Entry" temporary;
        TempInventory: Record "Item Ledger Entry" temporary;
        TempArchive: Record "Purchase Line Archive" temporary;
        TempSource: Record "Purchase Line" temporary;
        TempHeader: Record "Purchase Header" temporary;
        TempParent: Record "Subc. WIP Record Provenance" temporary;
        TempExpectedParent: Record "Subc. WIP Record Provenance" temporary;
        LegacyWIP: Boolean;
        ReferencesCapacity: Boolean;
    begin
        if (Retained."Table ID" <> Database::"Purch. Rcpt. Line") or
           not (Retained."Evidence State" in [Retained."Evidence State"::Native, Retained."Evidence State"::LegacyNonWIP,
               Retained."Evidence State"::LegacyWIP])
        then
            exit(false);
        TempReceipt.Copy(TempOriginalReceipts, true);
        TempCapacity.Copy(TempOriginalCapacity, true);
        TempWitness.Copy(TempOriginalCapacity, true);
        TempInventory.Copy(TempOriginalInventory, true);
        TempArchive.Copy(TempOriginalArchives, true);
        TempSource.Copy(TempOriginalLines, true);
        TempHeader.Copy(TempOriginalHeaders, true);
        TempParent.Copy(TempOriginalCertificates, true);
        LegacyWIP := Retained."Evidence State" = Retained."Evidence State"::LegacyWIP;
        if not TempReceipt.GetBySystemId(Retained."Record SystemId") then
            exit(true);
        // Only the certified incarnation is a surviving parent; same-key replacements are unrelated.
        if Retained."Parent Table ID" = Database::"Purchase Line" then begin
            if TempParent.Get(Retained."Parent Table ID", Retained."Parent SystemId") then begin
                TempExpectedParent := TempParent;
                TempSource."Document Type" := TempSource."Document Type"::Order;
                TempExpectedParent."Document Type" := TempSource."Document Type".AsInteger();
                TempExpectedParent."Document No." := TempReceipt."Order No.";
                TempExpectedParent."Document Line No." := TempReceipt."Order Line No.";
                SetTuple(TempExpectedParent, TempReceipt."Prod. Order No.", TempReceipt."Prod. Order Line No.",
                    TempReceipt."Routing Reference No.", TempReceipt."Routing No.", TempReceipt."Operation No.",
                    TempReceipt."No.", TempReceipt."Variant Code", TempReceipt."Work Center No.");
                if not SameIdentity(TempParent, TempExpectedParent) or (TempParent."Evidence State" <> Retained."Evidence State") or
                   (TempParent."Root ID" <> Retained."Root ID") or (TempParent."Generation ID" <> Retained."Generation ID") or
                   (TempParent."Policy Version" <> Retained."Policy Version")
                then
                    exit(true);
            end;
            if TempSource.GetBySystemId(Retained."Parent SystemId") then
                if not PurchaseLineMatchesReceipt(TempSource, TempReceipt) or (TempSource."WIP Item" <> LegacyWIP) then
                    exit(true);
        end;
        if TempHeader.Get(TempHeader."Document Type"::Order, TempReceipt."Order No.") then
            if (TempHeader.SystemCreatedAt <> 0DT) and (TempHeader.SystemCreatedAt <= TempReceipt.SystemCreatedAt) then
                if TempHeader."Buy-from Vendor No." <> TempReceipt."Buy-from Vendor No." then
                    exit(true);
        ReferencesCapacity := GetReceiptCapacity(TempReceipt, TempReceiptCapacity);
        if Retained."Witness Table ID" = Database::"Capacity Ledger Entry" then
            if TempWitness.GetBySystemId(Retained."Witness SystemId") then begin
                FilterOutputTuple(TempCapacity, TempReceipt);
                TempCapacity.SetRange(SystemId, TempWitness.SystemId);
                if TempCapacity.IsEmpty() or HasOutputConflict(TempCapacity, TempReceipt, LegacyWIP) then
                    exit(true);
                if ReferencesCapacity then begin
                    if not HasInventoryOutput(TempWitness, TempReceipt) then
                        exit(true);
                end else
                    if TempInventory.Get(TempReceipt."Item Rcpt. Entry No.") then
                        if TempWitness."Last Output Line" and (TempWitness."Item Register No." <> TempInventory."Item Register No.") then
                            exit(true);
            end;
        if not ReferencesCapacity then
            if TempInventory.Get(TempReceipt."Item Rcpt. Entry No.") then
                if not InventoryMatchesReceipt(TempInventory, TempReceipt) then
                    exit(true);
        TempCapacity.Reset();
        FilterOutput(TempCapacity, TempReceipt);
        if HasOutputConflict(TempCapacity, TempReceipt, LegacyWIP) then
            exit(true);
        TempArchive.SetRange("Document Type", TempArchive."Document Type"::Order);
        TempArchive.SetRange("Document No.", TempReceipt."Order No.");
        TempArchive.SetRange("Line No.", TempReceipt."Order Line No.");
        if TempArchive.FindSet() then
            repeat
                if (TempArchive.Type <> TempArchive.Type::Item) or (TempArchive."WIP Item" <> LegacyWIP) or
                   (TempArchive."No." <> TempReceipt."No.") or (TempArchive."Variant Code" <> TempReceipt."Variant Code") or
                   (TempArchive."Buy-from Vendor No." <> TempReceipt."Buy-from Vendor No.") or
                   (TempArchive."Prod. Order No." <> TempReceipt."Prod. Order No.") or
                   (TempArchive."Prod. Order Line No." <> TempReceipt."Prod. Order Line No.") or
                   (TempArchive."Routing Reference No." <> TempReceipt."Routing Reference No.") or
                   (TempArchive."Routing No." <> TempReceipt."Routing No.") or (TempArchive."Operation No." <> TempReceipt."Operation No.") or
                   (TempArchive."Work Center No." <> TempReceipt."Work Center No.")
                then
                    exit(true);
            until TempArchive.Next() = 0;
        exit(false);
    end;

    local procedure SameIdentity(Left: Record "Subc. WIP Record Provenance"; Right: Record "Subc. WIP Record Provenance"): Boolean
    begin
        exit((Left."Document Type" = Right."Document Type") and (Left."Document No." = Right."Document No.") and
            (Left."Document Line No." = Right."Document Line No.") and
            (Left."Doc. No. Occurrence" = Right."Doc. No. Occurrence") and (Left."Version No." = Right."Version No.") and
            (Left."Prod. Order No." = Right."Prod. Order No.") and (Left."Prod. Order Line No." = Right."Prod. Order Line No.") and
            (Left."Routing Reference No." = Right."Routing Reference No.") and (Left."Routing No." = Right."Routing No.") and
            (Left."Operation No." = Right."Operation No.") and (Left."Item No." = Right."Item No.") and
            (Left."Variant Code" = Right."Variant Code") and (Left."Work Center No." = Right."Work Center No.") and
            (Left."Source Operation No." = Right."Source Operation No."));
    end;

    local procedure HasOriginalProduction(Certificate: Record "Subc. WIP Record Provenance"; CreatedAt: DateTime): Boolean
    var
        TempHeader: Record "Production Order" temporary;
        TempLine: Record "Prod. Order Line" temporary;
        Matches: Integer;
    begin
        TempHeader.Copy(TempOriginalProduction, true);
        TempLine.Copy(TempOriginalProductionLines, true);
        TempHeader.SetFilter(Status, '%1|%2', TempHeader.Status::Released, TempHeader.Status::Finished);
        TempHeader.SetRange("No.", Certificate."Prod. Order No.");
        if TempHeader.FindSet() then
            repeat
                if TempLine.Get(TempHeader.Status, TempHeader."No.", Certificate."Prod. Order Line No.") then
                    if (CreatedAt <> 0DT) and (TempHeader.SystemCreatedAt <> 0DT) and (TempLine.SystemCreatedAt <> 0DT) and
                       (TempHeader.SystemCreatedAt <= CreatedAt) and (TempLine.SystemCreatedAt <= CreatedAt) and
                       MatchesOriginalProductionItem(Certificate, TempLine, CreatedAt) and
                       (TempLine."Routing Reference No." = Certificate."Routing Reference No.") and
                       (TempLine."Routing No." = Certificate."Routing No.")
                    then
                        Matches += 1;
            until TempHeader.Next() = 0;
        exit(Matches = 1);
    end;

    local procedure ResolveRoot(Certificate: Record "Subc. WIP Record Provenance"; CreatedAt: DateTime): Guid
    var
        TempHeader: Record "Production Order" temporary;
        TempLine: Record "Prod. Order Line" temporary;
    begin
        if not HasOriginalProduction(Certificate, CreatedAt) then
            exit(ResolveDetachedRoot(Certificate));
        TempHeader.Copy(TempOriginalProduction, true);
        TempLine.Copy(TempOriginalProductionLines, true);
        TempHeader.SetFilter(Status, '%1|%2', TempHeader.Status::Released, TempHeader.Status::Finished);
        TempHeader.SetRange("No.", Certificate."Prod. Order No.");
        TempHeader.FindSet();
        repeat
            if TempLine.Get(TempHeader.Status, TempHeader."No.", Certificate."Prod. Order Line No.") then
                if (TempHeader.SystemCreatedAt <> 0DT) and (TempLine.SystemCreatedAt <> 0DT) and
                   (TempHeader.SystemCreatedAt <= CreatedAt) and (TempLine.SystemCreatedAt <= CreatedAt) and
                   MatchesOriginalProductionItem(Certificate, TempLine, CreatedAt) and
                   (TempLine."Routing Reference No." = Certificate."Routing Reference No.") and (TempLine."Routing No." = Certificate."Routing No.")
                then
                    exit(PlanRoot(TempHeader));
        until TempHeader.Next() = 0;
        RaiseVerificationError(CoverageErr);
    end;

    local procedure MatchesOriginalProductionItem(Certificate: Record "Subc. WIP Record Provenance"; ProductionLine: Record "Prod. Order Line"; CreatedAt: DateTime): Boolean
    var
        TempTransfer: Record "Transfer Line" temporary;
        TempShipment: Record "Transfer Shipment Line" temporary;
        TempReceipt: Record "Transfer Receipt Line" temporary;
        TempComponent: Record "Prod. Order Component" temporary;
        TempRouting: Record "Prod. Order Routing Line" temporary;
        ComponentLineNo: Integer;
    begin
        case Certificate."Table ID" of
            Database::"Transfer Line":
                begin
                    TempTransfer.Copy(TempOriginalTransfers, true);
                    if not TempTransfer.GetBySystemId(Certificate."Record SystemId") then
                        exit(false);
                    if not TempTransfer."WIP Item" then
                        ComponentLineNo := TempTransfer."Prod. Order Comp. Line No.";
                end;
            Database::"Transfer Shipment Line":
                begin
                    TempShipment.Copy(TempOriginalShipments, true);
                    if not TempShipment.GetBySystemId(Certificate."Record SystemId") then
                        exit(false);
                    if not TempShipment."WIP Item" then
                        ComponentLineNo := TempShipment."Prod. Order Comp. Line No.";
                end;
            Database::"Transfer Receipt Line":
                begin
                    TempReceipt.Copy(TempOriginalTransferReceipts, true);
                    if not TempReceipt.GetBySystemId(Certificate."Record SystemId") then
                        exit(false);
                    ComponentLineNo := TempReceipt."Prod. Order Comp. Line No.";
                end;
        end;
        if ComponentLineNo = 0 then
            exit((ProductionLine."Item No." = Certificate."Item No.") and
                (ProductionLine."Variant Code" = Certificate."Variant Code"));

        // A component transfer proves its exact original component, not the finished item or an item-only guess.
        TempComponent.Copy(TempOriginalComponents, true);
        if not TempComponent.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.", ComponentLineNo) then
            exit(false);
        if (TempComponent.SystemCreatedAt = 0DT) or (TempComponent.SystemCreatedAt > CreatedAt) or
           (TempComponent."Item No." <> Certificate."Item No.") or
           (TempComponent."Variant Code" <> Certificate."Variant Code")
        then
            exit(false);
        if TempComponent."Routing Link Code" = '' then
            exit(true);
        TempRouting.Copy(TempOriginalRoutings, true);
        if not TempRouting.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", Certificate."Routing Reference No.",
             Certificate."Routing No.", Certificate."Operation No.")
        then
            exit(false);
        exit(TempComponent."Routing Link Code" = TempRouting."Routing Link Code");
    end;

    local procedure ResolveDetachedRoot(Witness: Record "Subc. WIP Record Provenance"): Guid
    var
        TempState: Record "Subc. WIP Operation State" temporary;
        TempHeader: Record "Production Order" temporary;
    begin
        TempState.Copy(TempOriginalOperations, true);
        TempHeader.Copy(TempOriginalProduction, true);
        TempState.SetRange("Witness Table ID", Witness."Table ID");
        TempState.SetRange("Witness SystemId", Witness."Record SystemId");
        TempState.SetRange("Prod. Order Line No.", Witness."Prod. Order Line No.");
        if Witness."Prod. Order Line No." = 0 then
            TempState.SetRange(Scope, TempState.Scope::Root)
        else
            if Witness."Operation No." = '' then
                TempState.SetRange(Scope, TempState.Scope::Line)
            else
                TempState.SetRange(Scope, TempState.Scope::Exact);
        if (Witness."Prod. Order Line No." <> 0) and (Witness."Operation No." <> '') then begin
            TempState.SetRange("Routing Reference No.", Witness."Routing Reference No.");
            TempState.SetRange("Routing No.", Witness."Routing No.");
            TempState.SetRange("Operation No.", Witness."Operation No.");
        end else begin
            TempState.SetRange("Routing Reference No.", 0);
            TempState.SetRange("Routing No.", '');
            TempState.SetRange("Operation No.", '');
        end;
        TempState.SetRange("Item No.", Witness."Item No.");
        TempState.SetRange("Variant Code", Witness."Variant Code");
        TempState.SetRange("Work Center No.", Witness."Work Center No.");
        if TempState.Count() = 1 then begin
            TempState.FindFirst();
            TempHeader.SetRange("Subc. WIP Provenance Root", TempState."Root ID");
            if TempHeader.IsEmpty() then
                exit(TempState."Root ID");
        end;
        // A retained detached witness can stay detached, never attach to a replacement header.
        exit(CreateGuid());
    end;

    local procedure PlanRoot(Header: Record "Production Order"): Guid
    begin
        if TempExpectedRoots.Get(Header.Status, Header."No.") then
            exit(TempExpectedRoots."Subc. WIP Provenance Root");
        TempExpectedRoots := Header;
        if IsNullGuid(TempExpectedRoots."Subc. WIP Provenance Root") then
            TempExpectedRoots."Subc. WIP Provenance Root" := CreateGuid();
        TempExpectedRoots.Insert(false, true);
        exit(TempExpectedRoots."Subc. WIP Provenance Root");
    end;

    local procedure AssertClassification(ProductionNo: Code[20]; LineNo: Integer; RoutingReference: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; OriginalKey: Text): Enum "Subc. Purchase Line Type"
    var
        TempRouting: Record "Prod. Order Routing Line" temporary;
        TempLine: Record "Prod. Order Line" temporary;
        Matches: Integer;
        NextOperationNo: Code[30];
    begin
        TempRouting.Copy(TempOriginalRoutings, true);
        TempLine.Copy(TempOriginalProductionLines, true);
        TempRouting.SetFilter(Status, '%1|%2', TempRouting.Status::Released, TempRouting.Status::Finished);
        TempRouting.SetRange("Prod. Order No.", ProductionNo);
        TempRouting.SetRange("Routing Reference No.", RoutingReference);
        TempRouting.SetRange("Routing No.", RoutingNo);
        TempRouting.SetRange("Operation No.", OperationNo);
        if TempRouting.FindSet() then
            repeat
                if TempLine.Get(TempRouting.Status, ProductionNo, LineNo) then
                    if (TempLine."Routing Reference No." = RoutingReference) and (TempLine."Routing No." = RoutingNo) then begin
                        Matches += 1;
                        NextOperationNo := TempRouting."Next Operation No.";
                    end;
            until TempRouting.Next() = 0;
        if Matches <> 1 then
            Error(ClassificationErr, OriginalKey);
        if NextOperationNo = '' then
            exit("Subc. Purchase Line Type"::LastOperation);
        exit("Subc. Purchase Line Type"::NotLastOperation);
    end;

    local procedure CaptureExecution()
    var
        TempWitness: Record "Subc. WIP Record Provenance" temporary;
        ReceiptState: Enum "Subc. WIP Evidence State";
    begin
        TempOriginalCapacity.Reset();
        if TempOriginalCapacity.FindSet() then
            repeat
                if (TempOriginalCapacity."Order Type" = TempOriginalCapacity."Order Type"::Production) and
                   (IsSelectedProduction(TempOriginalCapacity."Order No.") or (TempOriginalCapacity."WIP Item Qty." <> 0) or
                    (TempOriginalCapacity."Subcontr. Purch. Order No." <> '') or (TempOriginalCapacity."Subcontr. Purch. Order Line" <> 0) or
                    (TempOriginalCapacity."Subcontractor No." <> ''))
                then begin
                    InitCertificate(TempWitness, Database::"Capacity Ledger Entry", TempOriginalCapacity.SystemId, TempOriginalCapacity."Document No.", 0);
                    SetTuple(TempWitness, TempOriginalCapacity."Order No.", TempOriginalCapacity."Order Line No.",
                        TempOriginalCapacity."Routing Reference No.", TempOriginalCapacity."Routing No.", TempOriginalCapacity."Operation No.",
                        TempOriginalCapacity."Item No.", TempOriginalCapacity."Variant Code", TempOriginalCapacity."Work Center No.");
                    TempWitness."Root ID" := ResolveRoot(TempWitness, TempOriginalCapacity.SystemCreatedAt);
                    ReceiptState := CapacityReceiptState(TempOriginalCapacity);
                    TempWitness."Evidence State" := ReceiptState;
                    AddOperation(TempWitness, true, (TempOriginalCapacity."WIP Item Qty." <> 0) or
                        (ReceiptState = ReceiptState::LegacyWIP),
                        (TempOriginalCapacity."WIP Item Qty." = 0) and (ReceiptState = ReceiptState::Unproven), 'CAPACITY-EXECUTION');
                    if not HasOriginalProduction(TempWitness, TempOriginalCapacity.SystemCreatedAt) then
                        CaptureUnlocatedWitness(TempWitness, TempOriginalCapacity.SystemCreatedAt, true, 'CAPACITY-IDENTITY-UNCERTAIN');
                end;

            until TempOriginalCapacity.Next() = 0;
        CaptureInventoryAndPending();
        CapturePlanningPending();
        TempOriginalProductionLines.Reset();
        if TempOriginalProductionLines.FindSet() then
            repeat
                if ((TempOriginalProductionLines."Finished Quantity" <> 0) or (TempOriginalProductionLines."Finished Qty. (Base)" <> 0)) and
                   HasPlannedRoot(TempOriginalProductionLines.Status, TempOriginalProductionLines."Prod. Order No.") and
                   not LineHasClassifiedOutput(TempOriginalProductionLines)
                then begin
                    InitCertificate(TempWitness, Database::"Prod. Order Line", TempOriginalProductionLines.SystemId, '', 0);
                    SetTuple(TempWitness, TempOriginalProductionLines."Prod. Order No.", TempOriginalProductionLines."Line No.",
                        TempOriginalProductionLines."Routing Reference No.", TempOriginalProductionLines."Routing No.", '',
                        TempOriginalProductionLines."Item No.", TempOriginalProductionLines."Variant Code", '');
                    TempOriginalProduction.Get(TempOriginalProductionLines.Status, TempOriginalProductionLines."Prod. Order No.");
                    TempWitness."Root ID" := PlanRoot(TempOriginalProduction);
                    AddOperation(TempWitness, true, false, true, 'FINISHED-LINE-UNCERTAIN');
                end;
            until TempOriginalProductionLines.Next() = 0;
    end;

    local procedure PlanCapabilityRoots()
    var
        TempLine: Record "Prod. Order Line" temporary;
        TempHeader: Record "Production Order" temporary;
        IgnoredRoot: Guid;
    begin
        TempLine.Copy(TempOriginalProductionLines, true);
        TempHeader.Copy(TempOriginalProduction, true);
        TempOriginalRoutings.Reset();
        TempOriginalRoutings.SetRange("WIP Item", true);
        if TempOriginalRoutings.FindSet() then
            repeat
                TempLine.SetRange(Status, TempOriginalRoutings.Status);
                TempLine.SetRange("Prod. Order No.", TempOriginalRoutings."Prod. Order No.");
                TempLine.SetRange("Routing Reference No.", TempOriginalRoutings."Routing Reference No.");
                TempLine.SetRange("Routing No.", TempOriginalRoutings."Routing No.");
                if TempLine.FindSet() then
                    repeat
                        if TempHeader.Get(TempLine.Status, TempLine."Prod. Order No.") then
                            IgnoredRoot := PlanRoot(TempHeader);
                    until TempLine.Next() = 0;
            until TempOriginalRoutings.Next() = 0;
        TempOriginalRoutings.Reset();
    end;

    local procedure IsSelectedProduction(ProductionNo: Code[20]): Boolean
    var
        TempHeader: Record "Production Order" temporary;
    begin
        TempHeader.Copy(TempExpectedRoots, true);
        TempHeader.SetRange("No.", ProductionNo);
        exit(not TempHeader.IsEmpty());
    end;

    local procedure CapacityReceiptState(Capacity: Record "Capacity Ledger Entry"): Enum "Subc. WIP Evidence State"
    var
        TempReceipt: Record "Purch. Rcpt. Line" temporary;
        TempOutput: Record "Capacity Ledger Entry" temporary;
        TempCertificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        TempReceipt.Copy(TempOriginalReceipts, true);
        TempOutput.Copy(TempOriginalCapacity, true);
        TempCertificate.Copy(TempExpectedRecords, true);
        TempReceipt.SetRange("Document No.", Capacity."Document No.");
        if TempReceipt.FindSet() then
            repeat
                TempOutput.Reset();
                FilterOutput(TempOutput, TempReceipt);
                TempOutput.SetRange("Entry No.", Capacity."Entry No.");
                if not TempOutput.IsEmpty() then
                    if TempCertificate.Get(Database::"Purch. Rcpt. Line", TempReceipt.SystemId) then
                        if TempCertificate."Evidence State" in [TempCertificate."Evidence State"::LegacyWIP,
                            TempCertificate."Evidence State"::LegacyNonWIP, TempCertificate."Evidence State"::Native]
                        then
                            exit(TempCertificate."Evidence State");
            until TempReceipt.Next() = 0;
        exit("Subc. WIP Evidence State"::Unproven);
    end;

    local procedure InventoryHasCapacityProof(Inventory: Record "Item Ledger Entry"): Boolean
    var
        TempCapacity: Record "Capacity Ledger Entry" temporary;
    begin
        TempCapacity.Copy(TempOriginalCapacity, true);
        TempCapacity.SetRange("Order Type", TempCapacity."Order Type"::Production);
        TempCapacity.SetRange("Order No.", Inventory."Order No.");
        TempCapacity.SetRange("Order Line No.", Inventory."Order Line No.");
        TempCapacity.SetRange("Item Register No.", Inventory."Item Register No.");
        if Inventory."Document No." <> Inventory."Order No." then
            TempCapacity.SetRange("Document No.", Inventory."Document No.");
        TempCapacity.SetRange("Posting Date", Inventory."Posting Date");
        TempCapacity.SetRange("Item No.", Inventory."Item No.");
        TempCapacity.SetRange("Variant Code", Inventory."Variant Code");
        TempCapacity.SetRange("Last Output Line", true);
        if Inventory.Quantity > 0 then
            TempCapacity.SetFilter("Output Quantity", '>0')
        else
            TempCapacity.SetFilter("Output Quantity", '<0');
        if TempCapacity.FindSet() then
            repeat
                if ((TempCapacity."WIP Item Qty." <> 0) and (TempCapacity."Document No." = Inventory."Document No.")) or
                   InventoryHasReceiptProof(Inventory, TempCapacity)
                then
                    exit(true);
            until TempCapacity.Next() = 0;
        exit(false);
    end;

    local procedure InventoryHasReceiptProof(Inventory: Record "Item Ledger Entry"; Capacity: Record "Capacity Ledger Entry"): Boolean
    var
        TempReceipt: Record "Purch. Rcpt. Line" temporary;
        TempOutput: Record "Capacity Ledger Entry" temporary;
        TempCertificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        TempReceipt.Copy(TempOriginalReceipts, true);
        TempOutput.Copy(TempOriginalCapacity, true);
        TempCertificate.Copy(TempExpectedRecords, true);
        TempReceipt.SetRange("Document No.", Capacity."Document No.");
        if TempReceipt.FindSet() then
            repeat
                if InventoryMatchesReceipt(Inventory, TempReceipt) then begin
                    TempOutput.Reset();
                    FilterOutput(TempOutput, TempReceipt);
                    TempOutput.SetRange("Entry No.", Capacity."Entry No.");
                    if not TempOutput.IsEmpty() then
                        if TempCertificate.Get(Database::"Purch. Rcpt. Line", TempReceipt.SystemId) then
                            if TempCertificate."Evidence State" in [TempCertificate."Evidence State"::LegacyWIP,
                                TempCertificate."Evidence State"::LegacyNonWIP, TempCertificate."Evidence State"::Native]
                            then
                                exit(true);
                end;
            until TempReceipt.Next() = 0;
        exit(false);
    end;

    local procedure LineHasClassifiedOutput(Line: Record "Prod. Order Line"): Boolean
    var
        TempInventory: Record "Item Ledger Entry" temporary;
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
        FinishedQuantity: Decimal;
        RoundingPrecision: Decimal;
    begin
        TempInventory.Copy(TempOriginalInventory, true);
        TempInventory.SetRange("Order Type", TempInventory."Order Type"::Production);
        TempInventory.SetRange("Order No.", Line."Prod. Order No.");
        TempInventory.SetRange("Order Line No.", Line."Line No.");
        TempInventory.SetRange("Entry Type", TempInventory."Entry Type"::Output);
        TempInventory.SetRange("Item No.", Line."Item No.");
        TempInventory.SetRange("Variant Code", Line."Variant Code");
        if not TempInventory.FindSet() then
            exit(false);
        repeat
            if not InventoryHasCapacityProof(TempInventory) then
                exit(false);
            FinishedQuantity += TempInventory.Quantity;
        until TempInventory.Next() = 0;
        RoundingPrecision := Line."Qty. Rounding Precision (Base)";
        if RoundingPrecision = 0 then
            RoundingPrecision := UnitOfMeasureManagement.QtyRndPrecision();
        exit(Round(FinishedQuantity - Line."Finished Qty. (Base)", RoundingPrecision) = 0);
    end;

    local procedure CaptureInventoryAndPending()
    var
        TempWitness: Record "Subc. WIP Record Provenance" temporary;
    begin
        TempOriginalInventory.Reset();
        if TempOriginalInventory.FindSet() then
            repeat
                if (TempOriginalInventory."Order Type" = TempOriginalInventory."Order Type"::Production) and
                   (TempOriginalInventory."Entry Type" = TempOriginalInventory."Entry Type"::Output) and
                   IsSelectedProduction(TempOriginalInventory."Order No.") and not InventoryHasCapacityProof(TempOriginalInventory)
                then begin
                    InitCertificate(TempWitness, Database::"Item Ledger Entry", TempOriginalInventory.SystemId, TempOriginalInventory."Document No.", 0);
                    SetTuple(TempWitness, TempOriginalInventory."Order No.", TempOriginalInventory."Order Line No.", 0, '', '',
                        TempOriginalInventory."Item No.", TempOriginalInventory."Variant Code", '');
                    CaptureUnlocatedWitness(TempWitness, TempOriginalInventory.SystemCreatedAt, true, 'OUTPUT-LINE-UNCERTAIN');
                end;
            until TempOriginalInventory.Next() = 0;
        TempOriginalJournals.Reset();
        if TempOriginalJournals.FindSet() then
            repeat
                if (TempOriginalJournals."Order Type" = TempOriginalJournals."Order Type"::Production) and
                   IsSelectedProduction(TempOriginalJournals."Order No.")
                then begin
                    InitCertificate(TempWitness, Database::"Item Journal Line", TempOriginalJournals.SystemId, TempOriginalJournals."Document No.", 0);
                    SetTuple(TempWitness, TempOriginalJournals."Order No.", TempOriginalJournals."Order Line No.",
                        TempOriginalJournals."Routing Reference No.", TempOriginalJournals."Routing No.", TempOriginalJournals."Operation No.",
                        TempOriginalJournals."Item No.", TempOriginalJournals."Variant Code", TempOriginalJournals."Work Center No.");
                    CaptureUnlocatedWitness(TempWitness, TempOriginalJournals.SystemCreatedAt, false, 'JOURNAL-PENDING');
                end;
            until TempOriginalJournals.Next() = 0;
    end;

    local procedure CaptureUnlocatedWitness(Witness: Record "Subc. WIP Record Provenance"; CreatedAt: DateTime; Executed: Boolean; Reason: Code[30])
    var
        TempHeader: Record "Production Order" temporary;
        TempLine: Record "Prod. Order Line" temporary;
        OriginalLineNo: Integer;
        OriginalOperationNo: Code[10];
    begin
        TempHeader.Copy(TempOriginalProduction, true);
        TempLine.Copy(TempOriginalProductionLines, true);
        TempHeader.SetRange("No.", Witness."Prod. Order No.");
        OriginalLineNo := Witness."Prod. Order Line No.";
        OriginalOperationNo := Witness."Operation No.";
        if TempHeader.FindSet() then
            repeat
                Witness."Prod. Order Line No." := OriginalLineNo;
                Witness."Operation No." := OriginalOperationNo;
                if (CreatedAt <> 0DT) and (TempHeader.SystemCreatedAt <> 0DT) and (TempHeader.SystemCreatedAt <= CreatedAt) then
                    if TempLine.Get(TempHeader.Status, TempHeader."No.", Witness."Prod. Order Line No.") then begin
                        if (TempLine.SystemCreatedAt <> 0DT) and (TempLine.SystemCreatedAt <= CreatedAt) and
                           MatchesOriginalProductionItem(Witness, TempLine, CreatedAt)
                        then begin
                            Witness."Root ID" := PlanRoot(TempHeader);
                            if (TempLine."Routing Reference No." <> Witness."Routing Reference No.") or
                               (TempLine."Routing No." <> Witness."Routing No.")
                            then
                                Witness."Operation No." := '';
                            AddOperation(Witness, Executed, false, true, Reason);
                        end else begin
                            Witness."Root ID" := PlanRoot(TempHeader);
                            Witness."Prod. Order Line No." := 0;
                            AddOperation(Witness, Executed, false, true, Reason);
                        end;
                    end else begin
                        Witness."Root ID" := PlanRoot(TempHeader);
                        Witness."Prod. Order Line No." := 0;
                        AddOperation(Witness, Executed, false, true, Reason);
                    end;
            until TempHeader.Next() = 0;
    end;

    local procedure AddOperation(Witness: Record "Subc. WIP Record Provenance"; Executed: Boolean; LegacyWIP: Boolean; Unproven: Boolean; Reason: Code[30])
    var
        TempState: Record "Subc. WIP Operation State" temporary;
    begin
        if IsNullGuid(Witness."Root ID") then
            exit;
        TempState."Root ID" := Witness."Root ID";
        TempState.Scope := TempState.Scope::Exact;
        TempState."Prod. Order Line No." := Witness."Prod. Order Line No.";
        TempState."Routing Reference No." := Witness."Routing Reference No.";
        TempState."Routing No." := Witness."Routing No.";
        TempState."Operation No." := Witness."Operation No.";
        if TempState."Prod. Order Line No." = 0 then
            TempState.Scope := TempState.Scope::Root
        else
            if TempState."Operation No." = '' then
                TempState.Scope := TempState.Scope::Line;
        if TempState.Scope <> TempState.Scope::Exact then begin
            TempState."Routing Reference No." := 0;
            TempState."Routing No." := '';
            TempState."Operation No." := '';
            Unproven := true;
        end;
        if not TempExpectedOperations.Get(TempState."Root ID", TempState.Scope, TempState."Prod. Order Line No.",
             TempState."Routing Reference No.", TempState."Routing No.", TempState."Operation No.")
        then begin
            TempExpectedOperations := TempState;
            TempExpectedOperations."Generation ID" := GenerationID;
            TempExpectedOperations."Policy Version" := 1;
            TempExpectedOperations."Item No." := Witness."Item No.";
            TempExpectedOperations."Variant Code" := Witness."Variant Code";
            TempExpectedOperations."Work Center No." := Witness."Work Center No.";
            SetOriginalOperationItem(TempExpectedOperations);
            TempExpectedOperations.Insert(false);
        end;
        TempExpectedOperations."Has Execution" := TempExpectedOperations."Has Execution" or Executed;
        TempExpectedOperations."Has Legacy WIP" := TempExpectedOperations."Has Legacy WIP" or (Executed and LegacyWIP);
        TempExpectedOperations."Has Legacy Non-WIP" := TempExpectedOperations."Has Legacy Non-WIP" or
            (Executed and not LegacyWIP and not Unproven and (Witness."Evidence State" <> Witness."Evidence State"::Native));
        TempExpectedOperations."Has Unproven History" := TempExpectedOperations."Has Unproven History" or Unproven;
        TempExpectedOperations."Evidence Code" := Reason;
        TempExpectedOperations."Witness Table ID" := Witness."Table ID";
        TempExpectedOperations."Witness SystemId" := Witness."Record SystemId";
        TempExpectedOperations.Modify(false);
    end;

    local procedure SetOriginalOperationItem(var TempState: Record "Subc. WIP Operation State" temporary)
    var
        TempRoot: Record "Production Order" temporary;
        TempLine: Record "Prod. Order Line" temporary;
    begin
        if TempState.Scope <> TempState.Scope::Exact then
            exit;
        TempRoot.Copy(TempExpectedRoots, true);
        TempRoot.Reset();
        // This lookup is in the frozen temporary root map, not the physical production table.
#pragma warning disable AA0210
        TempRoot.SetRange("Subc. WIP Provenance Root", TempState."Root ID");
#pragma warning restore AA0210
        if TempRoot.Count() <> 1 then
            exit;
        TempRoot.FindFirst();
        TempLine.Copy(TempOriginalProductionLines, true);
        if not TempLine.Get(TempRoot.Status, TempRoot."No.", TempState."Prod. Order Line No.") then
            exit;
        if (TempLine."Routing Reference No." <> TempState."Routing Reference No.") or
           (TempLine."Routing No." <> TempState."Routing No.")
        then
            exit;
        // A component certificate identifies the transferred item, not the protected finished-item topology.
        TempState."Item No." := TempLine."Item No.";
        TempState."Variant Code" := TempLine."Variant Code";
    end;

    local procedure CaptureUnusedCapability()
    var
        TempLine: Record "Prod. Order Line" temporary;
        TempHeader: Record "Production Order" temporary;
        TempWitness: Record "Subc. WIP Record Provenance" temporary;
        RootID: Guid;
        HasActivity: Boolean;
    begin
        TempLine.Copy(TempOriginalProductionLines, true);
        TempHeader.Copy(TempOriginalProduction, true);
        TempOriginalRoutings.Reset();
        if TempOriginalRoutings.FindSet() then
            repeat
                TempLine.Reset();
                TempLine.SetRange(Status, TempOriginalRoutings.Status);
                TempLine.SetRange("Prod. Order No.", TempOriginalRoutings."Prod. Order No.");
                TempLine.SetRange("Routing Reference No.", TempOriginalRoutings."Routing Reference No.");
                TempLine.SetRange("Routing No.", TempOriginalRoutings."Routing No.");
                if TempLine.FindSet() then
                    repeat
                        if TempOriginalRoutings."WIP Item" or HasPlannedRoot(TempLine.Status, TempLine."Prod. Order No.") then begin
                            TempHeader.Get(TempLine.Status, TempLine."Prod. Order No.");
                            RootID := PlanRoot(TempHeader);
                            if not TempExpectedOperations.Get(RootID, TempExpectedOperations.Scope::Exact, TempLine."Line No.",
                                TempLine."Routing Reference No.", TempLine."Routing No.", TempOriginalRoutings."Operation No.")
                            then begin
                                InitCertificate(TempWitness, Database::"Prod. Order Routing Line", TempOriginalRoutings.SystemId, '', 0);
                                SetTuple(TempWitness, TempLine."Prod. Order No.", TempLine."Line No.", TempLine."Routing Reference No.",
                                    TempLine."Routing No.", TempOriginalRoutings."Operation No.", TempLine."Item No.", TempLine."Variant Code",
                                    TempOriginalRoutings."No.");
                                TempWitness."Root ID" := RootID;
                                AddOperation(TempWitness, false, false, false, 'ORIGINAL-UNUSED');
                                TempExpectedOperations."Unused Capability at Capture" := TempOriginalRoutings."WIP Item" and
                                    not HasBroaderUncertainty(RootID, TempLine."Line No.");
                                if RoutingActivity.Get(TempOriginalRoutings.SystemId, HasActivity) then
                                    if HasActivity and HasCurrentRoutingWitness(TempHeader, TempLine, TempOriginalRoutings) then begin
                                        TempExpectedOperations."Unused Capability at Capture" := false;
                                        TempExpectedOperations."Has Execution" := true;
                                        TempExpectedOperations."Has Unproven History" := true;
                                        TempExpectedOperations."Evidence Code" := 'ROUTING-OUTPUT-UNCERTAIN';
                                    end;
                            end;

                            TempExpectedOperations."Routing Link Code" := TempOriginalRoutings."Routing Link Code";
                            TempExpectedOperations."Previous Operation No." := TempOriginalRoutings."Previous Operation No.";
                            TempExpectedOperations."Next Operation No." := TempOriginalRoutings."Next Operation No.";
                            TempExpectedOperations.Modify(false);
                        end;
                    until TempLine.Next() = 0;
            until TempOriginalRoutings.Next() = 0;
    end;

    local procedure HasCurrentRoutingWitness(Header: Record "Production Order"; Line: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"): Boolean
    var
        TempCapacity: Record "Capacity Ledger Entry" temporary;
    begin
        TempCapacity.Copy(TempOriginalCapacity, true);
        TempCapacity.SetRange("Order Type", TempCapacity."Order Type"::Production);
        TempCapacity.SetRange("Order No.", Header."No.");
        TempCapacity.SetRange("Order Line No.", Line."Line No.");
        TempCapacity.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        TempCapacity.SetRange("Routing No.", Routing."Routing No.");
        TempCapacity.SetRange("Operation No.", Routing."Operation No.");
        TempCapacity.SetFilter(SystemCreatedAt, '>=%1', Header.SystemCreatedAt);
        exit(not TempCapacity.IsEmpty());
    end;

    local procedure HasPlannedRoot(Status: Enum "Production Order Status"; ProductionNo: Code[20]): Boolean
    var
        TempHeader: Record "Production Order" temporary;
    begin
        TempHeader.Copy(TempExpectedRoots, true);
        exit(TempHeader.Get(Status, ProductionNo));
    end;

    local procedure HasBroaderUncertainty(RootID: Guid; LineNo: Integer): Boolean
    var
        TempState: Record "Subc. WIP Operation State" temporary;
    begin
        TempState.Copy(TempExpectedOperations, true);
        if TempState.Get(RootID, TempState.Scope::Root, 0, 0, '', '') then
            exit(true);
        exit(TempState.Get(RootID, TempState.Scope::Line, LineNo, 0, '', ''));
    end;

    local procedure CapturePlanningPending()
    var
        TempPlanning: Record "Planning Routing Line" temporary;
        TempLine: Record "Prod. Order Line" temporary;
        TempHeader: Record "Production Order" temporary;
        TempWitness: Record "Subc. WIP Record Provenance" temporary;
    begin
        TempPlanning.Copy(TempOriginalPlanning, true);
        TempLine.Copy(TempOriginalProductionLines, true);
        TempHeader.Copy(TempOriginalProduction, true);
        TempOriginalRequisition.Reset();
        TempOriginalRequisition.SetRange("Ref. Order Type", TempOriginalRequisition."Ref. Order Type"::"Prod. Order");
        if TempOriginalRequisition.FindSet() then
            repeat
                if HasPlannedRoot(TempOriginalRequisition."Ref. Order Status", TempOriginalRequisition."Ref. Order No.") then begin
                    TempHeader.Get(TempOriginalRequisition."Ref. Order Status", TempOriginalRequisition."Ref. Order No.");
                    TempPlanning.SetRange("Worksheet Template Name", TempOriginalRequisition."Worksheet Template Name");
                    TempPlanning.SetRange("Worksheet Batch Name", TempOriginalRequisition."Journal Batch Name");
                    TempPlanning.SetRange("Worksheet Line No.", TempOriginalRequisition."Line No.");
                    if TempPlanning.FindSet() then
                        repeat
                            InitCertificate(TempWitness, Database::"Planning Routing Line", TempPlanning.SystemId, '', 0);
                            TempWitness."Root ID" := PlanRoot(TempHeader);
                            TempWitness."Prod. Order No." := TempHeader."No.";
                            if TempLine.Get(TempHeader.Status, TempHeader."No.", TempOriginalRequisition."Ref. Line No.") then begin
                                SetTuple(TempWitness, TempHeader."No.", TempLine."Line No.", TempLine."Routing Reference No.",
                                    TempLine."Routing No.", TempPlanning."Operation No.", TempLine."Item No.", TempLine."Variant Code", TempPlanning."Work Center No.");
                                if (TempLine."Routing Reference No." <> TempOriginalRequisition."Routing Reference No.") or
                                   (TempLine."Item No." <> TempOriginalRequisition."No.") or
                                   (TempLine."Variant Code" <> TempOriginalRequisition."Variant Code")
                                then
                                    TempWitness."Operation No." := '';
                            end;
                            AddOperation(TempWitness, false, false, true, 'PLANNING-PENDING');
                        until TempPlanning.Next() = 0;
                end;
            until TempOriginalRequisition.Next() = 0;
        TempOriginalRequisition.Reset();
    end;

    local procedure VerifyUnchanged(Original: Variant)
    var
        Expected: RecordRef;
        Actual: RecordRef;
        ExpectedField: FieldRef;
        ActualField: FieldRef;
        FieldIndex: Integer;
    begin
        Expected.GetTable(Original);
        Expected.Reset();
        Actual.Open(Expected.Number);
        if Actual.Count() <> Expected.Count() then
            RaiseVerificationError(CoverageErr);
        if Expected.FindSet() then
            repeat
                if not Actual.Get(Expected.RecordId) then
                    RaiseVerificationError(CoverageErr);
                if Format(Actual.Field(Actual.SystemIdNo).Value, 0, 9) <>
                   Format(Expected.Field(Expected.SystemIdNo).Value, 0, 9)
                then
                    RaiseVerificationError(CoverageErr);
                for FieldIndex := 1 to Expected.FieldCount do begin
                    ExpectedField := Expected.FieldIndex(FieldIndex);
                    if (ExpectedField.Class = FieldClass::Normal) and (ExpectedField.Number < 2000000000) then begin
                        ActualField := Actual.Field(ExpectedField.Number);
                        if Format(ExpectedField.Value, 0, 9) <> Format(ActualField.Value, 0, 9) then
                            RaiseVerificationError(StrSubstNo(OriginalChangedErr, Expected.RecordId, ExpectedField.Name));
                    end;
                end;
            until Expected.Next() = 0;
        Actual.Close();
    end;

    local procedure RaiseVerificationError(Diagnostic: Text)
    var
        VerificationError: ErrorInfo;
    begin
        VerificationError := ErrorInfo.Create(Diagnostic, false);
        VerificationError.ErrorType := ErrorType::Internal;
        VerificationError.DataClassification := DataClassification::CustomerContent;
        Error(VerificationError);
    end;

    local procedure RequireFrozen()
    begin
        if not Frozen or (CaptureCompany <> CompanyName()) or IsNullGuid(GenerationID) then
            Error(LifecycleErr);
    end;

    local procedure RequireStarted()
    begin
        RequireFrozen();
        if not Started then
            Error(LifecycleErr);
    end;

    var
        TempOriginalReceipts: Record "Purch. Rcpt. Line" temporary;
        TempOriginalHeaders: Record "Purchase Header" temporary;
        TempOriginalLines: Record "Purchase Line" temporary;
        TempOriginalArchives: Record "Purchase Line Archive" temporary;
        TempOriginalArchiveHeaders: Record "Purchase Header Archive" temporary;
        TempOriginalProduction: Record "Production Order" temporary;
        TempOriginalProductionLines: Record "Prod. Order Line" temporary;
        TempOriginalComponents: Record "Prod. Order Component" temporary;
        TempOriginalRoutings: Record "Prod. Order Routing Line" temporary;
        TempOriginalWorkCenters: Record "Work Center" temporary;
        TempOriginalCapacity: Record "Capacity Ledger Entry" temporary;
        TempOriginalInventory: Record "Item Ledger Entry" temporary;
        TempOriginalTransfers: Record "Transfer Line" temporary;
        TempOriginalShipments: Record "Transfer Shipment Line" temporary;
        TempOriginalTransferReceipts: Record "Transfer Receipt Line" temporary;
        TempOriginalJournals: Record "Item Journal Line" temporary;
        TempOriginalPlanning: Record "Planning Routing Line" temporary;
        TempOriginalRequisition: Record "Requisition Line" temporary;
        TempOriginalCertificates: Record "Subc. WIP Record Provenance" temporary;
        TempOriginalOperations: Record "Subc. WIP Operation State" temporary;
        TempMappedJournals: Record "Item Journal Line" temporary;
        TempMappedPlanning: Record "Planning Routing Line" temporary;
        TempMappedRequisition: Record "Requisition Line" temporary;
        TempMappedShipments: Record "Transfer Shipment Line" temporary;
        TempMappedTransferReceipts: Record "Transfer Receipt Line" temporary;
        TempMappedArchives: Record "Purchase Line Archive" temporary;
        TempMappedArchiveHeaders: Record "Purchase Header Archive" temporary;
        TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary;
        TempExpectedTombstones: Record "Subc. WIP Record Provenance" temporary;
        TempExpectedOperations: Record "Subc. WIP Operation State" temporary;
        TempExpectedRoots: Record "Production Order" temporary;
        TempExpectedProduction: Record "Production Order" temporary;
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
        Task2Planned: Boolean;
        TransientsPlanned: Boolean;
        GenerationID: Guid;
        CaptureCompany: Text;
        Frozen: Boolean;
        Started: Boolean;
        AlreadyComplete: Boolean;
        RoutingActivity: Dictionary of [Guid, Boolean];
        LifecycleErr: Label 'Original WIP capture requires a fresh locked legacy-enabled migration attempt.';
        CoverageErr: Label 'Original WIP assessment coverage or identity changed during migration.';
        ClassificationErr: Label 'Required historical purchase operation classification cannot be resolved uniquely for %1.', Comment = '%1 = Original record key';
        RetainedConflictErr: Label 'Retained WIP certificate conflicts with original evidence for %1/%2.', Comment = '%1 = Table ID, %2 = Record SystemId';
        OriginalChangedErr: Label 'Original WIP input %1 changed in protected field %2.', Comment = '%1 = Record key, %2 = Field name';
}
#endif
