// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Warehouse.History;

codeunit 20585 "Subc. WIP Provenance Mgt."
{
    Access = Internal;
    Permissions = tabledata "Subc. WIP Record Provenance" = RIM,
                  tabledata "Subc. WIP Operation State" = RIM,
                  tabledata "Subc. WIP Provenance Setup" = RIM,
                  tabledata "Production Order" = RM;

    internal procedure AuthorizeLegacyCapture(GenerationID: Guid)
    begin
        AuthorizedGenerationID := GenerationID;
        AuthorizedCompany := CompanyName();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure BeginMigration(GenerationID: Guid)
    var
        Setup: Record "Subc. WIP Provenance Setup";
        Authorized: Boolean;
    begin
        // Consume the country migrator's approval on this instance before any persistence.
        Authorized := (AuthorizedGenerationID = GenerationID) and (AuthorizedCompany = CompanyName());
        Clear(AuthorizedGenerationID);
        Clear(AuthorizedCompany);
        if IsNullGuid(GenerationID) then
            RaiseInvariantError(GenerationErr);
        if not Authorized then
            RaiseInvariantError(AuthorizationErr);
        Setup.LockTable();
        if Setup.Get('') then begin
            AssertGeneration(Setup."Generation ID", Setup."Policy Version", GenerationID);
            if Setup.State <> Setup.State::Capturing then
                RaiseInvariantError(CaptureClosedErr);
        end else begin
            Setup.Init();
            Setup."Generation ID" := GenerationID;
            Setup."Policy Version" := 1;
            Setup.State := Setup.State::Capturing;
            Setup.Insert(false);
        end;
        CaptureGenerationID := GenerationID;
        CaptureCompany := CompanyName();
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure PersistCapturedRecord(var Expected: Record "Subc. WIP Record Provenance")
    var
        Existing: Record "Subc. WIP Record Provenance";
    begin
        RequireTemporary(Expected.IsTemporary());
        RequireCapture(Expected."Generation ID");
        AssertCertificateShape(Expected);
        AssertRecordIdentity(Expected);
        if Expected."Evidence Code" = 'FRESH-DRAFT' then
            RaiseInvariantError(FreshDraftErr);
        if (Expected."Evidence State" = Expected."Evidence State"::Native) or Expected."Source Used by Native WIP" then begin
            if not Existing.Get(Expected."Table ID", Expected."Record SystemId") then
                RaiseInvariantError(NativeCaptureErr);
            AssertEqual(Expected, Existing);
        end;
        WriteCertificate(Expected);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure PersistCapturedOperation(var Expected: Record "Subc. WIP Operation State")
    var
        Existing: Record "Subc. WIP Operation State";
    begin
        RequireTemporary(Expected.IsTemporary());
        RequireCapture(Expected."Generation ID");
        AssertOperationShape(Expected);
        Existing.LockTable();
        if Existing.Get(Expected."Root ID", Expected.Scope, Expected."Prod. Order Line No.",
             Expected."Routing Reference No.", Expected."Routing No.", Expected."Operation No.")
        then
            AssertEqual(Expected, Existing)
        else begin
            if Expected."Has Native WIP" then
                RaiseInvariantError(NativeCaptureErr);
            Existing := Expected;
            Existing.Insert(false);
        end;
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure PersistCapturedRoot(GenerationID: Guid; var Original: Record "Production Order"; ExpectedRoot: Guid)
    var
        Current: Record "Production Order";
    begin
        RequireTemporary(Original.IsTemporary());
        RequireCapture(GenerationID);
        if IsNullGuid(ExpectedRoot) then
            RaiseRootError();
        Current.LockTable();
        GetProductionOrder(Original, Current);
        if not IsNullGuid(Original."Subc. WIP Provenance Root") then
            if Original."Subc. WIP Provenance Root" <> ExpectedRoot then
                RaiseRootError();
        if Current."Subc. WIP Provenance Root" = ExpectedRoot then
            exit;
        if (Current."Subc. WIP Provenance Root" <> Original."Subc. WIP Provenance Root") or
           not IsNullGuid(Original."Subc. WIP Provenance Root")
        then
            RaiseRootError();
        AuthorizeRootInitialization(Current, ExpectedRoot);
        Current."Subc. WIP Provenance Root" := ExpectedRoot;
        Current.Modify(false);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CompleteMigration(GenerationID: Guid; var TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary; var TempExpectedOperations: Record "Subc. WIP Operation State" temporary; var TempExpectedRoots: Record "Production Order" temporary)
    var
        TempExpectedTombstones: Record "Subc. WIP Record Provenance" temporary;
    begin
        CompleteMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CompleteMigration(GenerationID: Guid; var TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary; var TempExpectedOperations: Record "Subc. WIP Operation State" temporary; var TempExpectedRoots: Record "Production Order" temporary; var TempExpectedTombstones: Record "Subc. WIP Record Provenance" temporary)
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.LockTable();
        Setup.Get('');
        AssertGeneration(Setup."Generation ID", Setup."Policy Version", GenerationID);
        if not (Setup.State in [Setup.State::Capturing, Setup.State::Complete]) then
            RaiseInvariantError(CaptureClosedErr);
        if Setup.State = Setup.State::Capturing then
            RequireCapture(GenerationID);
        VerifyMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones);
        if Setup.State = Setup.State::Complete then
            exit;
        Setup.State := Setup.State::Complete;
        Setup."Completed At" := CurrentDateTime();
        Setup.Modify(false);
        Clear(CaptureGenerationID);
        Clear(CaptureCompany);
    end;

    internal procedure VerifyMigration(GenerationID: Guid; var TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary; var TempExpectedOperations: Record "Subc. WIP Operation State" temporary; var TempExpectedRoots: Record "Production Order" temporary)
    var
        TempExpectedTombstones: Record "Subc. WIP Record Provenance" temporary;
    begin
        VerifyMigration(GenerationID, TempExpectedRecords, TempExpectedOperations, TempExpectedRoots, TempExpectedTombstones);
    end;

    internal procedure VerifyMigration(GenerationID: Guid; var TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary; var TempExpectedOperations: Record "Subc. WIP Operation State" temporary; var TempExpectedRoots: Record "Production Order" temporary; var TempExpectedTombstones: Record "Subc. WIP Record Provenance" temporary)
    var
        TempExpectedRecord: Record "Subc. WIP Record Provenance" temporary;
        TempExpectedOperation: Record "Subc. WIP Operation State" temporary;
        TempTombstone: Record "Subc. WIP Record Provenance" temporary;
        ActualRecord: Record "Subc. WIP Record Provenance";
        ActualOperation: Record "Subc. WIP Operation State";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get('');
        AssertGeneration(Setup."Generation ID", Setup."Policy Version", GenerationID);
        RequireTemporary(TempExpectedRecords.IsTemporary() and TempExpectedOperations.IsTemporary());
        RequireTemporary(TempExpectedTombstones.IsTemporary());
        TempTombstone.Copy(TempExpectedTombstones, true);
        TempTombstone.Reset();
        if TempTombstone.FindSet() then
            repeat
                if not TempExpectedRecords.Get(TempTombstone."Table ID", TempTombstone."Record SystemId") then
                    RaiseInvariantError(CoverageErr);
                AssertEqual(TempTombstone, TempExpectedRecords);
                AssertGeneration(TempTombstone."Generation ID", TempTombstone."Policy Version", GenerationID);
                AssertCapturedTombstone(TempTombstone, TempExpectedRecords);
            until TempTombstone.Next() = 0;
        TempExpectedRecord.Copy(TempExpectedRecords, true);
        TempExpectedRecord.Reset();
        ActualRecord.SetRange("Generation ID", GenerationID);
        if TempExpectedRecord.Count() <> ActualRecord.Count() then
            RaiseInvariantError(CoverageErr);
        if TempExpectedRecord.FindSet() then
            repeat
                AssertGeneration(TempExpectedRecord."Generation ID", TempExpectedRecord."Policy Version", GenerationID);
                if not ActualRecord.Get(TempExpectedRecord."Table ID", TempExpectedRecord."Record SystemId") then
                    RaiseInvariantError(CoverageErr);
                AssertEqual(TempExpectedRecord, ActualRecord);
                if not TempTombstone.Get(TempExpectedRecord."Table ID", TempExpectedRecord."Record SystemId") then
                    AssertRecordIdentity(ActualRecord);
            until TempExpectedRecord.Next() = 0;
        TempExpectedOperation.Copy(TempExpectedOperations, true);
        TempExpectedOperation.Reset();
        ActualOperation.SetRange("Generation ID", GenerationID);
        if TempExpectedOperation.Count() <> ActualOperation.Count() then
            RaiseInvariantError(CoverageErr);
        if TempExpectedOperation.FindSet() then
            repeat
                AssertGeneration(TempExpectedOperation."Generation ID", TempExpectedOperation."Policy Version", GenerationID);
                if not ActualOperation.Get(TempExpectedOperation."Root ID", TempExpectedOperation.Scope,
                     TempExpectedOperation."Prod. Order Line No.", TempExpectedOperation."Routing Reference No.",
                     TempExpectedOperation."Routing No.", TempExpectedOperation."Operation No.")
                then
                    RaiseInvariantError(CoverageErr);
                AssertEqual(TempExpectedOperation, ActualOperation);
            until TempExpectedOperation.Next() = 0;
        VerifyCapturedRoots(GenerationID, TempExpectedRoots);
    end;

    internal procedure AssertCapturedTombstone(var TempTombstone: Record "Subc. WIP Record Provenance"; var TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary)
    var
        TempChild: Record "Subc. WIP Record Provenance" temporary;
        Source: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
    begin
        // The sole absence exception is a frozen purchase-parent certificate anchored by a live certified receipt.
        RequireTemporary(TempTombstone.IsTemporary() and TempExpectedRecords.IsTemporary());
        AssertCertificateShape(TempTombstone);
        Source."Document Type" := Source."Document Type"::Order;
        if (TempTombstone."Table ID" <> Database::"Purchase Line") or
           (TempTombstone."Document Type" <> Source."Document Type".AsInteger()) or
           not (TempTombstone."Evidence State" in [TempTombstone."Evidence State"::Native, TempTombstone."Evidence State"::LegacyWIP,
               TempTombstone."Evidence State"::LegacyNonWIP]) or
           Source.GetBySystemId(TempTombstone."Record SystemId")
        then
            RaiseInvariantError(CoverageErr);
        TempChild.Copy(TempExpectedRecords, true);
        TempChild.Reset();
        TempChild.SetRange("Table ID", Database::"Purch. Rcpt. Line");
        TempChild.SetRange("Parent Table ID", TempTombstone."Table ID");
        TempChild.SetRange("Parent SystemId", TempTombstone."Record SystemId");
        TempChild.SetRange("Evidence State", TempTombstone."Evidence State");
        if TempChild.FindSet() then
            repeat
                if Receipt.GetBySystemId(TempChild."Record SystemId") then
                    if (Receipt.Type = Receipt.Type::Item) and
                       (Receipt."Order No." = TempTombstone."Document No.") and
                       (Receipt."Order Line No." = TempTombstone."Document Line No.") and
                       (TempChild."Root ID" = TempTombstone."Root ID")
                    then begin
                        AssertManufacturingIdentity(TempTombstone, TempChild);
                        AssertRecordIdentity(TempChild);
                        exit;
                    end;
            until TempChild.Next() = 0;
        RaiseInvariantError(CoverageErr);
    end;

    internal procedure VerifyCapturedRoots(GenerationID: Guid; var TempExpectedRoots: Record "Production Order" temporary)
    var
        TempExpected: Record "Production Order" temporary;
        Actual: Record "Production Order";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get('');
        AssertGeneration(Setup."Generation ID", Setup."Policy Version", GenerationID);
        RequireTemporary(TempExpectedRoots.IsTemporary());
        TempExpected.Copy(TempExpectedRoots, true);
        TempExpected.Reset();
        if TempExpected.FindSet() then
            repeat
                if IsNullGuid(TempExpected."Subc. WIP Provenance Root") then
                    RaiseRootError();
                GetProductionOrder(TempExpected, Actual);
                AssertEqual(TempExpected, Actual);
            until TempExpected.Next() = 0;
    end;

    internal procedure IsAssessmentComplete(): Boolean
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not Setup.Get('') then
            exit(false);
        AssertGeneration(Setup."Generation ID", Setup."Policy Version", Setup."Generation ID");
        exit(Setup.State = Setup.State::Complete);
    end;

    internal procedure TryGetCertificate(TableID: Integer; RecordSystemId: Guid; var Certificate: Record "Subc. WIP Record Provenance"): Boolean
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Clear(Certificate);
        if not GetOperationalSetup(Setup) then
            exit(false);
        if not Certificate.Get(TableID, RecordSystemId) then
            exit(false);
        AssertGeneration(Certificate."Generation ID", Certificate."Policy Version", Setup."Generation ID");
        AssertCertificateShape(Certificate);
        AssertRecordIdentity(Certificate);
        exit(true);
    end;

    internal procedure AssertRecordCanOperate(TableID: Integer; RecordSystemId: Guid; Operation: Text)
    var
        Certificate: Record "Subc. WIP Record Provenance";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if not TryGetCertificate(TableID, RecordSystemId, Certificate) then
            Error(MissingCertificateErr, TableID, RecordSystemId, Operation);
        case Certificate."Evidence State" of
            Certificate."Evidence State"::Unproven:
                Error(UnprovenRecordErr, TableID, RecordSystemId, Operation, Certificate."Evidence Code");
            Certificate."Evidence State"::LegacyWIP:
                Error(LegacyRecordErr, TableID, RecordSystemId, Operation, Certificate."Evidence Code");
        end;
        if IsNullGuid(Certificate."Root ID") then begin
            if (Certificate."Prod. Order No." <> '') or (Certificate."Prod. Order Line No." <> 0) or
               (Certificate."Operation No." <> '') or (Certificate."Routing No." <> '') or
               (Certificate."Routing Reference No." <> 0)
            then
                RaiseRootError();
            exit;
        end;
        AssertOperationCanUseWIP(Certificate."Root ID", Certificate."Prod. Order Line No.",
            Certificate."Routing Reference No.", Certificate."Routing No.", Certificate."Operation No.",
            Certificate."Source Operation No.");
    end;

    internal procedure AssertRecordCanReverse(TableID: Integer; RecordSystemId: Guid; Operation: Text)
    var
        Certificate: Record "Subc. WIP Record Provenance";
        Dependency: Record "Subc. WIP Record Provenance";
    begin
        AssertRecordCanOperate(TableID, RecordSystemId, Operation);
        if not TryGetCertificate(TableID, RecordSystemId, Certificate) then
            exit;
        if Certificate."Evidence State" <> Certificate."Evidence State"::LegacyNonWIP then
            exit;
        Dependency.SetRange("Root ID", Certificate."Root ID");
        Dependency.SetRange("Prod. Order Line No.", Certificate."Prod. Order Line No.");
        Dependency.SetRange("Routing Reference No.", Certificate."Routing Reference No.");
        Dependency.SetRange("Routing No.", Certificate."Routing No.");
        Dependency.SetRange("Source Operation No.", Certificate."Operation No.");
        Dependency.SetRange("Source Used by Native WIP", true);
        if Dependency.FindFirst() then begin
            AssertGeneration(Dependency."Generation ID", Dependency."Policy Version", Certificate."Generation ID");
            Error(NativeDependencyErr, TableID, RecordSystemId, Operation);
        end;
    end;

    internal procedure AssertOperationCanUseWIP(RootID: Guid; ProductionLineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; SourceOperationNo: Code[10])
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if IsNullGuid(RootID) then
            RaiseRootError();
        AssertOneOperation(Setup."Generation ID", RootID, ProductionLineNo, RoutingReferenceNo, RoutingNo, OperationNo);
        if SourceOperationNo <> '' then
            AssertOneOperation(Setup."Generation ID", RootID, ProductionLineNo, RoutingReferenceNo, RoutingNo, SourceOperationNo);
        AssertProcessingTopology(RootID, ProductionLineNo, RoutingReferenceNo, RoutingNo, OperationNo);
        if SourceOperationNo <> '' then
            AssertProcessingTopology(RootID, ProductionLineNo, RoutingReferenceNo, RoutingNo, SourceOperationNo);
    end;

    internal procedure AssertRootUnchanged(Current: Record "Production Order"; Original: Record "Production Order")
    begin
        if not IsNullGuid(Original."Subc. WIP Provenance Root") then
            if Current."Subc. WIP Provenance Root" <> Original."Subc. WIP Provenance Root" then
                RaiseRootError();
    end;

    internal procedure AssertPurchaseCanOperate(PurchaseLine: Record "Purchase Line"; Operation: Text)
    var
        Identity: Record "Subc. WIP Record Provenance";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        DescribePurchaseLine(PurchaseLine, Identity);
        if not IsConsumerCandidate(Identity, PurchaseLine."Transfer WIP Item") then
            exit;
        AssertRecordCanOperate(Database::"Purchase Line", PurchaseLine.SystemId, Operation);
        if TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Certificate) then
            AssertIdentity(Certificate, Identity);
    end;

    internal procedure AssertReceiptCanReverse(Receipt: Record "Purch. Rcpt. Line")
    begin
        if IsReceiptConsumerCandidate(Receipt) then
            AssertRecordCanReverse(Database::"Purch. Rcpt. Line", Receipt.SystemId, 'undo purchase receipt');
    end;

    local procedure IsReceiptConsumerCandidate(Receipt: Record "Purch. Rcpt. Line"): Boolean
    var
        Identity: Record "Subc. WIP Record Provenance";
    begin
        Identity."Table ID" := Database::"Purch. Rcpt. Line";
        Identity."Record SystemId" := Receipt.SystemId;
        SetManufacturingIdentity(Identity, Receipt."Prod. Order No.", Receipt."Prod. Order Line No.",
            Receipt."Routing Reference No.", Receipt."Routing No.", Receipt."Operation No.",
            Receipt."No.", Receipt."Variant Code", Receipt."Work Center No.");
        exit(IsConsumerCandidate(Identity, false));
    end;

    internal procedure AssertTransferCanOperate(TransferLine: Record "Transfer Line"; Operation: Text)
    var
        Identity: Record "Subc. WIP Record Provenance";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        DescribeTransferLine(TransferLine, Identity);
        if not IsConsumerCandidate(Identity, TransferLine."Transfer WIP Item") then
            exit;
        AssertRecordCanOperate(Database::"Transfer Line", TransferLine.SystemId, Operation);
        if TryGetCertificate(Database::"Transfer Line", TransferLine.SystemId, Certificate) then
            AssertIdentity(Certificate, Identity);
    end;

    internal procedure AssertShipmentCanReverse(Shipment: Record "Transfer Shipment Line")
    begin
        if IsShipmentConsumerCandidate(Shipment) then
            AssertRecordCanReverse(Database::"Transfer Shipment Line", Shipment.SystemId, 'undo transfer shipment');
    end;

    internal procedure AssertReceiptDerivedSources(TransferLine: Record "Transfer Line")
    var
        DerivedLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        TempDerivedSpecification: Record "Tracking Specification" temporary;
        Setup: Record "Subc. WIP Provenance Setup";
        ItemTrackingMgt: Codeunit "Item Tracking Management";
        RemainingBase: Decimal;
        DerivedBase: Decimal;
        HasTracking: Boolean;
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if TransferLine."Qty. to Receive" <= 0 then
            exit;
        DerivedLine.SetRange("Document No.", TransferLine."Document No.");
        DerivedLine.SetRange("Derived From Line No.", TransferLine."Line No.");
        if not DerivedLine.FindSet() then
            exit;
        // Mirror the read-only selection prefix of TransferOrder-Post Receipt.WriteDownDerivedLines.
        ReservationEntry.SetCurrentKey("Source ID", "Source Ref. No.", "Source Type", "Source Subtype",
            "Source Batch Name", "Source Prod. Order Line");
        ReservationEntry.SetRange("Source ID", TransferLine."Document No.");
        ReservationEntry.SetRange("Source Type", Database::"Transfer Line");
        ReservationEntry.SetRange("Source Subtype", 1);
        ReservationEntry.SetRange("Source Batch Name", '');
        ReservationEntry.SetRange("Source Prod. Order Line", TransferLine."Line No.");
        ReservationEntry.SetFilter("Qty. to Handle (Base)", '<>0');
        HasTracking := ItemTrackingMgt.SumUpItemTracking(ReservationEntry, TempDerivedSpecification, true, false);
        RemainingBase := TransferLine."Qty. to Receive (Base)";
        repeat
            AssertTransferCanOperate(DerivedLine, 'receive derived transfer source');
            DerivedBase := DerivedLine."Qty. to Receive (Base)";
            if HasTracking then begin
                DerivedBase := 0;
                TempDerivedSpecification.SetRange("Source Ref. No.", DerivedLine."Line No.");
                if TempDerivedSpecification.FindFirst() then
                    DerivedBase := TempDerivedSpecification."Qty. to Handle (Base)";
            end;
            if DerivedBase <= RemainingBase then
                RemainingBase -= DerivedBase
            else
                RemainingBase := 0;
        until (DerivedLine.Next() = 0) or (RemainingBase = 0);
    end;

    local procedure IsShipmentConsumerCandidate(Shipment: Record "Transfer Shipment Line"): Boolean
    var
        Identity: Record "Subc. WIP Record Provenance";
    begin
        Identity."Table ID" := Database::"Transfer Shipment Line";
        Identity."Record SystemId" := Shipment.SystemId;
        SetManufacturingIdentity(Identity, Shipment."Subc. Prod. Order No.", Shipment."Subc. Prod. Order Line No.",
            Shipment."Subc. Routing Reference No.", Shipment."Subc. Routing No.", Shipment."Subc. Operation No.",
            Shipment."Item No.", Shipment."Variant Code", Shipment."Subc. Work Center No.");
        exit(IsConsumerCandidate(Identity, Shipment."Transfer WIP Item"));
    end;

    internal procedure AssertTransferReceiptCanOperate(Receipt: Record "Transfer Receipt Line")
    var
        Identity: Record "Subc. WIP Record Provenance";
        TransferLine: Record "Transfer Line";
    begin
        // This posting hook receives an uninserted posted buffer. Its live source, not a fabricated posted ID, is authoritative.
        if TransferLine.Get(Receipt."Transfer Order No.", Receipt."Line No.") then begin
            AssertTransferCanOperate(TransferLine, 'post transfer receipt');
            exit;
        end;
        Identity."Table ID" := Database::"Transfer Receipt Line";
        Identity."Record SystemId" := Receipt.SystemId;
        SetManufacturingIdentity(Identity, Receipt."Subc. Prod. Order No.", Receipt."Subc. Prod. Order Line No.",
            Receipt."Subc. Routing Reference No.", Receipt."Subc. Routing No.", Receipt."Subc. Operation No.",
            Receipt."Item No.", Receipt."Variant Code", Receipt."Subc. Work Center No.");
        if IsConsumerCandidate(Identity, Receipt."Transfer WIP Item") then
            AssertRecordCanOperate(Database::"Transfer Receipt Line", Receipt.SystemId, 'post transfer receipt');
    end;

    internal procedure AssertPurchaseCreation(PurchaseLine: Record "Purchase Line")
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        AssertPurchaseCanOperate(PurchaseLine, 'create subcontracting transfer');
        if not ProdOrderLine.Get(ProdOrderLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.") then
            exit;
        if not RoutingLine.Get(ProdOrderLine.Status, ProdOrderLine."Prod. Order No.", PurchaseLine."Routing Reference No.",
             PurchaseLine."Routing No.", PurchaseLine."Operation No.")
        then
            exit;
        AssertCurrentPurchaseTarget(PurchaseLine, ProdOrderLine, RoutingLine);
        if RoutingLine."Transfer WIP Item" then
            AssertCreationSources(PurchaseLine, ProdOrderLine, RoutingLine);
    end;

    internal procedure AssertPurchaseReturnCreation(PurchaseLine: Record "Purchase Line")
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        AssertPurchaseCanOperate(PurchaseLine, 'create subcontracting return');
        if not ProdOrderLine.Get(ProdOrderLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.") then
            exit;
        if not RoutingLine.Get(ProdOrderLine.Status, ProdOrderLine."Prod. Order No.", PurchaseLine."Routing Reference No.",
             PurchaseLine."Routing No.", PurchaseLine."Operation No.")
        then
            exit;
        // A return sources the current operation, not the outbound transfer's predecessor filter.
        AssertCurrentPurchaseTarget(PurchaseLine, ProdOrderLine, RoutingLine);
    end;

    local procedure AssertCurrentPurchaseTarget(PurchaseLine: Record "Purchase Line"; ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
        ProductionOrder: Record "Production Order";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if not TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Certificate) then
            Error(MissingCertificateErr, Database::"Purchase Line", PurchaseLine.SystemId, 'create subcontracting transfer');
        ProductionOrder.Get(ProdOrderLine.Status, ProdOrderLine."Prod. Order No.");
        AssertProtectedLineComplete(ProductionOrder, ProdOrderLine);
        if Certificate."Root ID" <> ProductionOrder."Subc. WIP Provenance Root" then
            RaiseRootError();
        if (ProdOrderLine."Routing Reference No." <> PurchaseLine."Routing Reference No.") or
           (ProdOrderLine."Routing No." <> PurchaseLine."Routing No.") or
           (ProdOrderLine."Item No." <> PurchaseLine."No.") or (ProdOrderLine."Variant Code" <> PurchaseLine."Variant Code") or
           (RoutingLine."No." <> PurchaseLine."Work Center No.")
        then
            Error(ConsumerContextErr);
        AssertOperationCanUseWIP(ProductionOrder."Subc. WIP Provenance Root", ProdOrderLine."Line No.",
            ProdOrderLine."Routing Reference No.", ProdOrderLine."Routing No.", RoutingLine."Operation No.", '');
    end;

    internal procedure AssertCreationSources(PurchaseLine: Record "Purchase Line"; ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    var
        Identity: Record "Subc. WIP Record Provenance";
        ProductionOrder: Record "Production Order";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        AssertPurchaseCanOperate(PurchaseLine, 'create subcontracting transfer');
        if not GetOperationalSetup(Setup) then
            exit;
        DescribePurchaseLine(PurchaseLine, Identity);
        Identity."Generation ID" := Setup."Generation ID";
        // Reuse the same physical family, predecessor-filter and retained-deleted-source checks as native finalization.
        AssertNativeContext(Identity, ProdOrderLine, RoutingLine, ProductionOrder);
        AssertCreationPredecessors(Identity, ProdOrderLine, RoutingLine, ProductionOrder);
        AssertCurrentPurchaseTarget(PurchaseLine, ProdOrderLine, RoutingLine);
    end;

    internal procedure AssertJournalCanPost(JournalLine: Record "Item Journal Line")
    var
        PurchaseLine: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if JournalLine."Order Type" = JournalLine."Order Type"::Transfer then
            AssertTransferJournal(JournalLine);
        if JournalLine."Document Type" = JournalLine."Document Type"::"Purchase Receipt" then
            if Receipt.Get(JournalLine."Document No.", JournalLine."Document Line No.") then
                if JournalLine.Correction or (JournalLine.Quantity < 0) or (JournalLine."Output Quantity" < 0) then
                    AssertReceiptCanReverse(Receipt)
                else
                    if IsReceiptConsumerCandidate(Receipt) then
                        AssertRecordCanOperate(Database::"Purch. Rcpt. Line", Receipt.SystemId, 'post purchase receipt journal');
        if JournalLine."Subc. Purch. Order No." <> '' then
            if PurchaseLine.Get(PurchaseLine."Document Type"::Order, JournalLine."Subc. Purch. Order No.", JournalLine."Subc. Purch. Order Line No.") then
                AssertPurchaseCanOperate(PurchaseLine, 'post subcontracting journal')
            else
                if GetOperationalSetup(Setup) then
                    Error(ConsumerContextErr);

        if (JournalLine."Order Type" = JournalLine."Order Type"::Production) and
           ((JournalLine."Entry Type" = JournalLine."Entry Type"::Output) or (JournalLine."Operation No." <> ''))
        then
            AssertJournalOperation(JournalLine, JournalLine."Order No.", JournalLine."Order Line No.", JournalLine."Operation No.");
        if JournalLine."Order Type" <> JournalLine."Order Type"::Transfer then
            if (JournalLine."Subc. Prod. Order No." <> '') and (JournalLine."Subc. Operation No." <> '') then
                AssertJournalOperation(JournalLine, JournalLine."Subc. Prod. Order No.", JournalLine."Subc. Prod. Order Line No.", JournalLine."Subc. Operation No.");
    end;

    local procedure AssertTransferJournal(JournalLine: Record "Item Journal Line")
    var
        TransferLine: Record "Transfer Line";
        Setup: Record "Subc. WIP Provenance Setup";
        SourceNo: Code[20];
        SourceLineNo: Integer;
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if JournalLine."Entry Type" = JournalLine."Entry Type"::Transfer then
            if IsPostedEntryValuation(JournalLine) then
                exit;
        SourceNo := JournalLine."Order No.";
        SourceLineNo := JournalLine."Order Line No.";
        if JournalLine.Correction and (JournalLine."Document Type" = JournalLine."Document Type"::"Transfer Shipment") then
            ResolveShipmentCorrection(JournalLine, SourceNo, SourceLineNo);
        // The direct-transfer producer uses its copied document line number, not Order Line No.
        if JournalLine."Document Type" = JournalLine."Document Type"::"Direct Transfer" then begin
            SourceLineNo := JournalLine."Document Line No.";
            if (JournalLine."Order Line No." <> 0) and (JournalLine."Order Line No." <> SourceLineNo) then
                Error(ConsumerContextErr);
        end;
        if SourceLineNo <= 0 then
            Error(ConsumerContextErr);
        if not TransferLine.Get(SourceNo, SourceLineNo) then
            Error(ConsumerContextErr);
        if (TransferLine."Item No." <> JournalLine."Item No.") or
           (TransferLine."Variant Code" <> JournalLine."Variant Code")
        then
            Error(ConsumerContextErr);
        AssertTransferCanOperate(TransferLine, 'post transfer journal');
        // Transfer producers project Subc. identity only. Routing comes from the validated actual source certificate.
        if (JournalLine."Subc. Prod. Order No." <> '') or (JournalLine."Subc. Prod. Order Line No." <> 0) or
           (JournalLine."Subc. Operation No." <> '')
        then
            if (JournalLine."Subc. Prod. Order No." <> TransferLine."Subc. Prod. Order No.") or
               (JournalLine."Subc. Prod. Order Line No." <> TransferLine."Subc. Prod. Order Line No.") or
               (JournalLine."Subc. Operation No." <> TransferLine."Subc. Operation No.")
            then
                Error(ConsumerContextErr);
    end;

    local procedure ResolveShipmentCorrection(JournalLine: Record "Item Journal Line"; var SourceNo: Code[20]; var SourceLineNo: Integer)
    var
        OriginalEntry: Record "Item Ledger Entry";
        Shipment: Record "Transfer Shipment Line";
    begin
        // Undo uses the new correction line number. Only the applied entry identifies the original shipment line.
        if not OriginalEntry.Get(JournalLine."Applies-to Entry") then
            Error(ConsumerContextErr);
        if (OriginalEntry."Document Type" <> OriginalEntry."Document Type"::"Transfer Shipment") or
           (OriginalEntry."Document No." <> JournalLine."Document No.") or
           (OriginalEntry."Item No." <> JournalLine."Item No.") or (OriginalEntry."Variant Code" <> JournalLine."Variant Code")
        then
            Error(ConsumerContextErr);
        if not Shipment.Get(OriginalEntry."Document No.", OriginalEntry."Document Line No.") then
            Error(ConsumerContextErr);
        if (Shipment."Item No." <> JournalLine."Item No.") or (Shipment."Variant Code" <> JournalLine."Variant Code") or
           (Shipment."Transfer Order No." = '') or ((SourceNo <> '') and (SourceNo <> Shipment."Transfer Order No.")) or
           ((SourceLineNo <> 0) and (SourceLineNo <> Shipment."Trans. Order Line No."))
        then
            Error(ConsumerContextErr);
        AssertShipmentCanReverse(Shipment);
        SourceNo := Shipment."Transfer Order No.";
        SourceLineNo := Shipment."Trans. Order Line No.";
    end;

    internal procedure AssertWarehouseSource(SourceType: Integer; SourceSubtype: Integer; SourceNo: Code[20]; SourceLineNo: Integer)
    var
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not (SourceType in [Database::"Transfer Line", Database::"Purchase Line"]) then
            exit;
        if not GetOperationalSetup(Setup) then
            exit;
        case SourceType of
            Database::"Transfer Line":
                begin
                    TransferLine.Get(SourceNo, SourceLineNo);
                    AssertTransferCanOperate(TransferLine, 'process warehouse transfer');
                end;
            Database::"Purchase Line":
                begin
                    PurchaseLine.Get("Purchase Document Type".FromInteger(SourceSubtype), SourceNo, SourceLineNo);
                    AssertPurchaseCanOperate(PurchaseLine, 'process warehouse purchase');
                end;
        end;
    end;

    internal procedure AssertPostedWarehouseShipment(PostedLine: Record "Posted Whse. Shipment Line")
    var
        TransferLine: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if PostedLine."Source Type" <> Database::"Transfer Line" then
            exit;
        if not GetOperationalSetup(Setup) then
            exit;
        if TransferLine.Get(PostedLine."Source No.", PostedLine."Source Line No.") then begin
            AssertTransferCanOperate(TransferLine, 'post warehouse shipment journal');
            exit;
        end;
        // Source posting can have removed its live line. Only the actual posted descendant can replace that context.
        Shipment.Get(PostedLine."Posted Source No.", PostedLine."Source Line No.");
        if IsShipmentConsumerCandidate(Shipment) then
            AssertRecordCanOperate(Database::"Transfer Shipment Line", Shipment.SystemId, 'post warehouse shipment journal');
    end;

    internal procedure AssertPostedWarehouseReceipt(PostedLine: Record "Posted Whse. Receipt Line")
    var
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        Receipt: Record "Transfer Receipt Line";
        PurchaseReceipt: Record "Purch. Rcpt. Line";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not (PostedLine."Source Type" in [Database::"Transfer Line", Database::"Purchase Line"]) then
            exit;
        if not GetOperationalSetup(Setup) then
            exit;
        case PostedLine."Source Type" of
            Database::"Transfer Line":
                begin
                    if TransferLine.Get(PostedLine."Source No.", PostedLine."Source Line No.") then begin
                        AssertTransferCanOperate(TransferLine, 'post warehouse receipt journal');
                        exit;
                    end;
                    Receipt.Get(PostedLine."Posted Source No.", PostedLine."Source Line No.");
                    AssertTransferReceiptCanOperate(Receipt);
                end;
            Database::"Purchase Line":
                begin
                    if PurchaseLine.Get("Purchase Document Type".FromInteger(PostedLine."Source Subtype"), PostedLine."Source No.", PostedLine."Source Line No.") then begin
                        AssertPurchaseCanOperate(PurchaseLine, 'post warehouse receipt journal');
                        exit;
                    end;
                    PurchaseReceipt.Get(PostedLine."Posted Source No.", PostedLine."Source Line No.");
                    if IsReceiptConsumerCandidate(PurchaseReceipt) then
                        AssertRecordCanOperate(Database::"Purch. Rcpt. Line", PurchaseReceipt.SystemId, 'post warehouse receipt journal');
                end;
        end;
    end;

    local procedure IsPostedEntryValuation(JournalLine: Record "Item Journal Line"): Boolean
    var
        ItemEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        ItemEntryNo: BigInteger;
    begin
        if not JournalLine.Adjustment and (JournalLine."Value Entry Type" <> JournalLine."Value Entry Type"::Revaluation) then
            exit(false);
        if JournalLine.Correction or JournalLine.Subcontracting or (JournalLine."Operation No." <> '') or
           (JournalLine."Subc. Prod. Order No." <> '') or (JournalLine."Subc. Prod. Order Line No." <> 0) or
           (JournalLine."Subc. Operation No." <> '') or (JournalLine."Subc. Purch. Order No." <> '') or
           (JournalLine."Subc. Purch. Order Line No." <> 0) or
           (JournalLine."Output Quantity" <> 0) or (JournalLine."Output Quantity (Base)" <> 0) or not JournalLine.TimeIsEmpty()
        then
            exit(false);

        // Adjust Cost targets a value entry; summed revaluation targets the remaining item quantity.
        ItemEntryNo := JournalLine."Applies-to Entry";
        if JournalLine.Adjustment then begin
            if not ValueEntry.Get(JournalLine."Applies-to Value Entry") then
                exit(false);
            if JournalLine."Value Entry Type" = JournalLine."Value Entry Type"::"Direct Cost" then begin
                if ItemEntryNo <> 0 then
                    exit(false);
                ItemEntryNo := JournalLine."Item Shpt. Entry No.";
            end else
                if JournalLine."Item Shpt. Entry No." <> 0 then
                    exit(false);
            if (ValueEntry."Item Ledger Entry No." <> ItemEntryNo) or
               (ValueEntry."Document Type" <> JournalLine."Document Type") or
               (ValueEntry."Document No." <> JournalLine."Document No.") or
               (ValueEntry."Document Line No." <> JournalLine."Document Line No.")
            then
                exit(false);
        end else
            if (JournalLine."Item Shpt. Entry No." <> 0) or (JournalLine."Applies-to Value Entry" <> 0) then
                exit(false);
        if ItemEntryNo <= 0 then
            exit(false);
        if not ItemEntry.Get(ItemEntryNo) then
            exit(false);
        exit((ItemEntry."Entry Type" = JournalLine."Entry Type") and
            (ItemEntry."Order Type" = JournalLine."Order Type") and (ItemEntry."Order No." = JournalLine."Order No.") and
            (ItemEntry."Order Line No." = JournalLine."Order Line No.") and (ItemEntry."Item No." = JournalLine."Item No.") and
            (ItemEntry."Variant Code" = JournalLine."Variant Code") and (ItemEntry."Location Code" = JournalLine."Location Code"));
    end;

    local procedure AssertJournalOperation(JournalLine: Record "Item Journal Line"; ProductionNo: Code[20]; LineNo: Integer; OperationNo: Code[10])
    var
        ProductionLine: Record "Prod. Order Line";
        ProductionOrder: Record "Production Order";
        Setup: Record "Subc. WIP Provenance Setup";
        Dependency: Record "Subc. WIP Record Provenance";
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if (JournalLine."Entry Type" = JournalLine."Entry Type"::Output) and (OperationNo = '') then
            if JournalLine.Adjustment or (JournalLine."Value Entry Type" = JournalLine."Value Entry Type"::Revaluation) then begin
                if IsPostedEntryValuation(JournalLine) then
                    exit;
            end else
                // Invoice-only output without an inventory movement does not execute a routing operation.
                if not JournalLine.Correction and (JournalLine.Quantity = 0) and (JournalLine."Quantity (Base)" = 0) and
                   (JournalLine."Output Quantity" = 0) and (JournalLine."Output Quantity (Base)" = 0)
                then
                    if JournalLine.OutputValuePosting() then
                        exit;
        // BaseApp posts new output against Released. Corrections and valuations can refer to older orders.
        if (JournalLine."Order Type" = JournalLine."Order Type"::Production) and
           (JournalLine."Entry Type" = JournalLine."Entry Type"::Output) and
           (JournalLine."Order No." = ProductionNo) and (JournalLine."Order Line No." = LineNo) and
           not JournalLine.Correction and not JournalLine.Adjustment and
           (JournalLine."Value Entry Type" <> JournalLine."Value Entry Type"::Revaluation) and
           (JournalLine.Quantity >= 0) and (JournalLine."Output Quantity" >= 0) and
           (JournalLine."Quantity (Base)" >= 0) and (JournalLine."Output Quantity (Base)" >= 0)
        then
            ProductionLine.SetRange(Status, ProductionLine.Status::Released);
        ProductionLine.SetRange("Prod. Order No.", ProductionNo);
        ProductionLine.SetRange("Line No.", LineNo);
        if ProductionLine.Count() <> 1 then
            Error(ConsumerContextErr);
        ProductionLine.FindFirst();
        ProductionOrder.Get(ProductionLine.Status, ProductionNo);
        AssertProtectedLineComplete(ProductionOrder, ProductionLine);
        if (ProductionLine."Routing Reference No." <> JournalLine."Routing Reference No.") or
           (ProductionLine."Routing No." <> JournalLine."Routing No.")
        then
            Error(ConsumerContextErr);
        AssertOperationCanUseWIP(ProductionOrder."Subc. WIP Provenance Root", LineNo,
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", OperationNo, '');
        if not (JournalLine.Correction or (JournalLine.Quantity < 0) or (JournalLine."Output Quantity" < 0)) then
            exit;
        Dependency.SetRange("Root ID", ProductionOrder."Subc. WIP Provenance Root");
        Dependency.SetRange("Prod. Order Line No.", LineNo);
        Dependency.SetRange("Routing Reference No.", ProductionLine."Routing Reference No.");
        Dependency.SetRange("Routing No.", ProductionLine."Routing No.");
        Dependency.SetRange("Source Operation No.", OperationNo);
        Dependency.SetRange("Source Used by Native WIP", true);
        if Dependency.FindFirst() then begin
            AssertGeneration(Dependency."Generation ID", Dependency."Policy Version", Setup."Generation ID");
            Error(NativeOperationDependencyErr, ProductionOrder."Subc. WIP Provenance Root", LineNo, OperationNo);
        end;
    end;

    local procedure IsConsumerCandidate(Identity: Record "Subc. WIP Record Provenance"; WIPItem: Boolean): Boolean
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        if WIPItem or (Identity."Prod. Order No." <> '') or (Identity."Prod. Order Line No." <> 0) or
           (Identity."Routing No." <> '') or (Identity."Routing Reference No." <> 0) or
           (Identity."Operation No." <> '') or (Identity."Work Center No." <> '')
        then
            exit(true);
        // A cleared current flag cannot hide captured/inherited ancestry; ordinary fresh nonmanufacturing rows remain ordinary.
        if Certificate.Get(Identity."Table ID", Identity."Record SystemId") then
            exit(not IsFreshDraft(Certificate));
        exit(false);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure InitializeRoot(var ProductionOrder: Record "Production Order")
    var
        Current: Record "Production Order";
    begin
        if ProductionOrder.IsTemporary() then
            RaiseInvariantError(StrSubstNo(IdentityErr, Database::"Production Order", ProductionOrder.SystemId));
        Current.LockTable();
        GetProductionOrder(ProductionOrder, Current);
        if Current."Subc. WIP Provenance Root" <> ProductionOrder."Subc. WIP Provenance Root" then
            RaiseRootError();
        if IsNullGuid(Current."Subc. WIP Provenance Root") then begin
            Current."Subc. WIP Provenance Root" := CreateGuid();
            AuthorizeRootInitialization(ProductionOrder, Current."Subc. WIP Provenance Root");
            Current.Modify(false);
        end;
        ProductionOrder := Current;
    end;

    local procedure AuthorizeRootInitialization(Original: Record "Production Order"; RootID: Guid)
    var
        Lifecycle: Codeunit "Subc. WIP Prod. Lifecycle";
    begin
        Lifecycle.ExpectRootInitialization(Original, RootID);
    end;

    internal procedure TransferRoot(FromProductionOrder: Record "Production Order"; var ToProductionOrder: Record "Production Order")
    var
        Source: Record "Production Order";
        Destination: Record "Production Order";
        Lifecycle: Codeunit "Subc. WIP Prod. Lifecycle";
    begin
        GetProductionOrder(FromProductionOrder, Source);
        if IsNullGuid(Source."Subc. WIP Provenance Root") or
           (Source."Subc. WIP Provenance Root" <> FromProductionOrder."Subc. WIP Provenance Root")
        then
            RaiseRootError();
        if (ToProductionOrder.Status = Source.Status) or ToProductionOrder.IsTemporary() then
            RaiseRootError();
        if ToProductionOrder."No." <> '' then
            if Destination.Get(ToProductionOrder.Status, ToProductionOrder."No.") then
                RaiseRootError();
        if not IsNullGuid(ToProductionOrder."Subc. WIP Provenance Root") then
            if ToProductionOrder."Subc. WIP Provenance Root" <> Source."Subc. WIP Provenance Root" then
                RaiseRootError();
        ToProductionOrder."Subc. WIP Provenance Root" := Source."Subc. WIP Provenance Root";
        AssertProductionHeaderIdentity(ToProductionOrder, Source);
        // The one-shot relationship is bound to this destination buffer, not to an ambient skip flag.
        ToProductionOrder.SystemId := CreateGuid();
        Lifecycle.ExpectStatusTransfer(Source, ToProductionOrder);
    end;

    internal procedure AssertProductionRefresh(ProductionOrder: Record "Production Order"; CalcLines: Boolean; CalcRoutings: Boolean; CalcComponents: Boolean)
    var
        State: Record "Subc. WIP Operation State";
        ProductionLine: Record "Prod. Order Line";
        Current: Record "Production Order";
    begin
        if ProductionOrder.IsTemporary() or not IsAssessmentComplete() then
            exit;
        GetProductionOrder(ProductionOrder, Current);
        State.SetRange("Root ID", Current."Subc. WIP Provenance Root");
        if State.FindSet() then
            repeat
                if IsProtectedTopology(State) then begin
                    if CalcLines or (CalcRoutings and (State.Scope <> State.Scope::Exact)) then
                        RaiseInvariantError(TopologyErr);
                    if State.Scope = State.Scope::Exact then begin
                        if not ProductionLine.Get(Current.Status, Current."No.", State."Prod. Order Line No.") then
                            RaiseInvariantError(TopologyErr);
                        AssertStateLine(State, ProductionLine);
                        AssertCurrentStateRouting(State, ProductionLine);
                        if CalcRoutings then
                            AssertSourceStateRouting(State, ProductionLine);
                    end;
                end;
            until State.Next() = 0;
    end;

    internal procedure AssertProductionHeaderIdentity(Current: Record "Production Order"; Original: Record "Production Order")
    var
        State: Record "Subc. WIP Operation State";
    begin
        AssertRootUnchanged(Current, Original);
        if not IsAssessmentComplete() then
            exit;
        if (Current."Source Type" = Original."Source Type") and (Current."Source No." = Original."Source No.") and
           (Current."Routing No." = Original."Routing No.") and (Current."Variant Code" = Original."Variant Code")
        then
            exit;
        State.SetRange("Root ID", Original."Subc. WIP Provenance Root");
        if State.FindSet() then
            repeat
                if IsProtectedTopology(State) then
                    RaiseInvariantError(TopologyErr);
            until State.Next() = 0;
    end;

    internal procedure AssertPlannedProductionOutput(Header: Record "Production Order"; ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line"; JournalLine: Record "Item Journal Line")
    var
        Dependency: Record "Subc. WIP Record Provenance";
    begin
        if not IsAssessmentComplete() then
            exit;
        // Reservation/dimension work still belongs to the original production line. Do not let
        // a mutable journal callback redirect that work before the lower journal identity guard.
        if (JournalLine."Entry Type" <> JournalLine."Entry Type"::Output) or
           (JournalLine."Order Type" <> JournalLine."Order Type"::Production) or
           (JournalLine."Order No." <> Header."No.") or
           (JournalLine."Order Line No." <> ProductionLine."Line No.") or
           (JournalLine."Routing Reference No." <> ProductionLine."Routing Reference No.") or
           (JournalLine."Routing No." <> ProductionLine."Routing No.") or
           (JournalLine."Operation No." <> RoutingLine."Operation No.") or
           (JournalLine."Item No." <> ProductionLine."Item No.") or
           (JournalLine."Variant Code" <> ProductionLine."Variant Code")
        then
            RaiseInvariantError(TopologyErr);
        AssertAutomaticOutputCompatibility(Header."Subc. WIP Provenance Root", ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", RoutingLine."Operation No.");
        AssertOperationCanUseWIP(Header."Subc. WIP Provenance Root", ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", RoutingLine."Operation No.", '');
        if not (JournalLine.Correction or (JournalLine."Output Quantity" < 0)) then
            exit;
        Dependency.SetRange("Root ID", Header."Subc. WIP Provenance Root");
        Dependency.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        Dependency.SetRange("Routing Reference No.", ProductionLine."Routing Reference No.");
        Dependency.SetRange("Routing No.", ProductionLine."Routing No.");
        Dependency.SetRange("Source Operation No.", RoutingLine."Operation No.");
        Dependency.SetRange("Source Used by Native WIP", true);
        if not Dependency.IsEmpty() then
            Error(NativeOperationDependencyErr, Header."Subc. WIP Provenance Root", ProductionLine."Line No.", RoutingLine."Operation No.");
    end;

    local procedure AssertAutomaticOutputCompatibility(RootID: Guid; LineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10])
    var
        State: Record "Subc. WIP Operation State";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get('');
        if State.Get(RootID, State.Scope::Root, 0, 0, '', '') then
            AssertAutomaticOutputState(State, Setup."Generation ID", LineNo, OperationNo);
        if State.Get(RootID, State.Scope::Line, LineNo, 0, '', '') then
            AssertAutomaticOutputState(State, Setup."Generation ID", LineNo, OperationNo);
        if State.Get(RootID, State.Scope::Exact, LineNo, RoutingReferenceNo, RoutingNo, OperationNo) then
            AssertAutomaticOutputState(State, Setup."Generation ID", LineNo, OperationNo);
    end;

    local procedure AssertAutomaticOutputState(State: Record "Subc. WIP Operation State"; GenerationID: Guid; LineNo: Integer; OperationNo: Code[10])
    begin
        AssertGeneration(State."Generation ID", State."Policy Version", GenerationID);
        AssertOperationShape(State);
        if State."Has Unproven History" then
            Error(AutomaticOutputCompatibilityErr,
                StrSubstNo(UnprovenOperationErr, State."Root ID", LineNo, OperationNo, State."Evidence Code"), ProductName.Short());
        if State."Has Legacy WIP" then
            Error(AutomaticOutputCompatibilityErr,
                StrSubstNo(LegacyOperationErr, State."Root ID", LineNo, OperationNo, State."Evidence Code"), ProductName.Short());
    end;

    internal procedure AssertProductionCalculation(ProductionLine: Record "Prod. Order Line"; CalcRouting: Boolean; DeleteRelations: Boolean)
    var
        Header: Record "Production Order";
        State: Record "Subc. WIP Operation State";
        OtherLine: Record "Prod. Order Line";
        DeletesRoutingFamily: Boolean;
    begin
        if ProductionLine.IsTemporary() or not IsAssessmentComplete() then
            exit;
        Header.Get(ProductionLine.Status, ProductionLine."Prod. Order No.");
        if DeleteRelations then begin
            // DeleteRelations removes every routing number at this reference if no sibling retains the routing.
            OtherLine.SetRange(Status, ProductionLine.Status);
            OtherLine.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
            OtherLine.SetRange("Routing No.", ProductionLine."Routing No.");
            OtherLine.SetRange("Routing Reference No.", ProductionLine."Routing Reference No.");
            OtherLine.SetFilter("Line No.", '<>%1', ProductionLine."Line No.");
            DeletesRoutingFamily := OtherLine.IsEmpty();
        end;
        State.SetRange("Root ID", Header."Subc. WIP Provenance Root");
        if State.FindSet() then
            repeat
                if IsProtectedTopology(State) and
                   ((State.Scope = State.Scope::Root) or (State."Prod. Order Line No." = ProductionLine."Line No.") or
                    (DeletesRoutingFamily and StateIntersectsRoutingDeletion(State, ProductionLine)))
                then begin
                    if (State.Scope <> State.Scope::Exact) or (State."Prod. Order Line No." <> ProductionLine."Line No.") or
                       (DeletesRoutingFamily and not CalcRouting)
                    then
                        RaiseInvariantError(TopologyErr);
                    AssertStateLine(State, ProductionLine);
                    if CalcRouting then
                        AssertSourceStateRouting(State, ProductionLine)
                    else
                        AssertCurrentStateRouting(State, ProductionLine);
                end;
            until State.Next() = 0;
    end;

    local procedure StateIntersectsRoutingDeletion(State: Record "Subc. WIP Operation State"; ProductionLine: Record "Prod. Order Line"): Boolean
    var
        AffectedLine: Record "Prod. Order Line";
    begin
        if State.Scope = State.Scope::Exact then
            exit(State."Routing Reference No." = ProductionLine."Routing Reference No.");
        if State.Scope <> State.Scope::Line then
            exit(false);
        // A missing owner cannot prove that its uncertainty lies outside the deleted reference.
        if not AffectedLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", State."Prod. Order Line No.") then
            exit(true);
        exit(AffectedLine."Routing Reference No." = ProductionLine."Routing Reference No.");
    end;

    internal procedure AssertProductionLineIdentity(var Current: Record "Prod. Order Line"; Original: Record "Prod. Order Line")
    var
        Header: Record "Production Order";
        State: Record "Subc. WIP Operation State";
    begin
        if Current.IsTemporary() or not IsAssessmentComplete() then
            exit;
        if Header.Get(Original.Status, Original."Prod. Order No.") then begin
            State.SetRange("Root ID", Header."Subc. WIP Provenance Root");
            if State.FindSet() then
                repeat
                    if IsProtectedTopology(State) and
                       ((State.Scope = State.Scope::Root) or (State."Prod. Order Line No." = Original."Line No."))
                    then
                        if (Current.Status <> Original.Status) or
                           (Current."Prod. Order No." <> Original."Prod. Order No.") or
                           (Current."Line No." <> Original."Line No.") or
                           (Current."Item No." <> Original."Item No.") or
                           (Current."Variant Code" <> Original."Variant Code") or
                           (Current."Routing Reference No." <> Original."Routing Reference No.") or
                           (Current."Routing No." <> Original."Routing No.")
                        then
                            RaiseInvariantError(TopologyErr);
                until State.Next() = 0;
        end;
        Header.Get(Current.Status, Current."Prod. Order No.");
        State.Reset();
        State.SetRange("Root ID", Header."Subc. WIP Provenance Root");
        State.SetRange(Scope, State.Scope::Exact);
        State.SetRange("Prod. Order Line No.", Current."Line No.");
        if State.FindSet() then
            repeat
                if IsProtectedTopology(State) then
                    AssertStateLine(State, Current);
            until State.Next() = 0;
    end;

    internal procedure AssertProductionRoutingIdentity(var Current: Record "Prod. Order Routing Line"; Original: Record "Prod. Order Routing Line")
    var
        Header: Record "Production Order";
        State: Record "Subc. WIP Operation State";
        ProductionLine: Record "Prod. Order Line";
    begin
        if Current.IsTemporary() or not IsAssessmentComplete() then
            exit;
        if Header.Get(Original.Status, Original."Prod. Order No.") then begin
            State.SetRange("Root ID", Header."Subc. WIP Provenance Root");
            if State.FindSet() then
                repeat
                    if IsProtectedTopology(State) and IsRoutingStateFamily(State, Header, Original) then
                        if (Current.Status <> Original.Status) or
                           (Current."Prod. Order No." <> Original."Prod. Order No.") or
                           (Current."Routing Reference No." <> Original."Routing Reference No.") or
                           (Current."Routing No." <> Original."Routing No.") or
                           (Current."Operation No." <> Original."Operation No.") or
                           (Current.Type <> Original.Type) or (Current."No." <> Original."No.") or
                           (Current."Work Center No." <> Original."Work Center No.") or
                           (Current."Routing Link Code" <> Original."Routing Link Code") or
                           (Current."Previous Operation No." <> Original."Previous Operation No.") or
                           (Current."Next Operation No." <> Original."Next Operation No.")
                        then
                            RaiseInvariantError(TopologyErr);
                until State.Next() = 0;
        end;
        if not Header.Get(Current.Status, Current."Prod. Order No.") then
            exit;
        State.Reset();
        State.SetRange("Root ID", Header."Subc. WIP Provenance Root");
        State.SetRange(Scope, State.Scope::Exact);
        State.SetRange("Routing Reference No.", Current."Routing Reference No.");
        State.SetRange("Routing No.", Current."Routing No.");
        State.SetRange("Operation No.", Current."Operation No.");
        if State.FindSet() then
            repeat
                if IsProtectedTopology(State) then begin
                    if not ProductionLine.Get(Current.Status, Current."Prod. Order No.", State."Prod. Order Line No.") then
                        RaiseInvariantError(TopologyErr);
                    AssertStateLine(State, ProductionLine);
                    AssertStateRouting(State, Current);
                end;
            until State.Next() = 0;
    end;

    local procedure IsRoutingStateFamily(State: Record "Subc. WIP Operation State"; Header: Record "Production Order"; RoutingLine: Record "Prod. Order Routing Line"): Boolean
    var
        ProductionLine: Record "Prod. Order Line";
    begin
        case State.Scope of
            State.Scope::Root:
                exit(true);
            State.Scope::Line:
                if ProductionLine.Get(Header.Status, Header."No.", State."Prod. Order Line No.") then
                    exit((ProductionLine."Routing Reference No." = RoutingLine."Routing Reference No.") and
                        (ProductionLine."Routing No." = RoutingLine."Routing No."));
            State.Scope::Exact:
                exit((State."Routing Reference No." = RoutingLine."Routing Reference No.") and
                    (State."Routing No." = RoutingLine."Routing No.") and
                    (State."Operation No." = RoutingLine."Operation No."));
        end;
        exit(false);
    end;

    local procedure AssertProcessingTopology(RootID: Guid; ProductionLineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10])
    var
        Header: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        State: Record "Subc. WIP Operation State";
    begin
        State.SetRange("Root ID", RootID);
        State.SetRange(Scope, State.Scope::Exact);
        State.SetRange("Prod. Order Line No.", ProductionLineNo);
        State.SetRange("Routing Reference No.", RoutingReferenceNo);
        State.SetRange("Routing No.", RoutingNo);
        State.SetRange("Operation No.", OperationNo);
        if State.FindSet() then
            repeat
                if IsProtectedTopology(State) then begin
                    Header.SetRange("Subc. WIP Provenance Root", RootID);
                    if Header.Count() <> 1 then
                        RaiseInvariantError(TopologyErr);
                    Header.FindFirst();
                    if not ProductionLine.Get(Header.Status, Header."No.", ProductionLineNo) then
                        RaiseInvariantError(TopologyErr);
                    AssertStateLine(State, ProductionLine);
                    AssertCurrentStateRouting(State, ProductionLine);
                end;
            until State.Next() = 0;
    end;

    local procedure AssertProtectedLineComplete(Header: Record "Production Order"; ProductionLine: Record "Prod. Order Line")
    var
        State: Record "Subc. WIP Operation State";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        State.SetRange("Root ID", Header."Subc. WIP Provenance Root");
        State.SetRange(Scope, State.Scope::Exact);
        State.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        if State.FindSet() then
            repeat
                // This is a completeness assertion, not a scan of alternative source permissions.
                if IsProtectedTopology(State) then
                    if not RoutingLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.",
                         State."Routing Reference No.", State."Routing No.", State."Operation No.")
                    then
                        RaiseInvariantError(TopologyErr);
            until State.Next() = 0;
    end;

    local procedure IsProtectedTopology(State: Record "Subc. WIP Operation State"): Boolean
    var
        Dependency: Record "Subc. WIP Record Provenance";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get('');
        AssertGeneration(State."Generation ID", State."Policy Version", Setup."Generation ID");
        if State."Has Execution" or State."Has Legacy WIP" or State."Has Unproven History" or State."Has Native WIP" or
           (State."Evidence Code" = 'NATIVE-DEPENDENCY')
        then
            exit(true);
        Dependency.SetRange("Root ID", State."Root ID");
        Dependency.SetRange("Prod. Order Line No.", State."Prod. Order Line No.");
        Dependency.SetRange("Routing Reference No.", State."Routing Reference No.");
        Dependency.SetRange("Routing No.", State."Routing No.");
        Dependency.SetRange("Source Operation No.", State."Operation No.");
        Dependency.SetRange("Source Used by Native WIP", true);
        if not Dependency.IsEmpty() then
            exit(true);
        Dependency.SetRange("Source Operation No.");
        Dependency.SetRange("Operation No.", State."Operation No.");
        exit(not Dependency.IsEmpty());
    end;

    local procedure AssertStateLine(State: Record "Subc. WIP Operation State"; ProductionLine: Record "Prod. Order Line")
    begin
        if (State."Prod. Order Line No." <> ProductionLine."Line No.") or
           (State."Routing Reference No." <> ProductionLine."Routing Reference No.") or
           (State."Routing No." <> ProductionLine."Routing No.") or
           (State."Item No." <> ProductionLine."Item No.") or
           (State."Variant Code" <> ProductionLine."Variant Code")
        then
            RaiseInvariantError(TopologyErr);
    end;

    local procedure AssertStateRouting(State: Record "Subc. WIP Operation State"; RoutingLine: Record "Prod. Order Routing Line")
    begin
        if (State."Routing Reference No." <> RoutingLine."Routing Reference No.") or
           (State."Routing No." <> RoutingLine."Routing No.") or
           (State."Operation No." <> RoutingLine."Operation No.") or
           ((RoutingLine.Type = RoutingLine.Type::"Work Center") and (State."Work Center No." <> RoutingLine."No.")) or
           (State."Work Center No." <> RoutingLine."Work Center No.") or
           (State."Routing Link Code" <> RoutingLine."Routing Link Code") or
           (State."Previous Operation No." <> RoutingLine."Previous Operation No.") or
           (State."Next Operation No." <> RoutingLine."Next Operation No.")
        then
            RaiseInvariantError(TopologyErr);
    end;

    local procedure AssertCurrentStateRouting(State: Record "Subc. WIP Operation State"; ProductionLine: Record "Prod. Order Line")
    var
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        if not RoutingLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.",
             State."Routing Reference No.", State."Routing No.", State."Operation No.")
        then
            RaiseInvariantError(TopologyErr);
        AssertStateRouting(State, RoutingLine);
    end;

    local procedure AssertSourceStateRouting(State: Record "Subc. WIP Operation State"; ProductionLine: Record "Prod. Order Line")
    var
        SourceRouting: Record "Routing Line";
        Candidate: Record "Prod. Order Routing Line";
    begin
        // TransferRouting reads this exact version; never consult the currently active version instead.
        if not SourceRouting.Get(ProductionLine."Routing No.", ProductionLine."Routing Version Code", State."Operation No.") then
            RaiseInvariantError(TopologyErr);
        Candidate."Routing Reference No." := ProductionLine."Routing Reference No.";
        Candidate."Routing No." := ProductionLine."Routing No.";
        Candidate."Operation No." := SourceRouting."Operation No.";
        Candidate.Type := SourceRouting.Type;
        Candidate."No." := SourceRouting."No.";
        Candidate."Work Center No." := SourceRouting."Work Center No.";
        Candidate."Routing Link Code" := SourceRouting."Routing Link Code";
        Candidate."Previous Operation No." := SourceRouting."Previous Operation No.";
        Candidate."Next Operation No." := SourceRouting."Next Operation No.";
        AssertStateRouting(State, Candidate);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure RegisterInherited(SourceTableID: Integer; SourceSystemId: Guid; var DestinationIdentity: Record "Subc. WIP Record Provenance")
    var
        Source: Record "Subc. WIP Record Provenance";
        Candidate: Record "Subc. WIP Record Provenance";
        Existing: Record "Subc. WIP Record Provenance";
    begin
        RequireTemporary(DestinationIdentity.IsTemporary());
        if (SourceTableID = DestinationIdentity."Table ID") and
           (SourceSystemId = DestinationIdentity."Record SystemId")
        then
            RaiseInvariantError(InheritanceErr);
        if not TryGetCertificate(SourceTableID, SourceSystemId, Source) then
            Error(MissingCertificateErr, SourceTableID, SourceSystemId, 'inheritance');
        AssertInheritanceRelation(SourceTableID, DestinationIdentity."Table ID");
        AssertRecordIdentity(DestinationIdentity);
        AssertManufacturingIdentity(Source, DestinationIdentity);
        Candidate := DestinationIdentity;
        Candidate."Evidence State" := Source."Evidence State";
        Candidate."Generation ID" := Source."Generation ID";
        Candidate."Policy Version" := Source."Policy Version";
        Candidate."Parent Table ID" := SourceTableID;
        Candidate."Parent SystemId" := SourceSystemId;
        Candidate."Root ID" := Source."Root ID";
        Candidate."Evidence Code" := 'INHERITED';
        Candidate."Witness Table ID" := Source."Witness Table ID";
        Candidate."Witness SystemId" := Source."Witness SystemId";
        Candidate."Source Operation No." := Source."Source Operation No.";
        Candidate."Source Used by Native WIP" := Source."Source Used by Native WIP";
        AssertCertificateShape(Candidate);
        AssertRecordIdentity(Candidate);
        if Source."Evidence State" = Source."Evidence State"::Native then
            AssertRecordCanOperate(SourceTableID, SourceSystemId, 'native inheritance');
        Existing.LockTable();
        if Existing.Get(Candidate."Table ID", Candidate."Record SystemId") then
            if IsFreshDraft(Existing) then begin
                FinalizeFresh(Existing, Candidate);
                exit;
            end;
        WriteCertificate(Candidate);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CertifyFreshPurchaseLine(PurchaseLine: Record "Purchase Line"; ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    var
        Candidate: Record "Subc. WIP Record Provenance";
        Existing: Record "Subc. WIP Record Provenance";
        Current: Record "Purchase Line";
        Header: Record "Purchase Header";
        ProductionOrder: Record "Production Order";
    begin
        RequireNativeCandidate(Database::"Purchase Line", PurchaseLine.SystemId, Existing);
        if not Current.GetBySystemId(PurchaseLine.SystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, Database::"Purchase Line", PurchaseLine.SystemId));
        DescribeRecord(Database::"Purchase Line", Current.SystemId, Candidate);
        Candidate."Generation ID" := Existing."Generation ID";
        AssertPurchaseBuffer(PurchaseLine, Candidate);
        Header.Get(Current."Document Type", Current."Document No.");
        if (Current."Document Type" <> Current."Document Type"::Order) or
           (Current.Type <> Current.Type::Item) or
           (Current."Quantity Received" <> 0) or (Current."Quantity Invoiced" <> 0)
        then
            RaiseInvariantError(FreshDraftErr);
        AssertNativeContext(Candidate, ProdOrderLine, RoutingLine, ProductionOrder);
        if RoutingLine."Transfer WIP Item" then
            AssertCreationPredecessors(Candidate, ProdOrderLine, RoutingLine, ProductionOrder);
        FinalizeNative(Candidate, Existing, ProductionOrder."Subc. WIP Provenance Root", 'NATIVE-PURCHASE');
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CertifyFreshTransferLine(TransferLine: Record "Transfer Line"; ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    var
        Candidate: Record "Subc. WIP Record Provenance";
        SuppliedIdentity: Record "Subc. WIP Record Provenance";
        Existing: Record "Subc. WIP Record Provenance";
        Current: Record "Transfer Line";
        Header: Record "Transfer Header";
        ProductionOrder: Record "Production Order";
    begin
        RequireNativeCandidate(Database::"Transfer Line", TransferLine.SystemId, Existing);
        if not Current.GetBySystemId(TransferLine.SystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, Database::"Transfer Line", TransferLine.SystemId));
        DescribeRecord(Database::"Transfer Line", Current.SystemId, Candidate);
        Candidate."Generation ID" := Existing."Generation ID";
        DescribeTransferLine(TransferLine, SuppliedIdentity);
        AssertIdentity(SuppliedIdentity, Candidate);
        Header.Get(Current."Document No.");
        if (Current."Quantity Shipped" <> 0) or (Current."Quantity Received" <> 0) then
            RaiseInvariantError(FreshDraftErr);
        AssertNativeContext(Candidate, ProdOrderLine, RoutingLine, ProductionOrder);
        if Candidate."Source Operation No." = '' then
            AssertCreationPredecessors(Candidate, ProdOrderLine, RoutingLine, ProductionOrder);
        AssertTransferSource(Candidate, RoutingLine, ProductionOrder);
        Candidate."Source Used by Native WIP" := Current."Transfer WIP Item" and (Candidate."Source Operation No." <> '');
        FinalizeNative(Candidate, Existing, ProductionOrder."Subc. WIP Provenance Root", 'NATIVE-TRANSFER');
    end;

    internal procedure AssertRequisitionProducer(RequisitionLine: Record "Requisition Line")
    var
        Identity: Record "Subc. WIP Record Provenance";
        Current: Record "Requisition Line";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not GetOperationalSetup(Setup) then
            exit;
        if (RequisitionLine."Prod. Order No." = '') and (RequisitionLine."Operation No." = '') then
            exit;
        if RequisitionLine.IsTemporary() or not Current.GetBySystemId(RequisitionLine.SystemId) then
            Error(ConsumerContextErr);
        if (Current."Worksheet Template Name" <> RequisitionLine."Worksheet Template Name") or
           (Current."Journal Batch Name" <> RequisitionLine."Journal Batch Name") or
           (Current."Line No." <> RequisitionLine."Line No.") or
           (Current.Type <> Current.Type::Item) or (Current.Type <> RequisitionLine.Type) or
           (Current."No." <> RequisitionLine."No.") or (Current."Variant Code" <> RequisitionLine."Variant Code") or
           (Current."Vendor No." <> RequisitionLine."Vendor No.") or
           (Current."Prod. Order No." <> RequisitionLine."Prod. Order No.") or
           (Current."Prod. Order Line No." <> RequisitionLine."Prod. Order Line No.") or
           (Current."Routing Reference No." <> RequisitionLine."Routing Reference No.") or
           (Current."Routing No." <> RequisitionLine."Routing No.") or
           (Current."Operation No." <> RequisitionLine."Operation No.") or
           (Current."Work Center No." <> RequisitionLine."Work Center No.")
        then
            Error(ConsumerContextErr);
        ProductionLine.Get(ProductionLine.Status::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Prod. Order Line No.");
        RoutingLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", RequisitionLine."Routing Reference No.",
            RequisitionLine."Routing No.", RequisitionLine."Operation No.");
        SetManufacturingIdentity(Identity, ProductionLine."Prod. Order No.", ProductionLine."Line No.",
            RequisitionLine."Routing Reference No.", RequisitionLine."Routing No.", RequisitionLine."Operation No.",
            RequisitionLine."No.", RequisitionLine."Variant Code", RequisitionLine."Work Center No.");
        Identity."Generation ID" := Setup."Generation ID";
        AssertNativeContext(Identity, ProductionLine, RoutingLine, ProductionOrder);
        if RoutingLine."Transfer WIP Item" then
            AssertCreationPredecessors(Identity, ProductionLine, RoutingLine, ProductionOrder);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CertifyRequisitionPurchase(PurchaseLine: Record "Purchase Line"; RequisitionLine: Record "Requisition Line")
    var
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        Current: Record "Purchase Line";
        Candidate: Record "Subc. WIP Record Provenance";
        Existing: Record "Subc. WIP Record Provenance";
    begin
        if not IsAssessmentComplete() then
            exit;
        if (RequisitionLine."Prod. Order No." = '') and (RequisitionLine."Operation No." = '') then
            exit;
        AssertRequisitionProducer(RequisitionLine);
        if (PurchaseLine."Prod. Order No." <> RequisitionLine."Prod. Order No.") or
           (PurchaseLine."Prod. Order Line No." <> RequisitionLine."Prod. Order Line No.") or
           (PurchaseLine."Routing Reference No." <> RequisitionLine."Routing Reference No.") or
           (PurchaseLine."Routing No." <> RequisitionLine."Routing No.") or
           (PurchaseLine."Operation No." <> RequisitionLine."Operation No.") or
           (PurchaseLine."No." <> RequisitionLine."No.") or
           (PurchaseLine."Variant Code" <> RequisitionLine."Variant Code") or
           (PurchaseLine."Buy-from Vendor No." <> RequisitionLine."Vendor No.")
        then
            Error(ConsumerContextErr);
        ProductionLine.Get(ProductionLine.Status::Released, RequisitionLine."Prod. Order No.", RequisitionLine."Prod. Order Line No.");
        RoutingLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", RequisitionLine."Routing Reference No.",
            RequisitionLine."Routing No.", RequisitionLine."Operation No.");
        Current.GetBySystemId(PurchaseLine.SystemId);
        AssertEqual(PurchaseLine, Current);
        Existing.LockTable();
        if not TryGetCertificate(Database::"Purchase Line", Current.SystemId, Existing) then
            RaiseInvariantError(FreshDraftErr);
        if (Current."Document Type" <> Current."Document Type"::Order) or
           (Current.Type <> Current.Type::Item) or
           (IsFreshDraft(Existing) and ((Current."Quantity Received" <> 0) or (Current."Quantity Invoiced" <> 0)))
        then
            RaiseInvariantError(FreshDraftErr);
        DescribeRecord(Database::"Purchase Line", Current.SystemId, Candidate);
        Candidate."Generation ID" := Existing."Generation ID";
        AssertNativeContext(Candidate, ProductionLine, RoutingLine, ProductionOrder);
        Candidate."Evidence State" := Candidate."Evidence State"::Native;
        Candidate."Policy Version" := 1;
        Candidate."Root ID" := ProductionOrder."Subc. WIP Provenance Root";
        Candidate."Parent Table ID" := Database::"Requisition Line";
        Candidate."Parent SystemId" := RequisitionLine.SystemId;
        Candidate."Evidence Code" := 'NATIVE-REQUISITION';
        AssertCertificateShape(Candidate);
        FinalizeProducer(Existing, Candidate);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure CertifyPurchaseTransfer(PurchaseLine: Record "Purchase Line"; TransferLine: Record "Transfer Line")
    var
        Source: Record "Subc. WIP Record Provenance";
        TempCandidate: Record "Subc. WIP Record Provenance" temporary;
        Existing: Record "Subc. WIP Record Provenance";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        ProductionOrder: Record "Production Order";
        Current: Record "Transfer Line";
    begin
        if not IsAssessmentComplete() then
            exit;
        Current.GetBySystemId(TransferLine.SystemId);
        AssertEqual(TransferLine, Current);
        AssertPurchaseCanOperate(PurchaseLine, 'create purchase transfer');
        if not TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Source) then
            Error(ConsumerContextErr);
        if (TransferLine."Subc. Purch. Order No." <> PurchaseLine."Document No.") or
           (TransferLine."Subc. Purch. Order Line No." <> PurchaseLine."Line No.")
        then
            Error(ConsumerContextErr);
        DescribeRecord(Database::"Transfer Line", TransferLine.SystemId, TempCandidate);
        AssertManufacturingIdentity(Source, TempCandidate);
        TempCandidate."Generation ID" := Source."Generation ID";
        ProductionLine.Get(ProductionLine.Status::Released, TempCandidate."Prod. Order No.", TempCandidate."Prod. Order Line No.");
        RoutingLine.Get(ProductionLine.Status, TempCandidate."Prod. Order No.", TempCandidate."Routing Reference No.",
            TempCandidate."Routing No.", TempCandidate."Operation No.");
        AssertNativeContext(TempCandidate, ProductionLine, RoutingLine, ProductionOrder);
        if ProductionOrder."Subc. WIP Provenance Root" <> Source."Root ID" then
            RaiseRootError();
        if TempCandidate."Source Operation No." = '' then
            AssertCreationPredecessors(TempCandidate, ProductionLine, RoutingLine, ProductionOrder);
        AssertTransferSource(TempCandidate, RoutingLine, ProductionOrder);
        TempCandidate."Evidence State" := Source."Evidence State";
        TempCandidate."Policy Version" := Source."Policy Version";
        TempCandidate."Parent Table ID" := Source."Table ID";
        TempCandidate."Parent SystemId" := Source."Record SystemId";
        TempCandidate."Root ID" := Source."Root ID";
        TempCandidate."Evidence Code" := 'PURCHASE-TRANSFER';
        TempCandidate."Source Used by Native WIP" := TransferLine."Transfer WIP Item" and (TempCandidate."Source Operation No." <> '');
        AssertCertificateShape(TempCandidate);
        Existing.LockTable();
        if not Existing.Get(TempCandidate."Table ID", TempCandidate."Record SystemId") then
            RaiseInvariantError(FreshDraftErr);
        if IsFreshDraft(Existing) then
            FinalizeFresh(Existing, TempCandidate)
        else
            AssertEqual(TempCandidate, Existing);
        RememberTransferDependency(TempCandidate);
    end;

    internal procedure CertifyRequisitionComponent(PurchaseLine: Record "Purchase Line"; RequisitionLine: Record "Requisition Line"; Component: Record "Prod. Order Component")
    var
        Candidate: Record "Subc. WIP Record Provenance";
        Existing: Record "Subc. WIP Record Provenance";
        ProductionOrder: Record "Production Order";
        Current: Record "Purchase Line";
    begin
        if not IsAssessmentComplete() then
            exit;
        AssertRequisitionProducer(RequisitionLine);
        AssertComponent(Component, RequisitionLine."Prod. Order No.", RequisitionLine."Prod. Order Line No.",
            RequisitionLine."Routing Reference No.", RequisitionLine."Routing No.", RequisitionLine."Operation No.");
        DescribeRecord(Database::"Purchase Line", PurchaseLine.SystemId, Candidate);
        Current.GetBySystemId(PurchaseLine.SystemId);
        AssertEqual(PurchaseLine, Current);
        if (PurchaseLine."Subc. Prod. Comp. Line No." <> Component."Line No.") or
           (PurchaseLine."No." <> Component."Item No.") or (PurchaseLine."Variant Code" <> Component."Variant Code") or
           (PurchaseLine."Quantity Received" <> 0) or (PurchaseLine."Quantity Invoiced" <> 0) or
           PurchaseLine."Transfer WIP Item" or
           (Candidate."Prod. Order No." <> RequisitionLine."Prod. Order No.") or
           (Candidate."Prod. Order Line No." <> RequisitionLine."Prod. Order Line No.") or
           (Candidate."Routing Reference No." <> RequisitionLine."Routing Reference No.") or
           (Candidate."Routing No." <> RequisitionLine."Routing No.") or
           (Candidate."Operation No." <> RequisitionLine."Operation No.") or
           (Candidate."Work Center No." <> RequisitionLine."Work Center No.") or
           (Current."Document Type" <> Current."Document Type"::Order) or
           (Current."Buy-from Vendor No." <> RequisitionLine."Vendor No.")
        then
            Error(ConsumerContextErr);
        Existing.LockTable();
        if not TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Existing) then
            RaiseInvariantError(FreshDraftErr);
        ProductionOrder.Get(Component.Status, Component."Prod. Order No.");
        Candidate."Evidence State" := Candidate."Evidence State"::Native;
        Candidate."Generation ID" := Existing."Generation ID";
        Candidate."Policy Version" := 1;
        Candidate."Root ID" := ProductionOrder."Subc. WIP Provenance Root";
        Candidate."Parent Table ID" := Database::"Prod. Order Component";
        Candidate."Parent SystemId" := Component.SystemId;
        Candidate."Witness Table ID" := Database::"Requisition Line";
        Candidate."Witness SystemId" := RequisitionLine.SystemId;
        Candidate."Evidence Code" := 'NATIVE-COMPONENT';
        AssertCertificateShape(Candidate);
        FinalizeProducer(Existing, Candidate);
    end;

    internal procedure CertifyComponentTransfer(PurchaseLine: Record "Purchase Line"; TransferLine: Record "Transfer Line"; Component: Record "Prod. Order Component")
    var
        Candidate: Record "Subc. WIP Record Provenance";
        Source: Record "Subc. WIP Record Provenance";
        Existing: Record "Subc. WIP Record Provenance";
        Current: Record "Transfer Line";
        ProductionOrder: Record "Production Order";
    begin
        if not IsAssessmentComplete() then
            exit;
        Current.GetBySystemId(TransferLine.SystemId);
        AssertEqual(TransferLine, Current);
        AssertPurchaseCanOperate(PurchaseLine, 'create component transfer');
        if not TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Source) then
            Error(ConsumerContextErr);
        AssertComponent(Component, Source."Prod. Order No.", Source."Prod. Order Line No.",
            Source."Routing Reference No.", Source."Routing No.", Source."Operation No.");
        ProductionOrder.Get(Component.Status, Component."Prod. Order No.");
        if ProductionOrder."Subc. WIP Provenance Root" <> Source."Root ID" then
            RaiseRootError();
        DescribeRecord(Database::"Transfer Line", TransferLine.SystemId, Candidate);
        if (TransferLine."Subc. Purch. Order No." <> Source."Document No.") or
           (TransferLine."Subc. Purch. Order Line No." <> Source."Document Line No.") or
           (TransferLine."Subc. Prod. Ord. Comp Line No." <> Component."Line No.") or
           (Candidate."Item No." <> Component."Item No.") or (Candidate."Variant Code" <> Component."Variant Code") or
           (Candidate."Prod. Order No." <> Source."Prod. Order No.") or
           (Candidate."Prod. Order Line No." <> Source."Prod. Order Line No.") or
           (Candidate."Routing Reference No." <> Source."Routing Reference No.") or
           (Candidate."Routing No." <> Source."Routing No.") or (Candidate."Operation No." <> Source."Operation No.") or
           (Candidate."Work Center No." <> Source."Work Center No.") or
           TransferLine."Transfer WIP Item" or (TransferLine."Quantity Shipped" <> 0) or (TransferLine."Quantity Received" <> 0)
        then
            Error(ConsumerContextErr);
        Existing.Get(Candidate."Table ID", Candidate."Record SystemId");
        Candidate."Evidence State" := Source."Evidence State";
        Candidate."Generation ID" := Source."Generation ID";
        Candidate."Policy Version" := 1;
        Candidate."Root ID" := Source."Root ID";
        Candidate."Parent Table ID" := Source."Table ID";
        Candidate."Parent SystemId" := Source."Record SystemId";
        Candidate."Evidence Code" := 'COMPONENT-TRANSFER';
        AssertCertificateShape(Candidate);
        FinalizeProducer(Existing, Candidate);
    end;

    local procedure AssertComponent(Component: Record "Prod. Order Component"; ProductionNo: Code[20]; LineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10])
    var
        Current: Record "Prod. Order Component";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        if not Current.GetBySystemId(Component.SystemId) then
            Error(ConsumerContextErr);
        AssertEqual(Component, Current);
        RoutingLine.Get(Component.Status, ProductionNo, RoutingReferenceNo, RoutingNo, OperationNo);
        if (Component.Status <> Component.Status::Released) or
           (Component."Prod. Order No." <> ProductionNo) or (Component."Prod. Order Line No." <> LineNo) or
           (Component."Routing Link Code" <> RoutingLine."Routing Link Code")
        then
            Error(ConsumerContextErr);
    end;

    local procedure FinalizeProducer(Existing: Record "Subc. WIP Record Provenance"; Candidate: Record "Subc. WIP Record Provenance")
    begin
        if IsFreshDraft(Existing) then
            FinalizeFresh(Existing, Candidate)
        else
            AssertEqual(Candidate, Existing);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure RecordTransferExecution(TransferLine: Record "Transfer Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
        Current: Record "Transfer Line";
    begin
        if not IsAssessmentComplete() then
            exit;
        AssertTransferCanOperate(TransferLine, 'record native transfer execution');
        Current.GetBySystemId(TransferLine.SystemId);
        if Current."Transfer WIP Item" <> TransferLine."Transfer WIP Item" then
            Error(ConsumerContextErr);
        if not Current."Transfer WIP Item" then
            exit;
        if not TryGetCertificate(Database::"Transfer Line", TransferLine.SystemId, Certificate) then
            Error(ConsumerContextErr);
        if (Certificate."Source Operation No." <> '') and not Certificate."Source Used by Native WIP" then
            Error(ConsumerContextErr);
        RecordNativeOperation(Certificate, Certificate."Operation No.", true);
        if Certificate."Source Operation No." <> '' then
            RecordNativeOperation(Certificate, Certificate."Source Operation No.", true);
    end;

    [CommitBehavior(CommitBehavior::Error)]
    internal procedure RecordPurchaseReceiptExecution(PurchaseLine: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line")
    var
        Identity: Record "Subc. WIP Record Provenance";
        Certificate: Record "Subc. WIP Record Provenance";
        Current: Record "Purchase Line";
    begin
        if not IsAssessmentComplete() or ((Receipt.Quantity = 0) and (Receipt."Quantity (Base)" = 0)) or
           (Receipt."Prod. Order No." = '')
        then
            exit;
        DescribeRecord(Database::"Purch. Rcpt. Line", Receipt.SystemId, Identity);
        if not IsConsumerCandidate(Identity, false) then
            exit;
        AssertPurchaseCanOperate(PurchaseLine, 'record purchase receipt execution');
        Current.GetBySystemId(PurchaseLine.SystemId);
        if not TryGetCertificate(Database::"Purch. Rcpt. Line", Receipt.SystemId, Certificate) then
            Error(ConsumerContextErr);
        if (Certificate."Parent Table ID" <> Database::"Purchase Line") or
           (Certificate."Parent SystemId" <> PurchaseLine.SystemId) or IsNullGuid(Certificate."Root ID")
        then
            Error(ConsumerContextErr);
        RecordNativeOperation(Certificate, Certificate."Operation No.", Current."Transfer WIP Item");
    end;

    local procedure RecordNativeOperation(Certificate: Record "Subc. WIP Record Provenance"; OperationNo: Code[10]; NativeWIP: Boolean)
    begin
        RememberNativeTopology(Certificate, OperationNo, true, NativeWIP);
    end;

    local procedure RememberNativeTopology(Certificate: Record "Subc. WIP Record Provenance"; OperationNo: Code[10]; Executed: Boolean; NativeWIP: Boolean)
    var
        State: Record "Subc. WIP Operation State";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        State.LockTable();
        if State.Get(Certificate."Root ID", State.Scope::Exact, Certificate."Prod. Order Line No.",
             Certificate."Routing Reference No.", Certificate."Routing No.", OperationNo)
        then begin
            AssertCompatibleState(State, Certificate."Generation ID");
            if not Executed or (State."Has Execution" and (not NativeWIP or State."Has Native WIP")) then
                exit;
            State."Has Execution" := Executed;
            State."Has Native WIP" := State."Has Native WIP" or NativeWIP;
            State.Modify(false);
            exit;
        end;
        RoutingLine.Get(RoutingLine.Status::Released, Certificate."Prod. Order No.", Certificate."Routing Reference No.",
            Certificate."Routing No.", OperationNo);
        State.Init();
        State."Root ID" := Certificate."Root ID";
        State.Scope := State.Scope::Exact;
        State."Prod. Order Line No." := Certificate."Prod. Order Line No.";
        State."Routing Reference No." := Certificate."Routing Reference No.";
        State."Routing No." := Certificate."Routing No.";
        State."Operation No." := OperationNo;
        State."Generation ID" := Certificate."Generation ID";
        State."Policy Version" := 1;
        State."Has Execution" := Executed;
        State."Has Native WIP" := NativeWIP;
        State."Item No." := Certificate."Item No.";
        State."Variant Code" := Certificate."Variant Code";
        State."Work Center No." := RoutingLine."Work Center No.";
        State."Routing Link Code" := RoutingLine."Routing Link Code";
        State."Previous Operation No." := RoutingLine."Previous Operation No.";
        State."Next Operation No." := RoutingLine."Next Operation No.";
        State."Witness Table ID" := Certificate."Table ID";
        State."Witness SystemId" := Certificate."Record SystemId";
        if Executed then
            State."Evidence Code" := 'NATIVE-EXECUTION'
        else
            State."Evidence Code" := 'NATIVE-DEPENDENCY';
        AssertOperationShape(State);
        State.Insert(false);
    end;

    internal procedure RegisterPostedPurchaseDocumentLine(PurchaseLine: Record "Purchase Line"; TargetTableID: Integer; TargetSystemId: Guid)
    var
        Identity: Record "Subc. WIP Record Provenance";
    begin
        // Posting creates prepayment deductions, their text and invoice rounding in the posting buffer only.
        if PurchaseLine."System-Created Entry" and
           ((PurchaseLine.Type = PurchaseLine.Type::"G/L Account") or
            ((PurchaseLine.Type = PurchaseLine.Type::" ") and PurchaseLine."Prepayment Line"))
        then begin
            if not IsAssessmentComplete() then
                exit;
            DescribePurchaseLine(PurchaseLine, Identity);
            if not IsConsumerCandidate(Identity, PurchaseLine."Transfer WIP Item") then
                exit;
        end;
        RegisterPostedDescendant(Database::"Purchase Line", PurchaseLine.SystemId, TargetTableID, TargetSystemId);
    end;

    internal procedure RegisterPostedDescendant(SourceTableID: Integer; SourceSystemId: Guid; TargetTableID: Integer; TargetSystemId: Guid)
    var
        TempIdentity: Record "Subc. WIP Record Provenance" temporary;
        Source: Record "Subc. WIP Record Provenance";
    begin
        if not IsAssessmentComplete() then
            exit;
        DescribeRecord(SourceTableID, SourceSystemId, Source);
        if not IsConsumerCandidate(Source, false) then
            exit;
        DescribeRecord(TargetTableID, TargetSystemId, TempIdentity);
        RegisterInherited(SourceTableID, SourceSystemId, TempIdentity);
    end;

    internal procedure AssertCopySource(TableID: Integer; RecordSystemId: Guid)
    var
        Identity: Record "Subc. WIP Record Provenance";
    begin
        if not IsAssessmentComplete() then
            exit;
        DescribeRecord(TableID, RecordSystemId, Identity);
        if IsConsumerCandidate(Identity, false) then
            AssertRecordCanOperate(TableID, RecordSystemId, 'copy purchase source');
    end;

    internal procedure AssertPostedCopySource(TableID: Integer; RecordSystemId: Guid; Buffer: Record "Purchase Line")
    var
        Actual: Record "Subc. WIP Record Provenance";
        Supplied: Record "Subc. WIP Record Provenance";
    begin
        if not IsAssessmentComplete() then
            exit;
        DescribePurchaseLine(Buffer, Supplied);
        if TableID = 0 then begin
            if IsConsumerCandidate(Supplied, Buffer."Transfer WIP Item") then
                Error(ConsumerContextErr);
            exit;
        end;
        AssertCopySource(TableID, RecordSystemId);
        DescribeRecord(TableID, RecordSystemId, Actual);
        AssertManufacturingIdentity(Actual, Supplied);
    end;

    internal procedure AssertArchiveSource(PurchaseLine: Record "Purchase Line")
    var
        Identity: Record "Subc. WIP Record Provenance";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        if not IsAssessmentComplete() then
            exit;
        DescribePurchaseLine(PurchaseLine, Identity);
        if not IsConsumerCandidate(Identity, PurchaseLine."Transfer WIP Item") then
            exit;
        if not TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Certificate) then
            Error(MissingCertificateErr, Database::"Purchase Line", PurchaseLine.SystemId, 'archive source');
        AssertIdentity(Certificate, Identity);
        if IsFreshDraft(Certificate) then
            RaiseInvariantError(FreshDraftErr);
    end;

    internal procedure PreparePurchaseCopy(Source: Record "Purchase Line"; var Target: Record "Purchase Line")
    begin
        if not IsAssessmentComplete() then
            exit;
        // Recalculation initializes the target. Restore source identity, never source quantities/prices or SystemId.
        Target."Prod. Order No." := Source."Prod. Order No.";
        Target."Prod. Order Line No." := Source."Prod. Order Line No.";
        Target."Routing Reference No." := Source."Routing Reference No.";
        Target."Routing No." := Source."Routing No.";
        Target."Operation No." := Source."Operation No.";
        Target."Work Center No." := Source."Work Center No.";
        Target."Transfer WIP Item" := Source."Transfer WIP Item";
        Target."Subc. Prod. Order No." := Source."Subc. Prod. Order No.";
        Target."Subc. Prod. Order Line No." := Source."Subc. Prod. Order Line No.";
        Target."Subc. Rtng Reference No." := Source."Subc. Rtng Reference No.";
        Target."Subc. Routing No." := Source."Subc. Routing No.";
        Target."Subc. Operation No." := Source."Subc. Operation No.";
        Target."Subc. Work Center No." := Source."Subc. Work Center No.";
        Target."Subc. Prod. Comp. Line No." := Source."Subc. Prod. Comp. Line No.";
        Target."Subc. Purchase Line Type" := Source."Subc. Purchase Line Type";
    end;

    internal procedure PrepareArchiveCopy(Source: Record "Purchase Line Archive"; var Target: Record "Purchase Line")
    var
        SourceBuffer: Record "Purchase Line";
    begin
        AssertCopySource(Database::"Purchase Line Archive", Source.SystemId);
        SourceBuffer.TransferFields(Source);
        PreparePurchaseCopy(SourceBuffer, Target);
    end;

    internal procedure PreparePurchasePosting(PurchaseLine: Record "Purchase Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        if not IsAssessmentComplete() then
            exit;
        if not TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Certificate) then
            exit; // The following read-only consumer assertion diagnoses missing proof.
        if not IsFreshDraft(Certificate) or (PurchaseLine."Prod. Order No." = '') then
            exit;
        ProductionLine.Get(ProductionLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.");
        RoutingLine.Get(ProductionLine.Status, PurchaseLine."Prod. Order No.", PurchaseLine."Routing Reference No.",
            PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        CertifyFreshPurchaseLine(PurchaseLine, ProductionLine, RoutingLine);
    end;

    internal procedure PrepareTransferPosting(TransferLine: Record "Transfer Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
    begin
        if not IsAssessmentComplete() then
            exit;
        if not TryGetCertificate(Database::"Transfer Line", TransferLine.SystemId, Certificate) then
            exit;
        if not IsFreshDraft(Certificate) or (TransferLine."Subc. Prod. Order No." = '') then
            exit;
        if TransferLine."Subc. Purch. Order No." <> '' then begin
            PurchaseLine.Get(PurchaseLine."Document Type"::Order, TransferLine."Subc. Purch. Order No.", TransferLine."Subc. Purch. Order Line No.");
            CertifyPurchaseTransfer(PurchaseLine, TransferLine);
            exit;
        end;
        ProductionLine.Get(ProductionLine.Status::Released, TransferLine."Subc. Prod. Order No.", TransferLine."Subc. Prod. Order Line No.");
        RoutingLine.Get(ProductionLine.Status, TransferLine."Subc. Prod. Order No.", TransferLine."Subc. Routing Reference No.",
            TransferLine."Subc. Routing No.", TransferLine."Subc. Operation No.");
        CertifyFreshTransferLine(TransferLine, ProductionLine, RoutingLine);
    end;

    local procedure RequireCapture(GenerationID: Guid)
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get('');
        AssertGeneration(Setup."Generation ID", Setup."Policy Version", GenerationID);
        if (CaptureGenerationID <> GenerationID) or (CaptureCompany <> CompanyName()) or
           (Setup.State <> Setup.State::Capturing)
        then
            RaiseInvariantError(CaptureClosedErr);
    end;

    internal procedure RaiseRootError()
    begin
        RaiseInvariantError(RootErr);
    end;

    local procedure RaiseInvariantError(Diagnostic: Text)
    var
        InvariantError: ErrorInfo;
    begin
        InvariantError := ErrorInfo.Create(Diagnostic, false);
        InvariantError.ErrorType := ErrorType::Internal;
        InvariantError.DataClassification := DataClassification::CustomerContent;
        Error(InvariantError);
    end;

    local procedure RequireTemporary(IsTemporary: Boolean)
    begin
        if not IsTemporary then
            RaiseInvariantError(TemporaryErr);
    end;

    local procedure AssertGeneration(ActualGeneration: Guid; PolicyVersion: Integer; ExpectedGeneration: Guid)
    begin
        if IsNullGuid(ActualGeneration) or (ActualGeneration <> ExpectedGeneration) or (PolicyVersion <> 1) then
            RaiseInvariantError(GenerationErr);
    end;

    local procedure GetOperationalSetup(var Setup: Record "Subc. WIP Provenance Setup"): Boolean
    begin
        if not Setup.Get('') then
            exit(false);
        AssertGeneration(Setup."Generation ID", Setup."Policy Version", Setup."Generation ID");
        if Setup.State <> Setup.State::Complete then
            RaiseInvariantError(CaptureClosedErr);
        exit(true);
    end;

    local procedure AssertCertificateShape(Certificate: Record "Subc. WIP Record Provenance")
    begin
        if (Certificate."Table ID" = 0) or IsNullGuid(Certificate."Record SystemId") or
           (Certificate."Policy Version" <> 1) or IsNullGuid(Certificate."Generation ID") or
           (Certificate."Evidence Code" = '') or
           not (Certificate."Evidence State" in [Certificate."Evidence State"::Unproven,
               Certificate."Evidence State"::LegacyNonWIP, Certificate."Evidence State"::LegacyWIP,
               Certificate."Evidence State"::Native]) or
           ((Certificate."Parent Table ID" = 0) <> IsNullGuid(Certificate."Parent SystemId")) or
           ((Certificate."Witness Table ID" = 0) <> IsNullGuid(Certificate."Witness SystemId"))
        then
            RaiseInvariantError(StrSubstNo(IdentityErr, Certificate."Table ID", Certificate."Record SystemId"));
    end;

    local procedure AssertOperationShape(State: Record "Subc. WIP Operation State")
    begin
        if IsNullGuid(State."Root ID") or (State."Policy Version" <> 1) or (State."Evidence Code" = '') or
           (State."Has Legacy WIP" and not State."Has Execution") or
           (State."Has Legacy Non-WIP" and not State."Has Execution") or
           (State."Has Native WIP" and not State."Has Execution") or
           (State."Unused Capability at Capture" and
            (State."Has Legacy WIP" or State."Has Unproven History" or State."Has Legacy Non-WIP")) or
           ((State."Witness Table ID" = 0) <> IsNullGuid(State."Witness SystemId"))
        then
            RaiseInvariantError(OperationShapeErr);
        case State.Scope of
            State.Scope::Exact:
                if (State."Prod. Order Line No." = 0) or (State."Operation No." = '') then
                    RaiseInvariantError(OperationShapeErr);
            State.Scope::Line:
                if (State."Prod. Order Line No." = 0) or (State."Routing Reference No." <> 0) or
                   (State."Routing No." <> '') or (State."Operation No." <> '')
                then
                    RaiseInvariantError(OperationShapeErr);
            State.Scope::Root:
                if (State."Prod. Order Line No." <> 0) or (State."Routing Reference No." <> 0) or
                   (State."Routing No." <> '') or (State."Operation No." <> '')
                then
                    RaiseInvariantError(OperationShapeErr);
            else
                RaiseInvariantError(OperationShapeErr);
        end;
    end;

    local procedure WriteCertificate(Candidate: Record "Subc. WIP Record Provenance")
    var
        Existing: Record "Subc. WIP Record Provenance";
    begin
        Existing.LockTable();
        if Existing.Get(Candidate."Table ID", Candidate."Record SystemId") then
            AssertEqual(Candidate, Existing)
        else begin
            Existing := Candidate;
            Existing.Insert(false);
        end;
    end;

    local procedure AssertEqual(Expected: Variant; Actual: Variant)
    var
        ExpectedRef: RecordRef;
        ActualRef: RecordRef;
        ExpectedField: FieldRef;
        ActualField: FieldRef;
        FieldIndex: Integer;
    begin
        ExpectedRef.GetTable(Expected);
        ActualRef.GetTable(Actual);
        if ExpectedRef.Number <> ActualRef.Number then
            RaiseInvariantError(StrSubstNo(ConflictErr, ExpectedRef.Number, ''));
        for FieldIndex := 1 to ExpectedRef.FieldCount do begin
            ExpectedField := ExpectedRef.FieldIndex(FieldIndex);
            if (ExpectedField.Class = FieldClass::Normal) and (ExpectedField.Number < 2000000000) then begin
                ActualField := ActualRef.Field(ExpectedField.Number);
                if Format(ExpectedField.Value, 0, 9) <> Format(ActualField.Value, 0, 9) then
                    RaiseInvariantError(StrSubstNo(ConflictErr, ExpectedRef.Number, ExpectedField.Name));
            end;
        end;
    end;

    local procedure AssertOneOperation(GenerationID: Guid; RootID: Guid; ProductionLineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10])
    var
        State: Record "Subc. WIP Operation State";
    begin
        if State.Get(RootID, State.Scope::Root, 0, 0, '', '') then
            AssertCompatibleState(State, GenerationID);
        if State.Get(RootID, State.Scope::Line, ProductionLineNo, 0, '', '') then
            AssertCompatibleState(State, GenerationID);
        if State.Get(RootID, State.Scope::Exact, ProductionLineNo, RoutingReferenceNo, RoutingNo, OperationNo) then
            AssertCompatibleState(State, GenerationID);
    end;

    local procedure AssertCompatibleState(State: Record "Subc. WIP Operation State"; GenerationID: Guid)
    begin
        AssertGeneration(State."Generation ID", State."Policy Version", GenerationID);
        AssertOperationShape(State);
        if State."Has Unproven History" then
            Error(UnprovenOperationErr, State."Root ID", State."Prod. Order Line No.", State."Operation No.", State."Evidence Code");
        if State."Has Legacy WIP" then
            Error(LegacyOperationErr, State."Root ID", State."Prod. Order Line No.", State."Operation No.", State."Evidence Code");
    end;

    local procedure GetProductionOrder(Expected: Record "Production Order"; var Actual: Record "Production Order")
    begin
        if IsNullGuid(Expected.SystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, Database::"Production Order", Expected.SystemId));
        if not Actual.GetBySystemId(Expected.SystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, Database::"Production Order", Expected.SystemId));
        if (Expected.Status <> Actual.Status) or (Expected."No." <> Actual."No.") then
            RaiseInvariantError(StrSubstNo(IdentityErr, Database::"Production Order", Expected.SystemId));
    end;

    local procedure IsFreshDraft(Certificate: Record "Subc. WIP Record Provenance"): Boolean
    begin
        // Manufacturing context, including source selection, is mutable only until trusted finalization.
        exit((Certificate."Evidence State" = Certificate."Evidence State"::Unproven) and
             (Certificate."Evidence Code" = 'FRESH-DRAFT') and (Certificate."Parent Table ID" = 0) and
             IsNullGuid(Certificate."Parent SystemId") and IsNullGuid(Certificate."Root ID") and
             (Certificate."Witness Table ID" = 0) and IsNullGuid(Certificate."Witness SystemId") and
             not Certificate."Source Used by Native WIP");
    end;

    local procedure RequireNativeCandidate(TableID: Integer; RecordSystemId: Guid; var Existing: Record "Subc. WIP Record Provenance")
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not GetOperationalSetup(Setup) then
            RaiseInvariantError(FreshDraftErr);
        Existing.LockTable();
        if not Existing.Get(TableID, RecordSystemId) then
            RaiseInvariantError(FreshDraftErr);
        AssertGeneration(Existing."Generation ID", Existing."Policy Version", Setup."Generation ID");
        if not IsFreshDraft(Existing) then
            if not ((Existing."Evidence State" = Existing."Evidence State"::Native) and
                    (Existing."Parent Table ID" = 0) and IsNullGuid(Existing."Parent SystemId") and
                    (Existing."Evidence Code" in ['NATIVE-PURCHASE', 'NATIVE-TRANSFER']))
            then
                RaiseInvariantError(FreshDraftErr);
    end;

    local procedure AssertFreshIdentity(Existing: Record "Subc. WIP Record Provenance"; Candidate: Record "Subc. WIP Record Provenance")
    begin
        if (Existing."Table ID" <> Candidate."Table ID") or
           (Existing."Record SystemId" <> Candidate."Record SystemId") or
           (Existing."Document Type" <> Candidate."Document Type") or
           (Existing."Document No." <> Candidate."Document No.") or
           (Existing."Document Line No." <> Candidate."Document Line No.") or
           (Existing."Doc. No. Occurrence" <> Candidate."Doc. No. Occurrence") or
           (Existing."Version No." <> Candidate."Version No.")
        then
            RaiseInvariantError(StrSubstNo(IdentityErr, Candidate."Table ID", Candidate."Record SystemId"));
    end;

    local procedure FinalizeNative(Candidate: Record "Subc. WIP Record Provenance"; Existing: Record "Subc. WIP Record Provenance"; RootID: Guid; EvidenceCode: Code[30])
    begin
        Candidate."Evidence State" := Candidate."Evidence State"::Native;
        Candidate."Generation ID" := Existing."Generation ID";
        Candidate."Policy Version" := 1;
        Candidate."Root ID" := RootID;
        Candidate."Evidence Code" := EvidenceCode;
        AssertCertificateShape(Candidate);
        if IsFreshDraft(Existing) then
            FinalizeFresh(Existing, Candidate)
        else begin
            AssertRecordIdentity(Existing);
            AssertEqual(Candidate, Existing);
        end;
        RememberTransferDependency(Candidate);
    end;

    local procedure RememberTransferDependency(Candidate: Record "Subc. WIP Record Provenance")
    begin
        if (Candidate."Table ID" = Database::"Transfer Line") and Candidate."Source Used by Native WIP" then begin
            RememberNativeTopology(Candidate, Candidate."Operation No.", false, false);
            RememberNativeTopology(Candidate, Candidate."Source Operation No.", false, false);
        end;
    end;

    local procedure FinalizeFresh(var Existing: Record "Subc. WIP Record Provenance"; Candidate: Record "Subc. WIP Record Provenance")
    begin
        if not IsFreshDraft(Existing) then
            RaiseInvariantError(FreshDraftErr);
        AssertGeneration(Existing."Generation ID", Existing."Policy Version", Candidate."Generation ID");
        AssertFreshIdentity(Existing, Candidate);
        // Keep the certificate row's own SystemId and audit identity on the sole permitted transition.
        Existing."Evidence State" := Candidate."Evidence State";
        Existing."Parent Table ID" := Candidate."Parent Table ID";
        Existing."Parent SystemId" := Candidate."Parent SystemId";
        Existing."Root ID" := Candidate."Root ID";
        Existing."Prod. Order No." := Candidate."Prod. Order No.";
        Existing."Prod. Order Line No." := Candidate."Prod. Order Line No.";
        Existing."Routing Reference No." := Candidate."Routing Reference No.";
        Existing."Routing No." := Candidate."Routing No.";
        Existing."Operation No." := Candidate."Operation No.";
        Existing."Evidence Code" := Candidate."Evidence Code";
        Existing."Witness Table ID" := Candidate."Witness Table ID";
        Existing."Witness SystemId" := Candidate."Witness SystemId";
        Existing."Item No." := Candidate."Item No.";
        Existing."Variant Code" := Candidate."Variant Code";
        Existing."Work Center No." := Candidate."Work Center No.";
        Existing."Source Operation No." := Candidate."Source Operation No.";
        Existing."Source Used by Native WIP" := Candidate."Source Used by Native WIP";
        Existing.Modify(false);
    end;

    local procedure AssertNativeContext(Candidate: Record "Subc. WIP Record Provenance"; ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line"; var ProductionOrder: Record "Production Order")
    var
        CurrentLine: Record "Prod. Order Line";
        CurrentRouting: Record "Prod. Order Routing Line";
    begin
        if not CurrentLine.GetBySystemId(ProdOrderLine.SystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, Candidate."Table ID", Candidate."Record SystemId"));
        if not CurrentRouting.GetBySystemId(RoutingLine.SystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, Candidate."Table ID", Candidate."Record SystemId"));
        AssertEqual(ProdOrderLine, CurrentLine);
        AssertEqual(RoutingLine, CurrentRouting);
        ProductionOrder.Get(CurrentLine.Status, CurrentLine."Prod. Order No.");
        AssertProtectedLineComplete(ProductionOrder, CurrentLine);
        if IsNullGuid(ProductionOrder."Subc. WIP Provenance Root") or
           (CurrentLine."Prod. Order No." = '') or (CurrentLine."Line No." <= 0) or
           (CurrentLine."Item No." = '') or (CurrentRouting."Operation No." = '') or (CurrentRouting."No." = '') or
           (Candidate."Prod. Order No." <> CurrentLine."Prod. Order No.") or
           (Candidate."Prod. Order Line No." <> CurrentLine."Line No.") or
           (Candidate."Routing Reference No." <> CurrentLine."Routing Reference No.") or
           (Candidate."Routing No." <> CurrentLine."Routing No.") or
           (Candidate."Item No." <> CurrentLine."Item No.") or (Candidate."Variant Code" <> CurrentLine."Variant Code") or
           (CurrentRouting.Status <> CurrentLine.Status) or
           (CurrentRouting."Prod. Order No." <> CurrentLine."Prod. Order No.") or
           (CurrentRouting."Routing Reference No." <> CurrentLine."Routing Reference No.") or
           (CurrentRouting."Routing No." <> CurrentLine."Routing No.") or
           (CurrentRouting."Operation No." <> Candidate."Operation No.") or
           (CurrentRouting.Type <> CurrentRouting.Type::"Work Center") or
           (CurrentRouting."No." <> Candidate."Work Center No.")
        then
            RaiseInvariantError(StrSubstNo(IdentityErr, Candidate."Table ID", Candidate."Record SystemId"));
        AssertOperationCanUseWIP(ProductionOrder."Subc. WIP Provenance Root", CurrentLine."Line No.",
            CurrentLine."Routing Reference No.", CurrentLine."Routing No.", CurrentRouting."Operation No.", '');
    end;

    local procedure AssertCreationPredecessors(Candidate: Record "Subc. WIP Record Provenance"; CurrentLine: Record "Prod. Order Line"; CurrentRouting: Record "Prod. Order Routing Line"; ProductionOrder: Record "Production Order")
    var
        PreviousRouting: Record "Prod. Order Routing Line";
        ProtectedSource: Record "Subc. WIP Operation State";
    begin
        if CurrentRouting."Previous Operation No." = '' then
            exit;
        // A deleted physical predecessor is not permission to fall back past its durable execution facts.
        ProtectedSource.SetRange("Root ID", ProductionOrder."Subc. WIP Provenance Root");
        ProtectedSource.SetRange(Scope, ProtectedSource.Scope::Exact);
        ProtectedSource.SetRange("Prod. Order Line No.", CurrentLine."Line No.");
        ProtectedSource.SetRange("Routing Reference No.", CurrentLine."Routing Reference No.");
        ProtectedSource.SetRange("Routing No.", CurrentLine."Routing No.");
        ProtectedSource.SetFilter("Operation No.", CurrentRouting."Previous Operation No.");
        if ProtectedSource.FindSet() then
            repeat
                AssertCompatibleState(ProtectedSource, Candidate."Generation ID");
            until ProtectedSource.Next() = 0;
        // Standard routing stores its predecessor selection as an operation filter.
        PreviousRouting.SetRange(Status, CurrentLine.Status);
        PreviousRouting.SetRange("Prod. Order No.", CurrentLine."Prod. Order No.");
        PreviousRouting.SetRange("Routing Reference No.", CurrentLine."Routing Reference No.");
        PreviousRouting.SetRange("Routing No.", CurrentLine."Routing No.");
        PreviousRouting.SetFilter("Operation No.", CurrentRouting."Previous Operation No.");
        if not PreviousRouting.FindSet() then
            RaiseInvariantError(StrSubstNo(IdentityErr, Candidate."Table ID", Candidate."Record SystemId"));
        repeat
            AssertOperationCanUseWIP(ProductionOrder."Subc. WIP Provenance Root", CurrentLine."Line No.",
                CurrentLine."Routing Reference No.", CurrentLine."Routing No.", PreviousRouting."Operation No.", '');
        until PreviousRouting.Next() = 0;
    end;

    local procedure AssertTransferSource(Candidate: Record "Subc. WIP Record Provenance"; RoutingLine: Record "Prod. Order Routing Line"; ProductionOrder: Record "Production Order")
    var
        SourceRouting: Record "Prod. Order Routing Line";
        TransferLine: Record "Transfer Line";
    begin
        // Shipment uses the persisted selection, even if the target's predecessor filter is now blank.
        AssertOperationCanUseWIP(ProductionOrder."Subc. WIP Provenance Root", Candidate."Prod. Order Line No.",
            Candidate."Routing Reference No.", Candidate."Routing No.", Candidate."Operation No.", Candidate."Source Operation No.");
        // The native producer also permits initial/location-fallback transfers without a selected operation.
        if Candidate."Source Operation No." = '' then
            exit;
        if TransferLine.GetBySystemId(Candidate."Record SystemId") then
            if TransferLine."Subc. Return Order" and (Candidate."Source Operation No." = Candidate."Operation No.") then
                exit;
        if RoutingLine."Previous Operation No." = '' then
            Error(TransferSourceErr, Candidate."Table ID", Candidate."Record SystemId", Candidate."Source Operation No.");
        SourceRouting.SetRange(Status, RoutingLine.Status);
        SourceRouting.SetRange("Prod. Order No.", Candidate."Prod. Order No.");
        SourceRouting.SetRange("Routing Reference No.", Candidate."Routing Reference No.");
        SourceRouting.SetRange("Routing No.", Candidate."Routing No.");
        SourceRouting.SetRange("Operation No.", Candidate."Source Operation No.");
        // Separate groups intersect an exact (literal) selection with the standard predecessor filter.
        SourceRouting.FilterGroup(2);
        SourceRouting.SetFilter("Operation No.", RoutingLine."Previous Operation No.");
        SourceRouting.FilterGroup(0);
        if SourceRouting.IsEmpty() then
            Error(TransferSourceErr, Candidate."Table ID", Candidate."Record SystemId", Candidate."Source Operation No.");
    end;

    local procedure AssertPurchaseBuffer(PurchaseLine: Record "Purchase Line"; Actual: Record "Subc. WIP Record Provenance")
    var
        Supplied: Record "Subc. WIP Record Provenance";
    begin
        DescribePurchaseLine(PurchaseLine, Supplied);
        AssertIdentity(Supplied, Actual);
    end;

    local procedure AssertRecordIdentity(Certificate: Record "Subc. WIP Record Provenance")
    var
        Actual: Record "Subc. WIP Record Provenance";
    begin
        DescribeRecord(Certificate."Table ID", Certificate."Record SystemId", Actual);
        if IsFreshDraft(Certificate) then
            AssertFreshIdentity(Certificate, Actual)
        else
            AssertIdentity(Certificate, Actual);
    end;

    local procedure AssertIdentity(Expected: Record "Subc. WIP Record Provenance"; Actual: Record "Subc. WIP Record Provenance")
    begin
        if (Expected."Table ID" <> Actual."Table ID") or (Expected."Record SystemId" <> Actual."Record SystemId") or
           (Expected."Document Type" <> Actual."Document Type") or (Expected."Document No." <> Actual."Document No.") or
           (Expected."Document Line No." <> Actual."Document Line No.") or
           (Expected."Doc. No. Occurrence" <> Actual."Doc. No. Occurrence") or (Expected."Version No." <> Actual."Version No.")
        then
            RaiseInvariantError(StrSubstNo(IdentityErr, Expected."Table ID", Expected."Record SystemId"));
        AssertManufacturingIdentity(Expected, Actual);
        // Posted targets retain this fact through ancestry but have no physical selection field to compare.
        if Actual."Table ID" = Database::"Transfer Line" then
            if Expected."Source Operation No." <> Actual."Source Operation No." then
                RaiseInvariantError(StrSubstNo(IdentityErr, Expected."Table ID", Expected."Record SystemId"));
    end;

    local procedure AssertManufacturingIdentity(Expected: Record "Subc. WIP Record Provenance"; Actual: Record "Subc. WIP Record Provenance")
    begin
        if (Expected."Prod. Order No." <> Actual."Prod. Order No.") or
           (Expected."Prod. Order Line No." <> Actual."Prod. Order Line No.") or
           (Expected."Routing Reference No." <> Actual."Routing Reference No.") or
           (Expected."Routing No." <> Actual."Routing No.") or (Expected."Operation No." <> Actual."Operation No.") or
           (Expected."Item No." <> Actual."Item No.") or (Expected."Variant Code" <> Actual."Variant Code") or
           (Expected."Work Center No." <> Actual."Work Center No.")
        then
            RaiseInvariantError(StrSubstNo(IdentityErr, Expected."Table ID", Expected."Record SystemId"));
    end;

    local procedure AssertInheritanceRelation(SourceTableID: Integer; DestinationTableID: Integer)
    var
        Allowed: Boolean;
    begin
        case SourceTableID of
            Database::"Purchase Line":
                Allowed := DestinationTableID in [Database::"Purchase Line", Database::"Purchase Line Archive",
                    Database::"Purch. Rcpt. Line", Database::"Purch. Inv. Line", Database::"Purch. Cr. Memo Line",
                    Database::"Return Shipment Line", Database::"Transfer Line"];
            Database::"Purchase Line Archive", Database::"Purch. Rcpt. Line", Database::"Purch. Inv. Line",
            Database::"Purch. Cr. Memo Line", Database::"Return Shipment Line":
                Allowed := DestinationTableID = Database::"Purchase Line";
            Database::"Transfer Line":
                Allowed := DestinationTableID in [Database::"Transfer Line", Database::"Transfer Shipment Line",
                    Database::"Transfer Receipt Line", Database::"Direct Trans. Line"];
            Database::"Transfer Shipment Line", Database::"Transfer Receipt Line", Database::"Direct Trans. Line":
                Allowed := DestinationTableID = Database::"Transfer Line";
        end;
        if not Allowed then
            RaiseInvariantError(InheritanceErr);
    end;

    local procedure DescribeRecord(TableID: Integer; RecordSystemId: Guid; var Identity: Record "Subc. WIP Record Provenance")
    var
        PurchaseLine: Record "Purchase Line";
        ArchiveLine: Record "Purchase Line Archive";
        PurchaseReceipt: Record "Purch. Rcpt. Line";
        TransferLine: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        DirectLine: Record "Direct Trans. Line";
        InvoiceLine: Record "Purch. Inv. Line";
        CreditLine: Record "Purch. Cr. Memo Line";
        ReturnLine: Record "Return Shipment Line";
        PostedBuffer: Record "Purchase Line";
    begin
        if IsNullGuid(RecordSystemId) then
            RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
        Clear(Identity);
        Identity."Table ID" := TableID;
        Identity."Record SystemId" := RecordSystemId;
        case TableID of
            Database::"Purchase Line":
                begin
                    if not PurchaseLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    DescribePurchaseLine(PurchaseLine, Identity);
                end;
            Database::"Purchase Line Archive":
                begin
                    if not ArchiveLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    Identity."Document Type" := ArchiveLine."Document Type".AsInteger();
                    Identity."Document No." := ArchiveLine."Document No.";
                    Identity."Document Line No." := ArchiveLine."Line No.";
                    Identity."Doc. No. Occurrence" := ArchiveLine."Doc. No. Occurrence";
                    Identity."Version No." := ArchiveLine."Version No.";
                    SetManufacturingIdentity(Identity, ArchiveLine."Prod. Order No.", ArchiveLine."Prod. Order Line No.",
                        ArchiveLine."Routing Reference No.", ArchiveLine."Routing No.", ArchiveLine."Operation No.",
                        ArchiveLine."No.", ArchiveLine."Variant Code", ArchiveLine."Work Center No.");
                    if (ArchiveLine."Prod. Order No." = '') and (ArchiveLine."Subc. Prod. Order No." <> '') then
                        SetManufacturingIdentity(Identity, ArchiveLine."Subc. Prod. Order No.", ArchiveLine."Subc. Prod. Order Line No.",
                            ArchiveLine."Subc. Rtng Reference No.", ArchiveLine."Subc. Routing No.", ArchiveLine."Subc. Operation No.",
                            ArchiveLine."No.", ArchiveLine."Variant Code", ArchiveLine."Subc. Work Center No.");
                end;
            Database::"Purch. Rcpt. Line":
                begin
                    if not PurchaseReceipt.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    Identity."Document No." := PurchaseReceipt."Document No.";
                    Identity."Document Line No." := PurchaseReceipt."Line No.";
                    SetManufacturingIdentity(Identity, PurchaseReceipt."Prod. Order No.", PurchaseReceipt."Prod. Order Line No.",
                        PurchaseReceipt."Routing Reference No.", PurchaseReceipt."Routing No.", PurchaseReceipt."Operation No.",
                        PurchaseReceipt."No.", PurchaseReceipt."Variant Code", PurchaseReceipt."Work Center No.");
                    if (PurchaseReceipt."Prod. Order No." = '') and (PurchaseReceipt."Subc. Prod. Order No." <> '') then
                        SetManufacturingIdentity(Identity, PurchaseReceipt."Subc. Prod. Order No.", PurchaseReceipt."Subc. Prod. Order Line No.",
                            PurchaseReceipt."Subc. Rtng Reference No.", PurchaseReceipt."Subc. Routing No.", PurchaseReceipt."Subc. Operation No.",
                            PurchaseReceipt."No.", PurchaseReceipt."Variant Code", PurchaseReceipt."Subc. Work Center No.");
                end;
            Database::"Transfer Line":
                begin
                    if not TransferLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    DescribeTransferLine(TransferLine, Identity);
                end;
            Database::"Transfer Shipment Line":
                begin
                    if not Shipment.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    Identity."Document No." := Shipment."Document No.";
                    Identity."Document Line No." := Shipment."Line No.";
                    SetManufacturingIdentity(Identity, Shipment."Subc. Prod. Order No.", Shipment."Subc. Prod. Order Line No.",
                        Shipment."Subc. Routing Reference No.", Shipment."Subc. Routing No.", Shipment."Subc. Operation No.",
                        Shipment."Item No.", Shipment."Variant Code", Shipment."Subc. Work Center No.");
                end;
            Database::"Transfer Receipt Line":
                begin
                    if not Receipt.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    Identity."Document No." := Receipt."Document No.";
                    Identity."Document Line No." := Receipt."Line No.";
                    SetManufacturingIdentity(Identity, Receipt."Subc. Prod. Order No.", Receipt."Subc. Prod. Order Line No.",
                        Receipt."Subc. Routing Reference No.", Receipt."Subc. Routing No.", Receipt."Subc. Operation No.",
                        Receipt."Item No.", Receipt."Variant Code", Receipt."Subc. Work Center No.");
                end;
            Database::"Direct Trans. Line":
                begin
                    if not DirectLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    Identity."Document No." := DirectLine."Document No.";
                    Identity."Document Line No." := DirectLine."Line No.";
                    SetManufacturingIdentity(Identity, DirectLine."Prod. Order No.", DirectLine."Prod. Order Line No.",
                        DirectLine."Routing Reference No.", DirectLine."Routing No.", DirectLine."Operation No.",
                        DirectLine."Item No.", DirectLine."Variant Code", DirectLine."Work Center No.");
                end;
            Database::"Purch. Inv. Line":
                begin
                    if not InvoiceLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    PostedBuffer.TransferFields(InvoiceLine);
                    DescribePurchaseLine(PostedBuffer, Identity);
                end;
            Database::"Purch. Cr. Memo Line":
                begin
                    if not CreditLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    PostedBuffer.TransferFields(CreditLine);
                    DescribePurchaseLine(PostedBuffer, Identity);
                end;
            Database::"Return Shipment Line":
                begin
                    if not ReturnLine.GetBySystemId(RecordSystemId) then
                        RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
                    PostedBuffer.TransferFields(ReturnLine);
                    DescribePurchaseLine(PostedBuffer, Identity);
                end;
            else
                RaiseInvariantError(StrSubstNo(IdentityErr, TableID, RecordSystemId));
        end;
        if TableID in [Database::"Purch. Inv. Line", Database::"Purch. Cr. Memo Line", Database::"Return Shipment Line"] then begin
            Identity."Table ID" := TableID;
            Identity."Record SystemId" := RecordSystemId;
            Identity."Document Type" := 0;
        end;
    end;

    local procedure DescribePurchaseLine(PurchaseLine: Record "Purchase Line"; var Identity: Record "Subc. WIP Record Provenance")
    begin
        Clear(Identity);
        Identity."Table ID" := Database::"Purchase Line";
        Identity."Record SystemId" := PurchaseLine.SystemId;
        Identity."Document Type" := PurchaseLine."Document Type".AsInteger();
        Identity."Document No." := PurchaseLine."Document No.";
        Identity."Document Line No." := PurchaseLine."Line No.";
        SetManufacturingIdentity(Identity, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.",
            PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.",
            PurchaseLine."No.", PurchaseLine."Variant Code", PurchaseLine."Work Center No.");
        if (PurchaseLine."Prod. Order No." = '') and (PurchaseLine."Subc. Prod. Order No." <> '') then
            SetManufacturingIdentity(Identity, PurchaseLine."Subc. Prod. Order No.", PurchaseLine."Subc. Prod. Order Line No.",
                PurchaseLine."Subc. Rtng Reference No.", PurchaseLine."Subc. Routing No.", PurchaseLine."Subc. Operation No.",
                PurchaseLine."No.", PurchaseLine."Variant Code", PurchaseLine."Subc. Work Center No.");
    end;

    local procedure DescribeTransferLine(TransferLine: Record "Transfer Line"; var Identity: Record "Subc. WIP Record Provenance")
    begin
        Clear(Identity);
        Identity."Table ID" := Database::"Transfer Line";
        Identity."Record SystemId" := TransferLine.SystemId;
        Identity."Document No." := TransferLine."Document No.";
        Identity."Document Line No." := TransferLine."Line No.";
        Identity."Source Operation No." := TransferLine."Prev. Operation No.";
        SetManufacturingIdentity(Identity, TransferLine."Subc. Prod. Order No.", TransferLine."Subc. Prod. Order Line No.",
            TransferLine."Subc. Routing Reference No.", TransferLine."Subc. Routing No.", TransferLine."Subc. Operation No.",
            TransferLine."Item No.", TransferLine."Variant Code", TransferLine."Subc. Work Center No.");
        if TransferLine."Subc. Return Order" and TransferLine."Transfer WIP Item" then
            Identity."Source Operation No." := TransferLine."Subc. Operation No.";
    end;

    local procedure SetManufacturingIdentity(var Identity: Record "Subc. WIP Record Provenance"; ProductionOrderNo: Code[20]; ProductionLineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; ItemNo: Code[20]; VariantCode: Code[10]; WorkCenterNo: Code[20])
    begin
        Identity."Prod. Order No." := ProductionOrderNo;
        Identity."Prod. Order Line No." := ProductionLineNo;
        Identity."Routing Reference No." := RoutingReferenceNo;
        Identity."Routing No." := RoutingNo;
        Identity."Operation No." := OperationNo;
        Identity."Item No." := ItemNo;
        Identity."Variant Code" := VariantCode;
        Identity."Work Center No." := WorkCenterNo;
    end;

    local procedure RegisterFresh(Identity: Record "Subc. WIP Record Provenance")
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        if not IsAssessmentComplete() then
            exit;
        Setup.Get('');
        Identity."Generation ID" := Setup."Generation ID";
        Identity."Policy Version" := 1;
        Identity."Evidence State" := Identity."Evidence State"::Unproven;
        Identity."Evidence Code" := 'FRESH-DRAFT';
        AssertCertificateShape(Identity);
        AssertRecordIdentity(Identity);
        WriteCertificate(Identity);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnAfterInsertEvent', '', false, false)]
    local procedure PurchaseLineInserted(var Rec: Record "Purchase Line"; RunTrigger: Boolean)
    var
        Identity: Record "Subc. WIP Record Provenance";
    begin
        if Rec.IsTemporary() then
            exit;
        DescribePurchaseLine(Rec, Identity);
        RegisterFresh(Identity);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Line", 'OnAfterInsertEvent', '', false, false)]
    local procedure TransferLineInserted(var Rec: Record "Transfer Line"; RunTrigger: Boolean)
    var
        Identity: Record "Subc. WIP Record Provenance";
    begin
        if Rec.IsTemporary() then
            exit;
        DescribeTransferLine(Rec, Identity);
        RegisterFresh(Identity);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production Order", 'OnAfterInsertEvent', '', false, false)]
    local procedure ProductionOrderInserted(var Rec: Record "Production Order"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or not IsAssessmentComplete() then
            exit;
        // The preinsert lifecycle guard has already separated typed status moves from fresh incarnations.
        if IsNullGuid(Rec."Subc. WIP Provenance Root") then
            InitializeRoot(Rec);
    end;

    var
        AuthorizedGenerationID: Guid;
        AuthorizedCompany: Text;
        CaptureGenerationID: Guid;
        CaptureCompany: Text;
        TransferSourceErr: Label 'The selected transfer source operation %3 does not match the routing context for record %1/%2.', Comment = '%1 = Table ID, %2 = Record SystemId, %3 = Source Operation No.';
        ConsumerContextErr: Label 'The exact production or source document identity for WIP processing could not be established.';
        NativeOperationDependencyErr: Label 'WIP root %1, line %2, operation %3 cannot be reversed because it has been used as a native WIP source.', Comment = '%1 = Root ID, %2 = Production line, %3 = Operation';
        AuthorizationErr: Label 'The locked legacy-enabled migration must authorize this capture generation.';
        GenerationErr: Label 'The WIP provenance generation or policy version does not match.';
        CaptureClosedErr: Label 'The WIP provenance capture generation is not active or assessment is not complete.';
        TemporaryErr: Label 'WIP migration persistence requires a typed temporary original expectation.';
        ConflictErr: Label 'WIP provenance conflict in table %1, field %2.', Comment = '%1 = table ID, %2 = field name';
        CoverageErr: Label 'WIP provenance verification failed: original generation coverage differs.';
        IdentityErr: Label 'WIP provenance identity mismatch for table %1, SystemId %2.', Comment = '%1 = table ID, %2 = record SystemId';
        RootErr: Label 'The production WIP provenance root is missing or cannot be changed or adopted.';
        TopologyErr: Label 'The protected production topology cannot be rebuilt, re-identified, or left missing.';
        FreshDraftErr: Label 'Only a trusted FRESH-DRAFT without captured history or a parent can become Native.';
        NativeCaptureErr: Label 'Migration cannot manufacture a Native certificate without an identical prior trusted certificate.';
        OperationShapeErr: Label 'The WIP operation state has an invalid explicit scope, identity, or execution fact.';
        InheritanceErr: Label 'The WIP provenance source and destination do not form a supported typed copy relationship.';
        MissingCertificateErr: Label 'WIP provenance is missing for table %1, SystemId %2; operation %3 is unsupported.', Comment = '%1 = table ID, %2 = record SystemId, %3 = operation';
        UnprovenRecordErr: Label 'Original compatibility could not be established for table %1, SystemId %2; operation %3 is unsupported (%4).', Comment = '%1 = table ID, %2 = record SystemId, %3 = operation, %4 = evidence code';
        LegacyRecordErr: Label 'Incompatible legacy WIP in table %1, SystemId %2; operation %3 is unsupported (%4).', Comment = '%1 = table ID, %2 = record SystemId, %3 = operation, %4 = evidence code';
        UnprovenOperationErr: Label 'The original compatibility of WIP root %1, line %2, operation %3 could not be established (%4).', Comment = '%1 = root ID, %2 = production line, %3 = operation, %4 = evidence code';
        LegacyOperationErr: Label 'Incompatible legacy WIP at root %1, line %2, operation %3 (%4).', Comment = '%1 = root ID, %2 = production line, %3 = operation, %4 = evidence code';
        AutomaticOutputCompatibilityErr: Label '%1 Automatic output/time for this protected operation is blocked, even with zero default output or a later customization that would cancel posting. Late cancellation is not a safety proof. Contact your %2 administrator to resolve this operation''s migration compatibility before retrying.', Comment = '%1 = original compatibility diagnostic with root, production line, operation and evidence, %2 = configured product name';
        NativeDependencyErr: Label 'Table %1, SystemId %2 cannot perform %3 because its exact source operation has been used by native WIP.', Comment = '%1 = table ID, %2 = record SystemId, %3 = operation';
}
