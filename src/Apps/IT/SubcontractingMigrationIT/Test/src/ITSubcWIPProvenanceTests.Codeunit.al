#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration.Test;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Enums;
using Microsoft.Foundation.NoSeries;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Posting;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;
using Microsoft.Utilities;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Request;
using System.Reflection;
using System.TestLibraries.Utilities;

// [FEATURE] [Subcontracting] [Italy] WIP provenance and posting after migration
codeunit 149958 "IT Subc. WIP Provenance Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    RequiredTestIsolation = Function;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;
    ObsoleteState = Pending;
    ObsoleteReason = 'The legacy subcontracting feature is being deprecated.';
    ObsoleteTag = '30.0';

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PhysicalCertificateCannotBeCaptured()
    var
        Certificate: Record "Subc. WIP Record Provenance";
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A physical certificate buffer cannot authorize capture persistence.
        Initialize();

        // [GIVEN] C is database-backed, not an original temporary expectation.
        OriginalCount := Certificate.Count();

        // [WHEN] C is passed to the capture boundary.
        Commit();
        asserterror Manager.PersistCapturedRecord(Certificate);

        // [THEN] The boundary rejects C without writing any certificate.
        VerifyPhysicalBufferError();
        Assert.RecordCount(Certificate, OriginalCount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PhysicalOperationCannotBeCaptured()
    var
        OperationState: Record "Subc. WIP Operation State";
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Physical operation state cannot be supplied as a frozen expectation.
        Initialize();

        // [GIVEN] O has physical backing.
        OriginalCount := OperationState.Count();

        // [WHEN] O is passed to operation capture.
        Commit();
        asserterror Manager.PersistCapturedOperation(OperationState);

        // [THEN] No operation state is written.
        VerifyPhysicalBufferError();
        Assert.RecordCount(OperationState, OriginalCount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PhysicalProductionRootCannotBeCaptured()
    var
        ProductionOrder: Record "Production Order";
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Root initialization requires the frozen temporary original.
        Initialize();

        // [GIVEN] P is a physical production-order buffer.
        OriginalCount := ProductionOrder.Count();

        // [WHEN] P is passed as the original root expectation.
        Commit();
        asserterror Manager.PersistCapturedRoot(GenerationID, ProductionOrder, CreateGuid());

        // [THEN] The physical buffer is rejected before production persistence.
        VerifyPhysicalBufferError();
        Assert.RecordCount(ProductionOrder, OriginalCount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PhysicalTombstoneCannotAuthorizeAbsence()
    var
        Certificate: Record "Subc. WIP Record Provenance";
        TempExpectedRecords: Record "Subc. WIP Record Provenance" temporary;
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Physical provenance cannot stand in for a frozen absence witness.
        Initialize();

        // [GIVEN] C has physical backing and E is an empty temporary expectation.
        OriginalCount := Certificate.Count();

        // [WHEN] C is offered as a captured tombstone.
        Commit();
        asserterror Manager.AssertCapturedTombstone(Certificate, TempExpectedRecords);

        // [THEN] The absence exception rejects C without changing provenance.
        VerifyPhysicalBufferError();
        Assert.RecordCount(Certificate, OriginalCount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PhysicalDestinationCannotInheritProvenance()
    var
        Certificate: Record "Subc. WIP Record Provenance";
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Inheritance requires a temporary destination identity.
        Initialize();

        // [GIVEN] C is a physical destination buffer.
        OriginalCount := Certificate.Count();

        // [WHEN] Inheritance is requested with C.
        Commit();
        asserterror Manager.RegisterInherited(Database::"Purchase Line", CreateGuid(), Certificate);

        // [THEN] The boundary rejects C before creating inherited provenance.
        VerifyPhysicalBufferError();
        Assert.RecordCount(Certificate, OriginalCount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MismatchedGenerationCannotPersistCertificate()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A capture cannot write into another migration generation.
        Initialize();

        // [GIVEN] P is an original record with a different expected generation.
        CreateCapturedPurchase(TempExpected, "Subc. WIP Evidence State"::Unproven);
        TempExpected."Generation ID" := CreateGuid();

        // [WHEN] The manager persists its typed original certificate.
        Commit();
        asserterror Manager.PersistCapturedRecord(TempExpected);

        // [THEN] The mismatch is rejected without creating a certificate.
        VerifyInvariantError();
        VerifyCertificateAbsent(TempExpected);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConflictingCertificateCannotOverwriteOriginal()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        Actual: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Persisted history cannot be downgraded by a second write.
        Initialize();

        // [GIVEN] P has a persisted LegacyWIP original certificate.
        CreateCapturedPurchase(TempExpected, "Subc. WIP Evidence State"::LegacyWIP);
        Manager.PersistCapturedRecord(TempExpected);
        TempExpected."Evidence State" := TempExpected."Evidence State"::LegacyNonWIP;

        // [WHEN] The same identity is written with contradictory evidence.
        Commit();
        asserterror Manager.PersistCapturedRecord(TempExpected);

        // [THEN] The original restrictive certificate survives.
        VerifyInvariantError();
        Actual.Get(TempExpected."Table ID", TempExpected."Record SystemId");
        Assert.AreEqual("Subc. WIP Evidence State"::LegacyWIP, Actual."Evidence State", 'Original evidence must survive.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure EqualCaptureWritesAreIdempotent()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        Actual: Record "Subc. WIP Record Provenance";
        FirstSystemId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Equal writes retain one certificate and its persisted identity.
        Initialize();

        // [GIVEN] P has already been certified from its original snapshot.
        CreateCapturedPurchase(TempExpected, "Subc. WIP Evidence State"::Unproven);
        Manager.PersistCapturedRecord(TempExpected);
        Actual.Get(TempExpected."Table ID", TempExpected."Record SystemId");
        FirstSystemId := Actual.SystemId;

        // [WHEN] Equal capture is persisted again.
        Manager.PersistCapturedRecord(TempExpected);

        // [THEN] No replacement or duplicate certificate is produced.
        Actual.Get(TempExpected."Table ID", TempExpected."Record SystemId");
        Actual.SetRange("Table ID", TempExpected."Table ID");
        Actual.SetRange("Record SystemId", TempExpected."Record SystemId");
        VerifySingleCertificate(Actual, FirstSystemId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CapturedUnprovenCannotBecomeNative()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        PurchaseLine: Record "Purchase Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Only actual fresh drafts, never captured Unproven history, can be finalized.
        Initialize();

        // [GIVEN] P's Unproven certificate was captured, not issued by post-insert.
        CreateCapturedPurchase(TempExpected, "Subc. WIP Evidence State"::Unproven);
        Manager.PersistCapturedRecord(TempExpected);
        CompleteCapture(TempExpected);
        PurchaseLine.GetBySystemId(TempExpected."Record SystemId");

        // [WHEN] A native producer attempts to finalize the captured row.
        Commit();
        asserterror Manager.CertifyFreshPurchaseLine(PurchaseLine, ProdOrderLine, RoutingLine);

        // [THEN] The protected transition fails before any state change.
        VerifyInvariantError();
        VerifyEvidence(TempExpected, "Subc. WIP Evidence State"::Unproven);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExactRestrictionDoesNotPoisonAnotherFamilyOrRoot()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Exact tombstones distinguish production line from routing reference.
        Initialize();

        // [GIVEN] One family line has executed legacy WIP at routing reference zero.
        RootID := CreateGuid();
        CreateOperation(RootID, TempOperations.Scope::Exact, 10000, 0, 'R', '10', true, false);
        CompleteCapture(TempEmptyRecords);

        // [WHEN] An unrelated family line and a fresh root use the same operation code.
        Manager.AssertOperationCanUseWIP(RootID, 20000, 0, 'R', '10', '');
        Manager.AssertOperationCanUseWIP(CreateGuid(), 10000, 0, 'R', '10', '');

        // [THEN] Only the exact original operation is rejected.
        Commit();
        asserterror Manager.AssertOperationCanUseWIP(RootID, 10000, 0, 'R', '10', '');
        VerifyError('legacy WIP');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ActualPredecessorRestrictionRejectsUnusedTarget()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An unrestricted target cannot source from an incompatible actual predecessor.
        Initialize();

        // [GIVEN] Operation 10 executed legacy WIP, but target 20 has no execution.
        RootID := CreateGuid();
        CreateOperation(RootID, TempOperations.Scope::Exact, 10000, 70000, 'R', '10', true, false);
        CompleteCapture(TempEmptyRecords);

        // [WHEN] Target 20 explicitly uses source 10.
        Commit();
        asserterror Manager.AssertOperationCanUseWIP(RootID, 10000, 70000, 'R', '20', '10');

        // [THEN] The dependency is rejected even with no native ledger balance.
        VerifyError('legacy WIP');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LineUncertaintyRestrictsOnlyItsProductionLine()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Explicit Line uncertainty is not a routing-reference-zero wildcard.
        Initialize();

        // [GIVEN] Only line 10000 has unclassified original activity.
        RootID := CreateGuid();
        CreateOperation(RootID, TempOperations.Scope::Line, 10000, 0, '', '', false, true);
        CompleteCapture(TempEmptyRecords);

        // [WHEN] Another line uses any routing reference.
        Manager.AssertOperationCanUseWIP(RootID, 20000, 70000, 'R', '10', '');

        // [THEN] Line 10000 remains restricted at a different routing reference.
        Commit();
        asserterror Manager.AssertOperationCanUseWIP(RootID, 10000, 80000, 'OTHER', '30', '');
        VerifyError('original compatibility');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RootUncertaintyRestrictsEveryLineOnlyInThatRoot()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Root uncertainty survives missing routing rows but not a fresh incarnation.
        Initialize();

        // [GIVEN] A detached root tombstone exists without any disposable routing row.
        RootID := CreateGuid();
        CreateOperation(RootID, TempOperations.Scope::Root, 0, 0, '', '', false, true);
        CompleteCapture(TempEmptyRecords);

        // [WHEN] A genuinely different root starts work without an old native ledger.
        Manager.AssertOperationCanUseWIP(CreateGuid(), 10000, 70000, 'R', '10', '');

        // [THEN] Every line of the original root is still restricted.
        Commit();
        asserterror Manager.AssertOperationCanUseWIP(RootID, 30000, 0, 'R', '40', '');
        VerifyError('original compatibility');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedInheritanceRetainsStateAndParent()
    var
        TempOriginal: Record "Subc. WIP Record Provenance" temporary;
        TempDestination: Record "Subc. WIP Record Provenance" temporary;
        Actual: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A new purchase document number cannot launder restricted ancestry.
        Initialize();

        // [GIVEN] P has completed captured LegacyWIP provenance and D is a real fresh draft.
        CreateCapturedPurchase(TempOriginal, "Subc. WIP Evidence State"::LegacyWIP);
        TempOriginal."Root ID" := CreateGuid();
        TempOriginal.Modify(false);
        Manager.PersistCapturedRecord(TempOriginal);
        CompleteCapture(TempOriginal);
        CreateCapturedPurchase(TempDestination, "Subc. WIP Evidence State"::Unproven);

        // [WHEN] The typed copy boundary records inheritance twice.
        Manager.RegisterInherited(TempOriginal."Table ID", TempOriginal."Record SystemId", TempDestination);
        Manager.RegisterInherited(TempOriginal."Table ID", TempOriginal."Record SystemId", TempDestination);

        // [THEN] The restrictive state and exact parent survive the new document identity.
        Actual.Get(TempDestination."Table ID", TempDestination."Record SystemId");
        VerifyInherited(TempOriginal, Actual);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FreshNativeFirstWorkNeedsNoPreviousNativeLedger()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        PurchaseLine: Record "Purchase Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Certificate: Record "Subc. WIP Record Provenance";
        CertificateSystemId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A real new draft on a compatible root can be certified without old WIP balances.
        Initialize();

        // [GIVEN] Assessment is complete and a producer inserts genuinely new native work.
        CompleteCapture(TempEmptyRecords);
        CreateNativePurchase(PurchaseLine, ProdOrderLine, RoutingLine);
        VerifyFreshDraft(PurchaseLine);
        Certificate.Get(Database::"Purchase Line", PurchaseLine.SystemId);
        CertificateSystemId := Certificate.SystemId;

        // [WHEN] The typed producer validates its actual manufacturing context.
        Manager.CertifyFreshPurchaseLine(PurchaseLine, ProdOrderLine, RoutingLine);
        Manager.CertifyFreshPurchaseLine(PurchaseLine, ProdOrderLine, RoutingLine);

        // [THEN] The real inserted row is Native and the read-only operation guard permits it.
        Assert.IsTrue(Manager.TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Certificate), 'Certificate must exist.');
        VerifyNative(Certificate, CertificateSystemId);
        Manager.AssertRecordCanOperate(Database::"Purchase Line", PurchaseLine.SystemId, 'native first work');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PersistedIdentityMutationFailsLookup()
    var
        TempOriginal: Record "Subc. WIP Record Provenance" temporary;
        Certificate: Record "Subc. WIP Record Provenance";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A stable SystemId does not excuse a changed certified manufacturing identity.
        Initialize();

        // [GIVEN] P has captured original provenance.
        CreateCapturedPurchase(TempOriginal, "Subc. WIP Evidence State"::LegacyNonWIP);
        Manager.PersistCapturedRecord(TempOriginal);
        CompleteCapture(TempOriginal);
        PurchaseLine.GetBySystemId(TempOriginal."Record SystemId");
        PurchaseLine."Operation No." := 'CHANGED';
        PurchaseLine.Modify(false);

        // [WHEN] A consumer looks up the original certificate.
        Commit();
        asserterror Manager.TryGetCertificate(Database::"Purchase Line", PurchaseLine.SystemId, Certificate);

        // [THEN] Identity corruption is not interpreted as Native or compatible.
        VerifyInvariantError();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure StatusTransferRetainsRootAndReusedNumberDoesNot()
    var
        ProductionOrder: Record "Production Order";
        Destination: Record "Production Order";
        Replacement: Record "Production Order";
        OriginalRoot: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Typed status lineage survives a number change but not deletion and number reuse.
        Initialize();

        // [GIVEN] A real production header has a stable initialized root.
        ProductionOrder.Status := ProductionOrder.Status::Released;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder.Insert(false);
        Manager.InitializeRoot(ProductionOrder);
        OriginalRoot := ProductionOrder."Subc. WIP Provenance Root";
        Destination.Status := Destination.Status::Finished;
        Destination."No." := LibraryUtility.GenerateGUID();

        // [WHEN] Status transfer supplies its actual source and destination buffers.
        Manager.TransferRoot(ProductionOrder, Destination);
        Destination.Insert(false, true);
        ProductionOrder.Delete(false);
        Replacement.Status := Replacement.Status::Released;
        Replacement."No." := ProductionOrder."No.";
        Replacement.Insert(false);
        Manager.InitializeRoot(Replacement);

        // [THEN] Status lineage is retained and a new incarnation has a distinct root.
        VerifyRoots(OriginalRoot, Destination, Replacement);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RoutingDeletionCannotDeleteExecutionTombstone()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        RoutingLine: Record "Prod. Order Routing Line";
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Restriction does not depend on a disposable routing record's lifetime.
        Initialize();

        // [GIVEN] An exact execution tombstone and its disposable original routing row exist.
        RoutingLine.Status := RoutingLine.Status::Released;
        RoutingLine."Prod. Order No." := LibraryUtility.GenerateGUID();
        RoutingLine."Routing Reference No." := 70000;
        RoutingLine."Operation No." := '10';
        RoutingLine.Insert(false);
        RootID := CreateGuid();
        CreateOperation(RootID, TempOperations.Scope::Exact, 10000, 70000, '', '10', true, false);

        // [WHEN] The routing row is removed before assessment completes.
        RoutingLine.Delete(false);
        CompleteCapture(TempEmptyRecords);

        // [THEN] The persisted tombstone still rejects the same operation.
        Commit();
        asserterror Manager.AssertOperationCanUseWIP(RootID, 10000, 70000, '', '10', '');
        VerifyError('legacy WIP');
        VerifyOperationRestriction(RootID, '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure EqualOperationWriteCannotClearExecutionFacts()
    var
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Repeating equal capture is harmless but clearing an original fact conflicts.
        Initialize();

        // [GIVEN] An executed exact operation is persisted twice with equal facts.
        RootID := CreateGuid();
        CreateOperation(RootID, TempOperations.Scope::Exact, 10000, 70000, 'R', '10', true, false);
        Manager.PersistCapturedOperation(TempOperations);
        TempOperations."Has Legacy WIP" := false;

        // [WHEN] The same original operation is persisted with its restriction cleared.
        Commit();
        asserterror Manager.PersistCapturedOperation(TempOperations);

        // [THEN] Conflict handling retains the original durable restriction.
        VerifyInvariantError();
        VerifyOperationRestriction(RootID, 'R');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CorruptedCertificateFailsFrozenCompletion()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        Actual: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Equal counts do not excuse corruption of captured provenance.
        Initialize();

        // [GIVEN] P is persisted, then corrupted without changing the immutable temporary original.
        CreateCapturedPurchase(TempExpected, "Subc. WIP Evidence State"::LegacyNonWIP);
        Manager.PersistCapturedRecord(TempExpected);
        Actual.Get(TempExpected."Table ID", TempExpected."Record SystemId");
        Actual."Evidence Code" := 'CORRUPTED';
        Actual.Modify(false);

        // [WHEN] The manager verifies the original expected generation before completion.
        Commit();
        asserterror CompleteCapture(TempExpected);

        // [THEN] The mismatch prevents the completed assessment boundary.
        VerifyInvariantError();
        VerifyCapturing();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConsumedLegacyAuthorizationCannotBeReused()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A capture approval is valid for only one call on the authorized manager.
        Initialize();

        // [GIVEN] The original manager has already started the capture.
        VerifyCapturing();

        // [WHEN] The same manager tries to reuse its approval.
        Commit();
        asserterror Manager.BeginMigration(GenerationID);

        // [THEN] The approval was consumed by the first call.
        VerifyInvariantError();
        VerifyCapturing();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingLegacyAuthorizationFailsClosed()
    var
        OtherManager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A second manager cannot join a capture using only its generation ID.
        Initialize();

        // [GIVEN] The original manager has started the capture.
        VerifyCapturing();

        // [WHEN] Another manager requests capture without its own approval.
        Commit();
        asserterror OtherManager.BeginMigration(GenerationID);

        // [THEN] Even the same generation does not substitute for authorization.
        VerifyInvariantError();
        VerifyCapturing();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OrdinaryHistoryAndUnusedCapabilityRemainCompatible()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary execution and unused WIP capability are not legacy WIP restrictions.
        Initialize();

        // [GIVEN] One exact operation has proven ordinary execution and another has unused capability.
        CreateTransferContext(ProductionLine, RoutingLine);
        RootID := GetProductionRoot(ProductionLine);
        TempOperations."Root ID" := RootID;
        TempOperations.Scope := TempOperations.Scope::Exact;
        TempOperations."Prod. Order Line No." := 10000;
        TempOperations."Routing Reference No." := 70000;
        TempOperations."Operation No." := '10';
        TempOperations."Item No." := ProductionLine."Item No.";
        TempOperations."Work Center No." := RoutingLine."Work Center No.";
        TempOperations."Generation ID" := GenerationID;
        TempOperations."Policy Version" := 1;
        TempOperations."Has Execution" := true;
        TempOperations."Has Legacy Non-WIP" := true;
        TempOperations."Evidence Code" := 'ORIGINAL-ORDINARY';
        TempOperations.Insert(false);
        Manager.PersistCapturedOperation(TempOperations);
        TempOperations.Init();
        TempOperations."Root ID" := RootID;
        TempOperations.Scope := TempOperations.Scope::Exact;
        TempOperations."Prod. Order Line No." := 10000;
        TempOperations."Routing Reference No." := 70000;
        TempOperations."Operation No." := '20';
        TempOperations."Item No." := ProductionLine."Item No.";
        TempOperations."Work Center No." := RoutingLine."Work Center No.";
        TempOperations."Previous Operation No." := RoutingLine."Previous Operation No.";
        TempOperations."Generation ID" := GenerationID;
        TempOperations."Policy Version" := 1;
        TempOperations."Unused Capability at Capture" := true;
        TempOperations."Evidence Code" := 'ORIGINAL-UNUSED';
        TempOperations.Insert(false);
        Manager.PersistCapturedOperation(TempOperations);
        CompleteCapture(TempEmptyRecords);

        // [WHEN] New WIP work uses the unused target and its ordinary predecessor.
        Manager.AssertOperationCanUseWIP(RootID, 10000, 70000, '', '20', '10');

        // [THEN] Neither operation has been converted into a restrictive scope.
        VerifyOrdinaryAndUnused(RootID);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingCertificateIsNotNative()
    var
        TempOriginal: Record "Subc. WIP Record Provenance" temporary;
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Missing exact candidate evidence is an error after assessment, never Native.
        Initialize();

        // [GIVEN] An original row exists but no certificate has been supplied for it.
        CreateCapturedPurchase(TempOriginal, "Subc. WIP Evidence State"::Unproven);
        CompleteCapture(TempEmptyRecords);

        // [WHEN] A declared operating candidate is looked up and then consumed.
        Assert.IsFalse(Manager.TryGetCertificate(TempOriginal."Table ID", TempOriginal."Record SystemId", Certificate), 'Lookup must report absence.');
        Commit();
        asserterror Manager.AssertRecordCanOperate(TempOriginal."Table ID", TempOriginal."Record SystemId", 'missing original');

        // [THEN] The operation errors rather than manufacturing a Native certificate.
        VerifyError('missing');
        VerifyCertificateAbsent(TempOriginal);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AssignedRootCannotBeClearedOrReplaced()
    var
        ProductionOrder: Record "Production Order";
        Changed: Record "Production Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Read-only root assertions protect an assigned lineage independently of flags.
        Initialize();

        // [GIVEN] A real header has a stable root; repeating initialization preserves it.
        ProductionOrder.Status := ProductionOrder.Status::Released;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder.Insert(false);
        Manager.InitializeRoot(ProductionOrder);
        Changed := ProductionOrder;
        Manager.InitializeRoot(Changed);
        Changed."Subc. WIP Provenance Root" := CreateGuid();

        // [WHEN] A caller tries to replace the assigned root.
        Commit();
        asserterror Manager.AssertRootUnchanged(Changed, ProductionOrder);

        // [THEN] The proposed change is rejected without changing the persisted header.
        VerifyInvariantError();
        VerifyPersistedRoot(ProductionOrder);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CapturedRootCorruptionFailsIndependentVerification()
    var
        ProductionOrder: Record "Production Order";
        TempOriginal: Record "Production Order" temporary;
        TempExpected: Record "Production Order" temporary;
        RootID: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Root verification rejects an expectation that disagrees with the protected header.
        Initialize();

        // [GIVEN] A captured original header receives its planned root.
        ProductionOrder.Status := ProductionOrder.Status::Released;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder.Insert(false);
        TempOriginal := ProductionOrder;
        TempOriginal.Insert(false, true);
        RootID := CreateGuid();
        TempExpected := TempOriginal;
        TempExpected."Subc. WIP Provenance Root" := RootID;
        TempExpected.Insert(false, true);
        Manager.PersistCapturedRoot(GenerationID, TempOriginal, RootID);
        Manager.VerifyCapturedRoots(GenerationID, TempExpected);

        // [WHEN] An independent root expectation disagrees with the protected persisted identity.
        TempExpected."Subc. WIP Provenance Root" := CreateGuid();
        TempExpected.Modify(false);
        Commit();
        asserterror Manager.VerifyCapturedRoots(GenerationID, TempExpected);

        // [THEN] Independent verification rejects the mismatch.
        VerifyInvariantError();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedSelectedTransferSourceCannotBecomeNative()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A transfer's actual selected source is protected even when the target has no predecessor.
        Initialize();

        // [GIVEN] T targets unrestricted20 but selects restricted10, absent from its current predecessor filter.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        RoutingLine."Previous Operation No." := '';
        RoutingLine.Modify(false);
        CreateOperation(GetProductionRoot(ProdOrderLine), TempOperations.Scope::Exact,
            ProdOrderLine."Line No.", ProdOrderLine."Routing Reference No.", ProdOrderLine."Routing No.", '10', true, false);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);

        // [WHEN] The trusted transfer manager attempts to finalize T.
        Commit();
        asserterror Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);

        // [THEN] The selected-source tombstone rejects it, not just routing-derived predecessor checks.
        VerifyError('legacy WIP');
        VerifyFreshTransfer(TransferLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TransferSelectionOutsidePredecessorsIsRejected()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A real but unrelated source operation cannot be certified against another predecessor.
        Initialize();

        // [GIVEN] T selects10 but the unchanged persisted target's predecessor is15.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        RoutingLine."Previous Operation No." := '15';
        RoutingLine.Modify(false);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);

        // [WHEN] The manager validates the selected source against the actual routing context.
        Commit();
        asserterror Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);

        // [THEN] Disagreement errors before Native finalization.
        VerifyError('source operation');
        VerifyFreshTransfer(TransferLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CertifiedTransferSelectionMutationFailsLookup()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Finalized transfer selection cannot change even to another valid predecessor.
        Initialize();

        // [GIVEN] T has a Native certificate for10; both10 and15 are valid unrestricted predecessors.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        TransferLine."Prev. Operation No." := '15';
        TransferLine.Modify(false);

        // [WHEN] A consumer reads the certificate by the unchanged real SystemId.
        Commit();
        asserterror Manager.TryGetCertificate(Database::"Transfer Line", TransferLine.SystemId, Certificate);

        // [THEN] The selected source is part of immutable finalized identity.
        VerifyInvariantError();
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LegitimateTransferSelectionIsCertified()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A real fresh selection in a predecessor filter can be certified without old native balances.
        Initialize();

        // [GIVEN] T is genuinely inserted with selected source10 in the filter10|15.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);
        VerifyFreshTransfer(TransferLine);

        // [WHEN] Its typed producer finalizes the exact same selection twice.
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);

        // [THEN] The actual selected source survives in an operable Native certificate.
        VerifyNativeTransfer(TransferLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ProvisionalTransferSelectionCanChangeBeforeCertification()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Provisional context can be populated or changed before trusted finalization.
        Initialize();

        // [GIVEN] T was inserted provisionally with15 before the producer selects10.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '15', TransferLine);
        TransferLine."Prev. Operation No." := '10';
        TransferLine.Modify(false);

        // [WHEN] The producer certifies the real persisted final selection.
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);

        // [THEN] The certificate records10 rather than freezing provisional selection15.
        VerifyNativeTransfer(TransferLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure InitialTransferWithoutSelectedSourceIsCertified()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Legitimate initial transfers do not require a fabricated predecessor or native balance.
        Initialize();

        // [GIVEN] T is an actual new initial transfer with no selected predecessor.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        RoutingLine."Previous Operation No." := '';
        RoutingLine.Modify(false);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '', TransferLine);

        // [WHEN] Its typed producer certifies the initial operation.
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);

        // [THEN] The blank selection remains blank without blocking new native work.
        VerifyNativeTransfer(TransferLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PostedTransferInheritanceRetainsSelectedSource()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TempDestination: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        CopiedTransfer: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Shipment: Record "Transfer Shipment Line";
        Certificate: Record "Subc. WIP Record Provenance";
        ShipmentCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Posted targets without a physical selection field retain the exact parent selection.
        Initialize();

        // [GIVEN] T is certified for10 and S is its actual typed posted destination without a selection field.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        CreateTransferShipment(TransferLine, Shipment, TempDestination);

        // [WHEN] The trusted adapter records and repeats posted inheritance.
        Manager.RegisterInherited(Database::"Transfer Line", TransferLine.SystemId, TempDestination);
        Manager.RegisterInherited(Database::"Transfer Line", TransferLine.SystemId, TempDestination);

        // [THEN] S retains source10 without comparing an unavailable physical field to blank.
        Assert.IsTrue(Manager.TryGetCertificate(Database::"Transfer Shipment Line", Shipment.SystemId, ShipmentCertificate), 'Posted certificate must exist.');
        VerifyTransferShipmentSource(TransferLine, ShipmentCertificate);

        // [WHEN] S is copied back into a real live line with the same physical selection.
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', CopiedTransfer);
        CreateTransferIdentity(CopiedTransfer, TempDestination);
        Manager.RegisterInherited(Database::"Transfer Shipment Line", Shipment.SystemId, TempDestination);

        // [THEN] C is readable with exact posted ancestry and the retained source10.
        Assert.IsTrue(Manager.TryGetCertificate(Database::"Transfer Line", CopiedTransfer.SystemId, Certificate), 'Copied certificate must exist.');
        VerifyInherited(ShipmentCertificate, Certificate);
        VerifyCertifiedTransferSource(CopiedTransfer.SystemId, '10');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TransferInheritanceCannotChangeParentSelection()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TempDestination: Record "Subc. WIP Record Provenance" temporary;
        TransferLine: Record "Transfer Line";
        CopiedTransfer: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A trusted copy cannot stamp parent selection10 on a destination that actually selects15.
        Initialize();

        // [GIVEN] T is certified for10 and C really selects another valid predecessor15.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCapture(TempEmptyRecords);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '15', CopiedTransfer);
        CreateTransferIdentity(CopiedTransfer, TempDestination);
        VerifyFreshTransfer(CopiedTransfer);

        // [WHEN] The copy attempts to retain T's incompatible selected-source fact.
        Commit();
        asserterror Manager.RegisterInherited(Database::"Transfer Line", TransferLine.SystemId, TempDestination);

        // [THEN] It rejects the incompatible identity; ASSERTERROR rolls back the transaction.
        VerifyInvariantError();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedOpenTransferCannotRelease()
    var
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Release rejects captured history even with the current WIP flag cleared.
        Initialize();

        // [GIVEN] T is restricted and has no current WIP flag.
        CreateRestrictedTransfer(TransferLine);
        TransferHeader.Get(TransferLine."Document No.");

        // [WHEN] The real release API is called.
        Commit();
        asserterror ReleaseTransfer.Release(TransferHeader);

        // [THEN] Release has not changed either header or line.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Open);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedReleasedDirectTransferCannotPost()
    var
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        PostTransfer: Codeunit "TransferOrder-Post Transfer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Already-Released direct entry rejects before any release or posting commit.
        Initialize();

        // [GIVEN] T is already Released and restricted.
        CreateRestrictedTransfer(TransferLine);
        TransferHeader.Get(TransferLine."Document No.");
        TransferHeader.Status := TransferHeader.Status::Released;
        TransferHeader.Modify(false);

        // [WHEN] Direct RunWithCheck is called, not its OnRun wrapper.
        Commit();
        asserterror PostTransfer.RunWithCheck(TransferHeader);

        // [THEN] T remains Released with no posted quantity or native balances.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedOpenDirectTransferCannotPost()
    var
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        PostTransfer: Codeunit "TransferOrder-Post Transfer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Open direct posting rejects before automatic release and its commit.
        Initialize();

        // [GIVEN] T is Open and restricted.
        CreateRestrictedTransfer(TransferLine);
        TransferHeader.Get(TransferLine."Document No.");

        // [WHEN] Direct posting would automatically release T.
        Commit();
        asserterror PostTransfer.RunWithCheck(TransferHeader);

        // [THEN] T has not been released.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Open);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedTransferCannotShip()
    var
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Shipment entry checks provenance before release.
        Initialize();

        // [GIVEN] T is restricted.
        CreateRestrictedTransfer(TransferLine);
        TransferHeader.Get(TransferLine."Document No.");

        // [WHEN] The real shipment codeunit runs.
        Commit();
        asserterror PostShipment.Run(TransferHeader);

        // [THEN] No quantity, status or native WIP row changed.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Open);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedTransferCannotReceive()
    var
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        PostReceipt: Codeunit "TransferOrder-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Receipt entry checks provenance before release.
        Initialize();

        // [GIVEN] T is restricted.
        CreateRestrictedTransfer(TransferLine);
        TransferHeader.Get(TransferLine."Document No.");

        // [WHEN] The real receipt codeunit runs.
        Commit();
        asserterror PostReceipt.Run(TransferHeader);

        // [THEN] No quantity, status or native WIP row changed.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Open);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedFirstReservationCannotInsert()
    var
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        TransferReserve: Codeunit "Transfer Line-Reserve";
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct CreateReservation rejects before even checking source initialization.
        Initialize();

        // [GIVEN] T has no reservation and is restricted.
        CreateRestrictedTransfer(TransferLine);
        OriginalCount := ReservationEntry.Count();

        // [WHEN] A caller attempts the very first reservation directly.
        Commit();
        asserterror TransferReserve.CreateReservation(TransferLine, '', WorkDate(), 1, 1, ReservationEntry, "Transfer Direction"::Outbound);

        // [THEN] No first reservation was inserted.
        VerifyError('Incompatible legacy WIP');
        Assert.AreEqual(OriginalCount, ReservationEntry.Count(), 'No reservation may be created.');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedDirectTrackingCannotOpen()
    var
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        OriginalCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct item tracking rejects before opening the tracking page.
        Initialize();

        // [GIVEN] T is restricted although its current flag is false.
        CreateRestrictedTransfer(TransferLine);
        OriginalCount := ReservationEntry.Count();

        // [WHEN] The real transfer table opens tracking.
        Commit();
        asserterror TransferLine.OpenItemTrackingLines("Transfer Direction"::Outbound);

        // [THEN] No UI or tracking mutation is reached.
        VerifyError('Incompatible legacy WIP');
        Assert.AreEqual(OriginalCount, ReservationEntry.Count(), 'No tracking reservation may be created.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseShipmentRejectsSelectedTransfer()
    var
        TransferLine: Record "Transfer Line";
        WarehouseLine: Record "Warehouse Shipment Line";
        UnrelatedLine: Record "Warehouse Shipment Line";
        PostShipment: Codeunit "Whse.-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse preflight resolves selected sources before warehouse commits.
        Initialize();

        // [GIVEN] W selects restricted T beside an unrelated source line.
        CreateRestrictedTransfer(TransferLine);
        CreateWarehouseShipment(TransferLine, WarehouseLine, UnrelatedLine);

        // [WHEN] The real warehouse posting codeunit runs.
        Commit();
        asserterror PostShipment.Run(WarehouseLine);

        // [THEN] Neither the selected nor unrelated line was posted.
        VerifyError('Incompatible legacy WIP');
        VerifyWarehouseShipmentUnchanged(WarehouseLine, UnrelatedLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptRejectsSelectedTransfer()
    var
        TransferLine: Record "Transfer Line";
        WarehouseLine: Record "Warehouse Receipt Line";
        WarehouseHeader: Record "Warehouse Receipt Header";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse receipt resolves its transfer before its first commit.
        Initialize();

        // [GIVEN] W selects restricted T.
        CreateRestrictedTransfer(TransferLine);
        WarehouseHeader."No." := LibraryUtility.GenerateGUID();
        WarehouseHeader.Insert(false);
        WarehouseLine."No." := WarehouseHeader."No.";
        WarehouseLine."Line No." := 10000;
        WarehouseLine."Source Type" := Database::"Transfer Line";
        WarehouseLine."Source No." := TransferLine."Document No.";
        WarehouseLine."Source Line No." := TransferLine."Line No.";
        WarehouseLine."Qty. to Receive" := 1;
        WarehouseLine.Insert(false);

        // [WHEN] The real warehouse receipt codeunit runs.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] W still has its unposted quantity.
        VerifyError('Incompatible legacy WIP');
        WarehouseLine.Get(WarehouseLine."No.", WarehouseLine."Line No.");
        Assert.AreEqual(1, WarehouseLine."Qty. to Receive", 'The receipt selection must not change.');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedLowLevelOutputCannotPost()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        JournalLine: Record "Item Journal Line";
        PostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Low-level output cannot escape an operation tombstone.
        Initialize();

        // [GIVEN] P has restricted execution, without a document certificate or WIP flag.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CreateOperation(GetProductionRoot(ProdOrderLine), TempOperations.Scope::Exact, ProdOrderLine."Line No.",
            ProdOrderLine."Routing Reference No.", ProdOrderLine."Routing No.", RoutingLine."Operation No.", true, false);
        CompleteCapture(TempExpected);
        JournalLine."Order Type" := JournalLine."Order Type"::Production;
        JournalLine."Order No." := ProdOrderLine."Prod. Order No.";
        JournalLine."Order Line No." := ProdOrderLine."Line No.";
        JournalLine."Entry Type" := JournalLine."Entry Type"::Output;
        JournalLine."Operation No." := RoutingLine."Operation No.";
        JournalLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        JournalLine."Routing No." := ProdOrderLine."Routing No.";
        JournalLine."Item No." := ProdOrderLine."Item No.";

        // [WHEN] Direct RunWithCheck is called.
        Commit();
        asserterror PostLine.RunWithCheck(JournalLine);

        // [THEN] Provenance rejects before normal journal preparation and posting.
        VerifyError('Incompatible legacy WIP');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NativeInitialReleaseRetainsStandardChecks()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        ProdOrderLine: Record "Prod. Order Line";
        OtherProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Certified initial native work reaches standard checks without an old ledger.
        Initialize();

        // [GIVEN] N is fresh initial work beside another restricted family line.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        RoutingLine."Previous Operation No." := '';
        RoutingLine.Modify(false);
        OtherProdOrderLine := ProdOrderLine;
        OtherProdOrderLine."Line No." := 20000;
        OtherProdOrderLine.Insert(false);
        CreateOperation(GetProductionRoot(ProdOrderLine), TempOperations.Scope::Exact, OtherProdOrderLine."Line No.",
            ProdOrderLine."Routing Reference No.", ProdOrderLine."Routing No.", RoutingLine."Operation No.", true, false);
        CompleteCapture(TempExpected);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '', TransferLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        TransferHeader.Get(TransferLine."Document No.");

        // [WHEN] Release checks N's still-incomplete locations.
        Commit();
        asserterror ReleaseTransfer.Release(TransferHeader);

        // [THEN] The normal location prerequisite, not missing old WIP, rejects N.
        Assert.ExpectedError('Transfer-from Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyNativeTransfer(TransferLine);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedShipmentUndoCannotReachLedgerBypass()
    var
        TransferLine: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
        TempDestination: Record "Subc. WIP Record Provenance" temporary;
        UndoShipment: Codeunit "Undo Transfer Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Shipment undo fails before source reopen or native-ledger bypass.
        Initialize();

        // [GIVEN] S inherits restricted T although its current flag is false.
        CreateRestrictedTransfer(TransferLine);
        CreateTransferShipment(TransferLine, Shipment, TempDestination);
        Shipment.Quantity := 1;
        Shipment."Quantity (Base)" := 1;
        Shipment.Modify(false);
        Manager.RegisterInherited(Database::"Transfer Line", TransferLine.SystemId, TempDestination);
        Shipment.SetRecFilter();
        UndoShipment.SetHideDialog(true);

        // [WHEN] The real shipment undo codeunit runs.
        Commit();
        asserterror UndoShipment.Run(Shipment);

        // [THEN] Reversal has not changed S or its source.
        VerifyError('Incompatible legacy WIP');
        Shipment.GetBySystemId(Shipment.SystemId);
        Assert.AreEqual(1, Shipment.Quantity, 'No reversal may be posted.');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedDirectReserveTrackingCannotOpen()
    var
        TransferLine: Record "Transfer Line";
        TransferReserve: Codeunit "Transfer Line-Reserve";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Calling reserve tracking directly cannot skip the table entry guard.
        Initialize();

        // [GIVEN] T is restricted.
        CreateRestrictedTransfer(TransferLine);

        // [WHEN] A caller skips the transfer table and directly opens tracking.
        Commit();
        asserterror TransferReserve.CallItemTracking(TransferLine, "Transfer Direction"::Outbound, true);

        // [THEN] The guard runs before tracking initialization or UI.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedWIPCopyCannotCreateNativeLedger()
    var
        TransferLine: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct posting-copy cannot create a native WIP entry from restricted ancestry.
        Initialize();

        // [GIVEN] T is restricted.
        CreateRestrictedTransfer(TransferLine);

        // [WHEN] A caller directly invokes the posted-line copy boundary.
        Commit();
        asserterror Shipment.CopyFromTransferLine(TransferLine);

        // [THEN] The copy hook rejects before setting WIP or creating a ledger row.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TransferCreationRejectsDeletedRestrictedPredecessor()
    var
        PurchaseHeader: Record "Purchase Header";
        CreateTransfer: Report "Subc. Create Transf. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A missing native ledger and deleted predecessor cannot trigger company-stock fallback.
        Initialize();

        // [GIVEN] P has an unused target but a retained restricted predecessor tombstone.
        CreatePurchaseCreationContext(PurchaseHeader, '05', true, "Subc. WIP Evidence State"::LegacyNonWIP);
        EnableNativeReports();
        CreateTransfer.UseRequestPage(false);
        CreateTransfer.SetTableView(PurchaseHeader);

        // [WHEN] The real transfer creation report preflights P.
        Commit();
        asserterror CreateTransfer.RunModal();

        // [THEN] Restriction precedes quantities, location fallback and any transfer insertion.
        VerifyInvariantError();
        VerifyCreationUnchanged(PurchaseHeader);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReturnCreationRejectsRestrictedSource()
    var
        PurchaseHeader: Record "Purchase Header";
        CreateReturn: Report "Subc. Create SubCReturnOrder";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Return creation preflights its actual source operation before location/quantity calculations.
        Initialize();

        // [GIVEN] P's return source has restrictive captured evidence.
        CreatePurchaseCreationContext(PurchaseHeader, '', false, "Subc. WIP Evidence State"::LegacyWIP);
        EnableNativeReports();
        CreateReturn.UseRequestPage(false);
        CreateReturn.SetTableView(PurchaseHeader);

        // [WHEN] The real return creation report runs.
        Commit();
        asserterror CreateReturn.RunModal();

        // [THEN] No transfer is inserted or quantity recalculated.
        VerifyError('Incompatible legacy WIP');
        VerifyCreationUnchanged(PurchaseHeader);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompatibleCreationRetainsStandardReportChecks()
    var
        PurchaseHeader: Record "Purchase Header";
        CreateTransfer: Report "Subc. Create Transf. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A compatible unused target needs no old native ledger to pass provenance preflight.
        Initialize();

        // [GIVEN] P has an unused target with no predecessor and no historical native WIP ledger.
        CreatePurchaseCreationContext(PurchaseHeader, '', false, "Subc. WIP Evidence State"::LegacyNonWIP);
        EnableNativeReports();
        CreateTransfer.UseRequestPage(false);
        CreateTransfer.SetTableView(PurchaseHeader);

        // [WHEN] The real creation report checks P's unclassified purchase header.
        Commit();
        asserterror CreateTransfer.RunModal();

        // [THEN] The standard subcontractor-work prerequisite, not provenance, rejects P.
        VerifyError('not a Subcontractor work');
        VerifyCreationUnchanged(PurchaseHeader);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedQuantityValidationCannotBypassBalance()
    var
        TransferLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Quantity validation cannot reach the WIP quantity-balance bypass.
        Initialize();

        // [GIVEN] T has persisted restrictions and a cleared WIP flag.
        CreateRestrictedTransfer(TransferLine);

        // [WHEN] The real transfer quantity validation invokes balance checks.
        Commit();
        asserterror TransferLine.Validate("Qty. to Ship", 0);

        // [THEN] Provenance rejects before suppressing the ordinary balance check.
        VerifyError('Incompatible legacy WIP');
        TransferLine.GetBySystemId(TransferLine.SystemId);
        Assert.AreEqual(1, TransferLine."Qty. to Ship", 'The stored selection must remain unchanged.');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedDirectSplitJournalCannotPost()
    var
        TransferLine: Record "Transfer Line";
        JournalLine: Record "Item Journal Line";
        PostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] PostSplitJnlLine cannot bypass RunWithCheck preflight.
        Initialize();

        // [GIVEN] J identifies restricted T.
        CreateRestrictedTransfer(TransferLine);
        JournalLine."Item No." := TransferLine."Item No.";
        JournalLine."Variant Code" := TransferLine."Variant Code";
        JournalLine."Order Type" := JournalLine."Order Type"::Transfer;
        JournalLine."Order No." := TransferLine."Document No.";
        JournalLine."Order Line No." := TransferLine."Line No.";

        // [WHEN] A caller skips RunWithCheck.
        Commit();
        asserterror PostLine.PostSplitJnlLine(JournalLine, false);

        // [THEN] The typed preflight precedes split preparation or any posting.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedPurchaseRejectsBeforePostingChecks()
    var
        PurchaseHeader: Record "Purchase Header";
        PostPurchase: Codeunit "Purch.-Post";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Purchase posting rejects original WIP before ordinary header checks or posting.
        Initialize();

        // [GIVEN] P has a real source operation and restrictive captured evidence.
        CreatePurchaseCreationContext(PurchaseHeader, '', false, "Subc. WIP Evidence State"::LegacyWIP);
        EnableNativeReports();

        // [WHEN] The real purchase posting codeunit runs.
        Commit();
        asserterror PostPurchase.Run(PurchaseHeader);

        // [THEN] No quantity, document or native WIP ledger is produced.
        VerifyError('Incompatible legacy WIP');
        VerifyCreationUnchanged(PurchaseHeader);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnrelatedWarehouseSelectionRetainsStandardChecks()
    var
        TransferLine: Record "Transfer Line";
        WarehouseLine: Record "Warehouse Shipment Line";
        UnrelatedLine: Record "Warehouse Shipment Line";
        PostShipment: Codeunit "Whse.-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A selected unrelated line is not poisoned by restricted siblings on the warehouse document.
        Initialize();

        // [GIVEN] W has restricted T and a selected ordinary transfer line.
        CreateRestrictedTransfer(TransferLine);
        CreateWarehouseShipment(TransferLine, WarehouseLine, UnrelatedLine);
        UnrelatedLine.SetRecFilter();

        // [WHEN] Warehouse posting runs for only the ordinary selection.
        Commit();
        asserterror PostShipment.Run(UnrelatedLine);

        // [THEN] Standard UOM checks, not the unselected restriction, reject W.
        Assert.ExpectedError('Unit of Measure Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyWarehouseShipmentUnchanged(WarehouseLine, UnrelatedLine);
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UncertifiedTransferCannotReleaseInAssessedCompany()
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Completed assessment does not turn a missing transfer certificate into Native.
        Initialize();

        // [GIVEN] T has a real manufacturing context but no certificate in the completed assessment.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '', TransferLine);
        CompleteCaptureEmpty();
        TransferHeader.Get(TransferLine."Document No.");

        // [WHEN] Release is called without a certificate.
        Commit();
        asserterror ReleaseTransfer.Release(TransferHeader);

        // [THEN] Missing provenance fails closed before the header or quantities change.
        Assert.ExpectedError('WIP provenance is missing');
        Assert.ExpectedErrorCode('Dialog');
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OrdinaryDirectConstructionReachesJournalChecks()
    var
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        JournalLine: Record "Item Journal Line";
        PostDirect: Codeunit "TransferOrder-Post Transfer";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real ordinary direct-transfer construction uses Document Line No. without Order Line No.
        Initialize();

        // [GIVEN] T is ordinary stock movement in an assessed company.
        CompleteCaptureEmpty();
        EnableNativeReports();
        LibraryInventory.CreateItem(Item);
        CreateDirectPostingTransfer(Item."No.", TransferHeader, TransferLine);
        Observer.ObserveTransfer(TransferHeader."No.");
        BindSubscription(Observer);
        PostDirect.SetSuppressCommit(true);
        PostDirect.SetHideValidationDialog(true);

        // [WHEN] Actual posting constructs and submits its journal.
        Commit();
        asserterror PostDirect.Run(TransferHeader);
        UnbindSubscription(Observer);

        // [THEN] All early guards return and the standard journal stage is reached.
        VerifyError('Transfer journal passed early guards');
        Observer.GetObservedJournal(JournalLine);
        VerifyDirectJournalSource(JournalLine, TransferLine);
        Assert.AreEqual(0, JournalLine."Order Line No.", 'Ordinary direct producer does not supply Order Line No.');
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RoutedDirectConstructionUsesCertifiedSourceRouting()
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        JournalLine: Record "Item Journal Line";
        PostDirect: Codeunit "TransferOrder-Post Transfer";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual direct journal projects Subc. identity but not standard output routing fields.
        Initialize();

        // [GIVEN] T has a finalized real production source with routing reference70000.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCaptureEmpty();
        EnableNativeReports();
        CreateDirectPostingTransfer(ProdOrderLine."Item No.", TransferHeader, TransferLine);
        SetTransferProductionContext(TransferLine, ProdOrderLine, RoutingLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        Observer.ObserveTransfer(TransferHeader."No.");
        BindSubscription(Observer);
        PostDirect.SetSuppressCommit(true);
        PostDirect.SetHideValidationDialog(true);

        // [WHEN] The real direct producer constructs and submits its subcontracting journal.
        Commit();
        asserterror PostDirect.Run(TransferHeader);
        UnbindSubscription(Observer);

        // [THEN] Certified source routing, not absent standard output routing, authorizes this boundary.
        VerifyError('Transfer journal passed early guards');
        Observer.GetObservedJournal(JournalLine);
        VerifyDirectJournalSource(JournalLine, TransferLine);
        VerifyTransferJournalProduction(JournalLine, TransferLine);
        VerifyTransferUnchanged(TransferLine, TransferHeader.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ShipmentIgnoresUnselectedRestrictedSibling()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Shipment of A does not authorize or block on zero-selected B on the same Released header.
        Initialize();

        // [GIVEN] T has selected ordinary A and restricted B with no shipment/receipt selection.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);

        // [WHEN] Shipment posting starts on the actual shared header.
        Commit();
        asserterror PostShipment.Run(Header);

        // [THEN] Standard header checks, not B's unrelated restriction, are reached.
        Assert.ExpectedError('Transfer-from Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReceiptIgnoresUnselectedRestrictedSibling()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostReceipt: Codeunit "TransferOrder-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Receipt guards use receipt selection rather than every row on a Released header.
        Initialize();

        // [GIVEN] T has selected ordinary A beside restricted unselected B.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);

        // [WHEN] Receipt posting starts on the actual shared header.
        Commit();
        asserterror PostReceipt.Run(Header);

        // [THEN] Normal header validation remains available.
        Assert.ExpectedError('Transfer-from Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseIgnoresSameHeaderUnselectedRestrictedSibling()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        WarehouseLine: Record "Warehouse Shipment Line";
        OtherWarehouseLine: Record "Warehouse Shipment Line";
        PostShipment: Codeunit "Whse.-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse preflight does not poison selected A with zero-selected restricted B on the same transfer.
        Initialize();

        // [GIVEN] W selects A on shared T, whose restricted B is unselected.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        CreateWarehouseShipment(SelectedLine, WarehouseLine, OtherWarehouseLine);
        WarehouseLine.SetRecFilter();

        // [WHEN] Warehouse shipment starts for A.
        Commit();
        asserterror PostShipment.Run(WarehouseLine);

        // [THEN] Standard warehouse UOM validation, not B's restriction, is reached before any commit.
        Assert.ExpectedError('Unit of Measure Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyWarehouseShipmentUnchanged(WarehouseLine, OtherWarehouseLine);
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ZeroSelectedNativeWIPStillRejectsBeforeShipment()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A zero-selected WIP source is still processed by native copy/ledger hooks.
        Initialize();

        // [GIVEN] B has zero selected quantity but an active WIP producer flag.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        RestrictedLine."Transfer WIP Item" := true;
        RestrictedLine.Modify(false);

        // [WHEN] The same header is shipped.
        Commit();
        asserterror PostShipment.Run(Header);

        // [THEN] The actual WIP-producing row rejects before header validation or posting.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectPostingIgnoresDerivedRestrictedSibling()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostDirect: Codeunit "TransferOrder-Post Transfer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct posting excludes derived rows, unlike a document-wide release preflight.
        Initialize();

        // [GIVEN] The restricted sibling belongs to the derived rows not processed by direct posting.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        RestrictedLine."Derived From Line No." := SelectedLine."Line No.";
        RestrictedLine.Modify(false);

        // [WHEN] Direct posting starts.
        Commit();
        asserterror PostDirect.Run(Header);

        // [THEN] Standard location checks are reached without treating the derived sibling as a source.
        Assert.ExpectedError('Transfer-from Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectPostingStillChecksZeroQuantitySource()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostDirect: Codeunit "TransferOrder-Post Transfer";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct posting still processes zero-quantity parent source rows and their component/reservation state.
        Initialize();

        // [GIVEN] Ordinary A and zero-quantity restricted B are both parent sources on the same released header.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        Header."Direct Transfer" := true;
        Header.Modify(false);

        // [WHEN] The real direct posting entry consumes the header.
        Commit();
        asserterror PostDirect.Run(Header);

        // [THEN] B rejects before component/reservation mutation despite its zero selected quantity.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ZeroSelectedHistoricalCopiesDoNotCreateWIP()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Base posting copies zero-selected non-WIP history rows without executing their operations.
        Initialize();

        // [GIVEN] B is restricted but unselected and has no active native WIP flag.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);

        // [WHEN] The real shipment and receipt table copy boundaries run for B.
        Shipment.CopyFromTransferLine(RestrictedLine);
        Receipt.CopyFromTransferLine(RestrictedLine);

        // [THEN] The zero-quantity history copies cannot manufacture native WIP.
        Assert.AreEqual(0, Shipment.Quantity, 'Unselected shipment copy must have zero quantity.');
        Assert.AreEqual(0, Receipt.Quantity, 'Unselected receipt copy must have zero quantity.');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnselectedRestrictedPredecessorAllowsTransferRelease()
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferLine: Record "Transfer Line";
        Header: Record "Transfer Header";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Exact selection10 is not poisoned by restricted15 in the same predecessor filter.
        Initialize();

        // [GIVEN] T truly selects compatible10 while the same target filter also contains restricted15.
        CreateContextWithRestrictedAlternative(ProdOrderLine, RoutingLine);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);

        // [WHEN] The real typed producer certifies T and release consumes it.
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        Header.Get(TransferLine."Document No.");
        Commit();
        asserterror ReleaseTransfer.Release(Header);

        // [THEN] Exact selected identity remains Native and ordinary release validation is reached.
        Assert.ExpectedError('Transfer-from Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyNativeTransfer(TransferLine);
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SelectedRestrictedAlternativeCannotFinalize()
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Precise transfer finalization still rejects its actually selected restricted predecessor.
        Initialize();

        // [GIVEN] T selects restricted15 from the legitimate10|15 filter.
        CreateContextWithRestrictedAlternative(ProdOrderLine, RoutingLine);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '15', TransferLine);

        // [WHEN] Its actual selected source is finalized.
        Commit();
        asserterror Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);

        // [THEN] The restriction is not hidden by compatible10.
        VerifyError('Incompatible legacy WIP');
        VerifyFreshTransfer(TransferLine);
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ChangedCertifiedSelectionStillRejectsRelease()
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferLine: Record "Transfer Line";
        Header: Record "Transfer Header";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Allowing an unselected alternative does not allow mutation of the certified selected source.
        Initialize();

        // [GIVEN] T was certified for10 before its persisted selection was changed to15.
        CreateContextWithRestrictedAlternative(ProdOrderLine, RoutingLine);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);
        Manager.CertifyFreshTransferLine(TransferLine, ProdOrderLine, RoutingLine);
        TransferLine."Prev. Operation No." := '15';
        TransferLine.Modify(false);
        Header.Get(TransferLine."Document No.");

        // [WHEN] The real release boundary consumes changed T.
        Commit();
        asserterror ReleaseTransfer.Release(Header);

        // [THEN] Exact persisted identity still rejects before release.
        VerifyInvariantError();
        VerifyTransferUnchanged(TransferLine, 0);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectJournalCannotGuessMissingDocumentSource()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        JournalLine: Record "Item Journal Line";
        PostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A direct journal cannot substitute Order Line No. for its missing producer document identity.
        Initialize();

        // [GIVEN] A direct buffer has a real order line but no document line source.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        JournalLine."Order Type" := JournalLine."Order Type"::Transfer;
        JournalLine."Document Type" := JournalLine."Document Type"::"Direct Transfer";
        JournalLine."Order No." := Header."No.";
        JournalLine."Order Line No." := SelectedLine."Line No.";
        JournalLine."Item No." := SelectedLine."Item No.";

        // [WHEN] The real low-level posting boundary consumes that incomplete buffer.
        Commit();
        asserterror PostLine.RunWithCheck(JournalLine);

        // [THEN] Resolution fails closed rather than guessing an available sibling.
        VerifyError('exact production or source document identity');
        VerifyTransferUnchanged(SelectedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OutputJournalStillRequiresActualRoutingReference()
    var
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        JournalLine: Record "Item Journal Line";
        PostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Transfer projection support does not relax real output-journal routing identity.
        Initialize();

        // [GIVEN] O points at real production line10000 but omits its routing reference70000.
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CompleteCaptureEmpty();
        JournalLine."Order Type" := JournalLine."Order Type"::Production;
        JournalLine."Entry Type" := JournalLine."Entry Type"::Output;
        JournalLine."Order No." := ProdOrderLine."Prod. Order No.";
        JournalLine."Order Line No." := ProdOrderLine."Line No.";
        JournalLine."Operation No." := RoutingLine."Operation No.";
        JournalLine."Item No." := ProdOrderLine."Item No.";

        // [WHEN] Real output posting starts with the wrong standard routing identity.
        Commit();
        asserterror PostLine.RunWithCheck(JournalLine);

        // [THEN] Strict output context rejects before posting.
        VerifyError('exact production or source document identity');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SelectedRestrictedSiblingStillRejectsShipment()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Excluding unselected siblings does not exclude selected restricted sources.
        Initialize();

        // [GIVEN] B is restricted and now actually selected beside ordinary A.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        RestrictedLine."Qty. to Ship" := 1;
        RestrictedLine."Qty. to Ship (Base)" := 1;
        RestrictedLine.Modify(false);

        // [WHEN] Shipment posting consumes the shared header.
        Commit();
        asserterror PostShipment.Run(Header);

        // [THEN] B still rejects before standard header checks or mutations.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptIgnoresSameHeaderUnselectedSibling()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse receipt keeps ordinary same-header source processing available.
        Initialize();

        // [GIVEN] W selects A on T while restricted sibling B has no selected receipt quantity.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        WarehouseHeader."No." := LibraryUtility.GenerateGUID();
        WarehouseHeader.Insert(false);
        WarehouseLine."No." := WarehouseHeader."No.";
        WarehouseLine."Line No." := 10000;
        WarehouseLine."Source Type" := Database::"Transfer Line";
        WarehouseLine."Source No." := SelectedLine."Document No.";
        WarehouseLine."Source Line No." := SelectedLine."Line No.";
        WarehouseLine."Qty. to Receive" := 1;
        WarehouseLine.Insert(false);
        WarehouseLine.SetRecFilter();

        // [WHEN] The actual warehouse receipt entry runs.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] Standard UOM validation, not unselected B, rejects before warehouse work.
        Assert.ExpectedError('Unit of Measure Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ITLegacyWIPSelectionRejectsBeforeShipment()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Effective IT legacy WIP selection reaches the same durable typed guard before release.
        Initialize();

        // [GIVEN] B is selected only by the actual IT legacy WIP path.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        SelectITLegacyWIP(RestrictedLine);

        // [WHEN] The effective IT shipment entry runs.
        Commit();
        asserterror PostShipment.Run(Header);

        // [THEN] The selected old-WIP row rejects before header validation.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ITLegacyWIPSelectionRejectsBeforeWarehouseCommit()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        WarehouseLine: Record "Warehouse Shipment Line";
        OtherWarehouseLine: Record "Warehouse Shipment Line";
        PostShipment: Codeunit "Whse.-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse preflight includes effective IT work that its source posting would execute.
        Initialize();

        // [GIVEN] W selects ordinary A but source posting also processes IT WIP-selected restricted B.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        SelectITLegacyWIP(RestrictedLine);
        CreateWarehouseShipment(SelectedLine, WarehouseLine, OtherWarehouseLine);
        WarehouseLine.SetRecFilter();

        // [WHEN] The actual warehouse shipment entry runs.
        Commit();
        asserterror PostShipment.Run(WarehouseLine);

        // [THEN] B rejects before even the standard warehouse UOM check or first commit.
        VerifyError('Incompatible legacy WIP');
        VerifyWarehouseShipmentUnchanged(WarehouseLine, OtherWarehouseLine);
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseOpenReleasePreflightStillChecksWholeHeader()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        WarehouseLine: Record "Warehouse Shipment Line";
        OtherWarehouseLine: Record "Warehouse Shipment Line";
        PostShipment: Codeunit "Whse.-Post Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse must preflight an impending whole-header release before its own first commit.
        Initialize();

        // [GIVEN] W selects A but its source header is Open and includes restricted B.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        Header.Status := Header.Status::Open;
        Header.Modify(false);
        CreateWarehouseShipment(SelectedLine, WarehouseLine, OtherWarehouseLine);
        WarehouseLine.SetRecFilter();

        // [WHEN] Warehouse shipment starts, before it releases the source transfer.
        Commit();
        asserterror PostShipment.Run(WarehouseLine);

        // [THEN] Whole-header release rejects before warehouse validation or commit.
        VerifyError('Incompatible legacy WIP');
        VerifyWarehouseShipmentUnchanged(WarehouseLine, OtherWarehouseLine);
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Open);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReceiptChecksActuallyConsumedDerivedSource()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        PostReceipt: Codeunit "TransferOrder-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A selected receipt consumes its actual derived sources despite their exclusion from parent selection.
        Initialize();

        // [GIVEN] Restricted B is the derived source that receiving A would consume.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        RestrictedLine."Derived From Line No." := SelectedLine."Line No.";
        RestrictedLine."Qty. to Receive" := 1;
        RestrictedLine."Qty. to Receive (Base)" := 1;
        RestrictedLine.Modify(false);

        // [WHEN] Receipt posting starts on A.
        Commit();
        asserterror PostReceipt.Run(Header);

        // [THEN] B rejects before header validation and derived reservation/quantity write-down.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReceiptDoesNotScanUnconsumedDerivedSuffix()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        PostReceipt: Codeunit "TransferOrder-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The actual derived receipt prefix, not every linked suffix, determines source consumption.
        Initialize();

        // [GIVEN] Ordinary D exhausts A's receipt before later restricted B in the same derived chain.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        FirstDerived := SelectedLine;
        FirstDerived."Line No." := 5000;
        FirstDerived."Derived From Line No." := SelectedLine."Line No.";
        FirstDerived.Insert(false);
        RestrictedLine."Derived From Line No." := SelectedLine."Line No.";
        RestrictedLine."Qty. to Receive" := 1;
        RestrictedLine."Qty. to Receive (Base)" := 1;
        RestrictedLine.Modify(false);

        // [WHEN] Receipt posting preflights its real quantity-limited source selection.
        Commit();
        asserterror PostReceipt.Run(Header);

        // [THEN] The unconsumed restricted suffix does not replace standard header validation.
        Assert.ExpectedError('Transfer-from Code');
        Assert.ExpectedErrorCode('TestField');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DisabledNativeWIPStillChecksDerivedReceipt()
    var
        Header: Record "Transfer Header";
        SelectedLine: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        PostReceipt: Codeunit "TransferOrder-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A current WIP flag cannot hide derived consumption when its native receipt bypass is inactive.
        Initialize();

        // [GIVEN] Certified native A has a WIP flag but its receipt bypass is inactive, so receiving A consumes restricted B.
        CreateSameHeaderSelection(Header, SelectedLine, RestrictedLine);
        CreateTransferContext(ProdOrderLine, RoutingLine);
        SelectedLine."Item No." := ProdOrderLine."Item No.";
        SelectedLine."Transfer WIP Item" := true;
        SetTransferProductionContext(SelectedLine, ProdOrderLine, RoutingLine);
        Manager.CertifyFreshTransferLine(SelectedLine, ProdOrderLine, RoutingLine);
        SelectITLegacyWIP(SelectedLine);
        RestrictedLine."Derived From Line No." := SelectedLine."Line No.";
        RestrictedLine."Qty. to Receive" := 1;
        RestrictedLine."Qty. to Receive (Base)" := 1;
        RestrictedLine.Modify(false);

        // [WHEN] The real receipt entry preflights its effective non-bypassed journal path.
        Commit();
        asserterror PostReceipt.Run(Header);

        // [THEN] B rejects before header validation or any derived reservation/quantity write-down.
        VerifyError('Incompatible legacy WIP');
        VerifyTransferUnchanged(RestrictedLine, Header.Status::Released);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptIncreaseChecksEffectiveDerivedSource()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse receipt increasing A from1 to2 must preflight restricted E before the first warehouse commit.
        Initialize();

        // [GIVEN] D supplies1 and restricted E supplies1 while W selects2 against A's stale persisted1.
        CreateWarehouseDerivedReceipt(1, 2, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] The real warehouse receipt entry runs with its normal commit policy.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] E rejects before warehouse header/source quantities or its durable certificate change.
        VerifyError('Incompatible legacy WIP');
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptDecreaseExcludesDerivedSuffix()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Warehouse selection1 must not consume restricted E just because A still persists2.
        Initialize();

        // [GIVEN] Only D is needed by W's effective1, unlike A's stale persisted2.
        CreateWarehouseDerivedReceipt(2, 1, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] The real warehouse entry projects its selected quantity without persisting it.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] All early guards return and ordinary posting-date validation is reached unchanged.
        VerifyWarehousePostingDateError();
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptIncreaseUsesRealSourceUOM()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Two source units of factor2 require four base units and include restricted E.
        Initialize();

        // [GIVEN] W selects2 real alternate units while D can supply only two base units.
        CreateWarehouseDerivedReceipt(1, 2, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        SetWarehouseReceiptAlternateUOM(WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] Warehouse receipt uses the same source-unit conversion as actual quantity validation.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] The additional two base units require E and reject before warehouse mutation.
        VerifyError('Incompatible legacy WIP');
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptDecreaseUsesRealSourceUOM()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] One source unit of factor2 exhausts D without selecting restricted E.
        Initialize();

        // [GIVEN] W reduces A's persisted four base units to D's two base units.
        CreateWarehouseDerivedReceipt(2, 1, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        SetWarehouseReceiptAlternateUOM(WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] The warehouse entry computes the actual selected source base quantity.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] E remains unconsumed and ordinary header validation is reached.
        VerifyWarehousePostingDateError();
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptUsesSummedDerivedTracking()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        FirstReservation: Record "Reservation Entry";
        SecondReservation: Record "Reservation Entry";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual inbound tracking handling on D, not D's stale receipt quantity, exhausts W's effective2.
        Initialize();

        // [GIVEN] Two real lot handling entries each supply1 on D while D still persists receipt1.
        CreateWarehouseDerivedReceipt(1, 2, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        FirstDerived.Quantity := 2;
        FirstDerived."Quantity (Base)" := 2;
        FirstDerived.Modify(false);
        EnableWarehouseReceiptTracking(ParentLine);
        CreateDerivedReceiptTracking(FirstDerived, FirstReservation);
        CreateDerivedReceiptTracking(FirstDerived, SecondReservation);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] The real warehouse entry uses the native tracking-derived source prefix.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] Summed handling2 exhausts D; E and all source/reservation records remain unchanged.
        VerifyWarehousePostingDateError();
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
        VerifyProjectionRecordUnchanged(FirstReservation);
        VerifyProjectionRecordUnchanged(SecondReservation);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptChecksTrackingSelectedSuffix()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        FirstReservation: Record "Reservation Entry";
        SecondReservation: Record "Reservation Entry";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Tracking selects E after D even when D's persisted receipt quantity alone could exhaust W.
        Initialize();

        // [GIVEN] D persists receipt2 but actual handling is D1 then restricted E1 for W's effective2.
        CreateWarehouseDerivedReceipt(1, 2, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        FirstDerived.Quantity := 2;
        FirstDerived."Quantity (Base)" := 2;
        FirstDerived."Qty. to Receive" := 2;
        FirstDerived."Qty. to Receive (Base)" := 2;
        FirstDerived.Modify(false);
        EnableWarehouseReceiptTracking(ParentLine);
        CreateDerivedReceiptTracking(FirstDerived, FirstReservation);
        CreateDerivedReceiptTracking(RestrictedLine, SecondReservation);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] The warehouse entry preflights its effective tracked prefix.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] E rejects before either the warehouse header or reservation/source state changes.
        VerifyError('Incompatible legacy WIP');
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
        VerifyProjectionRecordUnchanged(FirstReservation);
        VerifyProjectionRecordUnchanged(SecondReservation);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptProjectionRetainsSelectedRowFilter()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ExcludedLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A selected warehouse row cannot broaden into a different excluded source row on the same document.
        Initialize();

        // [GIVEN] W selects ordinary A only; another warehouse row selects restricted parent E but is excluded.
        CreateWarehouseDerivedReceipt(2, 1, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        RestrictedLine."Derived From Line No." := 0;
        RestrictedLine."Qty. to Receive" := 0;
        RestrictedLine."Qty. to Receive (Base)" := 0;
        RestrictedLine."Quantity Shipped" := 1;
        RestrictedLine."Qty. Shipped (Base)" := 1;
        RestrictedLine."Qty. in Transit" := 1;
        RestrictedLine."Qty. in Transit (Base)" := 1;
        RestrictedLine.Modify(false);
        ExcludedLine := WarehouseLine;
        ExcludedLine."Line No." := 20000;
        ExcludedLine.SetSource(Database::"Transfer Line", 1, RestrictedLine."Document No.", RestrictedLine."Line No.");
        ExcludedLine."Qty. to Receive" := 1;
        ExcludedLine."Qty. to Receive (Base)" := 1;
        ExcludedLine.Insert(false);
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);

        // [WHEN] Only the original row's retained selection view is posted.
        Assert.RecordCount(WarehouseLine, 1);
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] E's excluded warehouse row is not projected into selected work.
        VerifyWarehousePostingDateError();
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
        VerifyProjectionRecordUnchanged(ExcludedLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WarehouseReceiptKeepsActiveNativeWIPBypass()
    var
        WarehouseHeader: Record "Warehouse Receipt Header";
        WarehouseLine: Record "Warehouse Receipt Line";
        ParentLine: Record "Transfer Line";
        FirstDerived: Record "Transfer Line";
        RestrictedLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        PostReceipt: Codeunit "Whse.-Post Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An active certified native WIP receipt does not execute ordinary derived-source write-down.
        Initialize();

        // [GIVEN] Certified native A selects2 but its active WIP receipt bypass leaves derived E unconsumed.
        CreateWarehouseDerivedReceipt(1, 2, WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine);
        CertifyWarehouseNativeParent(WarehouseLine, ParentLine);
        EnableNativeReports();
        Certificate.Get(Database::"Transfer Line", RestrictedLine.SystemId);
        ParentCertificate.Get(Database::"Transfer Line", ParentLine.SystemId);

        // [WHEN] The real warehouse receipt entry projects A's effective native work.
        Commit();
        asserterror PostReceipt.Run(WarehouseLine);

        // [THEN] Native source certification remains mandatory but ordinary derived E is not falsely selected.
        VerifyWarehousePostingDateError();
        VerifyWarehouseProjectionUnchanged(WarehouseHeader, WarehouseLine, ParentLine, FirstDerived, RestrictedLine, Certificate);
        VerifyProjectionRecordUnchanged(ParentCertificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure WorksheetFinalizesActualInsertedPurchase()
    var
        PurchaseLine: Record "Purchase Line";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The real worksheet pipeline finalizes P only after its physical insert.
        Initialize();

        // [GIVEN] R is new native subcontracting work with no native ledger.
        EnableNativeReports();

        // [WHEN] The standard worksheet order API creates P.
        CreateWorksheetPurchase(PurchaseLine);

        // [THEN] Its physical SystemId, not an initialization buffer, has immutable native proof.
        Certificate.Get(Database::"Purchase Line", PurchaseLine.SystemId);
        VerifyProducerCertificate(PurchaseLine, Certificate);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NativeReceiptUsesInsertedIdentityAndPurchaseParent()
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        Receipt: Record "Purch. Rcpt. Line";
        Certificate: Record "Subc. WIP Record Provenance";
        InvoiceHeader: Record "Purchase Header";
        InvoiceLine: Record "Purchase Line";
        GetReceipt: Codeunit "Purch.-Get Receipt";
        ReceiptNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual receipt posting inherits P using the inserted receipt SystemId.
        Initialize();

        // [GIVEN] P was produced by the actual worksheet pipeline.
        EnableNativeReports();
        CreateWorksheetPurchase(PurchaseLine);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Purchase posting creates R.
        ReceiptNo := PostNativePurchaseReceipt(PurchaseHeader);

        // [THEN] R has a new physical identity and the exact source parent.
        Receipt.Get(ReceiptNo, PurchaseLine."Line No.");
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        VerifyPostedParent(Certificate, Database::"Purchase Line", PurchaseLine.SystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'A native receipt must retain its producer state.');

        // [WHEN] The real Get Receipt Lines API creates I.
        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, PurchaseHeader."Buy-from Vendor No.");
        GetReceipt.SetPurchHeader(InvoiceHeader);
        Receipt.SetRecFilter();
        GetReceipt.CreateInvLines(Receipt);

        // [THEN] Financial invoicing keeps R as its exact parent.
        InvoiceLine.SetRange("Document Type", InvoiceHeader."Document Type");
        InvoiceLine.SetRange("Document No.", InvoiceHeader."No.");
        InvoiceLine.SetRange(Type, InvoiceLine.Type::Item);
        InvoiceLine.FindFirst();
        Certificate.Get(Database::"Purchase Line", InvoiceLine.SystemId);
        VerifyPostedParent(Certificate, Database::"Purch. Rcpt. Line", Receipt.SystemId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectPurchasePostingFinalizesActualInsertedOrder()
    var
        Placeholder: Record "Purchase Line";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Header: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
        WorkCenter: Record "Work Center";
        Certificate: Record "Subc. WIP Record Provenance";
        OperationState: Record "Subc. WIP Operation State";
        ReceiptNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real direct purchase posting finalizes a genuinely new draft without a worksheet or native ledger.
        Initialize();

        // [GIVEN] P is inserted after assessment and identifies a real new unexecuted production operation.
        EnableNativeReports();
        CreateNativePurchase(Placeholder, ProductionLine, RoutingLine);
        Placeholder.Delete(false);
        SetNativeProductionQuantity(ProductionLine);
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Order, '');
        WorkCenter.Get(RoutingLine."No.");
        WorkCenter."Subcontractor No." := Header."Buy-from Vendor No.";
        WorkCenter.Modify(false);
        CompleteCaptureEmpty();
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, Header, PurchaseLine.Type::Item, ProductionLine."Item No.", 1);
        PurchaseLine."Prod. Order No." := ProductionLine."Prod. Order No.";
        PurchaseLine."Prod. Order Line No." := ProductionLine."Line No.";
        PurchaseLine."Routing Reference No." := ProductionLine."Routing Reference No.";
        PurchaseLine."Routing No." := ProductionLine."Routing No.";
        PurchaseLine."Operation No." := RoutingLine."Operation No.";
        PurchaseLine."Work Center No." := RoutingLine."No.";
        PurchaseLine.Modify(false);
        VerifyNoNativeBalances();

        // [WHEN] The real posting producer creates R.
        ReceiptNo := PostNativePurchaseReceipt(Header);

        // [THEN] P has direct-native proof and R retains P as its actual source.
        Certificate.Get(Database::"Purchase Line", PurchaseLine.SystemId);
        Assert.AreEqual('NATIVE-PURCHASE', Certificate."Evidence Code", 'Only the actual direct producer may finalize P.');
        Receipt.Get(ReceiptNo, PurchaseLine."Line No.");
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        VerifyPostedParent(Certificate, Database::"Purchase Line", PurchaseLine.SystemId);
        OperationState.Get(Certificate."Root ID", OperationState.Scope::Exact, ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", RoutingLine."Operation No.");
        Assert.IsTrue(OperationState."Has Execution", 'Actual non-WIP receipt posting must record execution.');
        Assert.IsFalse(OperationState."Has Native WIP", 'Ordinary native receipts must not imply native WIP activity.');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure InitialTransferReleaseFinalizesWithoutLedger()
    var
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Header: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Initial native T finalizes through actual release with no ledger prerequisite.
        Initialize();

        // [GIVEN] T is genuinely inserted after assessment, with an initial operation.
        CreateTransferContext(ProductionLine, RoutingLine);
        RoutingLine."Previous Operation No." := '';
        RoutingLine.Modify(false);
        CompleteCaptureEmpty();
        CreateDirectPostingTransfer(ProductionLine."Item No.", Header, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Prev. Operation No." := '';
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        Header.Status := Header.Status::Open;
        Header.Modify(false);

        // [WHEN] The supported release producer runs.
        ReleaseTransfer.Release(Header);

        // [THEN] Native proof exists without native balance synthesis.
        VerifyNativeTransfer(TransferLine);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ActualDirectPostingFinalizesAndCertificatesInsertedDescendant()
    var
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Header: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        DirectLine: Record "Direct Trans. Line";
        JournalLine: Record "Item Journal Line";
        Certificate: Record "Subc. WIP Record Provenance";
        SourceCertificate: Record "Subc. WIP Record Provenance";
        OperationState: Record "Subc. WIP Operation State";
        Ledger: Record "Subcontractor WIP Ledger Entry";
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        PostDirect: Codeunit "TransferOrder-Post Transfer";
        PostJournal: Codeunit "Item Jnl.-Post Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An already-released real direct producer finalizes an initial native line before its first consumer.
        Initialize();

        // [GIVEN] T has a new initial operation, real inventory and no native WIP ledger.
        EnableNativeReports();
        CreateTransferContext(ProductionLine, RoutingLine);
        RoutingLine."Previous Operation No." := '';
        RoutingLine.Modify(false);
        CompleteCaptureEmpty();
        CreateDirectPostingTransfer(ProductionLine."Item No.", Header, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Prev. Operation No." := '';
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Subc. Location Code", Header."Transfer-to Code");
        Vendor.Modify(true);
        WorkCenter.Get(RoutingLine."No.");
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Modify(true);
        LibraryInventory.CreateItemJournalLineInItemTemplate(JournalLine, ProductionLine."Item No.", Header."Transfer-from Code", '', 1);
        PostJournal.RunWithCheck(JournalLine);
        PostDirect.SetSuppressCommit(true);
        PostDirect.SetHideValidationDialog(true);
        VerifyNoNativeBalances();

        // [WHEN] Actual direct posting runs without a preceding explicit release call.
        PostDirect.Run(Header);

        // [THEN] Actual posting, not migration/finalization, creates native execution and its physical descendant.
        DirectLine.SetRange("Item No.", ProductionLine."Item No.");
        DirectLine.FindFirst();
        Certificate.Get(Database::"Direct Trans. Line", DirectLine.SystemId);
        SourceCertificate.Get(Database::"Transfer Line", TransferLine.SystemId);
        VerifyPostedParent(Certificate, Database::"Transfer Line", TransferLine.SystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::Native, SourceCertificate."Evidence State", 'The actual direct producer must finalize the source.');
        OperationState.Get(Certificate."Root ID", OperationState.Scope::Exact, ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", RoutingLine."Operation No.");
        Assert.IsTrue(OperationState."Has Execution", 'Real nonzero native posting must retain an execution fact.');
        Assert.IsTrue(OperationState."Has Native WIP", 'Real WIP posting must add, not infer, the native WIP fact.');
        Ledger.SetRange("Document No.", DirectLine."Document No.");
        Ledger.SetRange("Item No.", ProductionLine."Item No.");
        Ledger.CalcSums("Quantity (Base)");
        Assert.AreEqual(1, Ledger."Quantity (Base)", 'The actual native posting must create the vendor WIP quantity.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SelectedTransferReleaseDoesNotScanUnselectedAlternative()
    var
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Header: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual selected source 10 is not replaced by a scan of restricted alternative 15.
        Initialize();

        // [GIVEN] T selects compatible 10 from a routing filter containing restricted 15.
        CreateContextWithRestrictedAlternative(ProductionLine, RoutingLine);
        CreateDirectPostingTransfer(ProductionLine."Item No.", Header, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        Header.Status := Header.Status::Open;
        Header.Modify(false);

        // [WHEN] Actual release certifies T.
        ReleaseTransfer.Release(Header);

        // [THEN] The exact physical selection survives without requiring a native balance.
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ArchiveStoreCertificatesAreOccurrenceAndVersionScoped()
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        ArchiveLine: Record "Purchase Line Archive";
        FirstCertificate: Record "Subc. WIP Record Provenance";
        SecondCertificate: Record "Subc. WIP Record Provenance";
        ArchiveManagement: Codeunit ArchiveManagement;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Two actual archive versions and a later occurrence cannot share a certificate identity.
        Initialize();

        // [GIVEN] P has a real native producer certificate.
        EnableNativeReports();
        CreateWorksheetPurchase(PurchaseLine);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");

        // [WHEN] Standard archiving stores two versions and a separate occurrence.
        ArchiveManagement.StorePurchDocument(PurchaseHeader, false);
        ArchiveLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseHeader."Doc. No. Occurrence", 1, PurchaseLine."Line No.");
        FirstCertificate.Get(Database::"Purchase Line Archive", ArchiveLine.SystemId);
        ArchiveManagement.StorePurchDocument(PurchaseHeader, false);
        ArchiveLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseHeader."Doc. No. Occurrence", 2, PurchaseLine."Line No.");
        SecondCertificate.Get(Database::"Purchase Line Archive", ArchiveLine.SystemId);
        Assert.AreEqual(2, SecondCertificate."Version No.", 'A second version must have its exact archived identity.');
        Assert.AreNotEqual(FirstCertificate."Record SystemId", SecondCertificate."Record SystemId", 'Archive versions must not share identity.');
        PurchaseHeader."Doc. No. Occurrence" += 1;
        PurchaseHeader.Modify(false);
        ArchiveManagement.StorePurchDocument(PurchaseHeader, false);

        // [THEN] The new occurrence starts at version 1 with its own immutable parented certificate.
        ArchiveLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseHeader."Doc. No. Occurrence", 1, PurchaseLine."Line No.");
        SecondCertificate.Get(Database::"Purchase Line Archive", ArchiveLine.SystemId);
        VerifyPostedParent(SecondCertificate, Database::"Purchase Line", PurchaseLine.SystemId);
        Assert.AreNotEqual(FirstCertificate."Record SystemId", SecondCertificate."Record SystemId", 'Archive occurrences must not share identity.');
        Assert.AreNotEqual(FirstCertificate."Doc. No. Occurrence", SecondCertificate."Doc. No. Occurrence", 'The full archive occurrence must be retained.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ActualArchiveRecalculationRetainsSourceParent()
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        ArchiveHeader: Record "Purchase Header Archive";
        ArchiveLine: Record "Purchase Line Archive";
        Certificate: Record "Subc. WIP Record Provenance";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocument: Codeunit "Copy Document Mgt.";
        NextLineNo: Integer;
        LinesNotCopied: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual archive copy with recalculation cannot discard native ancestry.
        Initialize();

        // [GIVEN] A is a real archived native purchase operation.
        EnableNativeReports();
        CreateWorksheetPurchase(PurchaseLine);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        ArchiveManagement.StorePurchDocument(PurchaseHeader, false);
        ArchiveHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.", PurchaseHeader."Doc. No. Occurrence", 1);
        ArchiveLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseHeader."Doc. No. Occurrence", 1, PurchaseLine."Line No.");
        LibraryPurchase.CreatePurchHeader(TargetHeader, TargetHeader."Document Type"::Order, PurchaseHeader."Buy-from Vendor No.");
        CopyDocument.SetProperties(false, true, false, false, true, false, false);

        // [WHEN] The real direct archive-copy entry point inserts T.
        Assert.IsTrue(CopyDocument.CopyArchPurchLine(TargetHeader, TargetLine, ArchiveHeader, ArchiveLine, NextLineNo, LinesNotCopied, false), 'The native archive line must be copied.');

        // [THEN] Recalculation retained manufacturing identity, root and the exact archive parent.
        Certificate.Get(Database::"Purchase Line", TargetLine.SystemId);
        VerifyPostedParent(Certificate, Database::"Purchase Line Archive", ArchiveLine.SystemId);
        Assert.AreEqual(PurchaseLine."Prod. Order No.", TargetLine."Prod. Order No.", 'Recalculation must not clear the source operation.');
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'A copied native line remains native through ancestry, not promotion.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FinalInvoiceDeductsPrepaymentAfterAssessment()
    var
        GLAccount: Record "G/L Account";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VATPostingSetup: Record "VAT Posting Setup";
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A generated deduction has no physical purchase line to certify.
        Initialize();

        // [GIVEN] Ordinary order P has a posted 50 percent prepayment.
        CompleteCaptureEmpty();
        LibraryPurchase.CreatePrepaymentVATSetup(GLAccount, "Tax Calculation Type"::"Normal VAT");
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order,
            LibraryPurchase.CreateVendorWithBusPostingGroups(GLAccount."Gen. Bus. Posting Group", GLAccount."VAT Bus. Posting Group"));
        PurchaseHeader.Validate("Prepayment %", 50);
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Validate("Prepayment Due Date", PurchaseHeader."Posting Date");
        PurchaseHeader."Prepayment No. Series" := LibraryERM.CreateNoSeriesPurchaseCode();
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::"G/L Account", GLAccount."No.", 1);
        PurchaseLine.Validate("Direct Unit Cost", 100);
        PurchaseLine.Modify(true);
        VATPostingSetup.Get(PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group");
        LibraryPurchase.SetCheckTotalOnPurchaseDocument(PurchaseHeader, true, false, true);
        LibraryPurchase.PostPurchasePrepaymentInvoice(PurchaseHeader);
        PurchaseHeader.Find();
        LibraryPurchase.ReopenPurchaseDocument(PurchaseHeader);
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(true);

        // [WHEN] P is received and invoiced in full.
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] I contains the actual deduction without a WIP parent.
        VerifyPrepaymentDeduction(InvoiceNo, PurchaseLine."Line No.", VATPostingSetup."Purch. Prepayments Account");
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure InvoiceRoundingPostsAfterAssessment()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorPostingGroup: Record "Vendor Posting Group";
        InvoiceNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An invoice rounding line is generated during posting, not read from a purchase order.
        Initialize();

        // [GIVEN] Invoice I requires rounding to the nearest ten.
        CompleteCaptureEmpty();
        LibrarySetupStorage.Save(Database::"General Ledger Setup");
        LibrarySetupStorage.Save(Database::"Purchases & Payables Setup");
        LibraryERM.SetInvRoundingPrecisionLCY(10);
        LibraryPurchase.SetInvoiceRounding(true);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, '');
        VendorPostingGroup.Get(PurchaseHeader."Vendor Posting Group");
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), 1);
        PurchaseLine.Validate("Direct Unit Cost", 101);
        PurchaseLine.Modify(true);

        // [WHEN] I is posted after the assessment.
        InvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, false, true);

        // [THEN] The generated rounding line posts without a WIP parent.
        VerifyGeneratedInvoiceLine(InvoiceNo, PurchaseLine."Line No.", VendorPostingGroup."Invoice Rounding Account", false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PurchaseDocumentCopyChecksSourceOnce()
    var
        SourceHeader: Record "Purchase Header";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        CopyDocument: Codeunit "Copy Document Mgt.";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Copying one document must not ask subscribers to inspect the selection twice.
        Initialize();

        // [GIVEN] Order P has a single line to copy to invoice I.
        CompleteCaptureEmpty();
        LibraryPurchase.CreatePurchaseOrder(SourceHeader);
        LibraryPurchase.CreatePurchHeader(TargetHeader, TargetHeader."Document Type"::Invoice, SourceHeader."Buy-from Vendor No.");
        CopyDocument.SetProperties(false, true, false, false, true, false, false);
        BindSubscription(Observer);

        // [WHEN] The full document copy runs.
        CopyDocument.CopyPurchDoc("Purchase Document Type From"::Order, SourceHeader."No.", TargetHeader);
        UnbindSubscription(Observer);

        // [THEN] One preflight protected the actual copy.
        Observer.VerifySinglePreflight(SourceHeader."No.");
        TargetLine.SetRange("Document Type", TargetHeader."Document Type");
        TargetLine.SetRange("Document No.", TargetHeader."No.");
        TargetLine.SetRange(Type, TargetLine.Type::Item);
        Assert.RecordCount(TargetLine, 1);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure IncludeHeaderRejectsUnprovenBeforeTargetDeletion()
    var
        SourceHeader: Record "Purchase Header";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        CopyDocument: Codeunit "Copy Document Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Include Header must reject U before its commit/delete-lines boundary.
        Initialize();

        // [GIVEN] U is captured Unproven and T already contains user work.
        CreatePurchaseCreationContext(SourceHeader, '', false, "Subc. WIP Evidence State"::Unproven);
        CreateCopyTarget(TargetHeader, TargetLine);
        CopyDocument.SetProperties(true, true, false, false, true, false, false);

        // [WHEN] The actual document copy attempts to replace T's lines.
        Commit();
        asserterror CopyDocument.CopyPurchDoc("Purchase Document Type From"::Order, SourceHeader."No.", TargetHeader);

        // [THEN] There was no confirm, target deletion, commit or certificate laundering.
        VerifyError('Original compatibility');
        VerifyProjectionRecordUnchanged(TargetHeader);
        VerifyProjectionRecordUnchanged(TargetLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NegativeMoveRejectsLegacyWIPBeforeSourceDeletion()
    var
        SourceHeader: Record "Purchase Header";
        SourceLine: Record "Purchase Line";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        CopyDocument: Codeunit "Copy Document Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Moving a negative WIP line cannot consume its source or leave a partial target.
        Initialize();

        // [GIVEN] W is captured LegacyWIP with a negative quantity and T contains user work.
        CreatePurchaseCreationContext(SourceHeader, '', false, "Subc. WIP Evidence State"::LegacyWIP);
        SourceLine.Get(SourceHeader."Document Type", SourceHeader."No.", 10000);
        SourceLine.Quantity := -1;
        SourceLine."Transfer WIP Item" := false;
        SourceLine.Modify(false);
        CreateCopyTarget(TargetHeader, TargetLine);
        CopyDocument.SetProperties(true, true, true, false, true, false, false);

        // [WHEN] The actual negative-line copy/move is requested.
        Commit();
        asserterror CopyDocument.CopyPurchDoc("Purchase Document Type From"::Order, SourceHeader."No.", TargetHeader);

        // [THEN] Clearing a flag cannot make captured history native.
        VerifyError('Incompatible legacy WIP');
        VerifyProjectionRecordUnchanged(SourceLine);
        VerifyProjectionRecordUnchanged(TargetLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure GetReceiptRejectsMissingProofBeforeAnyTargetLine()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        Receipt: Record "Purch. Rcpt. Line";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        GetReceipt: Codeunit "Purch.-Get Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Get Receipt Lines cannot classify an unknown manufacturing receipt as native.
        Initialize();

        // [GIVEN] R is an uncertified manufacturing receipt and T contains existing user work.
        CompleteCapture(TempExpected);
        Receipt."Document No." := LibraryUtility.GenerateGUID();
        Receipt."Line No." := 10000;
        Receipt."Prod. Order Line No." := 10000;
        Receipt."Qty. Rcd. Not Invoiced" := 1;
        Receipt.Insert(false);
        Receipt.SetRecFilter();
        CreateCopyTarget(TargetHeader, TargetLine);
        GetReceipt.SetPurchHeader(TargetHeader);

        // [WHEN] The actual Get Receipt Lines API is invoked.
        Commit();
        asserterror GetReceipt.CreateInvLines(Receipt);

        // [THEN] Missing proof fails before receipt/header/quantity checks or target insertion.
        VerifyError('WIP provenance is missing');
        VerifyProjectionRecordUnchanged(TargetLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectPostedBufferCopyRequiresActualSource()
    var
        PurchaseLine: Record "Purchase Line";
        SourceHeader: Record "Purchase Header";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        CopyDocument: Codeunit "Copy Document Mgt.";
        NextLineNo: Integer;
        LinesNotCopied: Integer;
        CopyPostedDeferral: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The public generic copy API cannot pass a posted buffer without actual posted parent context.
        Initialize();

        // [GIVEN] P has genuine manufacturing identity but no typed posted source relationship.
        EnableNativeReports();
        CreateWorksheetPurchase(PurchaseLine);
        SourceHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        CreateCopyTarget(TargetHeader, TargetLine);

        // [WHEN] The generic copy line API is misused as a posted receipt copy.
        Commit();
        asserterror CopyDocument.CopyPurchDocLine(TargetHeader, TargetLine, SourceHeader, PurchaseLine,
            NextLineNo, LinesNotCopied, false, "Purchase Document Type From"::"Posted Receipt", CopyPostedDeferral, PurchaseLine."Line No.");

        // [THEN] It fails before target construction rather than leaving a promotable draft.
        VerifyError('exact production or source document identity');
        VerifyProjectionRecordUnchanged(TargetLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ProvenNonWIPLiveCopyRetainsImmutableParent()
    var
        SourceHeader: Record "Purchase Header";
        SourceLine: Record "Purchase Line";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        OtherLine: Record "Purchase Line";
        Certificate: Record "Subc. WIP Record Provenance";
        OriginalCertificate: Record "Subc. WIP Record Provenance";
        CopyDocument: Codeunit "Copy Document Mgt.";
        NextLineNo: Integer;
        LinesNotCopied: Integer;
        CopyPostedDeferral: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A proven ordinary legacy operation can be copied without promotion or certificate rewrites.
        Initialize();

        // [GIVEN] L is certified LegacyNonWIP and T is an ordinary invoice.
        CreatePurchaseCreationContext(SourceHeader, '', false, "Subc. WIP Evidence State"::LegacyNonWIP);
        SourceLine.Get(SourceHeader."Document Type", SourceHeader."No.", 10000);
        LibraryPurchase.CreatePurchHeader(TargetHeader, TargetHeader."Document Type"::Invoice, '');
        CopyDocument.SetProperties(false, true, false, false, true, false, false);

        // [WHEN] The actual live line copy inserts T with recalculation.
        Assert.IsTrue(CopyDocument.CopyPurchDocLine(TargetHeader, TargetLine, SourceHeader, SourceLine,
            NextLineNo, LinesNotCopied, false, "Purchase Document Type From"::Order, CopyPostedDeferral, SourceLine."Line No."),
            'A proven non-WIP financial line must remain supported.');

        // [THEN] T inherits, rather than guesses, its source state.
        Certificate.Get(Database::"Purchase Line", TargetLine.SystemId);
        VerifyPostedParent(Certificate, Database::"Purchase Line", SourceLine.SystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::LegacyNonWIP, Certificate."Evidence State", 'A financial copy must not promote legacy history.');
        OriginalCertificate := Certificate;

        // [WHEN] An equal actual source/target notification is delivered again.
        Manager.RegisterPostedDescendant(Database::"Purchase Line", SourceLine.SystemId, Database::"Purchase Line", TargetLine.SystemId);

        // [THEN] Neither certificate fields nor its own audit identity were rewritten.
        VerifyProjectionRecordUnchanged(OriginalCertificate);

        // [WHEN] The same physical target is presented with a conflicting parent.
        Clear(CopyDocument);
        CopyDocument.SetProperties(false, true, false, false, true, false, false);
        Assert.IsTrue(CopyDocument.CopyPurchDocLine(TargetHeader, OtherLine, SourceHeader, SourceLine,
            NextLineNo, LinesNotCopied, false, "Purchase Document Type From"::Order, CopyPostedDeferral, SourceLine."Line No."),
            'A second certified copy must have an independent identity.');
        Assert.AreNotEqual(TargetLine.SystemId, OtherLine.SystemId, 'The competing parent cannot be the target itself.');
        Commit();
        asserterror Manager.RegisterPostedDescendant(Database::"Purchase Line", OtherLine.SystemId, Database::"Purchase Line", TargetLine.SystemId);

        // [THEN] A completed certificate cannot be reparented.
        VerifyInvariantError();
        VerifyProjectionRecordUnchanged(OriginalCertificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CapturedPurchaseCannotFinalizeAtActualPosting()
    var
        SourceHeader: Record "Purchase Header";
        SourceLine: Record "Purchase Line";
        Certificate: Record "Subc. WIP Record Provenance";
        PostPurchase: Codeunit "Purch.-Post";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The real direct-purchase producer cannot promote captured Unproven after clearing its flag.
        Initialize();

        // [GIVEN] U was captured, not inserted as a fresh draft after assessment.
        CreatePurchaseCreationContext(SourceHeader, '', false, "Subc. WIP Evidence State"::Unproven);
        SourceLine.Get(SourceHeader."Document Type", SourceHeader."No.", 10000);
        SourceLine."Transfer WIP Item" := false;
        SourceLine.Modify(false);
        Certificate.Get(Database::"Purchase Line", SourceLine.SystemId);
        SourceHeader.Receive := true;
        PostPurchase.SetSuppressCommit(true);

        // [WHEN] The actual posting preflight is invoked.
        Commit();
        asserterror PostPurchase.Run(SourceHeader);

        // [THEN] U remains captured Unproven and nothing has posted.
        VerifyError('Original compatibility');
        VerifyProjectionRecordUnchanged(Certificate);
        VerifyProjectionRecordUnchanged(SourceLine);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ActualReleaseSourceUseSurvivesCancelingNativeBalance()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Receipt: Record "Purch. Rcpt. Line";
        Header: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        ReleaseTransfer: Codeunit "Release Transfer Document";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual source selection remains an inverse dependency even with a net-zero native ledger.
        Initialize();

        // [GIVEN] R is a proven ordinary receipt from source operation 10.
        CreateTransferContext(ProductionLine, RoutingLine);
        CreateCapturedSourceReceipt(ProductionLine, RoutingLine, '10', Receipt, TempExpected);
        CompleteCapture(TempExpected);
        CreateDirectPostingTransfer(ProductionLine."Item No.", Header, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        Header.Status := Header.Status::Open;
        Header.Modify(false);

        // [WHEN] Actual release certifies selected source 10 and matching native entries later cancel.
        ReleaseTransfer.Release(Header);
        CreateCancelingNativeBalance(TransferLine);

        // [THEN] The source-use fact comes from the real transfer producer, not a balance.
        Certificate.Get(Database::"Transfer Line", TransferLine.SystemId);
        Assert.IsTrue(Certificate."Source Used by Native WIP", 'Producer source usage must be durable.');
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');

        // [WHEN] The actual inverse entry point is called without a dialog.
        Receipt.SetRecFilter();
        UndoReceipt.SetHideDialog(true);
        Commit();
        asserterror UndoReceipt.Run(Receipt);

        // [THEN] Zero native quantity cannot release the exact source dependency.
        VerifyError('exact source operation has been used by native WIP');
        VerifyProjectionRecordUnchanged(Receipt);
        VerifyProjectionRecordUnchanged(Certificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NativeSourceUseDoesNotBlockAnotherOperationInverse()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Receipt: Record "Purch. Rcpt. Line";
        Header: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReleaseTransfer: Codeunit "Release Transfer Document";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A dependency on source 10 cannot replace standard inverse checks on source 15.
        Initialize();

        // [GIVEN] R is a proven receipt for operation 15, with a standard already-invoiced obstacle.
        CreateTransferContext(ProductionLine, RoutingLine);
        CreateCapturedSourceReceipt(ProductionLine, RoutingLine, '15', Receipt, TempExpected);
        Receipt."Qty. Rcd. Not Invoiced" := 0;
        Receipt.Modify(false);
        CompleteCapture(TempExpected);
        CreateDirectPostingTransfer(ProductionLine."Item No.", Header, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        Header.Status := Header.Status::Open;
        Header.Modify(false);
        ReleaseTransfer.Release(Header);

        // [WHEN] The actual inverse entry point processes R, not source 10.
        Receipt.SetRecFilter();
        UndoReceipt.SetHideDialog(true);
        Commit();
        asserterror UndoReceipt.Run(Receipt);

        // [THEN] Standard validation is reached instead of an unrelated native-source dependency error.
        VerifyError('This receipt has already been invoiced');
        VerifyProjectionRecordUnchanged(Receipt);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ProvenNonWIPGetReceiptRetainsReceiptParent()
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Receipt: Record "Purch. Rcpt. Line";
        Header: Record "Purchase Header";
        InvoiceLine: Record "Purchase Line";
        Certificate: Record "Subc. WIP Record Provenance";
        GetReceipt: Codeunit "Purch.-Get Receipt";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Proven legacy non-WIP receipt invoicing remains supported without a native promotion.
        Initialize();

        // [GIVEN] R has original non-WIP proof and a real purchase order/vendor context.
        CreateTransferContext(ProductionLine, RoutingLine);
        CreateCapturedSourceReceipt(ProductionLine, RoutingLine, '10', Receipt, TempExpected);
        CompleteCapture(TempExpected);
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Invoice, Receipt."Buy-from Vendor No.");
        GetReceipt.SetPurchHeader(Header);
        Receipt.SetRecFilter();

        // [WHEN] The actual Get Receipt Lines API creates I.
        GetReceipt.CreateInvLines(Receipt);

        // [THEN] The financial line inherits the receipt's state and exact parent.
        InvoiceLine.SetRange("Document Type", Header."Document Type");
        InvoiceLine.SetRange("Document No.", Header."No.");
        InvoiceLine.SetRange(Type, InvoiceLine.Type::Item);
        InvoiceLine.FindFirst();
        Certificate.Get(Database::"Purchase Line", InvoiceLine.SystemId);
        VerifyPostedParent(Certificate, Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::LegacyNonWIP, Certificate."Evidence State", 'Invoicing must not reclassify original non-WIP history.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ArchiveHeaderClassificationUsesExactOccurrenceAndVersion()
    var
        PurchaseLine: Record "Purchase Line";
        Header: Record "Purchase Header";
        FirstArchive: Record "Purchase Header Archive";
        SecondArchive: Record "Purchase Header Archive";
        ArchiveManagement: Codeunit ArchiveManagement;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Header archive classification cannot leak from another version or live line.
        Initialize();

        // [GIVEN] V1 contains no classified subcontracting line.
        EnableNativeReports();
        CreateWorksheetPurchase(PurchaseLine);
        Header.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseLine."Subc. Purchase Line Type" := PurchaseLine."Subc. Purchase Line Type"::None;
        PurchaseLine.Modify(false);
        ArchiveManagement.StorePurchDocument(Header, false);
        FirstArchive.Get(Header."Document Type", Header."No.", Header."Doc. No. Occurrence", 1);

        // [WHEN] V2 archives a classified line with the same document number.
        PurchaseLine."Subc. Purchase Line Type" := PurchaseLine."Subc. Purchase Line Type"::LastOperation;
        PurchaseLine.Modify(false);
        ArchiveManagement.StorePurchDocument(Header, false);
        SecondArchive.Get(Header."Document Type", Header."No.", Header."Doc. No. Occurrence", 2);

        // [THEN] Only V2 has a subcontracting-order classification.
        FirstArchive.CalcFields("Subc. Order");
        SecondArchive.CalcFields("Subc. Order");
        Assert.IsFalse(FirstArchive."Subc. Order", 'Another version must not classify V1.');
        Assert.IsTrue(SecondArchive."Subc. Order", 'V2 must use its own exact archived lines.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ArchivedLegacyWIPRejectsIncludeHeaderBeforeMutation()
    var
        SourceHeader: Record "Purchase Header";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocument: Codeunit "Copy Document Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An exact restricted archive version cannot be restored as a fresh native document.
        Initialize();

        // [GIVEN] A preserves a captured LegacyWIP source and T already contains user work.
        CreatePurchaseCreationContext(SourceHeader, '', false, "Subc. WIP Evidence State"::LegacyWIP);
        ArchiveManagement.StorePurchDocument(SourceHeader, false);
        CreateCopyTarget(TargetHeader, TargetLine);
        CopyDocument.SetProperties(true, true, false, false, true, false, false);
        CopyDocument.SetArchDocVal(SourceHeader."Doc. No. Occurrence", 1);

        // [WHEN] Standard archive document copy requests Include Header and recalculation.
        Commit();
        asserterror CopyDocument.CopyPurchDoc("Purchase Document Type From"::"Arch. Order", SourceHeader."No.", TargetHeader);

        // [THEN] Source history fails before commit, target deletion or target draft creation.
        VerifyError('Incompatible legacy WIP');
        VerifyProjectionRecordUnchanged(TargetHeader);
        VerifyProjectionRecordUnchanged(TargetLine);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RefreshRejectsProtectedLinesBeforeHeaderOrLineMutation()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Refresh rejects line rebuilding before UpdateRoutingNo or deletion.
        Initialize();

        // [GIVEN] P has an executed operation and its original physical topology.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);

        // [WHEN] The real refresh report is asked to rebuild lines.
        Commit();
        asserterror RefreshLifecycleOrder(ProductionOrder, true, true, true);

        // [THEN] All original rows remain unchanged.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RoutingOnlyRefreshRecreatesExactVersionAndRetainsTombstone()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Recreated: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Routing-only refresh preserves the exact protected identity with a new row.
        Initialize();

        // [GIVEN] P has a protected operation and a compatible exact source routing version.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);

        // [WHEN] Actual refresh deletes and recreates the routing.
        RefreshLifecycleOrder(ProductionOrder, false, true, false);

        // [THEN] Its physical identity changes, but root and restriction do not.
        Recreated.Get(RoutingLine.Status, RoutingLine."Prod. Order No.", RoutingLine."Routing Reference No.",
            RoutingLine."Routing No.", RoutingLine."Operation No.");
        Assert.AreNotEqual(RoutingLine.SystemId, Recreated.SystemId, 'Actual refresh must recreate the routing row.');
        VerifyLifecycleRestriction(ProductionOrder, ProductionLine, Recreated);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure IncompatibleRoutingRefreshRejectsBeforeDeletion()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An incompatible exact source version fails before destructive refresh.
        Initialize();

        // [GIVEN] P's selected version no longer contains its protected operation.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        SourceRouting.Get(ProductionLine."Routing No.", ProductionLine."Routing Version Code", RoutingLine."Operation No.");
        SourceRouting.Delete(false);

        // [WHEN] Actual routing-only refresh is attempted.
        Commit();
        asserterror RefreshLifecycleOrder(ProductionOrder, false, true, false);

        // [THEN] No physical production data is deleted or updated.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateRejectsIncompatibleVersionBeforeMutation()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Routing Line";
        CalculateProductionOrder: Codeunit "Calculate Prod. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct Calculate cannot bypass the refresh report's source-version check.
        Initialize();

        // [GIVEN] P's exact source version has incompatible successor topology.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        SourceRouting.Get(ProductionLine."Routing No.", ProductionLine."Routing Version Code", RoutingLine."Operation No.");
        SourceRouting."Next Operation No." := '99';
        SourceRouting.Modify(false);

        // [WHEN] Direct calculation requests relation deletion and routing calculation.
        Commit();
        asserterror CalculateProductionOrder.Calculate(ProductionLine, 1, true, false, true, false);

        // [THEN] Rejection precedes relation or production-row mutation.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCreateLinesRejectsBeforeDeletion()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        CreateProductionLines: Codeunit "Create Prod. Order Lines";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct Copy cannot delete protected production lines.
        Initialize();

        // [GIVEN] P has an executed operation.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);

        // [WHEN] The actual direct Create Lines API is used.
        Commit();
        asserterror CreateProductionLines.Copy(ProductionOrder, 1, '', false);

        // [THEN] The same header, line and routing survive.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExactRecreationRetainsRestrictionAndRejectsChangedIdentity()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Recreated: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] New physical routing rows cannot erase exact tombstones.
        Initialize();

        // [GIVEN] P's protected routing is deleted without cascading its facts.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        RoutingLine.Delete(false);
        Recreated := RoutingLine;
        Clear(Recreated.SystemId);

        // [WHEN] The same key and topology is recreated.
        Recreated.Insert(false);

        // [THEN] Execution remains restricted and identity modification is rejected.
        Commit();
        VerifyLifecycleRestriction(ProductionOrder, ProductionLine, Recreated);
        RoutingLine := Recreated;
        Recreated."Next Operation No." := '99';
        Commit();
        asserterror Recreated.Modify(false);
        VerifyInvariantError();
        VerifyProjectionRecordUnchanged(RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingProtectedTopologyRejectsAffectedButNotIndependentLine()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        IndependentLine: Record "Prod. Order Line";
        JournalLine: Record "Item Journal Line";
        ItemJournalPostLine: Codeunit "Item Jnl.-Post Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A missing executed operation fails affected output without an order-wide veto.
        Initialize();

        // [GIVEN] P's protected operation is missing; a different family line is independent.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine, false);
        RoutingLine.Delete(false);
        IndependentLine := ProductionLine;
        IndependentLine."Line No." += 10000;
        IndependentLine."Routing Reference No." := 0;
        IndependentLine.Insert(false);
        JournalLine."Order Type" := JournalLine."Order Type"::Production;
        JournalLine."Entry Type" := JournalLine."Entry Type"::Output;
        JournalLine."Order No." := ProductionLine."Prod. Order No.";
        JournalLine."Order Line No." := ProductionLine."Line No.";
        JournalLine."Routing Reference No." := ProductionLine."Routing Reference No.";
        JournalLine."Routing No." := ProductionLine."Routing No.";
        JournalLine."Operation No." := '99';
        JournalLine."Output Quantity" := 1;

        // [WHEN] Actual direct journal processing addresses the affected line.
        Commit();
        asserterror ItemJournalPostLine.RunWithCheck(JournalLine);

        // [THEN] Missing topology fails closed but independent work remains eligible.
        VerifyInvariantError();
        Manager.AssertOperationCanUseWIP(ProductionOrder."Subc. WIP Provenance Root", IndependentLine."Line No.",
            0, IndependentLine."Routing No.", '99', '');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure GeneralStatusTransferWithNumberChangeRetainsRoot()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        NoSeries: Record "No. Series";
        NoSeriesLine: Record "No. Series Line";
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
        OriginalRoot: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The real status/number transfer retains protected lineage before insertion.
        Initialize();

        // [GIVEN] P is firm planned and has protected but manually flushed work.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        LibraryUtility.CreateNoSeries(NoSeries, true, false, false);
        LibraryUtility.CreateNoSeriesLine(NoSeriesLine, NoSeries.Code, 'REL000001', 'REL999999');
        ManufacturingSetup.Get();
        ManufacturingSetup.Validate("Released Order Nos.", NoSeries.Code);
        ManufacturingSetup.Modify(true);
        OriginalRoot := ProductionOrder."Subc. WIP Provenance Root";
        BindSubscription(Observer);

        // [WHEN] The actual supported general transfer allocates its destination number.
        StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        Observer.GetObservedProductionOrder(Destination);
        UnbindSubscription(Observer);

        // [THEN] Its header and transferred operation retain their root and restriction.
        Assert.AreEqual(OriginalRoot, Destination."Subc. WIP Provenance Root", 'Status movement must retain lineage.');
        Assert.AreNotEqual(ProductionLine."Prod. Order No.", Destination."No.", 'Different status series must allocate a number.');
        ProductionLine.Get(Destination.Status, Destination."No.", ProductionLine."Line No.");
        RoutingLine.Get(Destination.Status, Destination."No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        Commit();
        VerifyLifecycleRestriction(Destination, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectReopenChecksTopologyBeforeDestinationInsertion()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct reopen checks protected missing topology before inserting Released.
        Initialize();

        // [GIVEN] A finished incarnation retains a protected tombstone but no routing.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Finished, WorkDate(), false);
        StatusManagement.TransProdOrder(ProductionOrder);
        ProductionLine.Get(ProductionOrder.Status, ProductionOrder."No.", ProductionLine."Line No.");
        RoutingLine.Get(ProductionOrder.Status, ProductionOrder."No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        RoutingLine.Delete(false);

        // [WHEN] Direct reopen is called without a page or general status wrapper.
        Commit();
        asserterror StatusManagement.ProcessProdOrderForReopen(ProductionOrder);

        // [THEN] The early topology error precedes standard reopen validation and insertion.
        VerifyInvariantError();
        Assert.IsFalse(Destination.Get(Destination.Status::Released, ProductionOrder."No."), 'No destination may be inserted.');
        VerifyProjectionRecordUnchanged(ProductionOrder);
        VerifyProjectionRecordUnchanged(ProductionLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure HeaderRootCannotBeClearedOrRenamed()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Changed: Record "Production Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct header modify and rename cannot detach an assigned root.
        Initialize();

        // [GIVEN] P has a durable incarnation root.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        Changed := ProductionOrder;
        Clear(Changed."Subc. WIP Provenance Root");

        // [WHEN] Direct APIs attempt clearing or renaming.
        Commit();
        asserterror Changed.Modify(false);

        // [THEN] Both identity changes fail without touching production rows.
        VerifyInvariantError();
        Changed := ProductionOrder;
        Commit();
        asserterror Changed.Rename(ProductionOrder.Status, LibraryUtility.GenerateGUID());
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReusedDeletedNumberReceivesFreshRoot()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Replacement: Record "Production Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Reusing a deleted production number does not adopt old tombstones.
        Initialize();

        // [GIVEN] P has been deleted, leaving its durable operation state.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        ProductionOrder.Delete(false);

        // [WHEN] A genuinely new header is inserted with the same status and number.
        Replacement.Status := ProductionOrder.Status;
        Replacement."No." := ProductionOrder."No.";
        Replacement."Subc. WIP Provenance Root" := ProductionOrder."Subc. WIP Provenance Root";
        Replacement.Insert(false);

        // [THEN] The actual new incarnation has its own root and unrestricted work.
        Assert.AreNotEqual(ProductionOrder."Subc. WIP Provenance Root", Replacement."Subc. WIP Provenance Root", 'Deleted roots must not be adopted.');
        Manager.AssertOperationCanUseWIP(Replacement."Subc. WIP Provenance Root", ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", RoutingLine."Operation No.", '');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompatibleDirectReopenPreservesRootWithoutBlanketRejection()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A status-only direct reopen preserves legacy restrictions without flushing WIP.
        Initialize();

        // [GIVEN] P is completed and its exact protected topology remains intact.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        ProductionLine."Finished Quantity" := 1;
        ProductionLine."Finished Qty. (Base)" := 1;
        ProductionLine."Remaining Quantity" := 0;
        ProductionLine."Remaining Qty. (Base)" := 0;
        ProductionLine.Modify(false);
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Finished, WorkDate(), false);
        StatusManagement.TransProdOrder(ProductionOrder);

        // [WHEN] The real direct reopen path creates Released without output work.
        StatusManagement.ProcessProdOrderForReopen(ProductionOrder);

        // [THEN] The new physical header keeps the old lineage and exact restriction.
        Destination.Get(Destination.Status::Released, ProductionOrder."No.");
        ProductionLine.Get(Destination.Status, Destination."No.", ProductionLine."Line No.");
        RoutingLine.Get(Destination.Status, Destination."No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        Assert.AreEqual(ProductionOrder."Subc. WIP Provenance Root", Destination."Subc. WIP Provenance Root", 'Direct reopen must not reset root.');
        VerifyLifecycleRestriction(Destination, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PlannedFlushRejectsExactRestrictedWorkBeforeStatusInsert()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] General status preflight checks actual nonzero forward output.
        Initialize();

        // [GIVEN] P's protected operation is scheduled for actual forward flushing.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        RoutingLine."Flushing Method" := RoutingLine."Flushing Method"::Forward;
        RoutingLine.Modify(false);

        // [WHEN] The actual general status API would flush that exact operation.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);

        // [THEN] The restriction is found before any destination insertion or output.
        VerifyError('Incompatible legacy WIP');
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    [HandlerFunctions('CopyProductionRequest')]
    procedure ActualProductionCopyKeepsFreshDestinationRoot()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        CopiedLine: Record "Prod. Order Line";
        CopyProduction: Report "Copy Production Order Document";
        DestinationRoot: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Copy Production Order creates fresh work rather than a copy of old execution.
        Initialize();

        // [GIVEN] Source P is restricted; destination D is a genuinely new production header.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        LibraryManufacturing.CreateProductionOrder(Destination, Destination.Status::"Firm Planned",
            Destination."Source Type"::Item, ProductionOrder."Source No.", 1);
        DestinationRoot := Destination."Subc. WIP Provenance Root";
        LibraryVariableStorage.Enqueue(ProductionOrder."No.");
        CopyProduction.SetProdOrder(Destination);

        // [WHEN] The real report copies header and lines into D.
        Commit();
        CopyProduction.RunModal();

        // [THEN] D retains its independent root and can start independent work.
        Destination.GetBySystemId(Destination.SystemId);
        Assert.AreEqual(DestinationRoot, Destination."Subc. WIP Provenance Root", 'Production copy must retain destination root.');
        Assert.AreNotEqual(ProductionOrder."Subc. WIP Provenance Root", DestinationRoot, 'Copy must not adopt source lineage.');
        CopiedLine.Get(Destination.Status, Destination."No.", 10000);
        Manager.AssertOperationCanUseWIP(DestinationRoot, CopiedLine."Line No.",
            CopiedLine."Routing Reference No.", CopiedLine."Routing No.", RoutingLine."Operation No.", '');
        LibraryVariableStorage.AssertEmpty();
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ExactVersionRefreshIgnoresIncompatibleBaseRouting()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Routing Line";
        SelectedRouting: Record "Routing Line";
        RoutingVersion: Record "Routing Version";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Refresh uses the original selected version, not a different master version.
        Initialize();

        // [GIVEN] P selects compatible version F; the base version is incompatible.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        SourceRouting.Get(ProductionLine."Routing No.", '', RoutingLine."Operation No.");
        LibraryManufacturing.CreateRoutingVersion(RoutingVersion, ProductionLine."Routing No.", 'FROZEN');
        SelectedRouting := SourceRouting;
        SelectedRouting."Version Code" := RoutingVersion."Version Code";
        SelectedRouting.Insert(false);
        RoutingVersion.Validate(Status, RoutingVersion.Status::Certified);
        RoutingVersion.Modify(true);
        ProductionLine."Routing Version Code" := RoutingVersion."Version Code";
        ProductionLine.Modify(false);
        SourceRouting.Delete(false);

        // [WHEN] Actual routing-only refresh reconstructs F's exact operation.
        RefreshLifecycleOrder(ProductionOrder, false, true, false);

        // [THEN] F is retained and old execution remains restricted.
        ProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        Assert.AreEqual(RoutingVersion."Version Code", ProductionLine."Routing Version Code", 'The selected version must not be substituted.');
        RoutingLine.Get(RoutingLine.Status, RoutingLine."Prod. Order No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        VerifyLifecycleRestriction(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateRecreatesCompatibleProtectedRouting()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        CalculateProduction: Codeunit "Calculate Prod. Order";
        PreviousSystemId: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct Calculate remains available for exact protected routing recreation.
        Initialize();

        // [GIVEN] P's compatible routing row was deleted, leaving its tombstone.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        PreviousSystemId := RoutingLine.SystemId;
        RoutingLine.Delete(false);

        // [WHEN] Actual direct calculation rebuilds its exact routing.
        Assert.IsTrue(CalculateProduction.Calculate(ProductionLine, 1, true, false, false, false), 'Compatible calculation should complete.');

        // [THEN] A new routing row exists without erasing old restrictions.
        RoutingLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        Assert.AreNotEqual(PreviousSystemId, RoutingLine.SystemId, 'Calculation must insert the missing row.');
        VerifyLifecycleRestriction(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectLineRenameCannotMoveProtectedFamilyIdentity()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        ChangedLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A direct rename cannot turn a protected family line into independent work.
        Initialize();

        // [GIVEN] P has an exact line-scoped executed operation.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);

        // [WHEN] Direct Rename attempts a different line identity.
        ChangedLine := ProductionLine;
        Commit();
        asserterror ChangedLine.Rename(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No." + 10000);

        // [THEN] The source identity and all physical production data remain intact.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure IndependentNewRootCanCreateLinesDirectly()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        DestinationLine: Record "Prod. Order Line";
        CreateProductionLines: Codeunit "Create Prod. Order Lines";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Restricting one production root does not poison its master routing.
        Initialize();

        // [GIVEN] Source P is protected and D is new work using the same item and master routing.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        LibraryManufacturing.CreateProductionOrder(Destination, Destination.Status::"Firm Planned",
            Destination."Source Type"::Item, ProductionOrder."Source No.", 1);

        // [WHEN] The real direct Create Lines API builds D.
        Assert.IsTrue(CreateProductionLines.Copy(Destination, 1, '', false), 'New independent production must remain supported.');

        // [THEN] D has a real line and a distinct initialized root.
        DestinationLine.Get(Destination.Status, Destination."No.", 10000);
        Assert.AreEqual(ProductionLine."Item No.", DestinationLine."Item No.", 'The independent control must use the same item.');
        Assert.AreNotEqual(ProductionOrder."Subc. WIP Provenance Root", Destination."Subc. WIP Provenance Root", 'New work must be independent.');
        VerifyLifecycleRestriction(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnrelatedFamilyForwardOutputSurvivesGeneralStatusChange()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        IndependentLine: Record "Prod. Order Line";
        IndependentRouting: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        ItemLedger: Record "Item Ledger Entry";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual forward output on a separate family line is not an order-wide WIP veto.
        Initialize();

        // [GIVEN] P has protected manual work and a separate forward-flushed family member.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        IndependentLine := ProductionLine;
        IndependentLine."Line No." := 20000;
        IndependentLine."Routing Reference No." := 0;
        IndependentLine.Insert(false);
        IndependentRouting := RoutingLine;
        IndependentRouting."Routing Reference No." := 0;
        IndependentRouting."Flushing Method" := IndependentRouting."Flushing Method"::Forward;
        IndependentRouting.Insert(false);
        BindSubscription(Observer);

        // [WHEN] The actual general status API flushes that independent family member.
        StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        Observer.GetObservedProductionOrder(Destination);
        UnbindSubscription(Observer);

        // [THEN] Real output is posted for the independent line, without native WIP balances.
        ItemLedger.SetRange("Order Type", ItemLedger."Order Type"::Production);
        ItemLedger.SetRange("Order No.", Destination."No.");
        ItemLedger.SetRange("Order Line No.", IndependentLine."Line No.");
        ItemLedger.SetRange("Entry Type", ItemLedger."Entry Type"::Output);
        Assert.IsFalse(ItemLedger.IsEmpty(), 'The compatible control must actually post independent output.');
        ProductionLine.Get(Destination.Status, Destination."No.", ProductionLine."Line No.");
        RoutingLine.Get(Destination.Status, Destination."No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        VerifyLifecycleRestriction(Destination, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NativeSourceUseTopologySurvivesActualStatusTransfer()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Prod. Order Routing Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        State: Record "Subc. WIP Operation State";
        ReleaseTransfer: Codeunit "Release Transfer Document";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real source use freezes topology without inventing execution and survives status movement.
        Initialize();

        // [GIVEN] T genuinely selects source 10 at the actual native release boundary.
        CreateTransferContext(ProductionLine, RoutingLine);
        CompleteCapture(TempEmptyRecords);
        CreateDirectPostingTransfer(ProductionLine."Item No.", TransferHeader, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        TransferHeader.Status := TransferHeader.Status::Open;
        TransferHeader.Modify(false);
        ReleaseTransfer.Release(TransferHeader);
        ProductionOrder.Get(ProductionLine.Status, ProductionLine."Prod. Order No.");

        // [WHEN] The actual status-transfer API moves the same production lineage.
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Finished, WorkDate(), false);
        StatusManagement.TransProdOrder(ProductionOrder);

        // [THEN] The selected-source fact and topology survive with no fabricated output.
        State.Get(ProductionOrder."Subc. WIP Provenance Root", State.Scope::Exact, ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        Assert.IsFalse(State."Has Execution", 'Source selection alone must not manufacture execution.');
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
        SourceRouting.Get(ProductionOrder.Status, ProductionOrder."No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        Commit();
        asserterror SourceRouting.Rename(SourceRouting.Status, SourceRouting."Prod. Order No.", SourceRouting."Routing Reference No.", SourceRouting."Routing No.", '99');
        VerifyInvariantError();
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure GeneralStatusRejectsActualNativeSourceInverseBeforeMutation()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Prod. Order Routing Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReleaseTransfer: Codeunit "Release Transfer Document";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] General status preflight rejects an actual inverse of a native-used source.
        Initialize();

        // [GIVEN] T genuinely selected source 10; P would backward-flush negative output on 10.
        CreateRoutedTransferContext(ProductionLine, RoutingLine);
        ProductionLine.Quantity := 1;
        ProductionLine."Quantity (Base)" := 1;
        ProductionLine."Qty. per Unit of Measure" := 1;
        ProductionLine."Finished Quantity" := 2;
        ProductionLine."Finished Qty. (Base)" := 2;
        ProductionLine."Remaining Quantity" := -1;
        ProductionLine."Remaining Qty. (Base)" := -1;
        ProductionLine.Modify(false);
        CompleteCapture(TempEmptyRecords);
        CreateDirectPostingTransfer(ProductionLine."Item No.", TransferHeader, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        TransferHeader.Status := TransferHeader.Status::Open;
        TransferHeader.Modify(false);
        ReleaseTransfer.Release(TransferHeader);
        // Isolate the retained dependency from the independent open-transfer check.
        TransferLine.Delete(false);
        TransferHeader.Delete(false);
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
        ProductionOrder.Get(ProductionLine.Status, ProductionLine."Prod. Order No.");
        SourceRouting.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        SourceRouting."Flushing Method" := SourceRouting."Flushing Method"::Backward;
        SourceRouting.Modify(false);

        // [WHEN] The real general status entry would reverse its exact used source operation.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Finished, WorkDate(), false);

        // [THEN] Rejection precedes status insertion, deletion and output posting.
        VerifyError('has been used as a native WIP source');
        VerifyProjectionRecordUnchanged(ProductionOrder);
        VerifyProjectionRecordUnchanged(ProductionLine);
        VerifyProjectionRecordUnchanged(SourceRouting);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateCannotDeleteRoutingWithoutRebuildingIt()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        CalculateProduction: Codeunit "Calculate Prod. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct Calculate cannot delete protected routing while calculating components only.
        Initialize();

        // [GIVEN] P has a protected operation whose relations would be removed.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);

        // [WHEN] Actual Calculate requests relation deletion without routing reconstruction.
        Commit();
        asserterror CalculateProduction.Calculate(ProductionLine, 1, false, true, true, false);

        // [THEN] Rejection precedes routing or component deletion.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReentrantActualStatusTransfersRetainBothRoots()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        NestedOrder: Record "Production Order";
        NestedLine: Record "Prod. Order Line";
        NestedRouting: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
        OuterRoot: Guid;
        NestedRoot: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A subscriber transfers B while A's typed destination is pending.
        Initialize();

        // [GIVEN] A and B have different roots; B is moved after A has registered its destination.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        CreateIndependentLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine, NestedOrder, NestedLine, NestedRouting);
        OuterRoot := ProductionOrder."Subc. WIP Provenance Root";
        NestedRoot := NestedOrder."Subc. WIP Provenance Root";
        Observer.ReenterStatusTransfer(ProductionOrder.SystemId, NestedOrder);
        BindSubscription(Observer);

        // [WHEN] Both orders pass through the actual public status-transfer entry point.
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Finished, WorkDate(), false);
        StatusManagement.TransProdOrder(ProductionOrder);
        Observer.GetNestedProductionOrder(NestedOrder);
        UnbindSubscription(Observer);

        // [THEN] Neither the outer nor nested insertion can acquire a fresh or different root.
        VerifyTransferredRoot(OuterRoot, ProductionOrder);
        VerifyTransferredRoot(NestedRoot, NestedOrder);
        ProductionLine.Get(ProductionOrder.Status, ProductionOrder."No.", ProductionLine."Line No.");
        RoutingLine.Get(ProductionOrder.Status, ProductionOrder."No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        VerifyLifecycleRestriction(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FailedTypedStatusInsertCannotReuseItsPermission()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        ExpectedDestination: Record "Production Order";
        IndependentOrder: Record "Production Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Failure consumes only the exact attempted destination, including across rollback.
        Initialize();

        // [GIVEN] A real source authorizes one typed destination whose root is then corrupted.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        Destination := ProductionOrder;
        Destination.Status := Destination.Status::Finished;
        Manager.TransferRoot(ProductionOrder, Destination);
        ExpectedDestination := Destination;
        Destination."Subc. WIP Provenance Root" := CreateGuid();

        // [WHEN] The actual insert attempts to adopt an unauthorized root.
        Commit();
        asserterror Destination.Insert(false, true);

        // [THEN] Neither correcting the failed buffer nor retrying can reuse its consumed permission.
        VerifyInvariantError();
        Destination := ExpectedDestination;
        Commit();
        asserterror Destination.Insert(false, true);
        VerifyInvariantError();
        IndependentOrder := ProductionOrder;
        IndependentOrder."No." := LibraryUtility.GenerateGUID();
        IndependentOrder.SystemId := CreateGuid();
        IndependentOrder.Insert(false);
        Assert.AreNotEqual(ProductionOrder."Subc. WIP Provenance Root", IndependentOrder."Subc. WIP Provenance Root", 'Unrelated insertion must get a fresh root.');
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure LostStatusDestinationIdentityCannotBecomeFreshWork()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        ExpectedDestination: Record "Production Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A lost insertion identity fails closed without consuming another destination.
        Initialize();

        // [GIVEN] A typed destination is pending but a subscriber replaces its insertion identity.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        Destination := ProductionOrder;
        Destination.Status := Destination.Status::Finished;
        Manager.TransferRoot(ProductionOrder, Destination);
        ExpectedDestination := Destination;
        Destination.SystemId := CreateGuid();

        // [WHEN] The mismatched actual insert attempts to use the pending source relationship.
        Commit();
        asserterror Destination.Insert(false, true);

        // [THEN] It is not silently made fresh, and the exact untouched context remains usable.
        VerifyInvariantError();
        ExpectedDestination.Insert(false, true);
        VerifyTransferredRoot(ProductionOrder."Subc. WIP Provenance Root", ExpectedDestination);
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingTypedStatusContextRejectsActualTransferBeforeInsertion()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        IndependentOrder: Record "Production Order";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A missing typed context cannot make the actual status producer create fresh lineage.
        Initialize();

        // [GIVEN] A subscriber discards A's registered context before its destination insertion.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        Observer.DiscardStatusTransfer(ProductionOrder.SystemId);
        BindSubscription(Observer);
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Finished, WorkDate(), false);

        // [WHEN] The real public status transfer reaches its final read-only insertion boundary.
        Commit();
        asserterror StatusManagement.TransProdOrder(ProductionOrder);
        UnbindSubscription(Observer);

        // [THEN] A is unchanged while a genuinely unrelated copy still receives fresh lineage.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
        IndependentOrder := ProductionOrder;
        IndependentOrder."No." := LibraryUtility.GenerateGUID();
        IndependentOrder.SystemId := CreateGuid();
        IndependentOrder.Insert(false);
        Assert.AreNotEqual(ProductionOrder."Subc. WIP Provenance Root", IndependentOrder."Subc. WIP Provenance Root", 'A genuine new copy must remain independent.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NativeSourceSelectionDoesNotFabricateEitherExecutionFact()
    var
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual native selection freezes source and target without inventing execution.
        Initialize();

        // [GIVEN] P has no captured execution and T is genuinely released against its predecessor.
        CreateTransferContext(ProductionLine, RoutingLine);
        CompleteCaptureEmpty();

        // [WHEN] The actual transfer release finalizes the selected native source.
        ReleaseNativeSourceSelection(ProductionLine, RoutingLine, TransferHeader, TransferLine);

        // [THEN] Both exact rows retain topology and source use, but neither claims execution or WIP.
        VerifyDependencyState(ProductionLine, '10', false, false);
        VerifyDependencyState(ProductionLine, '20', false, false);
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MachineCenterSourceSurvivesActualStatusTransferUnchanged()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Prod. Order Routing Line";
        MachineCenter: Record "Machine Center";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        State: Record "Subc. WIP Operation State";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A real machine-center source keeps its owning work center in durable topology.
        Initialize();

        // [GIVEN] Source 10 is a real machine center whose owning work center has a different number.
        CreateTransferContext(ProductionLine, RoutingLine);
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        LibraryManufacturing.CreateMachineCenter(MachineCenter, RoutingLine."Work Center No.", 1);
        SourceRouting.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        SourceRouting.Type := SourceRouting.Type::"Machine Center";
        SourceRouting."No." := MachineCenter."No.";
        SourceRouting."Work Center No." := MachineCenter."Work Center No.";
        SourceRouting.Modify(false);
        CompleteCaptureEmpty();
        ReleaseNativeSourceSelection(ProductionLine, RoutingLine, TransferHeader, TransferLine);
        ProductionOrder.Get(ProductionLine.Status, ProductionLine."Prod. Order No.");

        // [WHEN] The actual public status API validates and moves unchanged source topology.
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Finished, WorkDate(), false);
        StatusManagement.TransProdOrder(ProductionOrder);

        // [THEN] It preserves the real work-center identity rather than confusing it with the machine.
        State.Get(ProductionOrder."Subc. WIP Provenance Root", State.Scope::Exact, ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        Assert.AreNotEqual(MachineCenter."No.", MachineCenter."Work Center No.", 'The fixture must distinguish the two resources.');
        Assert.AreEqual(MachineCenter."Work Center No.", State."Work Center No.", 'The dependency must freeze the owning work center.');
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateProtectsOtherUnprovenLineAtSharedZeroReference()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        AffectedLine: Record "Prod. Order Line";
        AffectedRouting: Record "Prod. Order Routing Line";
        CalculateProduction: Codeunit "Calculate Prod. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Calculating A cannot delete routing owned by Line-Unproven B at reference zero.
        Initialize();

        // [GIVEN] A and B have different routes at reference zero with no routing-retaining sibling.
        CreateUncertainRoutingFootprint(ProductionOrder, ProductionLine, RoutingLine, AffectedLine, AffectedRouting, 0);

        // [WHEN] Actual Calculate would delete all routing numbers at A's reference.
        Commit();
        asserterror CalculateProduction.Calculate(ProductionLine, 1, false, false, true, false);

        // [THEN] Rejection precedes deletion or modification of either line's topology.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
        VerifyProjectionRecordUnchanged(AffectedLine);
        VerifyProjectionRecordUnchanged(AffectedRouting);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateProtectsUnresolvedLineTombstoneBeforeDeletion()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        AffectedLine: Record "Prod. Order Line";
        AffectedRouting: Record "Prod. Order Routing Line";
        CalculateProduction: Codeunit "Calculate Prod. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Deleting an uncertain line cannot make its retained routing deletion-safe.
        Initialize();

        // [GIVEN] B's line was directly deleted while its uncertainty and routing remain.
        CreateUncertainRoutingFootprint(ProductionOrder, ProductionLine, RoutingLine, AffectedLine, AffectedRouting, 0);
        AffectedLine.Delete(false);

        // [WHEN] Actual Calculate A would delete the routing reference with an unresolved owner.
        Commit();
        asserterror CalculateProduction.Calculate(ProductionLine, 1, false, false, true, false);

        // [THEN] The missing-parent tombstone cannot be interpreted as independent fresh work.
        VerifyInvariantError();
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
        VerifyProjectionRecordUnchanged(AffectedRouting);
        VerifyUncertainLine(ProductionOrder, AffectedLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateAllowsUnprovenLineAtIndependentReference()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        AffectedLine: Record "Prod. Order Line";
        AffectedRouting: Record "Prod. Order Routing Line";
        CalculateProduction: Codeunit "Calculate Prod. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Line-Unproven B outside the actual deletion reference does not veto A.
        Initialize();

        // [GIVEN] A uses reference zero while uncertain B uses another reference.
        CreateUncertainRoutingFootprint(ProductionOrder, ProductionLine, RoutingLine, AffectedLine, AffectedRouting, 30000);

        // [WHEN] Actual Calculate deletes only A's routing family.
        Assert.IsTrue(CalculateProduction.Calculate(ProductionLine, 1, false, false, true, false), 'Independent calculation must complete.');

        // [THEN] B's physical topology and uncertainty remain untouched.
        VerifyProjectionRecordUnchanged(AffectedLine);
        VerifyProjectionRecordUnchanged(AffectedRouting);
        VerifyUncertainLine(ProductionOrder, AffectedLine);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectCalculateHonorsSameRoutingRetainingSibling()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        AffectedLine: Record "Prod. Order Line";
        AffectedRouting: Record "Prod. Order Routing Line";
        RetainingLine: Record "Prod. Order Line";
        CalculateProduction: Codeunit "Calculate Prod. Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A same-routing sibling means DeleteRelations will not delete the shared reference.
        Initialize();

        // [GIVEN] Uncertain B shares reference zero, but C retains A's exact routing family.
        CreateUncertainRoutingFootprint(ProductionOrder, ProductionLine, RoutingLine, AffectedLine, AffectedRouting, 0);
        RetainingLine := ProductionLine;
        RetainingLine."Line No." := 30000;
        RetainingLine.Insert(false);

        // [WHEN] Actual Calculate requests relation deletion for A.
        Assert.IsTrue(CalculateProduction.Calculate(ProductionLine, 1, false, false, true, false), 'A retaining sibling must permit calculation.');

        // [THEN] B is not treated as deleted work and its restriction remains intact.
        VerifyProjectionRecordUnchanged(AffectedLine);
        VerifyProjectionRecordUnchanged(AffectedRouting);
        VerifyUncertainLine(ProductionOrder, AffectedLine);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PreparedOutputRedirectRejectsBeforeDimensionsOrReservations()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A mutable callback cannot retarget allowed output to protected operation 10.
        Initialize();

        // [GIVEN] Only allowed operation 20 would flush, but a real callback redirects its journal to 10.
        CreatePreparedOutputOrder(ProductionOrder, ProductionLine, RoutingLine);
        Observer.RedirectPreparedOutput(ProductionLine."Item No.", '20', '10');
        BindSubscription(Observer);

        // [WHEN] The actual status/flush path prepares the redirected journal.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        UnbindSubscription(Observer);

        // [THEN] Actual identity divergence is rejected before the first dimension/reservation step.
        VerifyInvariantError();
        VerifyPreparedBoundary(Observer, 1, 0);
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnchangedPreparedOutputPostsNormally()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The actual compatible prepared target still posts without callback replay.
        Initialize();

        // [GIVEN] Protected operation 10 is manual and only compatible operation 20 flushes.
        CreatePreparedOutputOrder(ProductionOrder, ProductionLine, RoutingLine);
        Observer.RedirectPreparedOutput(ProductionLine."Item No.", '20', '20');
        BindSubscription(Observer);

        // [WHEN] The actual prepared journal retains its allowed identity.
        StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        Observer.GetObservedProductionOrder(Destination);
        UnbindSubscription(Observer);

        // [THEN] One actual callback posts real output with no native WIP balance.
        VerifyPreparedBoundary(Observer, 1, 1);
        VerifyActualOutputQuantity(Destination, ProductionLine."Line No.", 1);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PreparedActualInverseOfNativeSourceRejectsBeforeDimensions()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        SourceRouting: Record "Prod. Order Routing Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An actual callback's correction of the exact native-used source fails early.
        Initialize();

        // [GIVEN] Source 10 is native-used; its positive forward plan is changed to an actual correction.
        CreateRoutedTransferContext(ProductionLine, RoutingLine);
        SetNativeProductionQuantity(ProductionLine);
        CompleteCaptureEmpty();
        ReleaseNativeSourceSelection(ProductionLine, RoutingLine, TransferHeader, TransferLine);
        ProductionOrder.Get(ProductionLine.Status, ProductionLine."Prod. Order No.");
        SourceRouting.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        SourceRouting."Flushing Method" := SourceRouting."Flushing Method"::Forward;
        SourceRouting.Modify(false);
        Observer.CorrectPreparedOutput(ProductionLine."Item No.", '10');
        BindSubscription(Observer);

        // [WHEN] Direct actual flush prepares the correction on that same source identity.
        Commit();
        asserterror StatusManagement.FlushProdOrder(ProductionOrder, ProductionOrder.Status::Released, WorkDate());
        UnbindSubscription(Observer);

        // [THEN] The actual correction flag is checked before dimension/reservation work, not the default plan.
        VerifyError('has been used as a native WIP source');
        VerifyPreparedBoundary(Observer, 1, 0);
        VerifyCertifiedTransferSource(TransferLine.SystemId, '10');
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, SourceRouting);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ProtectedAutomaticOutputRejectsBeforeLateZeroCallback()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Owner policy blocks protected automatic work before a late zero-output callback.
        Initialize();

        // [GIVEN] Protected operation 10 would forward-flush, with a late callback configured to cancel it.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        RoutingLine."Flushing Method" := RoutingLine."Flushing Method"::Forward;
        RoutingLine.Modify(false);
        Observer.ZeroPreparedOutput(ProductionLine."Item No.", '10');
        BindSubscription(Observer);

        // [WHEN] The actual general status entry encounters incompatible automatic work.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        UnbindSubscription(Observer);

        // [THEN] The actionable early rejection does not inspect or run the late cancellation.
        VerifyAutomaticOutputEarlyRejection(Observer, ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ProtectedAutomaticOutputRejectsBeforeLateHandledRoutingCallback()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Owner policy does not rely on a later IsHandled decision to prove safety.
        Initialize();

        // [GIVEN] Protected operation 10 would forward-flush, with late IsHandled suppression configured.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        RoutingLine."Flushing Method" := RoutingLine."Flushing Method"::Forward;
        RoutingLine.Modify(false);
        Observer.HandlePreparedRouting(ProductionLine."Item No.");
        BindSubscription(Observer);

        // [WHEN] The actual general status entry encounters incompatible automatic work.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        UnbindSubscription(Observer);

        // [THEN] It rejects before the routing callback and leaves the production state unchanged.
        VerifyAutomaticOutputEarlyRejection(Observer, ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SupportedQuantityCallbackChangesOnlyActualCompatibleOutput()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Destination: Record "Production Order";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An existing mutable callback changes compatible output quantity on its sole execution.
        Initialize();

        // [GIVEN] Allowed operation 20 plans four units and the supported actual callback changes it to two.
        CreatePreparedOutputOrder(ProductionOrder, ProductionLine, RoutingLine);
        ProductionLine.Quantity := 4;
        ProductionLine."Quantity (Base)" := 4;
        ProductionLine."Remaining Quantity" := 4;
        ProductionLine."Remaining Qty. (Base)" := 4;
        ProductionLine.Modify(false);
        Observer.ChangePreparedOutputQuantity(ProductionLine."Item No.", '20', 2);
        BindSubscription(Observer);

        // [WHEN] The actual status/flush entry prepares and posts compatible output.
        StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        Observer.GetObservedProductionOrder(Destination);
        UnbindSubscription(Observer);

        // [THEN] Actual output reflects the callback's quantity without replaying the editing callback.
        VerifyPreparedBoundary(Observer, 1, 1);
        VerifyActualOutputQuantity(Destination, ProductionLine."Line No.", 2);
        VerifyNoNativeBalances();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedDefaultFlushRejectsBeforeCallbacksOrMutation()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real restricted default output still rejects before status insertion or callbacks.
        Initialize();

        // [GIVEN] Protected operation 10 would genuinely flush with no extension suppression.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        RoutingLine."Flushing Method" := RoutingLine."Flushing Method"::Forward;
        RoutingLine.Modify(false);
        Observer.RedirectPreparedOutput(ProductionLine."Item No.", '10', '10');
        BindSubscription(Observer);

        // [WHEN] The actual status entry tries to perform the restricted work.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        UnbindSubscription(Observer);

        // [THEN] The early boundary is not dropped and editing callbacks have not been moved or replayed.
        VerifyError('Incompatible legacy WIP');
        VerifyPreparedBoundary(Observer, 0, 0);
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ZeroDefaultLegacyAutomaticOutputRejectsBeforePromotionCallback()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Zero default output/time cannot let a callback promote protected work after insertion.
        Initialize();

        // [GIVEN] Protected operation 10 has zero default work but a late callback would add output.
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        SetZeroDefaultAutomaticOutput(ProductionLine, RoutingLine);
        Observer.ChangePreparedOutputQuantity(ProductionLine."Item No.", '10', 1);
        BindSubscription(Observer);

        // [WHEN] The actual status entry evaluates the selected automatic operation.
        Commit();
        asserterror StatusManagement.ChangeProdOrderStatus(ProductionOrder, ProductionOrder.Status::Released, WorkDate(), false);
        UnbindSubscription(Observer);

        // [THEN] Early rejection precedes insertion and callback promotion despite empty default work.
        VerifyAutomaticOutputEarlyRejection(Observer, ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ZeroDefaultUnprovenDirectFlushRejectsBeforePromotionCallback()
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct flush blocks unproven zero-default work before any actual callback.
        Initialize();

        // [GIVEN] P has Line-scoped uncertainty and first makes a compatible manual/status-only move.
        CreateUncapturedLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        CreateOperation(ProductionOrder."Subc. WIP Provenance Root", TempOperations.Scope::Line, ProductionLine."Line No.", 0, '', '', false, true);
        CompleteCaptureEmpty();
        StatusManagement.SetPostingInfo(ProductionOrder.Status::Released, WorkDate(), false);
        StatusManagement.TransProdOrder(ProductionOrder);
        ProductionLine.Get(ProductionOrder.Status, ProductionOrder."No.", ProductionLine."Line No.");
        RoutingLine.Get(ProductionOrder.Status, ProductionOrder."No.", RoutingLine."Routing Reference No.", RoutingLine."Routing No.", RoutingLine."Operation No.");
        SetZeroDefaultAutomaticOutput(ProductionLine, RoutingLine);
        Observer.ChangePreparedOutputQuantity(ProductionLine."Item No.", '10', 1);
        BindSubscription(Observer);

        // [WHEN] The actual direct flush entry evaluates the unproven selected automatic operation.
        Commit();
        asserterror StatusManagement.FlushProdOrder(ProductionOrder, ProductionOrder.Status::Released, WorkDate());
        UnbindSubscription(Observer);

        // [THEN] Uncertainty is not treated as safe just because default output and time are zero.
        VerifyAutomaticOutputEarlyRejection(Observer, ProductionOrder, ProductionLine, RoutingLine);
    end;

    [Test]
    [TestPermissions(TestPermissions::Restrictive)]
    procedure OrdinaryBuyerCanInsertAndEditLineAfterAssessment()
    var
        Header: Record "Purchase Header";
        Line: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An ordinary buyer needs no subcontracting edit role to add a purchase line.
        Initialize();

        // [GIVEN] An ordinary purchase order P in an assessed company.
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Order, '');
        CompleteCaptureEmpty();

        // [WHEN] A buyer with only basic and purchase editing rights adds and edits a comment.
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet('D365 BASIC');
        LibraryLowerPermissions.AddPurchDocsCreate();
        Line."Document Type" := Header."Document Type";
        Line."Document No." := Header."No.";
        Line."Line No." := 10000;
        Line.Insert(true);
        Line.Validate(Description, 'Ordinary purchase');
        Line.Modify(true);
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] The edit persisted and the new line still has its original identity.
        Line.GetBySystemId(Line.SystemId);
        Assert.AreEqual('Ordinary purchase', Line.Description, 'The buyer must be able to edit the line.');
        VerifyFreshDraft(Line);
    end;

    local procedure Initialize()
    var
        Setup: Record "Subc. WIP Provenance Setup";
        Ledger: Record "Subcontractor WIP Ledger Entry";
    begin
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        Clear(Manager);
        InitialWIPCount := Ledger.Count();
        TempOperations.Reset();
        TempOperations.DeleteAll();
        Clear(TempOperations);
        // Only the singleton test footprint is reset; function isolation protects its original contents.
        Setup.SetRange("Primary Key", '');
        Setup.DeleteAll(false);
        GenerationID := CreateGuid();
        Manager.AuthorizeLegacyCapture(GenerationID);
        Manager.BeginMigration(GenerationID);
    end;

    local procedure CreateLifecycleOrder(var ProductionOrder: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    begin
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine, true);
    end;

    local procedure CreateLifecycleOrder(var ProductionOrder: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line"; LegacyWIP: Boolean)
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
        TempEmptyRoots: Record "Production Order" temporary;
    begin
        CreateUncapturedLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        TempOperations.Init();
        TempOperations."Root ID" := ProductionOrder."Subc. WIP Provenance Root";
        TempOperations.Scope := TempOperations.Scope::Exact;
        TempOperations."Prod. Order Line No." := ProductionLine."Line No.";
        TempOperations."Routing Reference No." := ProductionLine."Routing Reference No.";
        TempOperations."Routing No." := ProductionLine."Routing No.";
        TempOperations."Operation No." := RoutingLine."Operation No.";
        TempOperations."Item No." := ProductionLine."Item No.";
        TempOperations."Variant Code" := ProductionLine."Variant Code";
        TempOperations."Work Center No." := RoutingLine."No.";
        TempOperations."Routing Link Code" := RoutingLine."Routing Link Code";
        TempOperations."Previous Operation No." := RoutingLine."Previous Operation No.";
        TempOperations."Next Operation No." := RoutingLine."Next Operation No.";
        TempOperations."Has Execution" := true;
        TempOperations."Has Legacy WIP" := LegacyWIP;
        TempOperations."Has Legacy Non-WIP" := not LegacyWIP;
        TempOperations."Generation ID" := GenerationID;
        TempOperations."Policy Version" := 1;
        TempOperations."Evidence Code" := 'ORIGINAL-TEST';
        TempOperations.Insert(false);
        Manager.PersistCapturedOperation(TempOperations);
        Manager.CompleteMigration(GenerationID, TempEmptyRecords, TempOperations, TempEmptyRoots);
    end;

    local procedure CreateUncapturedLifecycleOrder(var ProductionOrder: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    var
        Item: Record Item;
        WorkCenter: Record "Work Center";
        RoutingHeader: Record "Routing Header";
        SourceRouting: Record "Routing Line";
        ManufacturingSetup: Record "Manufacturing Setup";
        CalculateCalendar: Report "Calculate Work Center Calendar";
    begin
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        LibraryUtility.UpdateSetupNoSeriesCode(Database::"Manufacturing Setup", ManufacturingSetup.FieldNo("Released Order Nos."));
        LibraryInventory.CreateItem(Item);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Flushing Method", WorkCenter."Flushing Method"::Manual);
        WorkCenter.Modify(true);
        WorkCenter.SetRange("No.", WorkCenter."No.");
        CalculateCalendar.InitializeRequest(CalcDate('<-1M>', WorkDate()), CalcDate('<1M>', WorkDate()));
        CalculateCalendar.SetTableView(WorkCenter);
        CalculateCalendar.UseRequestPage(false);
        CalculateCalendar.RunModal();
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, SourceRouting, '', '10', SourceRouting.Type::"Work Center", WorkCenter."No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        Item.Validate("Routing No.", RoutingHeader."No.");
        Item.Modify(true);
        LibraryManufacturing.CreateProductionOrder(ProductionOrder, ProductionOrder.Status::"Firm Planned",
            ProductionOrder."Source Type"::Item, Item."No.", 1);
        Manager.InitializeRoot(ProductionOrder);
        RefreshLifecycleOrder(ProductionOrder, true, true, false);
        ProductionLine.SetRange(Status, ProductionOrder.Status);
        ProductionLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProductionLine.FindFirst();
        RoutingLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
    end;

    local procedure CreateIndependentLifecycleOrder(SourceOrder: Record "Production Order"; SourceLine: Record "Prod. Order Line"; SourceRouting: Record "Prod. Order Routing Line"; var Destination: Record "Production Order"; var DestinationLine: Record "Prod. Order Line"; var DestinationRouting: Record "Prod. Order Routing Line")
    begin
        Destination := SourceOrder;
        Destination."No." := LibraryUtility.GenerateGUID();
        Destination.SystemId := CreateGuid();
        Destination.Insert(false);
        DestinationLine := SourceLine;
        DestinationLine."Prod. Order No." := Destination."No.";
        DestinationLine.Insert(false);
        DestinationRouting := SourceRouting;
        DestinationRouting."Prod. Order No." := Destination."No.";
        DestinationRouting.Insert(false);
    end;

    local procedure CreatePreparedOutputOrder(var ProductionOrder: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    var
        AllowedRouting: Record "Prod. Order Routing Line";
    begin
        CreateLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        AllowedRouting := RoutingLine;
        AllowedRouting."Operation No." := '20';
        AllowedRouting."Flushing Method" := AllowedRouting."Flushing Method"::Forward;
        AllowedRouting.Insert(false);
    end;

    local procedure CreateUncertainRoutingFootprint(var ProductionOrder: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line"; var AffectedLine: Record "Prod. Order Line"; var AffectedRouting: Record "Prod. Order Routing Line"; AffectedReference: Integer)
    var
        OtherRoutingHeader: Record "Routing Header";
        SourceRouting: Record "Routing Line";
    begin
        CreateUncapturedLifecycleOrder(ProductionOrder, ProductionLine, RoutingLine);
        ProductionLine.DeleteRelations();
        ProductionLine."Routing Reference No." := 0;
        ProductionLine.Modify(false);
        RoutingLine."Routing Reference No." := 0;
        RoutingLine.Insert(false);
        LibraryManufacturing.CreateRoutingHeader(OtherRoutingHeader, OtherRoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(OtherRoutingHeader, SourceRouting, '', '10', SourceRouting.Type::"Work Center", RoutingLine."Work Center No.");
        OtherRoutingHeader.Validate(Status, OtherRoutingHeader.Status::Certified);
        OtherRoutingHeader.Modify(true);
        AffectedLine := ProductionLine;
        AffectedLine."Line No." := 20000;
        AffectedLine."Routing Reference No." := AffectedReference;
        AffectedLine."Routing No." := OtherRoutingHeader."No.";
        AffectedLine.Insert(false);
        AffectedRouting := RoutingLine;
        AffectedRouting."Routing Reference No." := AffectedReference;
        AffectedRouting."Routing No." := AffectedLine."Routing No.";
        AffectedRouting.Insert(false);
        CreateOperation(ProductionOrder."Subc. WIP Provenance Root", TempOperations.Scope::Line, AffectedLine."Line No.", 0, '', '', false, true);
        CompleteCaptureEmpty();
    end;

    local procedure ReleaseNativeSourceSelection(ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line"; var TransferHeader: Record "Transfer Header"; var TransferLine: Record "Transfer Line")
    var
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        CreateDirectPostingTransfer(ProductionLine."Item No.", TransferHeader, TransferLine);
        SetTransferProductionContext(TransferLine, ProductionLine, RoutingLine);
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
        TransferHeader.Status := TransferHeader.Status::Open;
        TransferHeader.Modify(false);
        ReleaseTransfer.Release(TransferHeader);
    end;

    procedure ReenterStatusTransfer(OuterSourceID: Guid; NestedSource: Record "Production Order")
    begin
        ReentrySourceID := OuterSourceID;
        NestedProductionOrder := NestedSource;
    end;

    procedure DiscardStatusTransfer(SourceID: Guid)
    begin
        DiscardSourceID := SourceID;
    end;

    procedure GetNestedProductionOrder(var ProductionOrder: Record "Production Order")
    begin
        ProductionOrder := NestedProductionOrder;
    end;

    procedure RedirectPreparedOutput(ItemNo: Code[20]; OperationNo: Code[10]; TargetOperationNo: Code[10])
    begin
        PreparedItemNo := ItemNo;
        PreparedOperationNo := OperationNo;
        PreparedTargetOperationNo := TargetOperationNo;
    end;

    procedure CorrectPreparedOutput(ItemNo: Code[20]; OperationNo: Code[10])
    begin
        RedirectPreparedOutput(ItemNo, OperationNo, OperationNo);
        PreparedCorrection := true;
    end;

    procedure ZeroPreparedOutput(ItemNo: Code[20]; OperationNo: Code[10])
    begin
        RedirectPreparedOutput(ItemNo, OperationNo, OperationNo);
        PreparedZeroOutput := true;
    end;

    procedure HandlePreparedRouting(ItemNo: Code[20])
    begin
        PreparedItemNo := ItemNo;
        PreparedHandleRouting := true;
    end;

    procedure ChangePreparedOutputQuantity(ItemNo: Code[20]; OperationNo: Code[10]; Quantity: Decimal)
    begin
        RedirectPreparedOutput(ItemNo, OperationNo, OperationNo);
        PreparedChangeQuantity := true;
        PreparedQuantity := Quantity;
    end;

    procedure GetPreparedCallbackCalls(): Integer
    begin
        exit(PreparedCallbackCalls);
    end;

    procedure GetPreparedDimensionCalls(): Integer
    begin
        exit(PreparedDimensionCalls);
    end;

    procedure GetHandledRoutingCalls(): Integer
    begin
        exit(HandledRoutingCalls);
    end;

    local procedure SetZeroDefaultAutomaticOutput(var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    begin
        ProductionLine."Finished Quantity" := ProductionLine.Quantity;
        ProductionLine."Finished Qty. (Base)" := ProductionLine."Quantity (Base)";
        ProductionLine."Remaining Quantity" := 0;
        ProductionLine."Remaining Qty. (Base)" := 0;
        ProductionLine.Modify(false);
        RoutingLine."Flushing Method" := RoutingLine."Flushing Method"::Forward;
        RoutingLine."Setup Time" := 0;
        RoutingLine."Run Time" := 0;
        RoutingLine.Modify(false);
    end;

    local procedure VerifyAutomaticOutputEarlyRejection(Observer: Codeunit "IT Subc. WIP Provenance Tests"; ProductionOrder: Record "Production Order"; ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    begin
        VerifyError('Automatic output/time for this protected operation is blocked');
        Assert.ExpectedError('later customization that would cancel posting');
        Assert.ExpectedError(StrSubstNo(ContactAdministratorErr, ProductName.Short()));
        Assert.AreEqual(0, Observer.GetHandledRoutingCalls(), 'Late IsHandled suppression must not have run.');
        VerifyPreparedBoundary(Observer, 0, 0);
        VerifyLifecycleUnchanged(ProductionOrder, ProductionLine, RoutingLine);
        VerifyActualOutputQuantity(ProductionOrder, ProductionLine."Line No.", 0);
    end;

    local procedure VerifyPreparedBoundary(Observer: Codeunit "IT Subc. WIP Provenance Tests"; ExpectedCallbacks: Integer; ExpectedDimensions: Integer)
    begin
        Assert.AreEqual(ExpectedCallbacks, Observer.GetPreparedCallbackCalls(), 'Editing callbacks must run only on the actual path.');
        Assert.AreEqual(ExpectedDimensions, Observer.GetPreparedDimensionCalls(), 'Rejected actual work must not reach dimensions/reservations.');
    end;

    local procedure VerifyActualOutputQuantity(ProductionOrder: Record "Production Order"; LineNo: Integer; ExpectedQuantity: Decimal)
    var
        ItemLedger: Record "Item Ledger Entry";
    begin
        ItemLedger.SetRange("Order Type", ItemLedger."Order Type"::Production);
        ItemLedger.SetRange("Order No.", ProductionOrder."No.");
        ItemLedger.SetRange("Order Line No.", LineNo);
        ItemLedger.SetRange("Entry Type", ItemLedger."Entry Type"::Output);
        ItemLedger.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQuantity, ItemLedger.Quantity, 'The actual posted output must match supported callback decisions.');
    end;

    local procedure VerifyDependencyState(ProductionLine: Record "Prod. Order Line"; OperationNo: Code[10]; ExpectedExecution: Boolean; ExpectedNativeWIP: Boolean)
    var
        State: Record "Subc. WIP Operation State";
    begin
        State.Get(GetProductionRoot(ProductionLine), State.Scope::Exact, ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", OperationNo);
        Assert.AreEqual(ExpectedExecution, State."Has Execution", 'Only genuine execution can add this fact.');
        Assert.AreEqual(ExpectedNativeWIP, State."Has Native WIP", 'Source selection must not invent native WIP.');
        Assert.AreEqual('NATIVE-DEPENDENCY', State."Evidence Code", 'Selection must retain its topology dependency reason.');
    end;

    local procedure VerifyTransferredRoot(ExpectedRoot: Guid; ProductionOrder: Record "Production Order")
    var
        Current: Record "Production Order";
    begin
        Current.GetBySystemId(ProductionOrder.SystemId);
        Assert.AreEqual(ExpectedRoot, ProductionOrder."Subc. WIP Provenance Root", 'The returned actual destination must retain its source root.');
        Assert.AreEqual(ExpectedRoot, Current."Subc. WIP Provenance Root", 'The persisted actual destination must retain its source root.');
    end;

    local procedure VerifyUncertainLine(ProductionOrder: Record "Production Order"; ProductionLine: Record "Prod. Order Line")
    var
        State: Record "Subc. WIP Operation State";
    begin
        State.Get(ProductionOrder."Subc. WIP Provenance Root", State.Scope::Line, ProductionLine."Line No.", 0, '', '');
        Assert.IsTrue(State."Has Unproven History", 'Independent calculation must not repair or remove uncertainty.');
    end;

    local procedure VerifyLifecycleRestriction(ProductionOrder: Record "Production Order"; ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    var
        Current: Record "Production Order";
    begin
        Current.GetBySystemId(ProductionOrder.SystemId);
        Assert.AreEqual(ProductionOrder."Subc. WIP Provenance Root", Current."Subc. WIP Provenance Root", 'Lifecycle must preserve root.');
        asserterror Manager.AssertOperationCanUseWIP(Current."Subc. WIP Provenance Root", ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", RoutingLine."Operation No.", '');
        VerifyError('Incompatible legacy WIP');
        VerifyNoNativeBalances();
    end;

    local procedure RefreshLifecycleOrder(var ProductionOrder: Record "Production Order"; CalcLines: Boolean; CalcRoutings: Boolean; CalcComponents: Boolean)
    var
        SelectedHeader: Record "Production Order";
    begin
        SelectedHeader := ProductionOrder;
        SelectedHeader.SetRecFilter();
        LibraryManufacturing.RefreshProdOrder(SelectedHeader, false, CalcLines, CalcRoutings, CalcComponents, false);
        ProductionOrder.GetBySystemId(ProductionOrder.SystemId);
    end;

    local procedure VerifyLifecycleUnchanged(ProductionOrder: Record "Production Order"; ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    begin
        VerifyProjectionRecordUnchanged(ProductionOrder);
        VerifyProjectionRecordUnchanged(ProductionLine);
        VerifyProjectionRecordUnchanged(RoutingLine);
        VerifyNoNativeBalances();
    end;

    procedure ObserveTransfer(TransferNo: Code[20])
    begin
        ObservedTransferNo := TransferNo;
        Clear(ObservedJournal);
    end;

    procedure GetObservedJournal(var JournalLine: Record "Item Journal Line")
    begin
        JournalLine := ObservedJournal;
    end;

    procedure GetObservedProductionOrder(var ProductionOrder: Record "Production Order")
    begin
        ProductionOrder := ObservedProductionOrder;
    end;

    local procedure VerifyPrepaymentDeduction(InvoiceNo: Code[20]; SourceLineNo: Integer; AccountNo: Code[20])
    var
        InvoiceLine: Record "Purch. Inv. Line";
    begin
        InvoiceLine := VerifyGeneratedInvoiceLine(InvoiceNo, SourceLineNo, AccountNo, true);
        Assert.AreEqual(-50, InvoiceLine.Amount, 'The invoice must deduct the posted advance.');
    end;

    local procedure VerifyGeneratedInvoiceLine(InvoiceNo: Code[20]; SourceLineNo: Integer; AccountNo: Code[20]; Prepayment: Boolean) InvoiceLine: Record "Purch. Inv. Line"
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        InvoiceLine.SetRange("Document No.", InvoiceNo);
        InvoiceLine.SetFilter("Line No.", '<>%1', SourceLineNo);
        InvoiceLine.SetRange(Type, InvoiceLine.Type::"G/L Account");
        InvoiceLine.SetRange("No.", AccountNo);
        Assert.RecordCount(InvoiceLine, 1);
        InvoiceLine.FindFirst();
        Assert.IsTrue(InvoiceLine."System-Created Entry", 'Posting must generate the financial line.');
        Assert.AreEqual(Prepayment, InvoiceLine."Prepayment Line", 'The posted line must have the expected purpose.');
        Assert.AreNotEqual(0, InvoiceLine.Amount, 'The generated line must affect the invoice amount.');
        Assert.IsFalse(Certificate.Get(Database::"Purch. Inv. Line", InvoiceLine.SystemId), 'Generated financial lines must not acquire WIP ancestry.');
    end;

    internal procedure VerifySinglePreflight(SourceNo: Code[20])
    begin
        Assert.AreEqual(SourceNo, ObservedCopySourceNo, 'Preflight must inspect the requested document.');
        Assert.AreEqual(1, CopyPreflightCount, 'Each copy must preflight its selection once.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copy Document Mgt.", OnBeforePurchCopySourcePreflight, '', false, false)]
    local procedure ObservePurchasePreflight(FromDocumentNo: Code[20])
    begin
        ObservedCopySourceNo := FromDocumentNo;
        CopyPreflightCount += 1;
    end;

    local procedure CreateCopyTarget(var Header: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    begin
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Invoice, '');
        PurchaseLine."Document Type" := Header."Document Type";
        PurchaseLine."Document No." := Header."No.";
        PurchaseLine."Line No." := 10000;
        PurchaseLine.Description := 'User work retained at rejection';
        PurchaseLine.Insert(false);
    end;

    local procedure CreateCapturedSourceReceipt(ProductionLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line"; OperationNo: Code[10]; var Receipt: Record "Purch. Rcpt. Line"; var TempExpected: Record "Subc. WIP Record Provenance" temporary)
    var
        SourceHeader: Record "Purchase Header";
        SourceLine: Record "Purchase Line";
        ReceiptHeader: Record "Purch. Rcpt. Header";
    begin
        LibraryPurchase.CreatePurchHeader(SourceHeader, SourceHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchaseLine(SourceLine, SourceHeader, SourceLine.Type::Item, ProductionLine."Item No.", 1);
        SourceLine."Prod. Order No." := ProductionLine."Prod. Order No.";
        SourceLine."Prod. Order Line No." := ProductionLine."Line No.";
        SourceLine."Routing Reference No." := ProductionLine."Routing Reference No.";
        SourceLine."Routing No." := ProductionLine."Routing No.";
        SourceLine."Operation No." := OperationNo;
        SourceLine."Work Center No." := RoutingLine."No.";
        SourceLine."Quantity Received" := 1;
        SourceLine."Qty. Rcd. Not Invoiced" := 1;
        SourceLine.Modify(false);
        ReceiptHeader.TransferFields(SourceHeader);
        ReceiptHeader."No." := LibraryUtility.GenerateGUID();
        ReceiptHeader."Order No." := SourceHeader."No.";
        ReceiptHeader.Insert(false);
        Receipt.TransferFields(SourceLine);
        Receipt."Document No." := ReceiptHeader."No.";
        Receipt."Order No." := SourceLine."Document No.";
        Receipt."Order Line No." := SourceLine."Line No.";
        Receipt."Qty. Rcd. Not Invoiced" := 1;
        Receipt.Insert(false);
        TempExpected."Table ID" := Database::"Purch. Rcpt. Line";
        TempExpected."Record SystemId" := Receipt.SystemId;
        TempExpected."Document No." := Receipt."Document No.";
        TempExpected."Document Line No." := Receipt."Line No.";
        TempExpected."Prod. Order No." := Receipt."Prod. Order No.";
        TempExpected."Prod. Order Line No." := Receipt."Prod. Order Line No.";
        TempExpected."Routing Reference No." := Receipt."Routing Reference No.";
        TempExpected."Routing No." := Receipt."Routing No.";
        TempExpected."Operation No." := Receipt."Operation No.";
        TempExpected."Item No." := Receipt."No.";
        TempExpected."Work Center No." := Receipt."Work Center No.";
        TempExpected."Root ID" := GetProductionRoot(ProductionLine);
        TempExpected."Evidence State" := TempExpected."Evidence State"::LegacyNonWIP;
        TempExpected."Evidence Code" := 'ORIGINAL-TEST';
        TempExpected."Generation ID" := GenerationID;
        TempExpected."Policy Version" := 1;
        TempExpected.Insert(false);
        Manager.PersistCapturedRecord(TempExpected);
    end;

    local procedure CreateCancelingNativeBalance(TransferLine: Record "Transfer Line")
    var
        Ledger: Record "Subcontractor WIP Ledger Entry";
    begin
        Ledger.LockTable();
        Ledger."Entry No." := Ledger.GetNextEntryNo();
        Ledger."Document No." := TransferLine."Document No.";
        Ledger."Document Line No." := TransferLine."Line No.";
        Ledger."Prod. Order Status" := Ledger."Prod. Order Status"::Released;
        Ledger."Prod. Order No." := TransferLine."Subc. Prod. Order No.";
        Ledger."Prod. Order Line No." := TransferLine."Subc. Prod. Order Line No.";
        Ledger."Routing Reference No." := TransferLine."Subc. Routing Reference No.";
        Ledger."Routing No." := TransferLine."Subc. Routing No.";
        Ledger."Operation No." := TransferLine."Prev. Operation No.";
        Ledger."Item No." := TransferLine."Item No.";
        Ledger."Quantity (Base)" := 1;
        Ledger.Insert(false);
        Ledger."Entry No." += 1;
        Ledger."Quantity (Base)" := -1;
        Ledger.Insert(false);
        Ledger.SetRange("Document No.", TransferLine."Document No.");
        Ledger.CalcSums("Quantity (Base)");
        Assert.AreEqual(0, Ledger."Quantity (Base)", 'The inverse must not depend on net native quantity.');
    end;

    local procedure PostNativePurchaseReceipt(var Header: Record "Purchase Header"): Code[20]
    var
        PostPurchase: Codeunit "Purch.-Post";
    begin
        Header.Receive := true;
        Header.Invoice := false;
        PostPurchase.SetSuppressCommit(true);
        PostPurchase.Run(Header);
        Header.Get(Header."Document Type", Header."No.");
        exit(Header."Last Receiving No.");
    end;

    local procedure CreateWorksheetPurchase(var PurchaseLine: Record "Purchase Line")
    var
        Placeholder: Record "Purchase Line";
        ProductionLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        PurchaseHeader: Record "Purchase Header";
        WorkCenter: Record "Work Center";
        RequisitionLine: Record "Requisition Line";
        Worksheet: Record "Requisition Wksh. Name";
        MakeOrder: Codeunit "Req. Wksh.-Make Order";
        Observer: Codeunit "IT Subc. WIP Provenance Tests";
    begin
        CreateNativePurchase(Placeholder, ProductionLine, RoutingLine);
        Placeholder.Delete(false);
        SetNativeProductionQuantity(ProductionLine);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        WorkCenter.Get(RoutingLine."No.");
        WorkCenter."Subcontractor No." := PurchaseHeader."Buy-from Vendor No.";
        WorkCenter.Modify(false);
        LibraryPlanning.SelectRequisitionWkshName(Worksheet, Worksheet."Template Type"::Planning);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, Worksheet."Worksheet Template Name", Worksheet.Name);
        RequisitionLine.Validate(Type, RequisitionLine.Type::Item);
        RequisitionLine.Validate("No.", ProductionLine."Item No.");
        RequisitionLine.Validate("Vendor No.", PurchaseHeader."Buy-from Vendor No.");
        RequisitionLine.Validate(Quantity, 1);
        RequisitionLine."Action Message" := RequisitionLine."Action Message"::New;
        RequisitionLine."Ref. Order Type" := RequisitionLine."Ref. Order Type"::Purchase;
        RequisitionLine."Ref. Order No." := PurchaseHeader."No.";
        RequisitionLine."Prod. Order No." := ProductionLine."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProductionLine."Line No.";
        RequisitionLine."Routing Reference No." := ProductionLine."Routing Reference No.";
        RequisitionLine."Routing No." := ProductionLine."Routing No.";
        RequisitionLine."Operation No." := RoutingLine."Operation No.";
        RequisitionLine."Work Center No." := RoutingLine."No.";
        RequisitionLine."Order Date" := WorkDate();
        RequisitionLine."Due Date" := WorkDate();
        RequisitionLine.Modify(false);
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        CompleteCaptureEmpty();
        MakeOrder.SetSuppressCommit(true);
        BindSubscription(Observer);
        MakeOrder.InsertPurchOrderLine(RequisitionLine, PurchaseHeader);
        UnbindSubscription(Observer);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.FindFirst();
    end;

    local procedure SetNativeProductionQuantity(var ProductionLine: Record "Prod. Order Line")
    begin
        ProductionLine.Quantity := 1;
        ProductionLine."Quantity (Base)" := 1;
        ProductionLine."Remaining Quantity" := 1;
        ProductionLine."Remaining Qty. (Base)" := 1;
        ProductionLine."Qty. per Unit of Measure" := 1;
        ProductionLine.Modify(false);
    end;

    local procedure VerifyProducerCertificate(PurchaseLine: Record "Purchase Line"; Certificate: Record "Subc. WIP Record Provenance")
    var
        RequisitionLine: Record "Requisition Line";
    begin
        Assert.AreEqual(PurchaseLine.SystemId, Certificate."Record SystemId", 'The real inserted purchase identity must be certified.');
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'The actual worksheet producer must finalize the draft.');
        Assert.AreEqual('NATIVE-REQUISITION', Certificate."Evidence Code", 'Initialization alone must not certify a purchase.');
        Assert.AreEqual(Database::"Requisition Line", Certificate."Parent Table ID", 'The actual worksheet source must be retained.');
        RequisitionLine.GetBySystemId(Certificate."Parent SystemId");
        Assert.AreEqual(PurchaseLine."Prod. Order No.", RequisitionLine."Prod. Order No.", 'The producer parent must belong to this exact operation family.');
        Assert.AreEqual(PurchaseLine."No.", RequisitionLine."No.", 'The real worksheet item must match its purchase descendant.');
    end;

    local procedure VerifyPostedParent(Certificate: Record "Subc. WIP Record Provenance"; ParentTableID: Integer; ParentSystemId: Guid)
    begin
        Assert.AreEqual(ParentTableID, Certificate."Parent Table ID", 'The actual source table must be retained.');
        Assert.AreEqual(ParentSystemId, Certificate."Parent SystemId", 'The actual source incarnation must be retained.');
        Assert.AreEqual(GenerationID, Certificate."Generation ID", 'Copy must remain in the completed assessment generation.');
        Assert.IsFalse(IsNullGuid(Certificate."Root ID"), 'Manufacturing ancestry must retain its production root.');
    end;

    local procedure CertifyWarehouseNativeParent(var WarehouseLine: Record "Warehouse Receipt Line"; var ParentLine: Record "Transfer Line")
    var
        Item: Record Item;
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        CreateTransferContext(ProdOrderLine, RoutingLine);
        Item.Get(ProdOrderLine."Item No.");
        ParentLine."Item No." := Item."No.";
        ParentLine."Unit of Measure Code" := Item."Base Unit of Measure";
        ParentLine."Transfer WIP Item" := true;
        ParentLine."Quantity Shipped" := 0;
        ParentLine."Qty. Shipped (Base)" := 0;
        SetTransferProductionContext(ParentLine, ProdOrderLine, RoutingLine);
        Manager.CertifyFreshTransferLine(ParentLine, ProdOrderLine, RoutingLine);
        ParentLine."Quantity Shipped" := 2;
        ParentLine."Qty. Shipped (Base)" := 2;
        ParentLine.Modify(false);
        WarehouseLine."Item No." := ParentLine."Item No.";
        WarehouseLine."Unit of Measure Code" := ParentLine."Unit of Measure Code";
        WarehouseLine.Modify(false);
    end;

    local procedure CreateDerivedReceiptTracking(DerivedLine: Record "Transfer Line"; var ReservationEntry: Record "Reservation Entry")
    var
        TrackingEntry: Record "Reservation Entry";
        CreateReservation: Codeunit "Create Reserv. Entry";
    begin
        TrackingEntry."Lot No." := LibraryUtility.GenerateGUID();
        CreateReservation.CreateReservEntryFor(
            Database::"Transfer Line", 1, DerivedLine."Document No.", '', DerivedLine."Derived From Line No.",
            DerivedLine."Line No.", DerivedLine."Qty. per Unit of Measure", 1, 1, TrackingEntry);
        CreateReservation.CreateEntry(
            DerivedLine."Item No.", DerivedLine."Variant Code", DerivedLine."Transfer-to Code", '',
            WorkDate(), 0D, 0, ReservationEntry."Reservation Status"::Surplus);
        ReservationEntry.SetSourceFilter(Database::"Transfer Line", 1, DerivedLine."Document No.", DerivedLine."Line No.", true);
        ReservationEntry.SetRange("Source Prod. Order Line", DerivedLine."Derived From Line No.");
        ReservationEntry.SetRange("Lot No.", TrackingEntry."Lot No.");
        ReservationEntry.FindFirst();
    end;

    local procedure CreateWarehouseDerivedReceipt(PersistedQuantity: Decimal; SelectedQuantity: Decimal; var WarehouseHeader: Record "Warehouse Receipt Header"; var WarehouseLine: Record "Warehouse Receipt Line"; var ParentLine: Record "Transfer Line"; var FirstDerived: Record "Transfer Line"; var RestrictedLine: Record "Transfer Line")
    var
        Header: Record "Transfer Header";
        WarehouseRequest: Record "Warehouse Request";
    begin
        CreateSameHeaderSelection(Header, ParentLine, RestrictedLine);
        ParentLine.Quantity := 2;
        ParentLine."Quantity (Base)" := 2;
        ParentLine."Qty. to Ship" := 0;
        ParentLine."Qty. to Ship (Base)" := 0;
        ParentLine."Quantity Shipped" := 2;
        ParentLine."Qty. Shipped (Base)" := 2;
        ParentLine."Qty. in Transit" := 2;
        ParentLine."Qty. in Transit (Base)" := 2;
        ParentLine."Qty. to Receive" := PersistedQuantity;
        ParentLine."Qty. to Receive (Base)" := PersistedQuantity;
        ParentLine.Modify(false);
        FirstDerived := ParentLine;
        FirstDerived."Line No." := 5000;
        FirstDerived."Derived From Line No." := ParentLine."Line No.";
        FirstDerived.Quantity := 1;
        FirstDerived."Quantity (Base)" := 1;
        FirstDerived."Qty. to Receive" := 1;
        FirstDerived."Qty. to Receive (Base)" := 1;
        FirstDerived.Insert(false);
        RestrictedLine."Derived From Line No." := ParentLine."Line No.";
        RestrictedLine."Qty. to Receive" := 1;
        RestrictedLine."Qty. to Receive (Base)" := 1;
        RestrictedLine.Modify(false);
        WarehouseHeader."No." := LibraryUtility.GenerateGUID();
        WarehouseHeader.Insert(false);
        WarehouseLine."No." := WarehouseHeader."No.";
        WarehouseLine."Line No." := 10000;
        WarehouseLine.SetSource(Database::"Transfer Line", 1, ParentLine."Document No.", ParentLine."Line No.");
        WarehouseLine."Item No." := ParentLine."Item No.";
        WarehouseLine."Unit of Measure Code" := ParentLine."Unit of Measure Code";
        WarehouseLine."Qty. per Unit of Measure" := 1;
        WarehouseLine.Quantity := 2;
        WarehouseLine."Qty. (Base)" := 2;
        WarehouseLine."Qty. Outstanding" := 2;
        WarehouseLine."Qty. Outstanding (Base)" := 2;
        WarehouseLine."Qty. to Receive" := SelectedQuantity;
        WarehouseLine."Qty. to Receive (Base)" := SelectedQuantity;
        WarehouseLine.Insert(false);
        WarehouseLine.SetRecFilter();
        WarehouseRequest.Type := WarehouseRequest.Type::Inbound;
        WarehouseRequest."Source Type" := Database::"Transfer Line";
        WarehouseRequest."Source Subtype" := 1;
        WarehouseRequest."Source No." := ParentLine."Document No.";
        WarehouseRequest."Document Status" := WarehouseRequest."Document Status"::Released;
        WarehouseRequest.Insert(false);
    end;

    local procedure EnableWarehouseReceiptTracking(ParentLine: Record "Transfer Line")
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryInventory.CreateItemTrackingCode(ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Specific Tracking", true);
        ItemTrackingCode.Modify(true);
        Item.Get(ParentLine."Item No.");
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Modify(true);
    end;

    local procedure SetWarehouseReceiptAlternateUOM(var WarehouseLine: Record "Warehouse Receipt Line"; var ParentLine: Record "Transfer Line"; var FirstDerived: Record "Transfer Line"; var RestrictedLine: Record "Transfer Line")
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
    begin
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, ParentLine."Item No.", 2);
        SetReceiptSourceUOM(ParentLine, ItemUnitOfMeasure);
        SetReceiptSourceUOM(FirstDerived, ItemUnitOfMeasure);
        SetReceiptSourceUOM(RestrictedLine, ItemUnitOfMeasure);
        WarehouseLine."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        WarehouseLine."Qty. per Unit of Measure" := 2;
        WarehouseLine."Qty. (Base)" := WarehouseLine.Quantity * 2;
        WarehouseLine."Qty. Outstanding (Base)" := WarehouseLine."Qty. Outstanding" * 2;
        WarehouseLine."Qty. to Receive (Base)" := WarehouseLine."Qty. to Receive" * 2;
        WarehouseLine.Modify(false);
    end;

    local procedure SetReceiptSourceUOM(var TransferLine: Record "Transfer Line"; ItemUnitOfMeasure: Record "Item Unit of Measure")
    begin
        TransferLine."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        TransferLine."Qty. per Unit of Measure" := ItemUnitOfMeasure."Qty. per Unit of Measure";
        TransferLine."Quantity (Base)" := TransferLine.Quantity * ItemUnitOfMeasure."Qty. per Unit of Measure";
        TransferLine."Qty. Shipped (Base)" := TransferLine."Quantity Shipped" * ItemUnitOfMeasure."Qty. per Unit of Measure";
        TransferLine."Qty. in Transit (Base)" := TransferLine."Qty. in Transit" * ItemUnitOfMeasure."Qty. per Unit of Measure";
        TransferLine."Qty. to Receive (Base)" := TransferLine."Qty. to Receive" * ItemUnitOfMeasure."Qty. per Unit of Measure";
        TransferLine.Modify(false);
    end;

    local procedure VerifyWarehouseProjectionUnchanged(WarehouseHeader: Record "Warehouse Receipt Header"; WarehouseLine: Record "Warehouse Receipt Line"; ParentLine: Record "Transfer Line"; FirstDerived: Record "Transfer Line"; RestrictedLine: Record "Transfer Line"; Certificate: Record "Subc. WIP Record Provenance")
    begin
        VerifyProjectionRecordUnchanged(WarehouseHeader);
        VerifyProjectionRecordUnchanged(WarehouseLine);
        VerifyProjectionRecordUnchanged(ParentLine);
        VerifyProjectionRecordUnchanged(FirstDerived);
        VerifyProjectionRecordUnchanged(RestrictedLine);
        VerifyProjectionRecordUnchanged(Certificate);
        VerifyNoNativeBalances();
    end;

    local procedure VerifyProjectionRecordUnchanged(Original: Variant)
    var
        TempIgnoredFields: Record Field temporary;
        OriginalRef: RecordRef;
        CurrentRef: RecordRef;
    begin
        OriginalRef.GetTable(Original);
        CurrentRef.Open(OriginalRef.Number);
        CurrentRef.Get(OriginalRef.RecordId);
        Assert.IsTrue(
            Assert.RecordsAreEqualExceptCertainFields(OriginalRef, CurrentRef, TempIgnoredFields, 'Precommit projection must not write records.'),
            'All original fields must remain unchanged.');
        CurrentRef.Close();
    end;

    local procedure VerifyWarehousePostingDateError()
    begin
        Assert.ExpectedError('Posting Date');
        Assert.ExpectedErrorCode('TestField');
    end;

    local procedure CreateContextWithRestrictedAlternative(var ProdOrderLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    begin
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CreateOperation(GetProductionRoot(ProdOrderLine), TempOperations.Scope::Exact, ProdOrderLine."Line No.",
            ProdOrderLine."Routing Reference No.", ProdOrderLine."Routing No.", '15', true, false);
        CompleteCaptureEmpty();
    end;

    local procedure CreateDirectPostingTransfer(ItemNo: Code[20]; var Header: Record "Transfer Header"; var TransferLine: Record "Transfer Line")
    var
        InventorySetup: Record "Inventory Setup";
        FromLocation: Record Location;
        ToLocation: Record Location;
    begin
        InventorySetup.Get();
        LibrarySetupStorage.Save(Database::"Inventory Setup");
        LibraryInventory.NoSeriesSetup(InventorySetup);
        InventorySetup."Posted Direct Trans. Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup.Modify(false);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(FromLocation);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(ToLocation);
        LibraryWarehouse.CreateTransferHeader(Header, FromLocation.Code, ToLocation.Code, '');
        Header.Validate("Direct Transfer", true);
        Header.Validate("Direct Transfer Posting", Header."Direct Transfer Posting"::"Direct Transfer");
        Header.Modify(true);
        LibraryWarehouse.CreateTransferLine(Header, TransferLine, ItemNo, 1);
        Header.Status := Header.Status::Released;
        Header.Modify(false);
    end;

    local procedure CreateSameHeaderSelection(var Header: Record "Transfer Header"; var SelectedLine: Record "Transfer Line"; var RestrictedLine: Record "Transfer Line")
    begin
        CreateRestrictedTransfer(RestrictedLine);
        RestrictedLine."Qty. to Ship" := 0;
        RestrictedLine."Qty. to Ship (Base)" := 0;
        RestrictedLine."Qty. to Receive" := 0;
        RestrictedLine."Qty. to Receive (Base)" := 0;
        RestrictedLine.Modify(false);
        Header.Get(RestrictedLine."Document No.");
        Header.Status := Header.Status::Released;
        Header.Modify(false);
        SelectedLine."Document No." := Header."No.";
        SelectedLine."Line No." := 20000;
        SelectedLine."Item No." := RestrictedLine."Item No.";
        SelectedLine."Unit of Measure Code" := RestrictedLine."Unit of Measure Code";
        SelectedLine."Qty. per Unit of Measure" := 1;
        SelectedLine.Quantity := 1;
        SelectedLine."Quantity (Base)" := 1;
        SelectedLine."Qty. to Ship" := 1;
        SelectedLine."Qty. to Ship (Base)" := 1;
        SelectedLine."Qty. to Receive" := 1;
        SelectedLine."Qty. to Receive (Base)" := 1;
        SelectedLine.Insert(false);
    end;

    local procedure SelectITLegacyWIP(var TransferLine: Record "Transfer Line")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        ManufacturingSetup."Legacy Subcontracting" := true;
        ManufacturingSetup.Modify(false);
        TransferLine."WIP Item" := true;
        TransferLine."WIP Qty. To Ship" := 1;
        TransferLine.Modify(false);
    end;

    local procedure SetTransferProductionContext(var TransferLine: Record "Transfer Line"; ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line")
    begin
        TransferLine."Subc. Prod. Order No." := ProdOrderLine."Prod. Order No.";
        TransferLine."Subc. Prod. Order Line No." := ProdOrderLine."Line No.";
        TransferLine."Subc. Routing Reference No." := ProdOrderLine."Routing Reference No.";
        TransferLine."Subc. Routing No." := ProdOrderLine."Routing No.";
        TransferLine."Subc. Operation No." := RoutingLine."Operation No.";
        TransferLine."Subc. Work Center No." := RoutingLine."No.";
        TransferLine."Prev. Operation No." := '10';
        TransferLine.Modify(false);
    end;

    local procedure VerifyDirectJournalSource(JournalLine: Record "Item Journal Line"; TransferLine: Record "Transfer Line")
    begin
        Assert.AreEqual(JournalLine."Document Type"::"Direct Transfer", JournalLine."Document Type", 'The actual direct producer must run.');
        Assert.AreEqual(TransferLine."Document No.", JournalLine."Order No.", 'Journal must identify its actual source order.');
        Assert.AreEqual(TransferLine."Line No.", JournalLine."Document Line No.", 'The producer copies the actual source line number.');
        VerifyNoNativeBalances();
    end;

    local procedure VerifyTransferJournalProduction(JournalLine: Record "Item Journal Line"; TransferLine: Record "Transfer Line")
    begin
        Assert.AreEqual(70000, TransferLine."Subc. Routing Reference No.", 'The source must have nonzero real routing context.');
        Assert.AreEqual(0, JournalLine."Routing Reference No.", 'Transfer journals do not populate standard output routing reference.');
        Assert.AreEqual('', JournalLine."Routing No.", 'Transfer journals do not populate standard output routing number.');
        Assert.AreEqual(TransferLine."Subc. Prod. Order No.", JournalLine."Subc. Prod. Order No.", 'The actual extension projects production identity.');
        Assert.AreEqual(TransferLine."Subc. Prod. Order Line No.", JournalLine."Subc. Prod. Order Line No.", 'The actual extension projects production line.');
        Assert.AreEqual(TransferLine."Subc. Operation No.", JournalLine."Subc. Operation No.", 'The actual extension projects operation.');
    end;

    local procedure CompleteCapture(var TempExpected: Record "Subc. WIP Record Provenance" temporary)
    var
        TempEmptyRoots: Record "Production Order" temporary;
    begin
        Manager.CompleteMigration(GenerationID, TempExpected, TempOperations, TempEmptyRoots);
    end;

    local procedure CompleteCaptureEmpty()
    var
        TempEmptyRecords: Record "Subc. WIP Record Provenance" temporary;
    begin
        CompleteCapture(TempEmptyRecords);
    end;

    local procedure CreateCapturedPurchase(var TempExpected: Record "Subc. WIP Record Provenance" temporary; State: Enum "Subc. WIP Evidence State")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine."Document Type" := PurchaseLine."Document Type"::Order;
        PurchaseLine."Document No." := LibraryUtility.GenerateGUID();
        PurchaseLine."Line No." := 10000;
        PurchaseLine.Insert(false);
        TempExpected.Init();
        TempExpected."Table ID" := Database::"Purchase Line";
        TempExpected."Record SystemId" := PurchaseLine.SystemId;
        TempExpected."Document Type" := PurchaseLine."Document Type".AsInteger();
        TempExpected."Document No." := PurchaseLine."Document No.";
        TempExpected."Document Line No." := PurchaseLine."Line No.";
        TempExpected."Evidence State" := State;
        TempExpected."Generation ID" := GenerationID;
        TempExpected."Policy Version" := 1;
        TempExpected."Evidence Code" := 'ORIGINAL-TEST';
        TempExpected.Insert(false);
    end;

    local procedure CreateFreshTransfer(ProdOrderLine: Record "Prod. Order Line"; RoutingLine: Record "Prod. Order Routing Line"; SourceOperationNo: Code[10]; var TransferLine: Record "Transfer Line")
    var
        TransferHeader: Record "Transfer Header";
    begin
        TransferHeader."No." := LibraryUtility.GenerateGUID();
        TransferHeader.Insert(false);
        TransferLine.Init();
        TransferLine."Document No." := TransferHeader."No.";
        TransferLine."Line No." := 10000;
        TransferLine."Prev. Operation No." := SourceOperationNo;
        TransferLine.Insert(false);
        TransferLine."Item No." := ProdOrderLine."Item No.";
        TransferLine."Variant Code" := ProdOrderLine."Variant Code";
        TransferLine."Subc. Prod. Order No." := ProdOrderLine."Prod. Order No.";
        TransferLine."Subc. Prod. Order Line No." := ProdOrderLine."Line No.";
        TransferLine."Subc. Routing Reference No." := ProdOrderLine."Routing Reference No.";
        TransferLine."Subc. Routing No." := ProdOrderLine."Routing No.";
        TransferLine."Subc. Operation No." := RoutingLine."Operation No.";
        TransferLine."Subc. Work Center No." := RoutingLine."No.";
        TransferLine."Transfer WIP Item" := true;
        TransferLine.Modify(false);
    end;

    local procedure CreateNativePurchase(var PurchaseLine: Record "Purchase Line"; var ProdOrderLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    var
        ProductionOrder: Record "Production Order";
        Item: Record Item;
        WorkCenter: Record "Work Center";
        RoutingHeader: Record "Routing Header";
        SourceRouting: Record "Routing Line";
        PurchaseHeader: Record "Purchase Header";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, SourceRouting, '', '10', SourceRouting.Type::"Work Center", WorkCenter."No.");
        LibraryManufacturing.UpdateRoutingStatus(RoutingHeader, RoutingHeader.Status::Certified);
        ProductionOrder.Status := ProductionOrder.Status::Released;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder."Routing No." := RoutingHeader."No.";
        ProductionOrder.Insert(false);
        Manager.InitializeRoot(ProductionOrder);
        ProdOrderLine.Status := ProductionOrder.Status;
        ProdOrderLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderLine."Routing No." := RoutingHeader."No.";
        ProdOrderLine."Line No." := 10000;
        ProdOrderLine."Routing Reference No." := 70000;
        ProdOrderLine."Item No." := Item."No.";
        ProdOrderLine.Insert(false);
        RoutingLine.Status := ProductionOrder.Status;
        RoutingLine."Prod. Order No." := ProductionOrder."No.";
        RoutingLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        RoutingLine."Routing No." := RoutingHeader."No.";
        RoutingLine."Operation No." := '10';
        RoutingLine.Type := RoutingLine.Type::"Work Center";
        RoutingLine."No." := WorkCenter."No.";
        RoutingLine."Work Center No." := WorkCenter."No.";
        RoutingLine.Insert(false);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Order;
        PurchaseHeader."No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Insert(false);
        PurchaseLine."Document Type" := PurchaseHeader."Document Type";
        PurchaseLine."Document No." := PurchaseHeader."No.";
        PurchaseLine."Line No." := 10000;
        PurchaseLine.Type := PurchaseLine.Type::Item;
        PurchaseLine."No." := Item."No.";
        PurchaseLine."Prod. Order No." := ProdOrderLine."Prod. Order No.";
        PurchaseLine."Prod. Order Line No." := ProdOrderLine."Line No.";
        PurchaseLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        PurchaseLine."Routing No." := ProdOrderLine."Routing No.";
        PurchaseLine."Operation No." := RoutingLine."Operation No.";
        PurchaseLine."Work Center No." := WorkCenter."No.";
        PurchaseLine.Insert(false);
    end;

    local procedure CreateOperation(RootID: Guid; Scope: Enum "Subc. WIP Operation Scope"; LineNo: Integer; RoutingReferenceNo: Integer; RoutingNo: Code[20]; OperationNo: Code[10]; LegacyWIP: Boolean; Unproven: Boolean)
    begin
        TempOperations.Init();
        TempOperations."Root ID" := RootID;
        TempOperations.Scope := Scope;
        TempOperations."Prod. Order Line No." := LineNo;
        TempOperations."Routing Reference No." := RoutingReferenceNo;
        TempOperations."Routing No." := RoutingNo;
        TempOperations."Operation No." := OperationNo;
        TempOperations."Generation ID" := GenerationID;
        TempOperations."Policy Version" := 1;
        TempOperations."Has Execution" := LegacyWIP;
        TempOperations."Has Legacy WIP" := LegacyWIP;
        TempOperations."Has Unproven History" := Unproven;
        TempOperations."Evidence Code" := 'ORIGINAL-TEST';
        TempOperations.Insert(false);
        Manager.PersistCapturedOperation(TempOperations);
    end;

    local procedure CreateRoutedTransferContext(var ProductionLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    var
        Placeholder: Record "Purchase Line";
    begin
        CreateNativePurchase(Placeholder, ProductionLine, RoutingLine);
        Placeholder.Delete(false);
        RoutingLine."Operation No." := '20';
        RoutingLine."Previous Operation No." := '10';
        RoutingLine.Insert(false);
    end;

    local procedure CreateTransferContext(var ProdOrderLine: Record "Prod. Order Line"; var RoutingLine: Record "Prod. Order Routing Line")
    var
        ProductionOrder: Record "Production Order";
        Item: Record Item;
        WorkCenter: Record "Work Center";
        SourceRouting: Record "Prod. Order Routing Line";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        ProductionOrder.Status := ProductionOrder.Status::Released;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder.Insert(false);
        Manager.InitializeRoot(ProductionOrder);
        ProdOrderLine.Status := ProductionOrder.Status;
        ProdOrderLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderLine."Line No." := 10000;
        ProdOrderLine."Routing Reference No." := 70000;
        ProdOrderLine."Item No." := Item."No.";
        ProdOrderLine.Insert(false);
        RoutingLine.Status := ProductionOrder.Status;
        RoutingLine."Prod. Order No." := ProductionOrder."No.";
        RoutingLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        RoutingLine."Operation No." := '20';
        RoutingLine."Previous Operation No." := '10|15';
        RoutingLine.Type := RoutingLine.Type::"Work Center";
        RoutingLine."No." := WorkCenter."No.";
        RoutingLine."Work Center No." := WorkCenter."No.";
        RoutingLine.Insert(false);
        SourceRouting := RoutingLine;
        SourceRouting."Previous Operation No." := '';
        SourceRouting."Operation No." := '10';
        SourceRouting.Insert(false);
        SourceRouting."Operation No." := '15';
        SourceRouting.Insert(false);
    end;

    local procedure CreateTransferIdentity(TransferLine: Record "Transfer Line"; var TempDestination: Record "Subc. WIP Record Provenance" temporary)
    begin
        TempDestination.Init();
        TempDestination."Table ID" := Database::"Transfer Line";
        TempDestination."Record SystemId" := TransferLine.SystemId;
        TempDestination."Document No." := TransferLine."Document No.";
        TempDestination."Document Line No." := TransferLine."Line No.";
        TempDestination."Prod. Order No." := TransferLine."Subc. Prod. Order No.";
        TempDestination."Prod. Order Line No." := TransferLine."Subc. Prod. Order Line No.";
        TempDestination."Routing Reference No." := TransferLine."Subc. Routing Reference No.";
        TempDestination."Routing No." := TransferLine."Subc. Routing No.";
        TempDestination."Operation No." := TransferLine."Subc. Operation No.";
        TempDestination."Item No." := TransferLine."Item No.";
        TempDestination."Variant Code" := TransferLine."Variant Code";
        TempDestination."Work Center No." := TransferLine."Subc. Work Center No.";
        TempDestination."Source Operation No." := TransferLine."Prev. Operation No.";
    end;

    local procedure CreateRestrictedTransfer(var TransferLine: Record "Transfer Line")
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
        Item: Record Item;
    begin
        CreateTransferContext(ProdOrderLine, RoutingLine);
        CreateFreshTransfer(ProdOrderLine, RoutingLine, '10', TransferLine);
        TransferLine."Transfer WIP Item" := false;
        Item.Get(TransferLine."Item No.");
        TransferLine."Unit of Measure Code" := Item."Base Unit of Measure";
        TransferLine."Qty. per Unit of Measure" := 1;
        TransferLine.Quantity := 1;
        TransferLine."Quantity (Base)" := 1;
        TransferLine."Qty. to Ship" := 1;
        TransferLine."Qty. to Receive" := 1;
        TransferLine.Modify(false);
        CreateTransferIdentity(TransferLine, TempExpected);
        TempExpected."Root ID" := GetProductionRoot(ProdOrderLine);
        TempExpected."Generation ID" := GenerationID;
        TempExpected."Policy Version" := 1;
        TempExpected."Evidence State" := TempExpected."Evidence State"::LegacyWIP;
        TempExpected."Evidence Code" := 'ORIGINAL-TEST';
        TempExpected.Insert(false);
        Manager.PersistCapturedRecord(TempExpected);
        CompleteCapture(TempExpected);
    end;

    local procedure CreatePurchaseCreationContext(var PurchaseHeader: Record "Purchase Header"; PreviousOperationNo: Code[10]; RestrictedPredecessor: Boolean; EvidenceState: Enum "Subc. WIP Evidence State")
    var
        TempExpected: Record "Subc. WIP Record Provenance" temporary;
        PurchaseLine: Record "Purchase Line";
        ProdOrderLine: Record "Prod. Order Line";
        RoutingLine: Record "Prod. Order Routing Line";
    begin
        CreateNativePurchase(PurchaseLine, ProdOrderLine, RoutingLine);
        RoutingLine."Transfer WIP Item" := true;
        RoutingLine."Previous Operation No." := PreviousOperationNo;
        RoutingLine.Modify(false);
        CreateOperation(GetProductionRoot(ProdOrderLine), TempOperations.Scope::Exact, ProdOrderLine."Line No.",
            ProdOrderLine."Routing Reference No.", ProdOrderLine."Routing No.", '05', RestrictedPredecessor, false);
        TempExpected."Table ID" := Database::"Purchase Line";
        TempExpected."Record SystemId" := PurchaseLine.SystemId;
        TempExpected."Document Type" := PurchaseLine."Document Type".AsInteger();
        TempExpected."Document No." := PurchaseLine."Document No.";
        TempExpected."Document Line No." := PurchaseLine."Line No.";
        TempExpected."Prod. Order No." := PurchaseLine."Prod. Order No.";
        TempExpected."Prod. Order Line No." := PurchaseLine."Prod. Order Line No.";
        TempExpected."Routing Reference No." := PurchaseLine."Routing Reference No.";
        TempExpected."Routing No." := PurchaseLine."Routing No.";
        TempExpected."Operation No." := PurchaseLine."Operation No.";
        TempExpected."Item No." := PurchaseLine."No.";
        TempExpected."Work Center No." := PurchaseLine."Work Center No.";
        TempExpected."Root ID" := GetProductionRoot(ProdOrderLine);
        TempExpected."Evidence State" := EvidenceState;
        TempExpected."Evidence Code" := 'ORIGINAL-TEST';
        TempExpected."Generation ID" := GenerationID;
        TempExpected."Policy Version" := 1;
        TempExpected.Insert(false);
        Manager.PersistCapturedRecord(TempExpected);
        CompleteCapture(TempExpected);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeader.SetRecFilter();
    end;

    local procedure EnableNativeReports()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        TransferHeader: Record "Transfer Header";
    begin
        ManufacturingSetup.Get();
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        ManufacturingSetup."Legacy Subcontracting" := false;
        ManufacturingSetup.Modify(false);
        InitialTransferCount := TransferHeader.Count();
    end;

    local procedure VerifyCreationUnchanged(PurchaseHeader: Record "Purchase Header")
    var
        TransferHeader: Record "Transfer Header";
        PurchaseLine: Record "Purchase Line";
    begin
        Assert.AreEqual(InitialTransferCount, TransferHeader.Count(), 'No transfer may be inserted before preflight.');
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        Assert.AreEqual(1, PurchaseLine.Count(), 'Source purchase lines must not be changed.');
        VerifyNoNativeBalances();
        LibrarySetupStorage.Restore();
    end;

    local procedure CreateWarehouseShipment(TransferLine: Record "Transfer Line"; var WarehouseLine: Record "Warehouse Shipment Line"; var UnrelatedLine: Record "Warehouse Shipment Line")
    var
        WarehouseHeader: Record "Warehouse Shipment Header";
        UnrelatedTransferHeader: Record "Transfer Header";
        UnrelatedTransferLine: Record "Transfer Line";
    begin
        WarehouseHeader."No." := LibraryUtility.GenerateGUID();
        WarehouseHeader.Insert(false);
        WarehouseLine."No." := WarehouseHeader."No.";
        WarehouseLine."Line No." := 10000;
        WarehouseLine."Source Type" := Database::"Transfer Line";
        WarehouseLine."Source No." := TransferLine."Document No.";
        WarehouseLine."Source Line No." := TransferLine."Line No.";
        WarehouseLine."Qty. to Ship" := 1;
        WarehouseLine.Insert(false);
        UnrelatedTransferHeader."No." := LibraryUtility.GenerateGUID();
        UnrelatedTransferHeader.Insert(false);
        UnrelatedTransferLine."Document No." := UnrelatedTransferHeader."No.";
        UnrelatedTransferLine."Line No." := 10000;
        UnrelatedTransferLine."Item No." := TransferLine."Item No.";
        UnrelatedTransferLine.Insert(false);
        UnrelatedLine."No." := WarehouseLine."No.";
        UnrelatedLine."Line No." := 20000;
        UnrelatedLine."Source Type" := Database::"Transfer Line";
        UnrelatedLine."Source No." := UnrelatedTransferLine."Document No.";
        UnrelatedLine."Source Line No." := UnrelatedTransferLine."Line No.";
        UnrelatedLine."Qty. to Ship" := 1;
        UnrelatedLine.Insert(false);
        WarehouseLine.SetRange("No.", WarehouseLine."No.");
    end;

    local procedure VerifyTransferUnchanged(Original: Record "Transfer Line"; ExpectedStatus: Option Open,Released)
    var
        TransferLine: Record "Transfer Line";
        TransferHeader: Record "Transfer Header";
    begin
        TransferLine.GetBySystemId(Original.SystemId);
        TransferHeader.Get(Original."Document No.");
        Assert.AreEqual(ExpectedStatus, TransferHeader.Status, 'Posting must not change header status.');
        Assert.AreEqual(Original.Quantity, TransferLine.Quantity, 'Quantity must not change.');
        Assert.AreEqual(Original."Quantity Shipped", TransferLine."Quantity Shipped", 'No shipment may post.');
        Assert.AreEqual(Original."Quantity Received", TransferLine."Quantity Received", 'No receipt may post.');
        VerifyNoNativeBalances();
    end;

    local procedure VerifyNoNativeBalances()
    var
        Ledger: Record "Subcontractor WIP Ledger Entry";
    begin
        Assert.AreEqual(InitialWIPCount, Ledger.Count(), 'No native WIP balance may be manufactured.');
    end;

    local procedure VerifyWarehouseShipmentUnchanged(WarehouseLine: Record "Warehouse Shipment Line"; UnrelatedLine: Record "Warehouse Shipment Line")
    begin
        WarehouseLine.Get(WarehouseLine."No.", WarehouseLine."Line No.");
        UnrelatedLine.Get(UnrelatedLine."No.", UnrelatedLine."Line No.");
        Assert.AreEqual(1, WarehouseLine."Qty. to Ship", 'Selected line must remain unposted.');
        Assert.AreEqual(1, UnrelatedLine."Qty. to Ship", 'Unrelated source must remain unchanged.');
    end;

    local procedure CreateTransferShipment(TransferLine: Record "Transfer Line"; var Shipment: Record "Transfer Shipment Line"; var TempDestination: Record "Subc. WIP Record Provenance" temporary)
    var
        ShipmentHeader: Record "Transfer Shipment Header";
    begin
        // Seed the posted destination before inheritance; current posting rejects a restricted source.
        ShipmentHeader."No." := LibraryUtility.GenerateGUID();
        ShipmentHeader.Insert(false);
        Shipment."Document No." := ShipmentHeader."No.";
        Shipment."Line No." := TransferLine."Line No.";
        Shipment."Item No." := TransferLine."Item No.";
        Shipment."Variant Code" := TransferLine."Variant Code";
        Shipment."Subc. Prod. Order No." := TransferLine."Subc. Prod. Order No.";
        Shipment."Subc. Prod. Order Line No." := TransferLine."Subc. Prod. Order Line No.";
        Shipment."Subc. Routing Reference No." := TransferLine."Subc. Routing Reference No.";
        Shipment."Subc. Routing No." := TransferLine."Subc. Routing No.";
        Shipment."Subc. Operation No." := TransferLine."Subc. Operation No.";
        Shipment."Subc. Work Center No." := TransferLine."Subc. Work Center No.";
        Shipment.Insert(false);
        CreateTransferIdentity(TransferLine, TempDestination);
        TempDestination."Table ID" := Database::"Transfer Shipment Line";
        TempDestination."Record SystemId" := Shipment.SystemId;
        TempDestination."Document No." := Shipment."Document No.";
        TempDestination."Source Operation No." := '';
    end;

    local procedure GetProductionRoot(ProdOrderLine: Record "Prod. Order Line"): Guid
    var
        ProductionOrder: Record "Production Order";
    begin
        ProductionOrder.Get(ProdOrderLine.Status, ProdOrderLine."Prod. Order No.");
        exit(ProductionOrder."Subc. WIP Provenance Root");
    end;

    local procedure VerifyCapturing()
    var
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get('');
        Assert.AreEqual(GenerationID, Setup."Generation ID", 'Generation must survive a rejected transition.');
        Assert.AreEqual(Setup.State::Capturing, Setup.State, 'Verification failure must not complete capture.');
        Assert.AreEqual(0DT, Setup."Completed At", 'No success time may be written.');
    end;

    local procedure VerifyCertificateAbsent(Expected: Record "Subc. WIP Record Provenance")
    var
        Actual: Record "Subc. WIP Record Provenance";
    begin
        Assert.IsFalse(Actual.Get(Expected."Table ID", Expected."Record SystemId"), 'Rejected capture must not insert.');
    end;

    local procedure VerifyCertifiedTransferSource(RecordSystemId: Guid; SourceOperationNo: Code[10])
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Certificate.Get(Database::"Transfer Line", RecordSystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'The stored Native certificate must survive a rejected change.');
        Assert.AreEqual(SourceOperationNo, Certificate."Source Operation No.", 'The certified source must not follow later record mutation.');
    end;

    local procedure VerifyPhysicalBufferError()
    begin
        Assert.IsTrue(StrPos(GetLastErrorCallStack(), 'RequireTemporary') > 0, 'The temporary-buffer guard must reject the physical record.');
        VerifyInvariantError();
    end;

    local procedure VerifyInvariantError()
    begin
        Assert.IsTrue(StrPos(GetLastErrorCallStack(), 'RaiseInvariantError') > 0, 'The provenance invariant must reject the request.');
        VerifyError('An error has occurred');
    end;

    local procedure VerifyError(Message: Text)
    begin
        Assert.ExpectedError(Message);
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyEvidence(Expected: Record "Subc. WIP Record Provenance"; State: Enum "Subc. WIP Evidence State")
    var
        Actual: Record "Subc. WIP Record Provenance";
    begin
        Actual.Get(Expected."Table ID", Expected."Record SystemId");
        Assert.AreEqual(State, Actual."Evidence State", 'Evidence must not be promoted.');
        Assert.AreEqual(Expected."Evidence Code", Actual."Evidence Code", 'Captured reason must survive.');
    end;

    local procedure VerifyFreshDraft(PurchaseLine: Record "Purchase Line")
    var
        Actual: Record "Subc. WIP Record Provenance";
    begin
        Actual.Get(Database::"Purchase Line", PurchaseLine.SystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::Unproven, Actual."Evidence State", 'Insertion alone is not Native.');
        Assert.AreEqual('FRESH-DRAFT', Actual."Evidence Code", 'Only a real post-insert produces the provisional marker.');
    end;

    local procedure VerifyFreshTransfer(TransferLine: Record "Transfer Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Certificate.Get(Database::"Transfer Line", TransferLine.SystemId);
        Assert.AreEqual("Subc. WIP Evidence State"::Unproven, Certificate."Evidence State", 'A rejected producer must not finalize Native.');
        Assert.AreEqual('FRESH-DRAFT', Certificate."Evidence Code", 'The actual insertion marker must survive.');
        Assert.IsTrue(IsNullGuid(Certificate."Root ID"), 'No Native root can be stamped by a rejected producer.');
    end;

    local procedure VerifyInherited(Original: Record "Subc. WIP Record Provenance"; Actual: Record "Subc. WIP Record Provenance")
    begin
        Assert.AreEqual(Original."Evidence State", Actual."Evidence State", 'Restricted ancestry must survive.');
        Assert.AreEqual(Original."Table ID", Actual."Parent Table ID", 'Parent table must survive.');
        Assert.AreEqual(Original."Record SystemId", Actual."Parent SystemId", 'Exact parent incarnation must survive.');
        Assert.AreEqual(Original."Root ID", Actual."Root ID", 'Lineage root must survive.');
    end;

    local procedure VerifyNative(Certificate: Record "Subc. WIP Record Provenance"; OriginalCertificateSystemId: Guid)
    begin
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'Trusted new work must be Native.');
        Assert.AreEqual('NATIVE-PURCHASE', Certificate."Evidence Code", 'Only the typed producer finalizes Native.');
        Assert.IsFalse(IsNullGuid(Certificate."Root ID"), 'Native manufacturing work needs its actual root.');
        Assert.AreEqual(OriginalCertificateSystemId, Certificate.SystemId, 'Finalization must preserve the certificate row identity.');
    end;

    local procedure VerifyNativeTransfer(TransferLine: Record "Transfer Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Assert.IsTrue(Manager.TryGetCertificate(Database::"Transfer Line", TransferLine.SystemId, Certificate), 'A valid transfer certificate must be readable.');
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'A coherent fresh producer must be Native.');
        Assert.AreEqual('NATIVE-TRANSFER', Certificate."Evidence Code", 'Only the typed transfer producer finalizes Native.');
        Assert.IsFalse(IsNullGuid(Certificate."Root ID"), 'Native transfer work must retain its actual production root.');
        Assert.AreEqual(TransferLine."Prev. Operation No.", Certificate."Source Operation No.", 'Certification must freeze the actual selected source.');
        Manager.AssertRecordCanOperate(Database::"Transfer Line", TransferLine.SystemId, 'native transfer');
    end;

    local procedure VerifyOperationRestriction(RootID: Guid; RoutingNo: Code[20])
    var
        Actual: Record "Subc. WIP Operation State";
    begin
        Actual.Get(RootID, Actual.Scope::Exact, 10000, 70000, RoutingNo, '10');
        Assert.IsTrue(Actual."Has Legacy WIP", 'The tombstone cannot lose its original restriction.');
        Assert.IsTrue(Actual."Has Execution", 'The tombstone cannot lose execution.');
    end;

    local procedure VerifyOrdinaryAndUnused(RootID: Guid)
    var
        State: Record "Subc. WIP Operation State";
    begin
        State.Get(RootID, State.Scope::Exact, 10000, 70000, '', '10');
        Assert.IsTrue(State."Has Legacy Non-WIP", 'Ordinary history must remain ordinary.');
        Assert.IsFalse(State."Has Legacy WIP", 'Ordinary history is not WIP execution.');
        State.Get(RootID, State.Scope::Exact, 10000, 70000, '', '20');
        Assert.IsTrue(State."Unused Capability at Capture", 'Unused capability must survive.');
        Assert.IsFalse(State."Has Execution", 'Capability alone must not become execution.');
    end;

    local procedure VerifyPersistedRoot(Original: Record "Production Order")
    var
        Current: Record "Production Order";
    begin
        Current.GetBySystemId(Original.SystemId);
        Assert.AreEqual(Original."Subc. WIP Provenance Root", Current."Subc. WIP Provenance Root", 'Read-only rejection must not change lineage.');
    end;

    local procedure VerifyRoots(OriginalRoot: Guid; Destination: Record "Production Order"; Replacement: Record "Production Order")
    begin
        Assert.AreEqual(OriginalRoot, Destination."Subc. WIP Provenance Root", 'Status transfer must preserve lineage.');
        Assert.AreNotEqual(OriginalRoot, Replacement."Subc. WIP Provenance Root", 'Number reuse must create fresh lineage.');
        Assert.IsFalse(IsNullGuid(Replacement."Subc. WIP Provenance Root"), 'A fresh root is required.');
    end;

    local procedure VerifySingleCertificate(var Actual: Record "Subc. WIP Record Provenance"; FirstSystemId: Guid)
    begin
        Assert.AreEqual(1, Actual.Count(), 'Equal persistence must not duplicate.');
        Assert.AreEqual(FirstSystemId, Actual.SystemId, 'Equal persistence must not replace.');
    end;

    local procedure VerifyTransferShipmentSource(TransferLine: Record "Transfer Line"; Certificate: Record "Subc. WIP Record Provenance")
    begin
        Assert.AreEqual("Subc. WIP Evidence State"::Native, Certificate."Evidence State", 'Posted inheritance must retain Native ancestry.');
        Assert.AreEqual(Database::"Transfer Line", Certificate."Parent Table ID", 'Posted inheritance must retain the actual source table.');
        Assert.AreEqual(TransferLine.SystemId, Certificate."Parent SystemId", 'Posted inheritance must retain the exact source incarnation.');
        Assert.AreEqual(TransferLine."Prev. Operation No.", Certificate."Source Operation No.", 'An unavailable posted field must not erase the retained source.');
    end;

    [EventSubscriber(ObjectType::Table, Database::"Subc. WIP Status Transfer", OnAfterInsertEvent, '', false, false)]
    local procedure ReenterAfterStatusDestinationRegistered(var Rec: Record "Subc. WIP Status Transfer"; RunTrigger: Boolean)
    var
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        if not IsNullGuid(DiscardSourceID) and (Rec."Source ID" = DiscardSourceID) then begin
            Clear(DiscardSourceID);
            Rec.Delete();
            exit;
        end;
        if IsNullGuid(ReentrySourceID) or (Rec."Source ID" <> ReentrySourceID) then
            exit;
        Clear(ReentrySourceID);
        StatusManagement.SetPostingInfo(NestedProductionOrder.Status::Finished, WorkDate(), false);
        StatusManagement.TransProdOrder(NestedProductionOrder);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnAfterSetTimeAndQuantityOmItemJnlLine, '', false, false)]
    local procedure ChangeActualPreparedOutput(var ItemJournalLine: Record "Item Journal Line")
    begin
        if (ItemJournalLine."Item No." <> PreparedItemNo) or (ItemJournalLine."Operation No." <> PreparedOperationNo) then
            exit;
        PreparedCallbackCalls += 1;
        ItemJournalLine."Operation No." := PreparedTargetOperationNo;
        if PreparedCorrection then
            ItemJournalLine.Correction := true;
        if PreparedZeroOutput then begin
            ItemJournalLine.Validate("Output Quantity", 0);
            ItemJournalLine.Validate("Setup Time", 0);
            ItemJournalLine.Validate("Run Time", 0);
        end;
        if PreparedChangeQuantity then
            ItemJournalLine.Validate("Output Quantity", PreparedQuantity);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnAfterUpdateGlobalDim, '', false, false)]
    local procedure ObservePreparedDimensions(var ItemJournalLine: Record "Item Journal Line")
    begin
        if ItemJournalLine."Item No." = PreparedItemNo then
            PreparedDimensionCalls += 1;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnBeforeFlushProdOrderProcessProdOrderRtngLine, '', false, false)]
    local procedure HandleActualRouting(var ProdOrderLine: Record "Prod. Order Line"; var IsHandled: Boolean)
    begin
        if PreparedHandleRouting and (ProdOrderLine."Item No." = PreparedItemNo) then begin
            HandledRoutingCalls += 1;
            IsHandled := true;
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnBeforeRunWithCheck, '', false, false)]
    local procedure ObserveJournalSender(var Sender: Codeunit "Item Jnl.-Post Line"; var ItemJournalLine: Record "Item Journal Line"; CalledFromAdjustment: Boolean; CalledFromInvtPutawayPick: Boolean; CalledFromApplicationWorksheet: Boolean; PostponeReservationHandling: Boolean; var IsHandled: Boolean)
    begin
        ObservedJournal := ItemJournalLine;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Item Jnl.-Post Line", OnRunWithCheckOnAfterRetrieveItemTracking, '', false, false)]
    local procedure StopAfterJournalGuards(var ItemJournalLine: Record "Item Journal Line"; var TempTrackingSpecification: Record "Tracking Specification"; var TrackingSpecExists: Boolean; PostponeReservationHandling: Boolean)
    begin
        if (ItemJournalLine."Order Type" = ItemJournalLine."Order Type"::Transfer) and
           (ItemJournalLine."Order No." = ObservedTransferNo)
        then begin
            ObservedJournal := ItemJournalLine;
            Error(JournalBoundaryReachedErr);
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnAfterChangeStatusOnProdOrder, '', false, false)]
    local procedure SuppressStatusCommit(var ToProdOrder: Record "Production Order"; var SuppressCommit: Boolean)
    begin
        ObservedProductionOrder := ToProdOrder;
        SuppressCommit := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Req. Wksh.-Make Order", OnBeforeInsertPurchOrderLine, '', false, false)]
    local procedure HideWorksheetProgress(var HideProgressWindow: Boolean)
    begin
        HideProgressWindow := true;
    end;

    [RequestPageHandler]
    procedure CopyProductionRequest(var RequestPage: TestRequestPage "Copy Production Order Document")
    begin
        RequestPage.Status.SetValue("Production Order Status"::"Firm Planned");
        RequestPage.DocumentNo.SetValue(LibraryVariableStorage.DequeueText());
        RequestPage.IncludeHeader.SetValue(true);
        RequestPage.OK().Invoke();
    end;

    var
        TempOperations: Record "Subc. WIP Operation State" temporary;
        ObservedJournal: Record "Item Journal Line";
        ObservedProductionOrder: Record "Production Order";
        NestedProductionOrder: Record "Production Order";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryUtility: Codeunit "Library - Utility";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        ObservedCopySourceNo: Code[20];
        CopyPreflightCount: Integer;
        ObservedTransferNo: Code[20];
        ReentrySourceID: Guid;
        DiscardSourceID: Guid;
        PreparedItemNo: Code[20];
        PreparedOperationNo: Code[10];
        PreparedTargetOperationNo: Code[10];
        PreparedCorrection: Boolean;
        PreparedZeroOutput: Boolean;
        PreparedChangeQuantity: Boolean;
        PreparedHandleRouting: Boolean;
        PreparedQuantity: Decimal;
        PreparedCallbackCalls: Integer;
        PreparedDimensionCalls: Integer;
        HandledRoutingCalls: Integer;
        JournalBoundaryReachedErr: Label 'Transfer journal passed early guards.';
        ContactAdministratorErr: Label 'Contact your %1 administrator', Comment = '%1 = configured product name';
        GenerationID: Guid;
        InitialWIPCount: Integer;
        InitialTransferCount: Integer;
}
#endif
