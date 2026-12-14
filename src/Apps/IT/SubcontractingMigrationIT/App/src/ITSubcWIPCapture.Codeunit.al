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
    EventSubscriberInstance = Manual;
    Permissions = tabledata "Purch. Rcpt. Line" = r,
                  tabledata "Purchase Header" = r,
                  tabledata "Purchase Line" = r,
                  tabledata "Purchase Header Archive" = r,
                  tabledata "Purchase Line Archive" = r,
                  tabledata "Production Order" = r,
                  tabledata "Prod. Order Line" = r,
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
    ObsoleteTag = '28.0';

    internal procedure CaptureOriginals()
    var
        Receipts: Record "Purch. Rcpt. Line";
        Headers: Record "Purchase Header";
        Lines: Record "Purchase Line";
        Archives: Record "Purchase Line Archive";
        ArchiveHeaders: Record "Purchase Header Archive";
        Production: Record "Production Order";
        ProductionLines: Record "Prod. Order Line";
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
                OriginalReceipts := Receipts;
                OriginalReceipts.Insert(false, true);
            until Receipts.Next() = 0;
        if Headers.FindSet() then
            repeat
                OriginalHeaders := Headers;
                OriginalHeaders.Insert(false, true);
            until Headers.Next() = 0;
        if Lines.FindSet() then
            repeat
                OriginalLines := Lines;
                OriginalLines.Insert(false, true);
            until Lines.Next() = 0;
        if Archives.FindSet() then
            repeat
                OriginalArchives := Archives;
                OriginalArchives.Insert(false, true);
            until Archives.Next() = 0;
        if ArchiveHeaders.FindSet() then
            repeat
                OriginalArchiveHeaders := ArchiveHeaders;
                OriginalArchiveHeaders.Insert(false, true);
            until ArchiveHeaders.Next() = 0;
        if Production.FindSet() then
            repeat
                OriginalProduction := Production;
                OriginalProduction.Insert(false, true);
            until Production.Next() = 0;
        if ProductionLines.FindSet() then
            repeat
                OriginalProductionLines := ProductionLines;
                OriginalProductionLines.Insert(false, true);
            until ProductionLines.Next() = 0;
        if WorkCenters.FindSet() then
            repeat
                OriginalWorkCenters := WorkCenters;
                OriginalWorkCenters.Insert(false, true);
            until WorkCenters.Next() = 0;
        if Routings.FindSet() then
            repeat
                Routings.CalcFields("Posted Output Quantity", "Posted Scrap Quantity", "Posted Run Time", "Posted Setup Time");
                RoutingActivity.Add(Routings.SystemId,
                    (Routings."Posted Output Quantity" <> 0) or (Routings."Posted Scrap Quantity" <> 0) or
                    (Routings."Posted Run Time" <> 0) or (Routings."Posted Setup Time" <> 0));
                OriginalRoutings := Routings;
                OriginalRoutings.Insert(false, true);
            until Routings.Next() = 0;
        if Capacity.FindSet() then
            repeat
                OriginalCapacity := Capacity;
                OriginalCapacity.Insert(false, true);
            until Capacity.Next() = 0;
        CapturePurchaseWitnesses();
        if TransferReceipts.FindSet() then
            repeat
                OriginalTransferReceipts := TransferReceipts;
                OriginalTransferReceipts.Insert(false, true);
            until TransferReceipts.Next() = 0;
        if Journals.FindSet() then
            repeat
                OriginalJournals := Journals;
                OriginalJournals.Insert(false, true);
            until Journals.Next() = 0;
        if Planning.FindSet() then
            repeat
                OriginalPlanning := Planning;
                OriginalPlanning.Insert(false, true);
            until Planning.Next() = 0;
        if Requisition.FindSet() then
            repeat
                OriginalRequisition := Requisition;
                OriginalRequisition.Insert(false, true);
            until Requisition.Next() = 0;
        if Certificates.FindSet() then
            repeat
                OriginalCertificates := Certificates;
                OriginalCertificates.Insert(false, true);
            until Certificates.Next() = 0;
        if Operations.FindSet() then
            repeat
                OriginalOperations := Operations;
                OriginalOperations.Insert(false, true);
                if (Operations."Generation ID" <> GenerationID) or (Operations."Policy Version" <> 1) then
                    Error(CoverageErr);
                ExpectedOperations := Operations;
                ExpectedOperations.Insert(false, true);
            until Operations.Next() = 0;
        CaptureDocuments();
        CaptureReceipts();
        PlanCapabilityRoots();
        CaptureExecution();
        CaptureUnusedCapability();
        OriginalCertificates.Reset();
        if OriginalCertificates.FindSet() then
            repeat
                if not ExpectedRecords.Get(OriginalCertificates."Table ID", OriginalCertificates."Record SystemId") then begin
                    if (OriginalCertificates."Generation ID" <> GenerationID) or (OriginalCertificates."Policy Version" <> 1) then
                        Error(CoverageErr);
                    ExpectedRecords := OriginalCertificates;
                    ExpectedRecords.Insert(false, true);
                end;
            until OriginalCertificates.Next() = 0;
        FreezeTombstones();
        FreezeProductionHeaders();
        Frozen := true;
    end;

    local procedure FreezeTombstones()
    var
        Certificate: Record "Subc. WIP Record Provenance" temporary;
        Source: Record "Purchase Line" temporary;
    begin
        Certificate.Copy(OriginalCertificates, true);
        Source.Copy(OriginalLines, true);
        Certificate.SetRange("Table ID", Database::"Purchase Line");
        if Certificate.FindSet() then
            repeat
                if not Source.GetBySystemId(Certificate."Record SystemId") then begin
                    ExpectedTombstones := Certificate;
                    ExpectedTombstones.Insert(false, true);
                    Manager.AssertCapturedTombstone(ExpectedTombstones, ExpectedRecords);
                end;
            until Certificate.Next() = 0;
    end;

    local procedure FreezeProductionHeaders()
    begin
        // Expand identity coverage only after all evidence/operation selection has finished.
        // ExpectedRoots also drives selection during capture; ordinary identities are not evidence.
        OriginalProduction.Reset();
        if OriginalProduction.FindSet() then
            repeat
                ExpectedProduction := OriginalProduction;
                ExpectedProduction."Subc. WIP Provenance Root" := PlanRoot(OriginalProduction);
                ExpectedProduction.Insert(false, true);
            until OriginalProduction.Next() = 0;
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
    begin
        RequireFrozen();
        if Started then
            Error(LifecycleErr);
        if AlreadyComplete then
            // An unchanged retry verifies the same closed generation; it cannot start or extend capture.
            Manager.VerifyMigration(GenerationID, ExpectedRecords, ExpectedOperations, ExpectedRoots, ExpectedTombstones)
        else begin
            Authorizing := true;
            Manager.BeginMigration(GenerationID);
            Authorizing := false;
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
        OriginalJournals.Reset();
        if OriginalJournals.FindSet() then
            repeat
                Migration.PlanItemJournalLine(OriginalJournals, MappedJournals, MapOperation);
                MappedJournals.Insert(false, true);
            until OriginalJournals.Next() = 0;
        OriginalPlanning.Reset();
        if OriginalPlanning.FindSet() then
            repeat
                Migration.PlanPlanningRoutingLine(OriginalPlanning, MappedPlanning);
                MappedPlanning.Insert(false, true);
            until OriginalPlanning.Next() = 0;
        OriginalRequisition.Reset();
        if OriginalRequisition.FindSet() then
            repeat
                Migration.PlanRequisitionLine(OriginalRequisition, MappedRequisition);
                MappedRequisition.Insert(false, true);
            until OriginalRequisition.Next() = 0;
        TransientsPlanned := true;
    end;

    internal procedure PlanTask2Mappings()
    var
        Child: Record "Purchase Line Archive" temporary;
    begin
        RequireFrozen();
        if Started or Task2Planned then
            Error(LifecycleErr);
        // Identity transitions are planned from typed originals, never from converted live records.
        OriginalTransfers.Reset();
        if OriginalTransfers.FindSet() then
            repeat
                if IsLegacyTransferLine(OriginalTransfers) then begin
                    ExpectedRecords.Get(Database::"Transfer Line", OriginalTransfers.SystemId);
                    SetTuple(ExpectedRecords, OriginalTransfers."Prod. Order No.", OriginalTransfers."Prod. Order Line No.",
                        OriginalTransfers."Routing Reference No.", OriginalTransfers."Routing No.", OriginalTransfers."Operation No.",
                        OriginalTransfers."Item No.", OriginalTransfers."Variant Code", OriginalTransfers."Work Center No.");
                    ExpectedRecords."Source Operation No." := OriginalTransfers."Prev. Operation No.";
                    if OriginalTransfers."Return Order" and OriginalTransfers."WIP Item" then
                        ExpectedRecords."Source Operation No." := OriginalTransfers."Operation No.";
                    ExpectedRecords.Modify(false);
                end;
            until OriginalTransfers.Next() = 0;
        OriginalShipments.Reset();
        if OriginalShipments.FindSet() then
            repeat
                MappedShipments := OriginalShipments;
                if IsLegacyShipment(OriginalShipments) then begin
                    ExpectedRecords.Get(Database::"Transfer Shipment Line", OriginalShipments.SystemId);
                    MappedShipments."Subc. Purch. Order No." := OriginalShipments."Subcontr. Purch. Order No.";
                    MappedShipments."Subc. Purch. Order Line No." := OriginalShipments."Subcontr. Purch. Order Line";
                    MappedShipments."Subc. Prod. Order No." := OriginalShipments."Prod. Order No.";
                    MappedShipments."Subc. Prod. Order Line No." := OriginalShipments."Prod. Order Line No.";
                    MappedShipments."Subc. Prod. Ord. Comp Line No." := OriginalShipments."Prod. Order Comp. Line No.";
                    MappedShipments."Subc. Routing No." := OriginalShipments."Routing No.";
                    MappedShipments."Subc. Routing Reference No." := OriginalShipments."Routing Reference No.";
                    MappedShipments."Subc. Operation No." := OriginalShipments."Operation No.";
                    MappedShipments."Subc. Work Center No." := OriginalShipments."Work Center No.";
                    MappedShipments."Subc. Return Order" := OriginalShipments."Return Order";
                    MappedShipments."Transfer WIP Item" := OriginalShipments."WIP Item";
                    SetTuple(ExpectedRecords, OriginalShipments."Prod. Order No.", OriginalShipments."Prod. Order Line No.",
                        OriginalShipments."Routing Reference No.", OriginalShipments."Routing No.", OriginalShipments."Operation No.",
                        OriginalShipments."Item No.", OriginalShipments."Variant Code", OriginalShipments."Work Center No.");
                    ExpectedRecords.Modify(false);
                end;
                MappedShipments.Insert(false, true);
            until OriginalShipments.Next() = 0;
        OriginalTransferReceipts.Reset();
        if OriginalTransferReceipts.FindSet() then
            repeat
                MappedTransferReceipts := OriginalTransferReceipts;
                if IsLegacyReceipt(OriginalTransferReceipts) then begin
                    ExpectedRecords.Get(Database::"Transfer Receipt Line", OriginalTransferReceipts.SystemId);
                    MappedTransferReceipts."Subc. Purch. Order No." := OriginalTransferReceipts."Subcontr. Purch. Order No.";
                    MappedTransferReceipts."Subc. Purch. Order Line No." := OriginalTransferReceipts."Subcontr. Purch. Order Line";
                    MappedTransferReceipts."Subc. Prod. Order No." := OriginalTransferReceipts."Prod. Order No.";
                    MappedTransferReceipts."Subc. Prod. Order Line No." := OriginalTransferReceipts."Prod. Order Line No.";
                    MappedTransferReceipts."Subc. Prod. Ord. Comp Line No." := OriginalTransferReceipts."Prod. Order Comp. Line No.";
                    MappedTransferReceipts."Subc. Return Order" := OriginalTransferReceipts."Return Order";
                    // The receipt has no original routing/work-center/operation/WIP source.
                    ExpectedRecords."Prod. Order No." := OriginalTransferReceipts."Prod. Order No.";
                    ExpectedRecords."Prod. Order Line No." := OriginalTransferReceipts."Prod. Order Line No.";
                    ExpectedRecords.Modify(false);
                end;
                MappedTransferReceipts.Insert(false, true);
            until OriginalTransferReceipts.Next() = 0;
        OriginalArchives.Reset();
        if OriginalArchives.FindSet() then
            repeat
                MappedArchives := OriginalArchives;
                if (OriginalArchives."Document Type" = OriginalArchives."Document Type"::Order) and
                   (OriginalArchives."Prod. Order No." <> '') and (OriginalArchives."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(OriginalArchives)
                then begin
                    MappedArchives."Subc. Purchase Line Type" := AssertClassification(
                        OriginalArchives."Prod. Order No.", OriginalArchives."Prod. Order Line No.",
                        OriginalArchives."Routing Reference No.", OriginalArchives."Routing No.", OriginalArchives."Operation No.",
                        Format(OriginalArchives.RecordId));
                    MappedArchives."Transfer WIP Item" := OriginalArchives."WIP Item";
                end;
                MappedArchives.Insert(false, true);
            until OriginalArchives.Next() = 0;
        Child.Copy(OriginalArchives, true);
        OriginalArchiveHeaders.Reset();
        if OriginalArchiveHeaders.FindSet() then
            repeat
                MappedArchiveHeaders := OriginalArchiveHeaders;
                Child.Reset();
                Child.SetRange("Document Type", OriginalArchiveHeaders."Document Type");
                Child.SetRange("Document No.", OriginalArchiveHeaders."No.");
                Child.SetRange("Doc. No. Occurrence", OriginalArchiveHeaders."Doc. No. Occurrence");
                Child.SetRange("Version No.", OriginalArchiveHeaders."Version No.");
                Child.SetFilter("Prod. Order No.", '<>%1', '');
                Child.SetFilter("Operation No.", '<>%1', '');
                if (OriginalArchiveHeaders."Subcontracting Location Code" <> '') or
                   ((OriginalArchiveHeaders."Document Type" = OriginalArchiveHeaders."Document Type"::Order) and HasLegacyArchiveChild(Child))
                then
                    MappedArchiveHeaders."Subc. Location Code" := OriginalArchiveHeaders."Subcontracting Location Code";
                MappedArchiveHeaders.Insert(false, true);
            until OriginalArchiveHeaders.Next() = 0;
        Task2Planned := true;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure Persist()
    begin
        RequireStarted();
        if AlreadyComplete then begin
            Manager.VerifyMigration(GenerationID, ExpectedRecords, ExpectedOperations, ExpectedRoots, ExpectedTombstones);
            exit;
        end;
        ExpectedRoots.Reset();
        if ExpectedRoots.FindSet() then
            repeat
                OriginalProduction.Get(ExpectedRoots.Status, ExpectedRoots."No.");
                Manager.PersistCapturedRoot(GenerationID, OriginalProduction, ExpectedRoots."Subc. WIP Provenance Root");
            until ExpectedRoots.Next() = 0;
        ExpectedRecords.Reset();
        if ExpectedRecords.FindSet() then
            repeat
                if not ExpectedTombstones.Get(ExpectedRecords."Table ID", ExpectedRecords."Record SystemId") then
                    Manager.PersistCapturedRecord(ExpectedRecords);
            until ExpectedRecords.Next() = 0;
        ExpectedOperations.Reset();
        if ExpectedOperations.FindSet() then
            repeat
                Manager.PersistCapturedOperation(ExpectedOperations);
            until ExpectedOperations.Next() = 0;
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
                    if not ExpectedRecords.Get(Database::"Purch. Rcpt. Line", Receipts.SystemId) then
                        Error(CoverageErr);
            until Receipts.Next() = 0;
        VerifyUnchanged(OriginalReceipts);
        if Task2Planned then begin
            VerifyUnchanged(MappedArchives);
            VerifyUnchanged(MappedArchiveHeaders);
        end else begin
            VerifyUnchanged(OriginalArchives);
            VerifyUnchanged(OriginalArchiveHeaders);
        end;
        VerifyUnchanged(OriginalProductionLines);
        VerifyUnchanged(OriginalWorkCenters);
        if Task2Planned then begin
            VerifyUnchanged(MappedShipments);
            VerifyUnchanged(MappedTransferReceipts);
        end else begin
            VerifyUnchanged(OriginalShipments);
            VerifyUnchanged(OriginalTransferReceipts);
        end;
        if TransientsPlanned then begin
            VerifyUnchanged(MappedJournals);
            VerifyUnchanged(MappedPlanning);
            VerifyUnchanged(MappedRequisition);
        end else begin
            VerifyUnchanged(OriginalJournals);
            VerifyUnchanged(OriginalPlanning);
            VerifyUnchanged(OriginalRequisition);
        end;
        Manager.VerifyMigration(GenerationID, ExpectedRecords, ExpectedOperations, ExpectedRoots, ExpectedTombstones);
        VerifyUnchanged(ExpectedProduction);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure Complete()
    begin
        Verify();
        Manager.CompleteMigration(GenerationID, ExpectedRecords, ExpectedOperations, ExpectedRoots, ExpectedTombstones);
        Started := false;
    end;

    local procedure CaptureDocuments()
    var
        Certificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        OriginalLines.Reset();
        if OriginalLines.FindSet() then
            repeat
                if (OriginalLines."Document Type" = OriginalLines."Document Type"::Order) and
                   (OriginalLines."Prod. Order No." <> '') and (OriginalLines."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(OriginalLines)
                then begin
                    AssertClassification(OriginalLines."Prod. Order No.", OriginalLines."Prod. Order Line No.",
                        OriginalLines."Routing Reference No.", OriginalLines."Routing No.", OriginalLines."Operation No.",
                        Format(OriginalLines.RecordId));
                    InitCertificate(Certificate, Database::"Purchase Line", OriginalLines.SystemId,
                        OriginalLines."Document No.", OriginalLines."Line No.");
                    Certificate."Document Type" := OriginalLines."Document Type".AsInteger();
                    SetTuple(Certificate, OriginalLines."Prod. Order No.", OriginalLines."Prod. Order Line No.",
                        OriginalLines."Routing Reference No.", OriginalLines."Routing No.", OriginalLines."Operation No.",
                        OriginalLines."No.", OriginalLines."Variant Code", OriginalLines."Work Center No.");
                    SetLegacyState(Certificate, OriginalLines."WIP Item", 'PURCHASE-ORIGINAL');
                    Certificate."Root ID" := ResolveLivePurchaseRoot(OriginalLines, Certificate);
                    FinishCertificate(Certificate, OriginalLines.SystemCreatedAt);
                    if (OriginalLines."Quantity Received" <> 0) and
                       not HasReceiptForPurchase(OriginalLines."Document No.", OriginalLines."Line No.")
                    then
                        AddOperation(Certificate, true, false, true, 'PURCHASE-RECEIVED-NO-OUTPUT');
                end;
            until OriginalLines.Next() = 0;
        OriginalArchives.Reset();
        if OriginalArchives.FindSet() then
            repeat
                if (OriginalArchives."Document Type" = OriginalArchives."Document Type"::Order) and
                   (OriginalArchives."Prod. Order No." <> '') and (OriginalArchives."Operation No." <> '') and
                   HasLegacyPurchaseEvidence(OriginalArchives)
                then begin
                    AssertClassification(OriginalArchives."Prod. Order No.", OriginalArchives."Prod. Order Line No.",
                        OriginalArchives."Routing Reference No.", OriginalArchives."Routing No.", OriginalArchives."Operation No.",
                        Format(OriginalArchives.RecordId));
                    InitCertificate(Certificate, Database::"Purchase Line Archive", OriginalArchives.SystemId,
                        OriginalArchives."Document No.", OriginalArchives."Line No.");
                    Certificate."Document Type" := OriginalArchives."Document Type".AsInteger();
                    Certificate."Doc. No. Occurrence" := OriginalArchives."Doc. No. Occurrence";
                    Certificate."Version No." := OriginalArchives."Version No.";
                    SetTuple(Certificate, OriginalArchives."Prod. Order No.", OriginalArchives."Prod. Order Line No.",
                        OriginalArchives."Routing Reference No.", OriginalArchives."Routing No.", OriginalArchives."Operation No.",
                        OriginalArchives."No.", OriginalArchives."Variant Code", OriginalArchives."Work Center No.");
                    SetLegacyState(Certificate, OriginalArchives."WIP Item", 'ARCHIVE-ORIGINAL');
                    FinishCertificate(Certificate, OriginalArchives.SystemCreatedAt);
                    if (OriginalArchives."Quantity Received" <> 0) and
                       not HasReceiptForPurchase(OriginalArchives."Document No.", OriginalArchives."Line No.")
                    then
                        AddOperation(Certificate, true, false, true, 'ARCHIVE-RECEIVED-NO-OUTPUT');
                end;
            until OriginalArchives.Next() = 0;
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
                OriginalProductionLines := ProductionLine;
                OriginalProductionLines.Insert(false, true);
            until ProductionLine.Next() = 0;
        if Routing.FindSet() then
            repeat
                OriginalRoutings := Routing;
                OriginalRoutings.Insert(false, true);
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
                OriginalInventory := Inventory;
                OriginalInventory.Insert(false, true);
            until Inventory.Next() = 0;
        if Transfers.FindSet() then
            repeat
                OriginalTransfers := Transfers;
                OriginalTransfers.Insert(false, true);
            until Transfers.Next() = 0;
        if Shipments.FindSet() then
            repeat
                OriginalShipments := Shipments;
                OriginalShipments.Insert(false, true);
            until Shipments.Next() = 0;
    end;

    local procedure HasLegacyArchiveChild(var Child: Record "Purchase Line Archive" temporary): Boolean
    begin
        if Child.FindSet() then
            repeat
                if HasLegacyPurchaseEvidence(Child) then
                    exit(true);
            until Child.Next() = 0;
        exit(false);
    end;

    local procedure HasReceiptForPurchase(DocumentNo: Code[20]; LineNo: Integer): Boolean
    var
        Receipt: Record "Purch. Rcpt. Line" temporary;
        Output: Record "Capacity Ledger Entry" temporary;
    begin
        Receipt.Copy(OriginalReceipts, true);
        Output.Copy(OriginalCapacity, true);
        Receipt.SetRange("Order No.", DocumentNo);
        Receipt.SetRange("Order Line No.", LineNo);
        if Receipt.FindSet() then
            repeat
                Output.Reset();
                FilterOutput(Output, Receipt);
                if not Output.IsEmpty() then
                    exit(true);
            until Receipt.Next() = 0;
        exit(false);
    end;

    local procedure ResolveLivePurchaseRoot(Source: Record "Purchase Line"; Certificate: Record "Subc. WIP Record Provenance"): Guid
    var
        Receipt: Record "Purch. Rcpt. Line" temporary;
        Header: Record "Purchase Header" temporary;
        Output: Record "Capacity Ledger Entry" temporary;
    begin
        Receipt.Copy(OriginalReceipts, true);
        Header.Copy(OriginalHeaders, true);
        Output.Copy(OriginalCapacity, true);
        if not Header.Get(Source."Document Type", Source."Document No.") then
            exit(ResolveRoot(Certificate, Source.SystemCreatedAt));
        Receipt.SetRange("Order No.", Source."Document No.");
        Receipt.SetRange("Order Line No.", Source."Line No.");
        if Receipt.FindSet() then
            repeat
                if SourceMatchesReceipt(Source, Header, Receipt) and
                   (Source.SystemCreatedAt <> 0DT) and (Header.SystemCreatedAt <> 0DT) and
                   (Source.SystemCreatedAt <= Receipt.SystemCreatedAt) and (Header.SystemCreatedAt <= Receipt.SystemCreatedAt) and
                   HasOriginalProduction(Certificate, Receipt.SystemCreatedAt)
                then begin
                    Output.Reset();
                    FilterOutput(Output, Receipt);
                    if not Output.IsEmpty() then
                        exit(ResolveRoot(Certificate, Receipt.SystemCreatedAt));
                end;
            until Receipt.Next() = 0;
        exit(ResolveRoot(Certificate, Source.SystemCreatedAt));
    end;

    local procedure CaptureTransfers()
    var
        Certificate: Record "Subc. WIP Record Provenance" temporary;
        Witness: Record "Subc. WIP Record Provenance" temporary;
        Executed: Boolean;
    begin
        OriginalTransfers.Reset();
        if OriginalTransfers.FindSet() then
            repeat
                if IsLegacyTransferLine(OriginalTransfers) then begin
                    InitCertificate(Certificate, Database::"Transfer Line", OriginalTransfers.SystemId,
                        OriginalTransfers."Document No.", OriginalTransfers."Line No.");
                    SetTuple(Certificate, OriginalTransfers."Subc. Prod. Order No.", OriginalTransfers."Subc. Prod. Order Line No.",
                        OriginalTransfers."Subc. Routing Reference No.", OriginalTransfers."Subc. Routing No.", OriginalTransfers."Subc. Operation No.",
                        OriginalTransfers."Item No.", OriginalTransfers."Variant Code", OriginalTransfers."Subc. Work Center No.");
                    Certificate."Source Operation No." := OriginalTransfers."Prev. Operation No.";
                    if OriginalTransfers."Subc. Return Order" and OriginalTransfers."Transfer WIP Item" then
                        Certificate."Source Operation No." := OriginalTransfers."Subc. Operation No.";
                    SetLegacyState(Certificate, OriginalTransfers."WIP Item", 'TRANSFER-ORIGINAL');
                    Witness := Certificate;
                    SetTuple(Witness, OriginalTransfers."Prod. Order No.", OriginalTransfers."Prod. Order Line No.",
                        OriginalTransfers."Routing Reference No.", OriginalTransfers."Routing No.", OriginalTransfers."Operation No.",
                        OriginalTransfers."Item No.", OriginalTransfers."Variant Code", OriginalTransfers."Work Center No.");
                    Witness."Root ID" := ResolveRoot(Witness, OriginalTransfers.SystemCreatedAt);
                    // Physical ORIGINAL identity and original legacy lineage are different facts.
                    // Freeze the lineage now; later reference planning must not replace its root.
                    Certificate."Root ID" := Witness."Root ID";
                    AssertRetainedTransferRoot(Certificate, Witness, OriginalTransfers.SystemCreatedAt);
                    FinishCertificate(Certificate, OriginalTransfers.SystemCreatedAt);
                    Executed := (OriginalTransfers."Quantity Shipped" <> 0) or (OriginalTransfers."Quantity Received" <> 0);
                    AddOperation(Witness, Executed, OriginalTransfers."WIP Item",
                        OriginalTransfers."WIP Item" and not Executed, 'TRANSFER-ORIGINAL');
                    if not HasOriginalProduction(Witness, OriginalTransfers.SystemCreatedAt) then
                        CaptureUnlocatedWitness(Witness, OriginalTransfers.SystemCreatedAt, Executed, 'TRANSFER-IDENTITY-UNCERTAIN');
                end;
            until OriginalTransfers.Next() = 0;
        OriginalShipments.Reset();
        if OriginalShipments.FindSet() then
            repeat
                if IsLegacyShipment(OriginalShipments) then begin
                    InitCertificate(Certificate, Database::"Transfer Shipment Line", OriginalShipments.SystemId,
                        OriginalShipments."Document No.", OriginalShipments."Line No.");
                    SetTuple(Certificate, OriginalShipments."Subc. Prod. Order No.", OriginalShipments."Subc. Prod. Order Line No.",
                        OriginalShipments."Subc. Routing Reference No.", OriginalShipments."Subc. Routing No.", OriginalShipments."Subc. Operation No.",
                        OriginalShipments."Item No.", OriginalShipments."Variant Code", OriginalShipments."Subc. Work Center No.");
                    SetLegacyState(Certificate, OriginalShipments."WIP Item", 'SHIPMENT-ORIGINAL');
                    Witness := Certificate;
                    SetTuple(Witness, OriginalShipments."Prod. Order No.", OriginalShipments."Prod. Order Line No.",
                        OriginalShipments."Routing Reference No.", OriginalShipments."Routing No.", OriginalShipments."Operation No.",
                        OriginalShipments."Item No.", OriginalShipments."Variant Code", OriginalShipments."Work Center No.");
                    Witness."Root ID" := ResolveRoot(Witness, OriginalShipments.SystemCreatedAt);
                    Certificate."Root ID" := Witness."Root ID";
                    AssertRetainedTransferRoot(Certificate, Witness, OriginalShipments.SystemCreatedAt);
                    FinishCertificate(Certificate, OriginalShipments.SystemCreatedAt);
                    AddOperation(Witness, OriginalShipments.Quantity <> 0, OriginalShipments."WIP Item",
                        false, 'SHIPMENT-EXECUTION');
                    if not HasOriginalProduction(Witness, OriginalShipments.SystemCreatedAt) then
                        CaptureUnlocatedWitness(Witness, OriginalShipments.SystemCreatedAt,
                            OriginalShipments.Quantity <> 0, 'SHIPMENT-IDENTITY-UNCERTAIN');
                end;
            until OriginalShipments.Next() = 0;
        OriginalTransferReceipts.Reset();
        if OriginalTransferReceipts.FindSet() then
            repeat
                if IsLegacyReceipt(OriginalTransferReceipts) then begin
                    InitCertificate(Certificate, Database::"Transfer Receipt Line", OriginalTransferReceipts.SystemId,
                        OriginalTransferReceipts."Document No.", OriginalTransferReceipts."Line No.");
                    SetTuple(Certificate, OriginalTransferReceipts."Subc. Prod. Order No.", OriginalTransferReceipts."Subc. Prod. Order Line No.",
                        OriginalTransferReceipts."Subc. Routing Reference No.", OriginalTransferReceipts."Subc. Routing No.",
                        OriginalTransferReceipts."Subc. Operation No.", OriginalTransferReceipts."Item No.",
                        OriginalTransferReceipts."Variant Code", OriginalTransferReceipts."Subc. Work Center No.");
                    Certificate."Evidence Code" := 'TRANSFER-RCPT-NO-OP';
                    FinishCertificate(Certificate, OriginalTransferReceipts.SystemCreatedAt);
                    Witness := Certificate;
                    SetTuple(Witness, OriginalTransferReceipts."Prod. Order No.", OriginalTransferReceipts."Prod. Order Line No.",
                        0, '', '', OriginalTransferReceipts."Item No.", OriginalTransferReceipts."Variant Code", '');
                    CaptureUnlocatedWitness(Witness, OriginalTransferReceipts.SystemCreatedAt,
                        OriginalTransferReceipts.Quantity <> 0, 'TRANSFER-RCPT-NO-OP');
                end;
            until OriginalTransferReceipts.Next() = 0;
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
        Retained: Record "Subc. WIP Record Provenance" temporary;
    begin
        // A retained certificate cannot detach newly mapped references from a proven original root.
        if not HasOriginalProduction(Witness, CreatedAt) then
            exit;
        Retained.Copy(OriginalCertificates, true);
        if Retained.Get(Certificate."Table ID", Certificate."Record SystemId") then
            if Retained."Root ID" <> Witness."Root ID" then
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
        Certificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        OriginalReceipts.Reset();
        if OriginalReceipts.FindSet() then
            repeat
                if IsReceiptCandidate(OriginalReceipts) then begin
                    InitCertificate(Certificate, Database::"Purch. Rcpt. Line", OriginalReceipts.SystemId,
                        OriginalReceipts."Document No.", OriginalReceipts."Line No.");
                    SetTuple(Certificate, OriginalReceipts."Prod. Order No.", OriginalReceipts."Prod. Order Line No.",
                        OriginalReceipts."Routing Reference No.", OriginalReceipts."Routing No.", OriginalReceipts."Operation No.",
                        OriginalReceipts."No.", OriginalReceipts."Variant Code", OriginalReceipts."Work Center No.");
                    Certificate."Root ID" := ResolveRoot(Certificate, OriginalReceipts.SystemCreatedAt);
                    if not TryRetainOriginalReceipt(Certificate) then
                        Certificate."Evidence Code" := ResolveReceipt(OriginalReceipts, Certificate);
                    FinishCertificate(Certificate, OriginalReceipts.SystemCreatedAt);
                    AddOperation(Certificate, OriginalReceipts.Quantity <> 0,
                        Certificate."Evidence State" = Certificate."Evidence State"::LegacyWIP,
                        Certificate."Evidence State" = Certificate."Evidence State"::Unproven, Certificate."Evidence Code");
                    if Certificate."Evidence State" = Certificate."Evidence State"::Unproven then
                        CaptureUnlocatedWitness(Certificate, OriginalReceipts.SystemCreatedAt,
                            OriginalReceipts.Quantity <> 0, Certificate."Evidence Code");
                end;
            until OriginalReceipts.Next() = 0;
    end;

    local procedure TryRetainOriginalReceipt(var Certificate: Record "Subc. WIP Record Provenance" temporary): Boolean
    var
        Retained: Record "Subc. WIP Record Provenance" temporary;
        Root: Record "Production Order" temporary;
    begin
        Retained.Copy(OriginalCertificates, true);
        Root.Copy(ExpectedRoots, true);
        if not Retained.Get(Certificate."Table ID", Certificate."Record SystemId") then
            exit(false);
        if (Retained."Policy Version" <> 1) or (Retained."Generation ID" <> GenerationID) or
           not SameIdentity(Retained, Certificate) or RetainedReceiptContradicts(Retained)
        then
            Error(RetainedConflictErr, Certificate."Table ID", Certificate."Record SystemId");
        Root.SetRange("Subc. WIP Provenance Root", Certificate."Root ID");
        if not Root.IsEmpty() and (Retained."Root ID" <> Certificate."Root ID") then
            Error(RetainedConflictErr, Certificate."Table ID", Certificate."Record SystemId");
        Certificate := Retained;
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
        Source: Record "Purchase Line" temporary;
        Header: Record "Purchase Header" temporary;
        Output: Record "Capacity Ledger Entry" temporary;
    begin
        if (Receipt."Order No." = '') or (Receipt."Order Line No." = 0) or
           (Receipt."Prod. Order No." = '') or (Receipt."Prod. Order Line No." = 0) or
           (Receipt."Routing No." = '') or (Receipt."Operation No." = '') or (Receipt."Work Center No." = '')
        then
            exit('RCPT-PARTIAL-IDENTITY');
        if Receipt.Correction then
            exit('RCPT-CORRECTION-HISTORY');
        Source.Copy(OriginalLines, true);
        Header.Copy(OriginalHeaders, true);
        if not Source.Get(Source."Document Type"::Order, Receipt."Order No.", Receipt."Order Line No.") then
            exit('RCPT-NO-LIVE-SOURCE');
        if not Header.Get(Header."Document Type"::Order, Receipt."Order No.") then
            exit('RCPT-NO-LIVE-HEADER');
        if (Receipt.SystemCreatedAt = 0DT) or (Source.SystemCreatedAt = 0DT) or (Header.SystemCreatedAt = 0DT) then
            exit('RCPT-NO-CREATION-PROOF');
        if (Source.SystemCreatedAt > Receipt.SystemCreatedAt) or (Header.SystemCreatedAt > Receipt.SystemCreatedAt) then
            exit('RCPT-SOURCE-AFTER-RECEIPT');
        if not SourceMatchesReceipt(Source, Header, Receipt) then
            exit('RCPT-SOURCE-TUPLE-CONFLICT');
        if not HasOriginalProduction(Certificate, Receipt.SystemCreatedAt) then
            exit('RCPT-PRODUCTION-INCARNATION');
        if not HasOriginalReceiptOperation(Certificate, Receipt) then
            exit('RCPT-OPERATION-VENDOR-CONFLICT');
        if HasArchiveConflict(Source, Receipt) then
            exit('RCPT-ARCHIVE-CONFLICT');
        if HasWIPOwnershipConflict(Source) then
            exit('RCPT-LEGACY-FLAG-CONFLICT');
        if not HasLegacyPurchaseEvidence(Source) then
            exit('RCPT-NO-LEGACY-PROOF');
        if HasCompetingReceipt(Receipt) then
            exit('RCPT-OUTPUT-OWNERSHIP');
        Output.Copy(OriginalCapacity, true);
        FilterOutput(Output, Receipt);
        if not Output.FindFirst() then
            exit('RCPT-NO-MATCHING-OUTPUT');
        if HasOutputConflict(Output, Receipt, Source."WIP Item") then
            exit('RCPT-OUTPUT-CONFLICT');
        if not AllInventoryOutputPresent(Output, Receipt) then
            exit('RCPT-NO-INVENTORY-OUTPUT');
        Certificate."Witness Table ID" := Database::"Capacity Ledger Entry";
        Certificate."Witness SystemId" := Output.SystemId;
        Certificate."Parent Table ID" := Database::"Purchase Line";
        Certificate."Parent SystemId" := Source.SystemId;
        if Source."WIP Item" then begin
            Certificate."Evidence State" := Certificate."Evidence State"::LegacyWIP;
            exit('RCPT-LIVE-WIP');
        end;

        Certificate."Evidence State" := Certificate."Evidence State"::LegacyNonWIP;
        exit('RCPT-LIVE-NONWIP');
    end;

    local procedure HasWIPOwnershipConflict(Source: Record "Purchase Line"): Boolean
    var
        Shipment: Record "Transfer Shipment Line" temporary;
        Transfer: Record "Transfer Line" temporary;
    begin
        if Source."WIP Item" then
            exit(false);
        Shipment.Copy(OriginalShipments, true);
        Shipment.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        Shipment.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        Shipment.SetRange("WIP Item", true);
        if not Shipment.IsEmpty() then
            exit(true);
        Transfer.Copy(OriginalTransfers, true);
        Transfer.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        Transfer.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        Transfer.SetRange("WIP Item", true);
        exit(not Transfer.IsEmpty());
    end;

    local procedure HasOriginalReceiptOperation(Certificate: Record "Subc. WIP Record Provenance"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        Header: Record "Production Order" temporary;
        Line: Record "Prod. Order Line" temporary;
        Routing: Record "Prod. Order Routing Line" temporary;
        WorkCenter: Record "Work Center" temporary;
    begin
        Header.Copy(OriginalProduction, true);
        Line.Copy(OriginalProductionLines, true);
        Routing.Copy(OriginalRoutings, true);
        WorkCenter.Copy(OriginalWorkCenters, true);
        Header.SetFilter(Status, '%1|%2', Header.Status::Released, Header.Status::Finished);
        Header.SetRange("No.", Certificate."Prod. Order No.");
        if Header.FindSet() then
            repeat
                if (Header.SystemCreatedAt <> 0DT) and (Header.SystemCreatedAt <= Receipt.SystemCreatedAt) then
                    if Line.Get(Header.Status, Header."No.", Certificate."Prod. Order Line No.") then
                        if (Line.SystemCreatedAt <> 0DT) and (Line.SystemCreatedAt <= Receipt.SystemCreatedAt) then
                            if Routing.Get(Header.Status, Header."No.", Certificate."Routing Reference No.",
                                Certificate."Routing No.", Certificate."Operation No.")
                            then
                                if (Routing.SystemCreatedAt <> 0DT) and (Routing.SystemCreatedAt <= Receipt.SystemCreatedAt) and
                                   (Routing.Type = Routing.Type::"Work Center") and (Routing."No." = Certificate."Work Center No.")
                                then
                                    if WorkCenter.Get(Certificate."Work Center No.") then
                                        exit((WorkCenter.SystemCreatedAt <> 0DT) and
                                            (WorkCenter.SystemCreatedAt <= Receipt.SystemCreatedAt) and
                                            (WorkCenter."Subcontractor No." = Receipt."Buy-from Vendor No."));
            until Header.Next() = 0;
        exit(false);
    end;

    local procedure HasInventoryOutput(Output: Record "Capacity Ledger Entry"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        Inventory: Record "Item Ledger Entry" temporary;
    begin
        if not Output."Last Output Line" then
            exit(true);
        if Output."Item Register No." = 0 then
            exit(false);
        Inventory.Copy(OriginalInventory, true);
        Inventory.SetRange("Order Type", Inventory."Order Type"::Production);
        Inventory.SetRange("Order No.", Receipt."Prod. Order No.");
        Inventory.SetRange("Order Line No.", Receipt."Prod. Order Line No.");
        Inventory.SetRange("Entry Type", Inventory."Entry Type"::Output);
        Inventory.SetRange("Item Register No.", Output."Item Register No.");
        Inventory.SetRange("Item No.", Receipt."No.");
        Inventory.SetRange("Variant Code", Receipt."Variant Code");
        Inventory.SetRange("Source Type", Inventory."Source Type"::Vendor);
        Inventory.SetRange("Source No.", Receipt."Buy-from Vendor No.");
        Inventory.SetRange("Document No.", Receipt."Document No.");
        Inventory.SetRange("Posting Date", Receipt."Posting Date");
        if Receipt."Item Rcpt. Entry No." <> 0 then
            Inventory.SetRange("Entry No.", Receipt."Item Rcpt. Entry No.");
        if Receipt.Quantity > 0 then
            Inventory.SetFilter(Quantity, '>0')
        else
            Inventory.SetFilter(Quantity, '<0');
        exit(not Inventory.IsEmpty());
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
        exit(HasLegacyPurchaseEvidence(Source, OriginalInventory, OriginalShipments, OriginalTransfers));
    end;

    local procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line Archive"): Boolean
    begin
        exit(HasLegacyPurchaseEvidence(Source, OriginalInventory, OriginalShipments, OriginalTransfers));
    end;

    internal procedure HasLegacyPurchaseEvidence(Archive: Record "Purchase Line Archive"; var InventorySource: Record "Item Ledger Entry" temporary; var ShipmentSource: Record "Transfer Shipment Line" temporary; var TransferSource: Record "Transfer Line" temporary): Boolean
    var
        Source: Record "Purchase Line";
    begin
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
        exit(HasLegacyPurchaseEvidence(Source, InventorySource, ShipmentSource, TransferSource));
    end;

    internal procedure HasLegacyPurchaseEvidence(Source: Record "Purchase Line"; var InventorySource: Record "Item Ledger Entry" temporary; var ShipmentSource: Record "Transfer Shipment Line" temporary; var TransferSource: Record "Transfer Line" temporary): Boolean
    var
        Inventory: Record "Item Ledger Entry" temporary;
        Shipment: Record "Transfer Shipment Line" temporary;
        Transfer: Record "Transfer Line" temporary;
    begin
        if Source."WIP Item" or (Source."Pricelist Cost" <> 0) or (Source."UoM for Pricelist" <> '') or
           ((Source."Base UM Qty/Pricelist UM Qty" <> 0) and (Source."Base UM Qty/Pricelist UM Qty" <> 1)) or
           ((Source."Pricelist UM Qty/Base UM Qty" <> 0) and (Source."Pricelist UM Qty/Base UM Qty" <> 1))
        then
            exit(true);
        Inventory.Copy(InventorySource, true);
        Inventory.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        Inventory.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        Inventory.SetRange("Prod. Order No.", Source."Prod. Order No.");
        Inventory.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        Inventory.SetRange("Item No.", Source."No.");
        Inventory.SetRange("Variant Code", Source."Variant Code");
        if not Inventory.IsEmpty() then
            exit(true);
        Shipment.Copy(ShipmentSource, true);
        Shipment.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        Shipment.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        Shipment.SetRange("Prod. Order No.", Source."Prod. Order No.");
        Shipment.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        Shipment.SetRange("Routing Reference No.", Source."Routing Reference No.");
        Shipment.SetRange("Routing No.", Source."Routing No.");
        Shipment.SetRange("Operation No.", Source."Operation No.");
        Shipment.SetRange("Item No.", Source."No.");
        Shipment.SetRange("Variant Code", Source."Variant Code");
        Shipment.SetRange("Work Center No.", Source."Work Center No.");
        if not Shipment.IsEmpty() then
            exit(true);
        Transfer.Copy(TransferSource, true);
        Transfer.SetRange("Subcontr. Purch. Order No.", Source."Document No.");
        Transfer.SetRange("Subcontr. Purch. Order Line", Source."Line No.");
        Transfer.SetRange("Prod. Order No.", Source."Prod. Order No.");
        Transfer.SetRange("Prod. Order Line No.", Source."Prod. Order Line No.");
        Transfer.SetRange("Routing Reference No.", Source."Routing Reference No.");
        Transfer.SetRange("Routing No.", Source."Routing No.");
        Transfer.SetRange("Operation No.", Source."Operation No.");
        Transfer.SetRange("Item No.", Source."No.");
        Transfer.SetRange("Variant Code", Source."Variant Code");
        Transfer.SetRange("Work Center No.", Source."Work Center No.");
        exit(not Transfer.IsEmpty());
    end;

    local procedure HasArchiveConflict(Source: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        Archive: Record "Purchase Line Archive" temporary;
    begin
        Archive.Copy(OriginalArchives, true);
        Archive.SetRange("Document Type", Source."Document Type");
        Archive.SetRange("Document No.", Source."Document No.");
        Archive.SetRange("Line No.", Source."Line No.");
        if Archive.FindSet() then
            repeat
                if (Archive.SystemCreatedAt = 0DT) or (Archive."WIP Item" <> Source."WIP Item") or
                   (Archive."No." <> Receipt."No.") or (Archive."Variant Code" <> Receipt."Variant Code") or
                   (Archive."Buy-from Vendor No." <> Receipt."Buy-from Vendor No.") or
                   (Archive."Prod. Order No." <> Receipt."Prod. Order No.") or
                   (Archive."Prod. Order Line No." <> Receipt."Prod. Order Line No.") or
                   (Archive."Routing Reference No." <> Receipt."Routing Reference No.") or
                   (Archive."Routing No." <> Receipt."Routing No.") or (Archive."Operation No." <> Receipt."Operation No.") or
                   (Archive."Work Center No." <> Receipt."Work Center No.")
                then
                    exit(true);
            until Archive.Next() = 0;
        exit(false);
    end;

    local procedure FilterOutput(var Output: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line")
    var
        Inventory: Record "Item Ledger Entry" temporary;
    begin
        FilterOutputTuple(Output, Receipt);
        if Receipt."Item Rcpt. Entry No." <> 0 then begin
            Inventory.Copy(OriginalInventory, true);
            if Inventory.Get(Receipt."Item Rcpt. Entry No.") then
                Output.SetRange("Item Register No.", Inventory."Item Register No.")
            else
                Output.SetRange("Entry No.", -1);
        end;
    end;

    local procedure FilterOutputTuple(var Output: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line")
    begin
        Output.SetRange("Order Type", Output."Order Type"::Production);
        Output.SetRange("Order No.", Receipt."Prod. Order No.");
        Output.SetRange("Order Line No.", Receipt."Prod. Order Line No.");
        Output.SetRange("Routing Reference No.", Receipt."Routing Reference No.");
        Output.SetRange("Routing No.", Receipt."Routing No.");
        Output.SetRange("Operation No.", Receipt."Operation No.");
        Output.SetRange("Work Center No.", Receipt."Work Center No.");
        Output.SetRange("Document No.", Receipt."Document No.");
        Output.SetRange("Posting Date", Receipt."Posting Date");
        Output.SetRange("Item No.", Receipt."No.");
        Output.SetRange("Variant Code", Receipt."Variant Code");
        Output.SetRange(Subcontracting, true);
        if Receipt.Quantity > 0 then
            Output.SetFilter("Output Quantity", '>0')
        else
            if Receipt.Quantity < 0 then
                Output.SetFilter("Output Quantity", '<0')
            else
                Output.SetRange("Entry No.", -1);
    end;

    local procedure HasOutputConflict(var Output: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line"; SourceWIP: Boolean): Boolean
    var
        Candidate: Record "Capacity Ledger Entry" temporary;
    begin
        Candidate.Copy(OriginalCapacity, true);
        Candidate.CopyFilters(Output);
        if Candidate.FindSet() then
            repeat
                if ((Candidate."Subcontr. Purch. Order No." <> '') and
                    (Candidate."Subcontr. Purch. Order No." <> Receipt."Order No.")) or
                   ((Candidate."Subcontr. Purch. Order Line" <> 0) and
                    (Candidate."Subcontr. Purch. Order Line" <> Receipt."Order Line No.")) or
                   ((Candidate."Subcontractor No." <> '') and
                    (Candidate."Subcontractor No." <> Receipt."Buy-from Vendor No.")) or
                   (not SourceWIP and (Candidate."WIP Item Qty." <> 0))
                then
                    exit(true);
            until Candidate.Next() = 0;
        exit(false);
    end;

    local procedure AllInventoryOutputPresent(var Output: Record "Capacity Ledger Entry" temporary; Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        Candidate: Record "Capacity Ledger Entry" temporary;
    begin
        Candidate.Copy(OriginalCapacity, true);
        Candidate.CopyFilters(Output);
        if Candidate.FindSet() then
            repeat
                if not HasInventoryOutput(Candidate, Receipt) then
                    exit(false);
            until Candidate.Next() = 0;
        exit(true);
    end;

    local procedure HasCompetingReceipt(Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        Candidate: Record "Purch. Rcpt. Line" temporary;
        OwnInventory: Record "Item Ledger Entry" temporary;
        OtherInventory: Record "Item Ledger Entry" temporary;
    begin
        Candidate.Copy(OriginalReceipts, true);
        Candidate.SetRange(Type, Candidate.Type::Item);
        Candidate.SetRange("Document No.", Receipt."Document No.");
        Candidate.SetRange("Posting Date", Receipt."Posting Date");
        Candidate.SetRange("Prod. Order No.", Receipt."Prod. Order No.");
        Candidate.SetRange("Prod. Order Line No.", Receipt."Prod. Order Line No.");
        Candidate.SetRange("Routing Reference No.", Receipt."Routing Reference No.");
        Candidate.SetRange("Routing No.", Receipt."Routing No.");
        Candidate.SetRange("Operation No.", Receipt."Operation No.");
        Candidate.SetRange("Work Center No.", Receipt."Work Center No.");
        Candidate.SetRange("No.", Receipt."No.");
        Candidate.SetRange("Variant Code", Receipt."Variant Code");
        if Receipt.Quantity > 0 then
            Candidate.SetFilter(Quantity, '>0')
        else
            Candidate.SetFilter(Quantity, '<0');
        OwnInventory.Copy(OriginalInventory, true);
        OtherInventory.Copy(OriginalInventory, true);
        if Candidate.FindSet() then
            repeat
                if Candidate.SystemId <> Receipt.SystemId then begin
                    if not OwnInventory.Get(Receipt."Item Rcpt. Entry No.") or
                       not OtherInventory.Get(Candidate."Item Rcpt. Entry No.")
                    then
                        exit(true);
                    if not InventoryMatchesReceipt(OwnInventory, Receipt) or
                       not InventoryMatchesReceipt(OtherInventory, Candidate) or
                       (OwnInventory."Item Register No." = OtherInventory."Item Register No.")
                    then
                        exit(true);
                end;
            until Candidate.Next() = 0;
        exit(false);
    end;

    local procedure InventoryMatchesReceipt(Inventory: Record "Item Ledger Entry"; Receipt: Record "Purch. Rcpt. Line"): Boolean
    begin
        exit((Inventory."Item Register No." <> 0) and
            (Inventory."Order Type" = Inventory."Order Type"::Production) and
            (Inventory."Order No." = Receipt."Prod. Order No.") and (Inventory."Order Line No." = Receipt."Prod. Order Line No.") and
            (Inventory."Entry Type" = Inventory."Entry Type"::Output) and
            (Inventory."Item No." = Receipt."No.") and (Inventory."Variant Code" = Receipt."Variant Code") and
            (Inventory."Source Type" = Inventory."Source Type"::Vendor) and (Inventory."Source No." = Receipt."Buy-from Vendor No.") and
            (Inventory."Document No." = Receipt."Document No.") and (Inventory."Posting Date" = Receipt."Posting Date") and
            (((Inventory.Quantity > 0) and (Receipt.Quantity > 0)) or ((Inventory.Quantity < 0) and (Receipt.Quantity < 0))));
    end;

    local procedure InitCertificate(var Certificate: Record "Subc. WIP Record Provenance" temporary; TableID: Integer; RecordSystemId: Guid; DocumentNo: Code[20]; LineNo: Integer)
    begin
        Clear(Certificate);
        Certificate."Table ID" := TableID;
        Certificate."Record SystemId" := RecordSystemId;
        Certificate."Generation ID" := GenerationID;
        Certificate."Policy Version" := 1;
        Certificate."Document No." := DocumentNo;
        Certificate."Document Line No." := LineNo;
        Certificate."Evidence State" := Certificate."Evidence State"::Unproven;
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

    local procedure FinishCertificate(var Certificate: Record "Subc. WIP Record Provenance" temporary; CreatedAt: DateTime)
    var
        Retained: Record "Subc. WIP Record Provenance" temporary;
    begin
        if IsNullGuid(Certificate."Root ID") and (Certificate."Prod. Order No." <> '') then
            Certificate."Root ID" := ResolveRoot(Certificate, CreatedAt);
        Retained.Copy(OriginalCertificates, true);
        if Retained.Get(Certificate."Table ID", Certificate."Record SystemId") then begin
            if (Retained."Policy Version" <> 1) or (Retained."Generation ID" <> GenerationID) then
                Error(CoverageErr);
            if SameIdentity(Retained, Certificate) and not RetainedReceiptContradicts(Retained) and
               (Certificate."Evidence State" = Retained."Evidence State")
            then
                Certificate := Retained
            else
                Error(RetainedConflictErr, Certificate."Table ID", Certificate."Record SystemId");
        end;
        ExpectedRecords := Certificate;
        ExpectedRecords.Insert(false);
    end;

    local procedure RetainedReceiptContradicts(Retained: Record "Subc. WIP Record Provenance"): Boolean
    var
        Receipt: Record "Purch. Rcpt. Line" temporary;
        Capacity: Record "Capacity Ledger Entry" temporary;
        Witness: Record "Capacity Ledger Entry" temporary;
        Inventory: Record "Item Ledger Entry" temporary;
        Archive: Record "Purchase Line Archive" temporary;
        Source: Record "Purchase Line" temporary;
        Header: Record "Purchase Header" temporary;
        Parent: Record "Subc. WIP Record Provenance" temporary;
        ExpectedParent: Record "Subc. WIP Record Provenance" temporary;
        LegacyWIP: Boolean;
    begin
        if (Retained."Table ID" <> Database::"Purch. Rcpt. Line") or
           not (Retained."Evidence State" in [Retained."Evidence State"::Native, Retained."Evidence State"::LegacyNonWIP,
               Retained."Evidence State"::LegacyWIP])
        then
            exit(false);
        Receipt.Copy(OriginalReceipts, true);
        Capacity.Copy(OriginalCapacity, true);
        Witness.Copy(OriginalCapacity, true);
        Inventory.Copy(OriginalInventory, true);
        Archive.Copy(OriginalArchives, true);
        Source.Copy(OriginalLines, true);
        Header.Copy(OriginalHeaders, true);
        Parent.Copy(OriginalCertificates, true);
        LegacyWIP := Retained."Evidence State" = Retained."Evidence State"::LegacyWIP;
        if not Receipt.GetBySystemId(Retained."Record SystemId") then
            exit(true);
        // Only the certified incarnation is a surviving parent; same-key replacements are unrelated.
        if Retained."Parent Table ID" = Database::"Purchase Line" then begin
            if Parent.Get(Retained."Parent Table ID", Retained."Parent SystemId") then begin
                ExpectedParent := Parent;
                Source."Document Type" := Source."Document Type"::Order;
                ExpectedParent."Document Type" := Source."Document Type".AsInteger();
                ExpectedParent."Document No." := Receipt."Order No.";
                ExpectedParent."Document Line No." := Receipt."Order Line No.";
                SetTuple(ExpectedParent, Receipt."Prod. Order No.", Receipt."Prod. Order Line No.",
                    Receipt."Routing Reference No.", Receipt."Routing No.", Receipt."Operation No.",
                    Receipt."No.", Receipt."Variant Code", Receipt."Work Center No.");
                if not SameIdentity(Parent, ExpectedParent) or (Parent."Evidence State" <> Retained."Evidence State") or
                   (Parent."Root ID" <> Retained."Root ID") or (Parent."Generation ID" <> Retained."Generation ID") or
                   (Parent."Policy Version" <> Retained."Policy Version")
                then
                    exit(true);
            end;
            if Source.GetBySystemId(Retained."Parent SystemId") then
                if not PurchaseLineMatchesReceipt(Source, Receipt) or (Source."WIP Item" <> LegacyWIP) then
                    exit(true);
        end;
        if Header.Get(Header."Document Type"::Order, Receipt."Order No.") then
            if (Header.SystemCreatedAt <> 0DT) and (Header.SystemCreatedAt <= Receipt.SystemCreatedAt) then
                if Header."Buy-from Vendor No." <> Receipt."Buy-from Vendor No." then
                    exit(true);
        if Retained."Witness Table ID" = Database::"Capacity Ledger Entry" then
            if Witness.GetBySystemId(Retained."Witness SystemId") then begin
                FilterOutputTuple(Capacity, Receipt);
                Capacity.SetRange(SystemId, Witness.SystemId);
                if Capacity.IsEmpty() or HasOutputConflict(Capacity, Receipt, LegacyWIP) then
                    exit(true);
                if Inventory.Get(Receipt."Item Rcpt. Entry No.") then
                    if not InventoryMatchesReceipt(Inventory, Receipt) or
                       (Witness."Last Output Line" and (Witness."Item Register No." <> Inventory."Item Register No."))
                    then
                        exit(true);
            end;
        if Inventory.Get(Receipt."Item Rcpt. Entry No.") then
            if not InventoryMatchesReceipt(Inventory, Receipt) then
                exit(true);
        Capacity.Reset();
        FilterOutput(Capacity, Receipt);
        if HasOutputConflict(Capacity, Receipt, LegacyWIP) then
            exit(true);
        Archive.SetRange("Document Type", Archive."Document Type"::Order);
        Archive.SetRange("Document No.", Receipt."Order No.");
        Archive.SetRange("Line No.", Receipt."Order Line No.");
        if Archive.FindSet() then
            repeat
                if (Archive.Type <> Archive.Type::Item) or (Archive."WIP Item" <> LegacyWIP) or
                   (Archive."No." <> Receipt."No.") or (Archive."Variant Code" <> Receipt."Variant Code") or
                   (Archive."Buy-from Vendor No." <> Receipt."Buy-from Vendor No.") or
                   (Archive."Prod. Order No." <> Receipt."Prod. Order No.") or
                   (Archive."Prod. Order Line No." <> Receipt."Prod. Order Line No.") or
                   (Archive."Routing Reference No." <> Receipt."Routing Reference No.") or
                   (Archive."Routing No." <> Receipt."Routing No.") or (Archive."Operation No." <> Receipt."Operation No.") or
                   (Archive."Work Center No." <> Receipt."Work Center No.")
                then
                    exit(true);
            until Archive.Next() = 0;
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
        Header: Record "Production Order" temporary;
        Line: Record "Prod. Order Line" temporary;
        Matches: Integer;
    begin
        Header.Copy(OriginalProduction, true);
        Line.Copy(OriginalProductionLines, true);
        Header.SetFilter(Status, '%1|%2', Header.Status::Released, Header.Status::Finished);
        Header.SetRange("No.", Certificate."Prod. Order No.");
        if Header.FindSet() then
            repeat
                if Line.Get(Header.Status, Header."No.", Certificate."Prod. Order Line No.") then
                    if (CreatedAt <> 0DT) and (Header.SystemCreatedAt <> 0DT) and (Line.SystemCreatedAt <> 0DT) and
                       (Header.SystemCreatedAt <= CreatedAt) and (Line.SystemCreatedAt <= CreatedAt) and
                       (Line."Item No." = Certificate."Item No.") and (Line."Variant Code" = Certificate."Variant Code") and
                       (Line."Routing Reference No." = Certificate."Routing Reference No.") and
                       (Line."Routing No." = Certificate."Routing No.")
                    then
                        Matches += 1;
            until Header.Next() = 0;
        exit(Matches = 1);
    end;

    local procedure ResolveRoot(Certificate: Record "Subc. WIP Record Provenance"; CreatedAt: DateTime): Guid
    var
        Header: Record "Production Order" temporary;
        Line: Record "Prod. Order Line" temporary;
    begin
        if not HasOriginalProduction(Certificate, CreatedAt) then
            exit(ResolveDetachedRoot(Certificate));
        Header.Copy(OriginalProduction, true);
        Line.Copy(OriginalProductionLines, true);
        Header.SetFilter(Status, '%1|%2', Header.Status::Released, Header.Status::Finished);
        Header.SetRange("No.", Certificate."Prod. Order No.");
        Header.FindSet();
        repeat
            if Line.Get(Header.Status, Header."No.", Certificate."Prod. Order Line No.") then
                if (Header.SystemCreatedAt <> 0DT) and (Line.SystemCreatedAt <> 0DT) and
                   (Header.SystemCreatedAt <= CreatedAt) and (Line.SystemCreatedAt <= CreatedAt) and
                   (Line."Item No." = Certificate."Item No.") and (Line."Variant Code" = Certificate."Variant Code") and
                   (Line."Routing Reference No." = Certificate."Routing Reference No.") and (Line."Routing No." = Certificate."Routing No.")
                then
                    exit(PlanRoot(Header));
        until Header.Next() = 0;
        Error(CoverageErr);
    end;

    local procedure ResolveDetachedRoot(Witness: Record "Subc. WIP Record Provenance"): Guid
    var
        State: Record "Subc. WIP Operation State" temporary;
        Header: Record "Production Order" temporary;
    begin
        State.Copy(OriginalOperations, true);
        Header.Copy(OriginalProduction, true);
        State.SetRange("Witness Table ID", Witness."Table ID");
        State.SetRange("Witness SystemId", Witness."Record SystemId");
        State.SetRange("Prod. Order Line No.", Witness."Prod. Order Line No.");
        if Witness."Prod. Order Line No." = 0 then
            State.SetRange(Scope, State.Scope::Root)
        else
            if Witness."Operation No." = '' then
                State.SetRange(Scope, State.Scope::Line)
            else
                State.SetRange(Scope, State.Scope::Exact);
        if (Witness."Prod. Order Line No." <> 0) and (Witness."Operation No." <> '') then begin
            State.SetRange("Routing Reference No.", Witness."Routing Reference No.");
            State.SetRange("Routing No.", Witness."Routing No.");
            State.SetRange("Operation No.", Witness."Operation No.");
        end else begin
            State.SetRange("Routing Reference No.", 0);
            State.SetRange("Routing No.", '');
            State.SetRange("Operation No.", '');
        end;
        State.SetRange("Item No.", Witness."Item No.");
        State.SetRange("Variant Code", Witness."Variant Code");
        State.SetRange("Work Center No.", Witness."Work Center No.");
        if State.Count() = 1 then begin
            State.FindFirst();
            Header.SetRange("Subc. WIP Provenance Root", State."Root ID");
            if Header.IsEmpty() then
                exit(State."Root ID");
        end;
        // A retained detached witness can stay detached, never attach to a replacement header.
        exit(CreateGuid());
    end;

    local procedure PlanRoot(Header: Record "Production Order"): Guid
    begin
        if ExpectedRoots.Get(Header.Status, Header."No.") then
            exit(ExpectedRoots."Subc. WIP Provenance Root");
        ExpectedRoots := Header;
        if IsNullGuid(ExpectedRoots."Subc. WIP Provenance Root") then
            ExpectedRoots."Subc. WIP Provenance Root" := CreateGuid();
        ExpectedRoots.Insert(false, true);
        exit(ExpectedRoots."Subc. WIP Provenance Root");
    end;

    local procedure AssertClassification(ProductionNo: Code[20]; LineNo: Integer; RoutingReference: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; OriginalKey: Text): Enum "Subc. Purchase Line Type"
    var
        Routing: Record "Prod. Order Routing Line" temporary;
        Line: Record "Prod. Order Line" temporary;
        Matches: Integer;
        NextOperationNo: Code[30];
    begin
        Routing.Copy(OriginalRoutings, true);
        Line.Copy(OriginalProductionLines, true);
        Routing.SetFilter(Status, '%1|%2', Routing.Status::Released, Routing.Status::Finished);
        Routing.SetRange("Prod. Order No.", ProductionNo);
        Routing.SetRange("Routing Reference No.", RoutingReference);
        Routing.SetRange("Routing No.", RoutingNo);
        Routing.SetRange("Operation No.", OperationNo);
        if Routing.FindSet() then
            repeat
                if Line.Get(Routing.Status, ProductionNo, LineNo) then
                    if (Line."Routing Reference No." = RoutingReference) and (Line."Routing No." = RoutingNo) then begin
                        Matches += 1;
                        NextOperationNo := Routing."Next Operation No.";
                    end;
            until Routing.Next() = 0;
        if Matches <> 1 then
            Error(ClassificationErr, OriginalKey);
        if NextOperationNo = '' then
            exit("Subc. Purchase Line Type"::LastOperation);
        exit("Subc. Purchase Line Type"::NotLastOperation);
    end;

    local procedure CaptureExecution()
    var
        Witness: Record "Subc. WIP Record Provenance" temporary;
        ReceiptState: Enum "Subc. WIP Evidence State";
    begin
        OriginalCapacity.Reset();
        if OriginalCapacity.FindSet() then
            repeat
                if (OriginalCapacity."Order Type" = OriginalCapacity."Order Type"::Production) and
                   (IsSelectedProduction(OriginalCapacity."Order No.") or (OriginalCapacity."WIP Item Qty." <> 0) or
                    (OriginalCapacity."Subcontr. Purch. Order No." <> '') or (OriginalCapacity."Subcontr. Purch. Order Line" <> 0) or
                    (OriginalCapacity."Subcontractor No." <> ''))
                then begin
                    InitCertificate(Witness, Database::"Capacity Ledger Entry", OriginalCapacity.SystemId, OriginalCapacity."Document No.", 0);
                    SetTuple(Witness, OriginalCapacity."Order No.", OriginalCapacity."Order Line No.",
                        OriginalCapacity."Routing Reference No.", OriginalCapacity."Routing No.", OriginalCapacity."Operation No.",
                        OriginalCapacity."Item No.", OriginalCapacity."Variant Code", OriginalCapacity."Work Center No.");
                    Witness."Root ID" := ResolveRoot(Witness, OriginalCapacity.SystemCreatedAt);
                    ReceiptState := CapacityReceiptState(OriginalCapacity);
                    Witness."Evidence State" := ReceiptState;
                    AddOperation(Witness, true, (OriginalCapacity."WIP Item Qty." <> 0) or
                        (ReceiptState = ReceiptState::LegacyWIP),
                        (OriginalCapacity."WIP Item Qty." = 0) and (ReceiptState = ReceiptState::Unproven), 'CAPACITY-EXECUTION');
                    if not HasOriginalProduction(Witness, OriginalCapacity.SystemCreatedAt) then
                        CaptureUnlocatedWitness(Witness, OriginalCapacity.SystemCreatedAt, true, 'CAPACITY-IDENTITY-UNCERTAIN');
                end;

            until OriginalCapacity.Next() = 0;
        CaptureInventoryAndPending();
        CapturePlanningPending();
        OriginalProductionLines.Reset();
        if OriginalProductionLines.FindSet() then
            repeat
                if ((OriginalProductionLines."Finished Quantity" <> 0) or (OriginalProductionLines."Finished Qty. (Base)" <> 0)) and
                   HasPlannedRoot(OriginalProductionLines.Status, OriginalProductionLines."Prod. Order No.") and
                   not LineHasClassifiedOutput(OriginalProductionLines)
                then begin
                    InitCertificate(Witness, Database::"Prod. Order Line", OriginalProductionLines.SystemId, '', 0);
                    SetTuple(Witness, OriginalProductionLines."Prod. Order No.", OriginalProductionLines."Line No.",
                        OriginalProductionLines."Routing Reference No.", OriginalProductionLines."Routing No.", '',
                        OriginalProductionLines."Item No.", OriginalProductionLines."Variant Code", '');
                    OriginalProduction.Get(OriginalProductionLines.Status, OriginalProductionLines."Prod. Order No.");
                    Witness."Root ID" := PlanRoot(OriginalProduction);
                    AddOperation(Witness, true, false, true, 'FINISHED-LINE-UNCERTAIN');
                end;
            until OriginalProductionLines.Next() = 0;
    end;

    local procedure PlanCapabilityRoots()
    var
        Line: Record "Prod. Order Line" temporary;
        Header: Record "Production Order" temporary;
        IgnoredRoot: Guid;
    begin
        Line.Copy(OriginalProductionLines, true);
        Header.Copy(OriginalProduction, true);
        OriginalRoutings.Reset();
        OriginalRoutings.SetRange("WIP Item", true);
        if OriginalRoutings.FindSet() then
            repeat
                Line.SetRange(Status, OriginalRoutings.Status);
                Line.SetRange("Prod. Order No.", OriginalRoutings."Prod. Order No.");
                Line.SetRange("Routing Reference No.", OriginalRoutings."Routing Reference No.");
                Line.SetRange("Routing No.", OriginalRoutings."Routing No.");
                if Line.FindSet() then
                    repeat
                        if Header.Get(Line.Status, Line."Prod. Order No.") then
                            IgnoredRoot := PlanRoot(Header);
                    until Line.Next() = 0;
            until OriginalRoutings.Next() = 0;
        OriginalRoutings.Reset();
    end;

    local procedure IsSelectedProduction(ProductionNo: Code[20]): Boolean
    var
        Header: Record "Production Order" temporary;
    begin
        Header.Copy(ExpectedRoots, true);
        Header.SetRange("No.", ProductionNo);
        exit(not Header.IsEmpty());
    end;

    local procedure CapacityReceiptState(Capacity: Record "Capacity Ledger Entry"): Enum "Subc. WIP Evidence State"
    var
        Receipt: Record "Purch. Rcpt. Line" temporary;
        Output: Record "Capacity Ledger Entry" temporary;
        Certificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        Receipt.Copy(OriginalReceipts, true);
        Output.Copy(OriginalCapacity, true);
        Certificate.Copy(ExpectedRecords, true);
        Receipt.SetRange("Document No.", Capacity."Document No.");
        if Receipt.FindSet() then
            repeat
                Output.Reset();
                FilterOutput(Output, Receipt);
                Output.SetRange("Entry No.", Capacity."Entry No.");
                if not Output.IsEmpty() then
                    if Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId) then
                        if Certificate."Evidence State" in [Certificate."Evidence State"::LegacyWIP,
                            Certificate."Evidence State"::LegacyNonWIP, Certificate."Evidence State"::Native]
                        then
                            exit(Certificate."Evidence State");
            until Receipt.Next() = 0;
        exit("Subc. WIP Evidence State"::Unproven);
    end;

    local procedure InventoryHasCapacityProof(Inventory: Record "Item Ledger Entry"): Boolean
    var
        Capacity: Record "Capacity Ledger Entry" temporary;
    begin
        Capacity.Copy(OriginalCapacity, true);
        Capacity.SetRange("Order Type", Capacity."Order Type"::Production);
        Capacity.SetRange("Order No.", Inventory."Order No.");
        Capacity.SetRange("Order Line No.", Inventory."Order Line No.");
        Capacity.SetRange("Item Register No.", Inventory."Item Register No.");
        Capacity.SetRange("Document No.", Inventory."Document No.");
        Capacity.SetRange("Posting Date", Inventory."Posting Date");
        Capacity.SetRange("Item No.", Inventory."Item No.");
        Capacity.SetRange("Variant Code", Inventory."Variant Code");
        Capacity.SetRange("Last Output Line", true);
        if Inventory.Quantity > 0 then
            Capacity.SetFilter("Output Quantity", '>0')
        else
            Capacity.SetFilter("Output Quantity", '<0');
        if Capacity.FindSet() then
            repeat
                if (Capacity."WIP Item Qty." <> 0) or
                   InventoryHasReceiptProof(Inventory, Capacity)
                then
                    exit(true);
            until Capacity.Next() = 0;
        exit(false);
    end;

    local procedure InventoryHasReceiptProof(Inventory: Record "Item Ledger Entry"; Capacity: Record "Capacity Ledger Entry"): Boolean
    var
        Receipt: Record "Purch. Rcpt. Line" temporary;
        Output: Record "Capacity Ledger Entry" temporary;
        Certificate: Record "Subc. WIP Record Provenance" temporary;
    begin
        Receipt.Copy(OriginalReceipts, true);
        Output.Copy(OriginalCapacity, true);
        Certificate.Copy(ExpectedRecords, true);
        Receipt.SetRange("Document No.", Inventory."Document No.");
        if Receipt.FindSet() then
            repeat
                if InventoryMatchesReceipt(Inventory, Receipt) and
                   ((Receipt."Item Rcpt. Entry No." = 0) or (Receipt."Item Rcpt. Entry No." = Inventory."Entry No."))
                then begin
                    Output.Reset();
                    FilterOutput(Output, Receipt);
                    Output.SetRange("Entry No.", Capacity."Entry No.");
                    if not Output.IsEmpty() then
                        if Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId) then
                            if Certificate."Evidence State" in [Certificate."Evidence State"::LegacyWIP,
                                Certificate."Evidence State"::LegacyNonWIP, Certificate."Evidence State"::Native]
                            then
                                exit(true);
                end;
            until Receipt.Next() = 0;
        exit(false);
    end;

    local procedure LineHasClassifiedOutput(Line: Record "Prod. Order Line"): Boolean
    var
        Inventory: Record "Item Ledger Entry" temporary;
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
        FinishedQuantity: Decimal;
        RoundingPrecision: Decimal;
    begin
        Inventory.Copy(OriginalInventory, true);
        Inventory.SetRange("Order Type", Inventory."Order Type"::Production);
        Inventory.SetRange("Order No.", Line."Prod. Order No.");
        Inventory.SetRange("Order Line No.", Line."Line No.");
        Inventory.SetRange("Entry Type", Inventory."Entry Type"::Output);
        Inventory.SetRange("Item No.", Line."Item No.");
        Inventory.SetRange("Variant Code", Line."Variant Code");
        if not Inventory.FindSet() then
            exit(false);
        repeat
            if not InventoryHasCapacityProof(Inventory) then
                exit(false);
            FinishedQuantity += Inventory.Quantity;
        until Inventory.Next() = 0;
        RoundingPrecision := Line."Qty. Rounding Precision (Base)";
        if RoundingPrecision = 0 then
            RoundingPrecision := UnitOfMeasureManagement.QtyRndPrecision();
        exit(Round(FinishedQuantity - Line."Finished Qty. (Base)", RoundingPrecision) = 0);
    end;

    local procedure CaptureInventoryAndPending()
    var
        Witness: Record "Subc. WIP Record Provenance" temporary;
    begin
        OriginalInventory.Reset();
        if OriginalInventory.FindSet() then
            repeat
                if (OriginalInventory."Order Type" = OriginalInventory."Order Type"::Production) and
                   (OriginalInventory."Entry Type" = OriginalInventory."Entry Type"::Output) and
                   IsSelectedProduction(OriginalInventory."Order No.") and not InventoryHasCapacityProof(OriginalInventory)
                then begin
                    InitCertificate(Witness, Database::"Item Ledger Entry", OriginalInventory.SystemId, OriginalInventory."Document No.", 0);
                    SetTuple(Witness, OriginalInventory."Order No.", OriginalInventory."Order Line No.", 0, '', '',
                        OriginalInventory."Item No.", OriginalInventory."Variant Code", '');
                    CaptureUnlocatedWitness(Witness, OriginalInventory.SystemCreatedAt, true, 'OUTPUT-LINE-UNCERTAIN');
                end;
            until OriginalInventory.Next() = 0;
        OriginalJournals.Reset();
        if OriginalJournals.FindSet() then
            repeat
                if (OriginalJournals."Order Type" = OriginalJournals."Order Type"::Production) and
                   IsSelectedProduction(OriginalJournals."Order No.")
                then begin
                    InitCertificate(Witness, Database::"Item Journal Line", OriginalJournals.SystemId, OriginalJournals."Document No.", 0);
                    SetTuple(Witness, OriginalJournals."Order No.", OriginalJournals."Order Line No.",
                        OriginalJournals."Routing Reference No.", OriginalJournals."Routing No.", OriginalJournals."Operation No.",
                        OriginalJournals."Item No.", OriginalJournals."Variant Code", OriginalJournals."Work Center No.");
                    CaptureUnlocatedWitness(Witness, OriginalJournals.SystemCreatedAt, false, 'JOURNAL-PENDING');
                end;
            until OriginalJournals.Next() = 0;
    end;

    local procedure CaptureUnlocatedWitness(Witness: Record "Subc. WIP Record Provenance"; CreatedAt: DateTime; Executed: Boolean; Reason: Code[30])
    var
        Header: Record "Production Order" temporary;
        Line: Record "Prod. Order Line" temporary;
        OriginalLineNo: Integer;
        OriginalOperationNo: Code[10];
    begin
        Header.Copy(OriginalProduction, true);
        Line.Copy(OriginalProductionLines, true);
        Header.SetRange("No.", Witness."Prod. Order No.");
        OriginalLineNo := Witness."Prod. Order Line No.";
        OriginalOperationNo := Witness."Operation No.";
        if Header.FindSet() then
            repeat
                Witness."Prod. Order Line No." := OriginalLineNo;
                Witness."Operation No." := OriginalOperationNo;
                if (CreatedAt <> 0DT) and (Header.SystemCreatedAt <> 0DT) and (Header.SystemCreatedAt <= CreatedAt) then
                    if Line.Get(Header.Status, Header."No.", Witness."Prod. Order Line No.") then begin
                        if (Line.SystemCreatedAt <> 0DT) and (Line.SystemCreatedAt <= CreatedAt) and
                           (Line."Item No." = Witness."Item No.") and (Line."Variant Code" = Witness."Variant Code")
                        then begin
                            Witness."Root ID" := PlanRoot(Header);
                            if (Line."Routing Reference No." <> Witness."Routing Reference No.") or
                               (Line."Routing No." <> Witness."Routing No.")
                            then
                                Witness."Operation No." := '';
                            AddOperation(Witness, Executed, false, true, Reason);
                        end else begin
                            Witness."Root ID" := PlanRoot(Header);
                            Witness."Prod. Order Line No." := 0;
                            AddOperation(Witness, Executed, false, true, Reason);
                        end;
                    end else begin
                        Witness."Root ID" := PlanRoot(Header);
                        Witness."Prod. Order Line No." := 0;
                        AddOperation(Witness, Executed, false, true, Reason);
                    end;
            until Header.Next() = 0;
    end;

    local procedure AddOperation(Witness: Record "Subc. WIP Record Provenance"; Executed: Boolean; LegacyWIP: Boolean; Unproven: Boolean; Reason: Code[30])
    var
        State: Record "Subc. WIP Operation State" temporary;
    begin
        if IsNullGuid(Witness."Root ID") then
            exit;
        State."Root ID" := Witness."Root ID";
        State.Scope := State.Scope::Exact;
        State."Prod. Order Line No." := Witness."Prod. Order Line No.";
        State."Routing Reference No." := Witness."Routing Reference No.";
        State."Routing No." := Witness."Routing No.";
        State."Operation No." := Witness."Operation No.";
        if State."Prod. Order Line No." = 0 then
            State.Scope := State.Scope::Root
        else
            if State."Operation No." = '' then
                State.Scope := State.Scope::Line;
        if State.Scope <> State.Scope::Exact then begin
            State."Routing Reference No." := 0;
            State."Routing No." := '';
            State."Operation No." := '';
            Unproven := true;
        end;
        if not ExpectedOperations.Get(State."Root ID", State.Scope, State."Prod. Order Line No.",
             State."Routing Reference No.", State."Routing No.", State."Operation No.")
        then begin
            ExpectedOperations := State;
            ExpectedOperations."Generation ID" := GenerationID;
            ExpectedOperations."Policy Version" := 1;
            ExpectedOperations."Item No." := Witness."Item No.";
            ExpectedOperations."Variant Code" := Witness."Variant Code";
            ExpectedOperations."Work Center No." := Witness."Work Center No.";
            ExpectedOperations.Insert(false);
        end;
        ExpectedOperations."Has Execution" := ExpectedOperations."Has Execution" or Executed;
        ExpectedOperations."Has Legacy WIP" := ExpectedOperations."Has Legacy WIP" or (Executed and LegacyWIP);
        ExpectedOperations."Has Legacy Non-WIP" := ExpectedOperations."Has Legacy Non-WIP" or
            (Executed and not LegacyWIP and not Unproven and (Witness."Evidence State" <> Witness."Evidence State"::Native));
        ExpectedOperations."Has Unproven History" := ExpectedOperations."Has Unproven History" or Unproven;
        ExpectedOperations."Evidence Code" := Reason;
        ExpectedOperations."Witness Table ID" := Witness."Table ID";
        ExpectedOperations."Witness SystemId" := Witness."Record SystemId";
        ExpectedOperations.Modify(false);
    end;

    local procedure CaptureUnusedCapability()
    var
        Line: Record "Prod. Order Line" temporary;
        Header: Record "Production Order" temporary;
        Witness: Record "Subc. WIP Record Provenance" temporary;
        RootID: Guid;
        HasActivity: Boolean;
    begin
        Line.Copy(OriginalProductionLines, true);
        Header.Copy(OriginalProduction, true);
        OriginalRoutings.Reset();
        if OriginalRoutings.FindSet() then
            repeat
                Line.Reset();
                Line.SetRange(Status, OriginalRoutings.Status);
                Line.SetRange("Prod. Order No.", OriginalRoutings."Prod. Order No.");
                Line.SetRange("Routing Reference No.", OriginalRoutings."Routing Reference No.");
                Line.SetRange("Routing No.", OriginalRoutings."Routing No.");
                if Line.FindSet() then
                    repeat
                        if OriginalRoutings."WIP Item" or HasPlannedRoot(Line.Status, Line."Prod. Order No.") then begin
                            Header.Get(Line.Status, Line."Prod. Order No.");
                            RootID := PlanRoot(Header);
                            if not ExpectedOperations.Get(RootID, ExpectedOperations.Scope::Exact, Line."Line No.",
                                Line."Routing Reference No.", Line."Routing No.", OriginalRoutings."Operation No.")
                            then begin
                                InitCertificate(Witness, Database::"Prod. Order Routing Line", OriginalRoutings.SystemId, '', 0);
                                SetTuple(Witness, Line."Prod. Order No.", Line."Line No.", Line."Routing Reference No.",
                                    Line."Routing No.", OriginalRoutings."Operation No.", Line."Item No.", Line."Variant Code",
                                    OriginalRoutings."No.");
                                Witness."Root ID" := RootID;
                                AddOperation(Witness, false, false, false, 'ORIGINAL-UNUSED');
                                ExpectedOperations."Unused Capability at Capture" := OriginalRoutings."WIP Item" and
                                    not HasBroaderUncertainty(RootID, Line."Line No.");
                                if RoutingActivity.Get(OriginalRoutings.SystemId, HasActivity) then
                                    if HasActivity and HasCurrentRoutingWitness(Header, Line, OriginalRoutings) then begin
                                        ExpectedOperations."Unused Capability at Capture" := false;
                                        ExpectedOperations."Has Execution" := true;
                                        ExpectedOperations."Has Unproven History" := true;
                                        ExpectedOperations."Evidence Code" := 'ROUTING-OUTPUT-UNCERTAIN';
                                    end;
                            end;

                            ExpectedOperations."Routing Link Code" := OriginalRoutings."Routing Link Code";
                            ExpectedOperations."Previous Operation No." := OriginalRoutings."Previous Operation No.";
                            ExpectedOperations."Next Operation No." := OriginalRoutings."Next Operation No.";
                            ExpectedOperations.Modify(false);
                        end;
                    until Line.Next() = 0;
            until OriginalRoutings.Next() = 0;
    end;

    local procedure HasCurrentRoutingWitness(Header: Record "Production Order"; Line: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"): Boolean
    var
        Capacity: Record "Capacity Ledger Entry" temporary;
    begin
        Capacity.Copy(OriginalCapacity, true);
        Capacity.SetRange("Order Type", Capacity."Order Type"::Production);
        Capacity.SetRange("Order No.", Header."No.");
        Capacity.SetRange("Order Line No.", Line."Line No.");
        Capacity.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        Capacity.SetRange("Routing No.", Routing."Routing No.");
        Capacity.SetRange("Operation No.", Routing."Operation No.");
        Capacity.SetFilter(SystemCreatedAt, '>=%1', Header.SystemCreatedAt);
        exit(not Capacity.IsEmpty());
    end;

    local procedure HasPlannedRoot(Status: Enum "Production Order Status"; ProductionNo: Code[20]): Boolean
    var
        Header: Record "Production Order" temporary;
    begin
        Header.Copy(ExpectedRoots, true);
        exit(Header.Get(Status, ProductionNo));
    end;

    local procedure HasBroaderUncertainty(RootID: Guid; LineNo: Integer): Boolean
    var
        State: Record "Subc. WIP Operation State" temporary;
    begin
        State.Copy(ExpectedOperations, true);
        if State.Get(RootID, State.Scope::Root, 0, 0, '', '') then
            exit(true);
        exit(State.Get(RootID, State.Scope::Line, LineNo, 0, '', ''));
    end;

    local procedure CapturePlanningPending()
    var
        Planning: Record "Planning Routing Line" temporary;
        Line: Record "Prod. Order Line" temporary;
        Header: Record "Production Order" temporary;
        Witness: Record "Subc. WIP Record Provenance" temporary;
    begin
        Planning.Copy(OriginalPlanning, true);
        Line.Copy(OriginalProductionLines, true);
        Header.Copy(OriginalProduction, true);
        OriginalRequisition.Reset();
        OriginalRequisition.SetRange("Ref. Order Type", OriginalRequisition."Ref. Order Type"::"Prod. Order");
        if OriginalRequisition.FindSet() then
            repeat
                if HasPlannedRoot(OriginalRequisition."Ref. Order Status", OriginalRequisition."Ref. Order No.") then begin
                    Header.Get(OriginalRequisition."Ref. Order Status", OriginalRequisition."Ref. Order No.");
                    Planning.SetRange("Worksheet Template Name", OriginalRequisition."Worksheet Template Name");
                    Planning.SetRange("Worksheet Batch Name", OriginalRequisition."Journal Batch Name");
                    Planning.SetRange("Worksheet Line No.", OriginalRequisition."Line No.");
                    if Planning.FindSet() then
                        repeat
                            InitCertificate(Witness, Database::"Planning Routing Line", Planning.SystemId, '', 0);
                            Witness."Root ID" := PlanRoot(Header);
                            Witness."Prod. Order No." := Header."No.";
                            if Line.Get(Header.Status, Header."No.", OriginalRequisition."Ref. Line No.") then begin
                                SetTuple(Witness, Header."No.", Line."Line No.", Line."Routing Reference No.",
                                    Line."Routing No.", Planning."Operation No.", Line."Item No.", Line."Variant Code", Planning."Work Center No.");
                                if (Line."Routing Reference No." <> OriginalRequisition."Routing Reference No.") or
                                   (Line."Item No." <> OriginalRequisition."No.") or
                                   (Line."Variant Code" <> OriginalRequisition."Variant Code")
                                then
                                    Witness."Operation No." := '';
                            end;
                            AddOperation(Witness, false, false, true, 'PLANNING-PENDING');
                        until Planning.Next() = 0;
                end;
            until OriginalRequisition.Next() = 0;
        OriginalRequisition.Reset();
    end;

    local procedure VerifyUnchanged(Original: Variant)
    var
        Expected: RecordRef;
        Actual: RecordRef;
        ExpectedField: FieldRef;
        ActualField: FieldRef;
        VerificationError: ErrorInfo;
        FieldIndex: Integer;
    begin
        Expected.GetTable(Original);
        Expected.Reset();
        Actual.Open(Expected.Number);
        if Actual.Count() <> Expected.Count() then
            Error(CoverageErr);
        if Expected.FindSet() then
            repeat
                if not Actual.Get(Expected.RecordId) then
                    Error(CoverageErr);
                if Format(Actual.Field(Actual.SystemIdNo).Value, 0, 9) <>
                   Format(Expected.Field(Expected.SystemIdNo).Value, 0, 9)
                then
                    Error(CoverageErr);
                for FieldIndex := 1 to Expected.FieldCount do begin
                    ExpectedField := Expected.FieldIndex(FieldIndex);
                    if (ExpectedField.Class = FieldClass::Normal) and (ExpectedField.Number < 2000000000) then begin
                        ActualField := Actual.Field(ExpectedField.Number);
                        if Format(ExpectedField.Value, 0, 9) <> Format(ActualField.Value, 0, 9) then begin
                            VerificationError := ErrorInfo.Create(
                                StrSubstNo(OriginalChangedErr, Expected.RecordId, ExpectedField.Name), false);
                            VerificationError.ErrorType := ErrorType::Internal;
                            Error(VerificationError);
                        end;
                    end;
                end;
            until Expected.Next() = 0;
        Actual.Close();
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

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Subc. WIP Provenance Mgt.", 'OnAuthorizeLegacyCapture', '', false, false)]
    local procedure AuthorizeCapture(Value: Guid; var LegacyCaptureAuthorized: Boolean)
    var
        Setup: Record "Manufacturing Setup";
    begin
        RequireFrozen();
        Setup.LockTable();
        Setup.Get();
        if Authorizing and not Started and (Value = GenerationID) and Setup."Legacy Subcontracting" then
            LegacyCaptureAuthorized := true;
    end;

    var
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
        OriginalReceipts: Record "Purch. Rcpt. Line" temporary;
        OriginalHeaders: Record "Purchase Header" temporary;
        OriginalLines: Record "Purchase Line" temporary;
        OriginalArchives: Record "Purchase Line Archive" temporary;
        OriginalArchiveHeaders: Record "Purchase Header Archive" temporary;
        OriginalProduction: Record "Production Order" temporary;
        OriginalProductionLines: Record "Prod. Order Line" temporary;
        OriginalRoutings: Record "Prod. Order Routing Line" temporary;
        OriginalWorkCenters: Record "Work Center" temporary;
        OriginalCapacity: Record "Capacity Ledger Entry" temporary;
        OriginalInventory: Record "Item Ledger Entry" temporary;
        OriginalTransfers: Record "Transfer Line" temporary;
        OriginalShipments: Record "Transfer Shipment Line" temporary;
        OriginalTransferReceipts: Record "Transfer Receipt Line" temporary;
        OriginalJournals: Record "Item Journal Line" temporary;
        OriginalPlanning: Record "Planning Routing Line" temporary;
        OriginalRequisition: Record "Requisition Line" temporary;
        OriginalCertificates: Record "Subc. WIP Record Provenance" temporary;
        OriginalOperations: Record "Subc. WIP Operation State" temporary;
        Task2Planned: Boolean;
        TransientsPlanned: Boolean;
        MappedJournals: Record "Item Journal Line" temporary;
        MappedPlanning: Record "Planning Routing Line" temporary;
        MappedRequisition: Record "Requisition Line" temporary;
        MappedShipments: Record "Transfer Shipment Line" temporary;
        MappedTransferReceipts: Record "Transfer Receipt Line" temporary;
        MappedArchives: Record "Purchase Line Archive" temporary;
        MappedArchiveHeaders: Record "Purchase Header Archive" temporary;
        ExpectedRecords: Record "Subc. WIP Record Provenance" temporary;
        ExpectedTombstones: Record "Subc. WIP Record Provenance" temporary;
        ExpectedOperations: Record "Subc. WIP Operation State" temporary;
        ExpectedRoots: Record "Production Order" temporary;
        ExpectedProduction: Record "Production Order" temporary;
        GenerationID: Guid;
        CaptureCompany: Text[30];
        Frozen: Boolean;
        Started: Boolean;
        Authorizing: Boolean;
        AlreadyComplete: Boolean;
        RoutingActivity: Dictionary of [Guid, Boolean];
        LifecycleErr: Label 'Original WIP capture requires a fresh locked legacy-enabled migration attempt.';
        CoverageErr: Label 'Original WIP assessment coverage or identity changed during migration.';
        ClassificationErr: Label 'Required historical purchase operation classification cannot be resolved uniquely for %1.', Comment = '%1 = Original record key';
        RetainedConflictErr: Label 'Retained WIP certificate conflicts with original evidence for %1/%2.', Comment = '%1 = Table ID, %2 = Record SystemId';
        OriginalChangedErr: Label 'Original WIP input %1 changed in protected field %2.', Comment = '%1 = Record key, %2 = Field name';
}
#endif
