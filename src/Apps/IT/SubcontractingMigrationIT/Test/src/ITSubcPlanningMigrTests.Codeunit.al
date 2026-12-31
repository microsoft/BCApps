#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration.Test;

using Microsoft.Assembly.Document;
using Microsoft.Finance.Currency;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.Subcontracting.Migration;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Warehouse.Structure;

// [FEATURE] [Subcontracting] [Italy] Migration of component supply methods and planning worksheets
codeunit 149959 "IT Subc. Planning Migr. Tests"
{
    Subtype = Test;
    EventSubscriberInstance = Manual;
    TestPermissions = Disabled;
    TestType = IntegrationTest;
    RequiredTestIsolation = Function;
    ObsoleteState = Pending;
    ObsoleteReason = 'The legacy subcontracting feature is being deprecated.';
    ObsoleteTag = '30.0';

    [Test]
    procedure EmptyDestinationsPassPublicPrecheckWithoutWrites()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Deterministic legacy component semantics need no prior conversion.
        Initialize();

        // [GIVEN] Component C with empty destination fields and an exact production reference.
        CreateProductionScenario(true);
        CreatePlanningComponent();

        // [WHEN] The public read-only precheck runs.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Neither component nor setup was converted.
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure ProcurementTrueOverridesConflictingMethodProspectively()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A populated destination cannot replace legacy procurement evidence.
        Initialize();

        // [GIVEN] Component C has a conflicting populated destination.
        CreateProductionScenario(true);
        ProdOrderComponent."Component Supply Method" := "Component Supply Method"::"Transfer to Vendor";
        ProdOrderComponent.Modify(false);
        CreatePlanningComponent();

        // [WHEN] Resolution and public precheck run without conversion.
        Assert.IsTrue(Migration.TryResolveExpectedProdOrderComponent(
            ProdOrderComponent, ExpectedMethod, ExpectedLocation, ExpectedBin), 'Legacy evidence must resolve.');
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] The prospective method is legacy-derived, but the persisted method is unchanged.
        VerifyExpected("Component Supply Method"::"Consignment at Vendor");
        VerifyUnchanged("Component Supply Method"::"Transfer to Vendor");
    end;

    [Test]
    procedure ProcurementFalseOverridesConflictingMethodProspectively()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Procurement false maps to transfer even with a populated destination.
        Initialize();

        // [GIVEN] Component C has a conflicting consignment method.
        CreateProductionScenario(false);
        ProdOrderComponent."Component Supply Method" := "Component Supply Method"::"Consignment at Vendor";
        ProdOrderComponent.Modify(false);
        CreatePlanningComponent();

        // [WHEN] Resolution and precheck run.
        Assert.IsTrue(Migration.TryResolveExpectedProdOrderComponent(
            ProdOrderComponent, ExpectedMethod, ExpectedLocation, ExpectedBin), 'Legacy evidence must resolve.');
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Legacy semantics resolve without overwriting the destination.
        VerifyExpected("Component Supply Method"::"Transfer to Vendor");
        VerifyUnchanged("Component Supply Method"::"Consignment at Vendor");
    end;

    [Test]
    procedure MissingRequiredPlanningEvidenceBlocksBeforeWrites()
    var
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Required active planning semantics cannot use a destination as evidence.
        Initialize();

        // [GIVEN] Planning component C refers to production whose required routing is missing.
        CreateProductionScenario(true);
        LibraryWarehouse.CreateLocation(Location);
        ProdOrderComponent."Original Location" := Location.Code;
        ProdOrderComponent.Modify(false);
        CreatePlanningComponent();
        ProdOrderRoutingLine.Delete(false);

        // [WHEN] The shared precheck runs.
        Commit();
        asserterror LegacySubcFeatureHandler.CheckCanDisableLegacySubcontracting();

        // [THEN] The actionable full worksheet/component identity is reported and legacy remains enabled.
        VerifyPlanningError();
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure ConflictingRequiredPlanningEvidenceBlocksBeforeWrites()
    var
        OtherRoutingLine: Record "Prod. Order Routing Line";
        OtherWorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Conflicting legacy operations are not resolved arbitrarily.
        Initialize();

        // [GIVEN] Component C matches operations with opposite procurement methods.
        CreateProductionScenario(true);
        CreatePlanningComponent();
        CreateWorkCenter(OtherWorkCenter, false);
        OtherRoutingLine := ProdOrderRoutingLine;
        OtherRoutingLine."Operation No." := '20';
        OtherRoutingLine."No." := OtherWorkCenter."No.";
        OtherRoutingLine.Insert(false);

        // [WHEN] The shared precheck runs.
        Commit();
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Ambiguity fails before any write.
        VerifyPlanningError();
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure OwnWorksheetRoutingIgnoresOtherWorksheet()
    var
        OtherRoutingLine: Record "Planning Routing Line";
        OtherWorkCenter: Record "Work Center";
        OtherRequisitionLine: Record "Requisition Line";
        OtherTemplate: Record "Req. Wksh. Template";
        OtherBatch: Record "Requisition Wksh. Name";
        OtherRoutingLink: Record "Routing Link";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Fallback uses the exact template, batch, worksheet line and link.
        Initialize();

        // [GIVEN] C has its own routing plus a conflicting operation on another worksheet line.
        CreateProductionScenario(true);
        CreatePlanningComponent();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::" ";
        PlanningComponent.Modify(false);
        CreatePlanningRouting();
        CreateWorkCenter(OtherWorkCenter, false);
        LibraryPlanning.CreateRequisitionLine(OtherRequisitionLine,
            PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name");
        OtherRoutingLine := PlanningRoutingLine;
        OtherRoutingLine."Worksheet Line No." := OtherRequisitionLine."Line No.";
        OtherRoutingLine."No." := OtherWorkCenter."No.";
        OtherRoutingLine.Insert(false);

        LibraryPlanning.CreateRequisitionWkshName(OtherBatch, PlanningComponent."Worksheet Template Name");
        LibraryPlanning.CreateRequisitionLine(OtherRequisitionLine,
            PlanningComponent."Worksheet Template Name", OtherBatch.Name);
        OtherRoutingLine := PlanningRoutingLine;
        OtherRoutingLine."Worksheet Batch Name" := OtherBatch.Name;
        OtherRoutingLine."Worksheet Line No." := OtherRequisitionLine."Line No.";
        OtherRoutingLine."No." := OtherWorkCenter."No.";
        OtherRoutingLine.Insert(false);

        OtherTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(OtherTemplate.Name));
        OtherTemplate.Type := OtherTemplate.Type::Planning;
        OtherTemplate.Insert(false);
        LibraryPlanning.CreateRequisitionWkshName(OtherBatch, OtherTemplate.Name);
        LibraryPlanning.CreateRequisitionLine(OtherRequisitionLine, OtherTemplate.Name, OtherBatch.Name);
        OtherRoutingLine := PlanningRoutingLine;
        OtherRoutingLine."Worksheet Template Name" := OtherTemplate.Name;
        OtherRoutingLine."Worksheet Batch Name" := OtherBatch.Name;
        OtherRoutingLine."Worksheet Line No." := OtherRequisitionLine."Line No.";
        OtherRoutingLine."No." := OtherWorkCenter."No.";
        OtherRoutingLine.Insert(false);

        LibraryManufacturing.CreateRoutingLink(OtherRoutingLink);
        OtherRoutingLine := PlanningRoutingLine;
        OtherRoutingLine."Operation No." := '20';
        OtherRoutingLine."Routing Link Code" := OtherRoutingLink.Code;
        OtherRoutingLine."No." := OtherWorkCenter."No.";
        OtherRoutingLine.Insert(false);

        // [WHEN] The public precheck runs.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Only the exact worksheet's consistent evidence is used, without writes.
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure FamilyRoutingReferenceIsNotProductionLineNumber()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The component key uses the production line, not the routing reference.
        Initialize();

        // [GIVEN] C belongs to line 10000 with routing reference 70000.
        CreateProductionScenario(true);
        CreatePlanningComponent();

        // [WHEN] The public precheck resolves the exact component.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] The family-style reference is accepted without converting either component.
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure AssemblyCoincidentProductionKeyCannotSupplyEvidence()
    var
        OtherRoutingLine: Record "Planning Routing Line";
        OtherWorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Assembly never borrows semantics from a coincident production identity.
        Initialize();

        // [GIVEN] Assembly C has conflicting own legacy operations and a resolvable coincident production identity.
        CreateProductionScenarioWithStatus(true, "Production Order Status"::Planned);
        CreatePlanningComponent();
        CreateCoincidentAssembly();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::Assembly;
        PlanningComponent.Modify(false);
        CreatePlanningRouting();
        CreateWorkCenter(OtherWorkCenter, false);
        OtherRoutingLine := PlanningRoutingLine;
        OtherRoutingLine."Operation No." := '20';
        OtherRoutingLine."No." := OtherWorkCenter."No.";
        OtherRoutingLine.Insert(false);

        // [WHEN] Required semantics are checked.
        Commit();
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] The unrelated production row cannot make this check pass.
        VerifyPlanningError();
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure PassiveUnresolvedEmptyMethodRemainsEmpty()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Unresolved passive Empty is a preserved value, not a wildcard.
        Initialize();

        // [GIVEN] Passive component C has no resolvable operation and an Empty method.
        CreateProductionScenario(true);
        ProdOrderRoutingLine.Delete(false);

        // [WHEN] The direct helper migrates its scoped capture.
        Migration.MigrateProdOrderComponentSupplyMethods();

        // [THEN] C remains Empty.
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", 10000, 10000);
        Assert.AreEqual("Component Supply Method"::Empty, ProdOrderComponent."Component Supply Method", 'Passive Empty must be preserved.');
    end;

    [Test]
    procedure PassiveUnresolvedPopulatedMethodRemainsUnchanged()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A passive unresolved populated method is also preserved.
        Initialize();

        // [GIVEN] Passive C has no resolvable operation and a populated original method.
        CreateProductionScenario(true);
        ProdOrderRoutingLine.Delete(false);
        ProdOrderComponent."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        ProdOrderComponent.Modify(false);

        // [WHEN] The direct helper migrates its scoped capture.
        Migration.MigrateProdOrderComponentSupplyMethods();

        // [THEN] The captured original method is retained.
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", 10000, 10000);
        Assert.AreEqual("Component Supply Method"::"Vendor-Supplied", ProdOrderComponent."Component Supply Method", 'Passive method must be preserved.');
    end;

    [Test]
    procedure ResolverClearsOutputsAfterFailedResolution()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A failed call cannot leak a prior result or stale vendor cache.
        Initialize();

        // [GIVEN] C initially resolves.
        CreateProductionScenario(true);
        SetOriginalLocationAndBin();
        Assert.IsTrue(Migration.TryResolveExpectedProdOrderComponent(
            ProdOrderComponent, ExpectedMethod, ExpectedLocation, ExpectedBin), 'Initial evidence must resolve.');
        ProdOrderRoutingLine.Delete(false);

        // [WHEN] Resolution is repeated after evidence disappears.
        Assert.IsFalse(Migration.TryResolveExpectedProdOrderComponent(
            ProdOrderComponent, ExpectedMethod, ExpectedLocation, ExpectedBin), 'Missing evidence must not resolve.');

        // [THEN] Every output has been cleared.
        VerifyClearedOutputs();
    end;

    [Test]
    procedure OriginalBinIsPreservedOnlyAtProvenOriginalLocation()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A captured new bin is preserved, never inferred from location defaults.
        Initialize();

        // [GIVEN] C has a legacy original location and a bin captured at that same location.
        CreateProductionScenario(true);
        SetOriginalLocationAndBin();

        // [WHEN] The prospective resolver reads original evidence.
        Assert.IsTrue(Migration.TryResolveExpectedProdOrderComponent(
            ProdOrderComponent, ExpectedMethod, ExpectedLocation, ExpectedBin), 'Original evidence must resolve.');

        // [THEN] The captured location and bin are returned without any write.
        Assert.AreEqual(ProdOrderComponent."Original Location", ExpectedLocation, 'Legacy location is authoritative.');
        Assert.AreEqual(ProdOrderComponent."Subc. Orig. Bin Code", ExpectedBin, 'Captured bin must be retained.');
    end;

    [Test]
    procedure BlankLegacyOriginalLocationOverwritesPopulatedDestination()
    var
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A valid blank mapped location is authoritative over a populated destination.
        Initialize();

        // [GIVEN] C has a blank legacy original location and a conflicting new original location.
        CreateProductionScenario(true);
        LibraryWarehouse.CreateLocation(Location);
        ProdOrderComponent."Subc. Original Location Code" := Location.Code;
        ProdOrderComponent.Modify(false);

        // [WHEN] The scoped component-location phase consumes its frozen expectation.
        Migration.MigrateProdOrderComponents();

        // [THEN] Blank is mapped, rather than treated as permission to preserve a conflicting value.
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", 10000, 10000);
        Assert.AreEqual('', ProdOrderComponent."Subc. Original Location Code", 'Valid blank legacy locations must overwrite.');
    end;

    [Test]
    procedure CorruptedDerivedMethodFailsFrozenExpectation()
    var
        PlanningTests: Codeunit "IT Subc. Planning Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A wrong derived value cannot verify against itself after conversion.
        Initialize();

        // [GIVEN] C has a resolvable method and a subscriber corrupts that method after its write.
        CreateProductionScenario(true);
        PlanningTests.SetCorruption(ProdOrderComponent."Prod. Order No.", false);
        BindSubscription(PlanningTests);

        // [WHEN] The direct helper converts and verifies against its pre-write capture.
        Commit();
        asserterror Migration.MigrateProdOrderComponentSupplyMethods();

        // [THEN] Counts still match, but the immutable derived expectation rejects the corruption.
        VerifySnapshotError('Component Supply Method', 'Mapped');
        UnbindSubscription(PlanningTests);
    end;

    [Test]
    procedure CorruptedPreservedDescriptionFailsOriginalSnapshot()
    var
        PlanningTests: Codeunit "IT Subc. Planning Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Unmapped fields are checked against the original, not the written record.
        Initialize();

        // [GIVEN] C has a resolvable method and a subscriber changes a protected description.
        CreateProductionScenario(true);
        PlanningTests.SetCorruption(ProdOrderComponent."Prod. Order No.", true);
        BindSubscription(PlanningTests);

        // [WHEN] Conversion writes the mapped method.
        Commit();
        asserterror Migration.MigrateProdOrderComponentSupplyMethods();

        // [THEN] Original protected data, not a post-write snapshot, is the verification authority.
        VerifySnapshotError('Description', 'Preserved');
        UnbindSubscription(PlanningTests);
    end;

    [Test]
    procedure CorruptedPassiveEmptyFailsPreservedDisposition()
    var
        PassiveComponent: Record "Prod. Order Component";
        PlanningTests: Codeunit "IT Subc. Planning Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A captured passive Empty cannot become an arbitrary method after capture.
        Initialize();

        // [GIVEN] Passive C is unresolved; converting C2 triggers corruption of C's Empty method.
        CreateProductionScenario(true);
        ProdOrderRoutingLine.Delete(false);
        PassiveComponent := ProdOrderComponent;
        Clear(ProdOrderComponent);
        Clear(ProdOrderRoutingLine);
        CreateProductionScenario(true);
        PlanningTests.SetPassiveCorruption(ProdOrderComponent."Prod. Order No.", PassiveComponent."Prod. Order No.");
        BindSubscription(PlanningTests);

        // [WHEN] The scoped phase converts C2 and verifies both captured components.
        Commit();
        asserterror Migration.MigrateProdOrderComponentSupplyMethods();

        // [THEN] Even Empty has a fixed original expectation.
        VerifySnapshotError('Component Supply Method', 'Preserved');
        UnbindSubscription(PlanningTests);
    end;

    [Test]
    procedure DirectMigrationRejectsAuthoritativelyDisabledSetup()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A direct call cannot migrate after legacy was already disabled.
        Initialize();

        // [GIVEN] C exists but the authoritative setup is no longer enabled.
        CreateProductionScenario(true);
        ManufacturingSetup.Get();
        ManufacturingSetup."Legacy Subcontracting" := false;
        ManufacturingSetup.Modify(false);

        // [WHEN] Migration rereads setup under its own locks.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Conversion is rejected before any destination write.
        Assert.ExpectedError('Legacy Subcontracting is already disabled');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure BlankVendorAndPurchaseLocationsDoNotBlockPrecheck()
    var
        Vendor: Record Vendor;
        PurchaseHeader: Record "Purchase Header";
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary blank legacy locations are not setup locations to validate.
        Initialize();

        // [GIVEN] V and P have blank legacy and new subcontracting locations.
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        Assert.IsFalse(Location.Get(''), 'The blank-location control requires no blank-key Location record.');

        // [WHEN] The shared public assertion validates setup locations.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Blank values remain untouched and legacy is still enabled.
        VerifyBlankLocationsPreserved(Vendor, PurchaseHeader);
    end;

    [Test]
    procedure OrdinaryInternalPlanningRemainsPreservedThroughCapture()
    var
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An ordinary internal operation needs no legacy subcontracting method.
        Initialize();

        // [GIVEN] C is linked to an internal work center and has a new-only populated method.
        CreateProductionScenario(false);
        WorkCenter.Get(ProdOrderRoutingLine."No.");
        WorkCenter."Subcontractor No." := '';
        WorkCenter.Modify(false);
        ProdOrderComponent."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        ProdOrderComponent.Modify(false);
        CreatePlanningComponent();
        CreatePlanningRouting();

        // [WHEN] Precheck and authoritative capture/conversion process the ordinary plan.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();
        Migration.RunMigration();

        // [THEN] Nonlegacy production and planning values remain exactly as originally captured.
        VerifyUnchanged("Component Supply Method"::"Vendor-Supplied");
    end;

    [Test]
    procedure BlankLinkDoesNotAssociateOwnSubcontractorOperation()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Blank worksheet links do not associate an ordinary component with a subcontractor operation.
        Initialize();

        // [GIVEN] C and an own worksheet subcontractor operation both have blank links.
        CreateBlankLinkPlanningScenario();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::" ";
        PlanningComponent.Modify(false);
        CreatePlanningRouting();

        // [WHEN] Public precheck and authoritative migration assess the unassociated component.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();
        Migration.RunMigration();

        // [THEN] C remains ordinary, with empty production and planning methods preserved.
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure BlankLinkDoesNotAssociateProductionSubcontractorOperation()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Blank production links do not associate a component with a subcontractor operation.
        Initialize();

        // [GIVEN] C references production whose component and subcontractor operation both have blank links.
        CreateBlankLinkPlanningScenario();
        ProdOrderRoutingLine."Routing Link Code" := '';
        ProdOrderRoutingLine.Modify(false);

        // [WHEN] Public precheck and authoritative migration assess the unassociated component.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();
        Migration.RunMigration();

        // [THEN] Neither ordinary component acquires required subcontracting semantics.
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure PrecheckThenMigrationRejectBlankLinkWithLegacyLocation()
    var
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] After precheck rejects a blank link, direct migration must reject the same unchanged component.
        Initialize();

        // [GIVEN] C has a blank link but its exact production component has a real legacy original location.
        CreateBlankLinkPlanningScenario();
        LibraryWarehouse.CreateLocation(Location);
        ProdOrderComponent."Original Location" := Location.Code;
        ProdOrderComponent.Modify(false);
        ProdOrderRoutingLine."Routing Link Code" := '';
        ProdOrderRoutingLine.Modify(false);

        // [WHEN] The public assertion checks the positively legacy-owned component.
        Commit();
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Missing association remains an actionable error, without destination or flag writes.
        VerifyPlanningError();
        VerifyUnchanged("Component Supply Method"::Empty);

        // [WHEN] Direct migration repeats the authoritative pre-write checks.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] It also rejects unresolved positive legacy evidence before any conversion.
        VerifyPlanningError();
        VerifyUnchanged("Component Supply Method"::Empty);
    end;

    [Test]
    procedure JournalMapsAllReferencesAndExactOperationWithoutChangingQuantity()
    var
        Journal: Record "Item Journal Line";
        NativeJournal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Only legacy references and a proven exact operation map on persisted journals.
        Initialize();

        // [GIVEN] J owns legacy references while N contains only native references.
        CreateProductionScenario(true);
        CreateJournal(Journal);
        Journal."Prod. Order No." := ProdOrderComponent."Prod. Order No.";
        Journal."Prod. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        Journal."Order Type" := Journal."Order Type"::Production;
        Journal."Order No." := Journal."Prod. Order No.";
        Journal."Order Line No." := Journal."Prod. Order Line No.";
        Journal."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        Journal."Routing No." := ProdOrderRoutingLine."Routing No.";
        Journal."Operation No." := ProdOrderRoutingLine."Operation No.";
        Journal."Work Center No." := ProdOrderRoutingLine."No.";
        Journal."Subcontr. Purch. Order No." := 'LEGACY-PO';
        Journal."Subcontr. Purch. Order Line" := 23000;
        Journal."Subc. Purch. Order No." := 'CONFLICT';
        Journal.Modify(false);
        CreateJournal(NativeJournal);
        NativeJournal."Subc. Prod. Order No." := Journal."Prod. Order No.";
        NativeJournal."Subc. Operation No." := ProdOrderRoutingLine."Operation No.";
        NativeJournal.Modify(false);

        // [WHEN] A scoped journal phase runs twice.
        Migration.MigrateItemJournalLines();
        Migration.MigrateItemJournalLines();

        // [THEN] All four distinct members and the operation map exactly.
        Journal.Get(Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
        NativeJournal.Get(NativeJournal."Journal Template Name", NativeJournal."Journal Batch Name", NativeJournal."Line No.");
        VerifyJournal(Journal, NativeJournal);

        // [GIVEN] The owned original purchase number is blank on a subsequent deliberate attempt.
        Journal."Subcontr. Purch. Order No." := '';
        Journal."Subc. Purch. Order No." := 'CONFLICT';
        Journal.Modify(false);

        // [WHEN] The phase runs again without resolving historical documents.
        Migration.MigrateItemJournalLines();

        // [THEN] A valid old blank clears the conflicting destination.
        Journal.Get(Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
        Assert.AreEqual('', Journal."Subc. Purch. Order No.", 'Owned original blank must map.');
    end;

    [Test]
    procedure WIPFlagJournalRejectsAdvisoryAndAuthoritativeMigration()
    var
        Journal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An actual old WIP journal flag cannot be dropped during disable.
        Initialize();

        // [GIVEN] J has old WIP work without any purchase reference.
        CreateJournal(Journal);
        Journal."WIP Item" := true;
        Journal.Modify(false);

        // [WHEN] Both public precheck and integrated migration are attempted.
        Commit();
        asserterror LegacySubcFeatureHandler.CheckCanDisableLegacySubcontracting();

        // [THEN] The exact row is reported.
        VerifyJournalError(Journal);

        // [WHEN] The authoritative entry is called independently.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Setup and old work remain unchanged.
        VerifyJournalError(Journal);
        VerifyBlockedJournal(Journal, true, 0);
    end;

    [Test]
    procedure WIPQuantityWithoutFlagRejectsAdvisoryAndAuthoritativeMigration()
    var
        Journal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Meaningful old WIP quantity blocks even when the flag is false.
        Initialize();

        // [GIVEN] J contains signed legacy WIP quantity, not a native balance.
        CreateJournal(Journal);
        Journal."WIP Quantity" := -7;
        Journal.Modify(false);

        // [WHEN] The read-only public precheck runs.
        Commit();
        asserterror LegacySubcFeatureHandler.CheckCanDisableLegacySubcontracting();

        // [THEN] It identifies the batch and line without modifying J.
        VerifyJournalError(Journal);

        // [WHEN] Direct migration runs.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] It fails atomically against the same source.
        VerifyJournalError(Journal);
        VerifyBlockedJournal(Journal, false, -7);
    end;

    [Test]
    procedure RequisitionRatiosOverwriteInitializedTargetsWithoutRepricing()
    var
        RequisitionLine: Record "Requisition Line";
        NativeLine: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Original pricing owns all five fields, not manual commercial work.
        Initialize();

        // [GIVEN] R has legacy ratios 2/3 and N has no legacy ownership.
        CreateProductionScenario(true);
        CreatePlanningComponent();
        CreateLegacyRequisition(RequisitionLine);
        NativeLine := RequisitionLine;
        NativeLine."Line No." += 10000;
        NativeLine."Standard Task Code" := '';
        NativeLine."Base UM Qty/Pricelist UM Qty" := 1;
        NativeLine."Pricelist UM Qty/Base UM Qty" := 0;
        NativeLine."UoM for Pricelist" := '';
        NativeLine."Pricelist Cost" := 0;
        NativeLine.Insert(false);

        // [WHEN] R maps from original evidence with initialized target 1.
        Migration.MigrateRequisitionLines();

        // [THEN] Ratios, task, unit and cost map, while manual cost/action/quantity and N survive.
        VerifyRequisition(RequisitionLine, NativeLine);

        // [GIVEN] The initialized conflicting ratio is three on another deliberate scoped attempt.
        RequisitionLine."Base UM Qty/PL UM Qty" := 3;
        RequisitionLine.Modify(false);

        // [WHEN] The same original legacy ratio is mapped again.
        Migration.MigrateRequisitionLines();

        // [THEN] Three is no more authoritative than one.
        VerifyRequisition(RequisitionLine, NativeLine);
    end;

    [Test]
    procedure RequisitionBlankZeroDefaultsClearConflictingTargets()
    var
        RequisitionLine: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Exact own legacy operation owns valid blank/zero pricing and ratio one.
        Initialize();

        // [GIVEN] R has default old pricing but its exact operation is positively legacy-owned.
        CreateProductionScenario(true);
        CreatePlanningComponent();
        CreatePlanningRouting();
        PlanningRoutingLine."WIP Item" := true;
        PlanningRoutingLine.Modify(false);
        CreateLegacyRequisition(RequisitionLine);
        RequisitionLine."Standard Task Code" := '';
        RequisitionLine."Base UM Qty/Pricelist UM Qty" := 1;
        RequisitionLine."Pricelist UM Qty/Base UM Qty" := 0;
        RequisitionLine."UoM for Pricelist" := '';
        RequisitionLine."Pricelist Cost" := 0;
        RequisitionLine."Base UM Qty/PL UM Qty" := 3;
        RequisitionLine.Modify(false);

        // [WHEN] Original defaults are mapped without validation or division.
        Migration.MigrateRequisitionLines();

        // [THEN] All five destination defaults replace conflicting initialized values.
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.AreEqual('', RequisitionLine."Subc. Standard Task Code", 'Blank task must map.');
        Assert.AreEqual(1, RequisitionLine."Base UM Qty/PL UM Qty", 'Legacy ratio one must map.');
        Assert.AreEqual(0, RequisitionLine."PL UM Qty/Base UM Qty", 'Zero inverse ratio must map without division.');
        Assert.AreEqual('', RequisitionLine."Subc. UoM for Pricelist", 'Blank unit must map.');
        Assert.AreEqual(0, RequisitionLine."Subc. Pricelist Cost", 'Zero cost must map.');
        Assert.AreEqual(37, RequisitionLine."Direct Unit Cost", 'Manual unit cost must survive.');

        // [GIVEN] An original zero base ratio owns an initialized target on the next attempt.
        RequisitionLine."Base UM Qty/Pricelist UM Qty" := 0;
        RequisitionLine."Base UM Qty/PL UM Qty" := 3;
        RequisitionLine.Modify(false);

        // [WHEN] The direct phase maps this valid original zero.
        Migration.MigrateRequisitionLines();

        // [THEN] No validation, repricing or division by zero occurs.
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.AreEqual(0, RequisitionLine."Base UM Qty/PL UM Qty", 'Original zero ratio must map.');
        Assert.AreEqual(37, RequisitionLine."Direct Unit Cost", 'Zero ratio must not reprice manual cost.');
    end;

    [Test]
    procedure PlanningMapsFrozenProductionLocationAndCompatibleBin()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Planning uses exact original production evidence before conversion.
        Initialize();

        // [GIVEN] P references a family component with a retained compatible bin.
        CreateProductionScenario(true);
        SetOriginalLocationAndBin();
        CreatePlanningComponent();
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Transfer to Vendor";
        PlanningComponent.Modify(false);

        // [WHEN] Integrated migration and a repeated scoped phase run.
        Migration.RunMigration();
        Migration.MigratePlanningComponents();

        // [THEN] The frozen expected production semantics, not old planning defaults, are written.
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        Assert.AreEqual("Component Supply Method"::"Consignment at Vendor", PlanningComponent."Component Supply Method", 'Legacy method must win.');
        Assert.AreEqual(ProdOrderComponent."Original Location", PlanningComponent."Orig. Location Code", 'Original production location must copy.');
        Assert.AreEqual(ProdOrderComponent."Subc. Orig. Bin Code", PlanningComponent."Orig. Bin Code", 'Proven bin must copy.');
    end;

    [Test]
    procedure OwnWorksheetProcurementFalseMapsWithoutCopyingProductionLocation()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Own-worksheet fallback maps transfer semantics, not coincident production data.
        Initialize();

        // [GIVEN] P has no production reference but owns an exact legacy operation.
        CreateProductionScenario(false);
        CreatePlanningComponent();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::" ";
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Consignment at Vendor";
        PlanningComponent.Quantity := 9;
        PlanningComponent.Modify(false);
        CreatePlanningRouting();
        PlanningRoutingLine."WIP Item" := true;
        PlanningRoutingLine.Modify(false);

        // [WHEN] Scoped planning conversion runs.
        Migration.MigratePlanningComponents();

        // [THEN] Only method maps; unapproved location/bin/quantity remain unchanged.
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        Assert.AreEqual("Component Supply Method"::"Transfer to Vendor", PlanningComponent."Component Supply Method", 'Exact own method must map.');
        Assert.AreEqual('', PlanningComponent."Orig. Location Code", 'No location may be guessed.');
        Assert.AreEqual('', PlanningComponent."Orig. Bin Code", 'No bin may be guessed.');
        Assert.AreEqual(9, PlanningComponent.Quantity, 'Manual quantity must survive.');
    end;

    [Test]
    procedure PlanningRoutingMapsWIPAndPreservesDescriptions()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Unexecuted legacy planning capability maps without regenerating work.
        Initialize();

        // [GIVEN] P has a legacy WIP routing operation and a native description.
        CreateProductionScenario(true);
        CreatePlanningComponent();
        CreatePlanningRouting();
        PlanningRoutingLine."WIP Item" := true;
        PlanningRoutingLine."Transfer Description" := 'KEEP';
        PlanningRoutingLine.Modify(false);

        // [WHEN] Scoped and integrated phases run repeatedly.
        Migration.MigratePlanningRoutingLines();
        Migration.RunMigration();
        Migration.MigratePlanningRoutingLines();

        // [THEN] The actual WIP flag maps, and no new description is invented.
        PlanningRoutingLine.Get(PlanningRoutingLine."Worksheet Template Name", PlanningRoutingLine."Worksheet Batch Name",
            PlanningRoutingLine."Worksheet Line No.", PlanningRoutingLine."Operation No.");
        Assert.IsTrue(PlanningRoutingLine."Transfer WIP Item", 'Legacy planning capability must map.');
        Assert.AreEqual('KEEP', PlanningRoutingLine."Transfer Description", 'Unmapped description must survive.');
    end;

    [Test]
    procedure CorruptedPlanningMappedMethodCannotVerifyAgainstItself()
    var
        PlanningTests: Codeunit "IT Subc. Planning Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Restoring the original conflicting method after mapping fails frozen verification.
        Initialize();

        // [GIVEN] P has a conflicting method and an armed post-conversion subscriber.
        CreateProductionScenario(true);
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        CreatePlanningComponent();
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Transfer to Vendor";
        PlanningComponent.Modify(false);
        PlanningTests.SetPlanningCorruption(PlanningComponent."Worksheet Template Name", false);
        BindSubscription(PlanningTests);

        // [WHEN] Integrated conversion reaches verification.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The captured mapped expectation rejects the original wrong value.
        UnbindSubscription(PlanningTests);
        VerifySnapshotError('Component Supply Method', 'Mapped');
    end;

    [Test]
    procedure CorruptedPlanningQuantityFailsPreservedVerification()
    var
        PlanningTests: Codeunit "IT Subc. Planning Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A mapped method does not exempt protected planning quantity from verification.
        Initialize();

        // [GIVEN] P has an armed protected-field corruption subscriber.
        CreateProductionScenario(true);
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        CreatePlanningComponent();
        PlanningTests.SetPlanningCorruption(PlanningComponent."Worksheet Template Name", true);
        BindSubscription(PlanningTests);

        // [WHEN] Scoped mapping changes P.
        Commit();
        asserterror Migration.MigratePlanningComponents();

        // [THEN] Original quantity is independently verified.
        UnbindSubscription(PlanningTests);
        VerifySnapshotError('Quantity', 'Preserved');
    end;

    [Test]
    procedure MappedNonWIPJournalPostsReferencesThroughNativeSubscriber()
    var
        Journal: Record "Item Journal Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real supported posting consumes mapped journal references after transition.
        Initialize();

        // [GIVEN] J is an ordinary positive adjustment with a real non-WIP purchase source.
        CreateJournal(Journal);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, '');
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Journal."Item No.", 11);
        Journal."Subcontr. Purch. Order No." := PurchaseHeader."No.";
        Journal."Subcontr. Purch. Order Line" := PurchaseLine."Line No.";
        Journal."Prod. Order No." := 'HISTORICAL-PROD';
        Journal."Prod. Order Line No." := 37000;
        Journal.Modify(false);
        Migration.RunMigration();
        DisableLegacyForConsumer();
        Journal.Get(Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");

        // [WHEN] The real low-level supported non-WIP posting codeunit posts J.
        LibraryInventory.PostItemJnlLineWithCheck(Journal);

        // [THEN] Its real ILE carries all four mapped references and original quantity.
        ItemLedgerEntry.SetRange("Item No.", Journal."Item No.");
        ItemLedgerEntry.FindFirst();
        Assert.AreEqual(PurchaseHeader."No.", ItemLedgerEntry."Subc. Purch. Order No.", 'Native posting must consume the mapped purchase reference.');
        Assert.AreEqual(PurchaseLine."Line No.", ItemLedgerEntry."Subc. Purch. Order Line No.", 'Purchase line must reach ILE.');
        Assert.AreEqual('HISTORICAL-PROD', ItemLedgerEntry."Subc. Prod. Order No.", 'Production reference must reach ILE.');
        Assert.AreEqual(37000, ItemLedgerEntry."Subc. Prod. Order Line No.", 'Production line must reach ILE.');
        Assert.AreEqual(11, ItemLedgerEntry.Quantity, 'Migration must not change the posted quantity.');
    end;

    [Test]
    procedure UnresolvedPlanningRejectsBeforeAnyJournalMapping()
    var
        Journal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Missing derived evidence rejects the entire attempt before transient writes.
        Initialize();

        // [GIVEN] P has independent legacy location evidence but no operation; J needs mapping.
        CreateProductionScenario(true);
        SetOriginalLocationAndBin();
        CreatePlanningComponent();
        ProdOrderRoutingLine.Delete(false);
        CreateJournal(Journal);
        Journal."Subcontr. Purch. Order Line" := 17000;
        Journal.Modify(false);

        // [WHEN] Integrated migration is attempted with empty native planning semantics.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] No earlier journal field or setup is changed.
        VerifyPlanningError();
        Journal.Get(Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
        Assert.AreEqual(0, Journal."Subc. Purch. Order Line No.", 'All expectations must be accepted before the first write.');
        Assert.AreEqual(17000, Journal."Subcontr. Purch. Order Line", 'Original reference must survive.');
        VerifyBlockedJournal(Journal, false, 0);
    end;

    [Test]
    procedure MigratedPlanningWIPSurvivesActualNativeCarryOut()
    var
        Item: Record Item;
        RequisitionLine: Record "Requisition Line";
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        TempUserTemplate: Record "Manufacturing User Template" temporary;
        ManufacturingSetup: Record "Manufacturing Setup";
        MakeSupplyOrders: Codeunit "Make Supply Orders (Yes/No)";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real native carry-out copies migrated unused planning capability to production.
        Initialize();

        // [GIVEN] A fully refreshed production proposal P has persisted old WIP capability only.
        CreateCarryOutProposal(Item, RequisitionLine);
        Migration.RunMigration();
        DisableLegacyForConsumer();
        LibraryUtility.UpdateSetupNoSeriesCode(Database::"Manufacturing Setup", ManufacturingSetup.FieldNo("Firm Planned Order Nos."));
        TempUserTemplate."Make Orders" := TempUserTemplate."Make Orders"::"All Lines";
        TempUserTemplate."Create Production Order" := TempUserTemplate."Create Production Order"::"Firm Planned";
        MakeSupplyOrders.SetManufUserTemplate(TempUserTemplate);
        MakeSupplyOrders.SetBlockForm();
        RequisitionLine.SetRecFilter();

        // [WHEN] The real carry-out report creates production, with all reviewed lifecycle subscribers active.
        MakeSupplyOrders.Run(RequisitionLine);

        // [THEN] Its actual production routing retains WIP without inventing executed history.
        ProductionOrder.SetRange(Status, ProductionOrder.Status::"Firm Planned");
        ProductionOrder.SetRange("Source Type", ProductionOrder."Source Type"::Item);
        ProductionOrder.SetRange("Source No.", Item."No.");
        ProductionOrder.FindFirst();
        ProductionLine.SetRange(Status, ProductionOrder.Status);
        ProductionLine.SetRange("Prod. Order No.", ProductionOrder."No.");
        ProductionLine.FindFirst();
        Routing.Get(ProductionOrder.Status, ProductionOrder."No.", ProductionLine."Routing Reference No.",
            ProductionLine."Routing No.", PlanningRoutingLine."Operation No.");
        Assert.IsTrue(Routing."Transfer WIP Item", 'Native carry-out must consume the migrated flag.');
        Assert.AreEqual('KEEP', Routing."Transfer Description", 'Unmapped description must survive real carry-out.');
        Assert.AreEqual(0, ProductionLine."Finished Quantity", 'Capability is not execution.');
        Assert.IsFalse(IsNullGuid(ProductionOrder."Subc. WIP Provenance Root"), 'Native production must use the real lifecycle root initializer.');
    end;

    [Test]
    procedure ReferenceZeroAndBlankOriginalLocationMapWithoutGuessing()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Routing reference zero is valid and is not the production component line.
        Initialize();

        // [GIVEN] P references line 10000 whose actual family routing reference is zero.
        CreateProductionScenario(true);
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        SetProductionRoutingReferenceZero();
        CreatePlanningComponent();
        PlanningComponent."Orig. Location Code" := '';
        PlanningComponent.Modify(false);

        // [WHEN] The scoped phase captures original production semantics and maps P.
        Migration.MigratePlanningComponents();

        // [THEN] Exact reference-zero evidence maps method and the valid blank location.
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        Assert.AreEqual("Component Supply Method"::"Consignment at Vendor", PlanningComponent."Component Supply Method", 'Reference zero must resolve exactly.');
        Assert.AreEqual('', PlanningComponent."Orig. Location Code", 'Valid blank location must not be inferred from defaults.');
    end;

    [Test]
    procedure IncompatiblePlanningOriginalBinRejectsBeforeMapping()
    var
        Location: Record Location;
        Bin: Record Bin;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A new-only bin cannot be lost when legacy maps a different original location.
        Initialize();

        // [GIVEN] Exact old WIP owns P, whose real bin conflicts with the valid blank production original location.
        CreateProductionScenario(true);
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        CreatePlanningComponent();
        LibraryWarehouse.CreateLocation(Location);
        LibraryWarehouse.CreateBin(Bin, Location.Code, CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Bin.Code)), '', '');
        PlanningComponent."Orig. Location Code" := Location.Code;
        PlanningComponent."Orig. Bin Code" := Bin.Code;
        PlanningComponent.Modify(false);

        // [WHEN] The advisory precheck evaluates the whole expected state.
        Commit();
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] It refuses rather than clearing or moving the unapproved bin.
        VerifyPlanningError();
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        Assert.AreEqual(Bin.Code, PlanningComponent."Orig. Bin Code", 'Unmapped bin must not be discarded.');
    end;

    [Test]
    procedure CorruptedCompatiblePlanningBinFailsPreservedVerification()
    var
        PlanningTests: Codeunit "IT Subc. Planning Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A compatible new-only planning bin stays protected during method mapping.
        Initialize();

        // [GIVEN] P has a compatible bin and a post-conversion subscriber that clears it.
        CreateProductionScenario(true);
        SetOriginalLocationAndBin();
        CreatePlanningComponent();
        PlanningComponent."Orig. Location Code" := ProdOrderComponent."Original Location";
        PlanningComponent."Orig. Bin Code" := ProdOrderComponent."Subc. Orig. Bin Code";
        PlanningComponent.Modify(false);
        PlanningTests.SetPlanningBinCorruption(PlanningComponent."Worksheet Template Name");
        BindSubscription(PlanningTests);

        // [WHEN] Integrated migration converts the method.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Verification rejects the protected-bin loss rather than healing it.
        UnbindSubscription(PlanningTests);
        VerifySnapshotError('Orig. Bin Code', 'Preserved');
    end;

    [Test]
    procedure NativeAssemblyPlanningCannotBorrowCoincidentProductionSemantics()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A native Assembly row with a coincident key remains native through mapping.
        Initialize();

        // [GIVEN] P references Assembly, has no own operation, and conflicts with a coincident production method.
        CreateProductionScenarioWithStatus(true, "Production Order Status"::Planned);
        CreatePlanningComponent();
        CreateCoincidentAssembly();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::Assembly;
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        PlanningComponent.Modify(false);

        // [WHEN] Scoped planning migration runs.
        Migration.MigratePlanningComponents();

        // [THEN] No coincident production value leaks into Assembly.
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        Assert.AreEqual("Component Supply Method"::"Vendor-Supplied", PlanningComponent."Component Supply Method", 'Assembly must not enter production lookup.');
    end;

    [Test]
    procedure NativeExternalWorksheetPreservesNewWIPAndSupplyMethod()
    var
        RequisitionLine: Record "Requisition Line";
        Location: Record Location;
        Bin: Record Bin;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Standard external work-center references and old defaults do not prove ownership.
        Initialize();

        // [GIVEN] P has an external operation, only new values and default old pricing.
        CreateProductionScenario(false);
        CreatePlanningComponent();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::" ";
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        PlanningComponent.Modify(false);
        CreatePlanningRouting();
        PlanningRoutingLine."Transfer WIP Item" := true;
        PlanningRoutingLine.Modify(false);
        RequisitionLine.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.");
        RequisitionLine."Operation No." := PlanningRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := PlanningRoutingLine."No.";
        RequisitionLine.Type := RequisitionLine.Type::Item;
        RequisitionLine."No." := ProdOrderComponent."Item No.";
        RequisitionLine."Prod. Order No." := ProdOrderComponent."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine."Base UM Qty/PL UM Qty" := 3;
        RequisitionLine.Modify(false);

        // [WHEN] All transient phases run through the integrated boundary.
        Migration.RunMigration();

        // [THEN] Standard references cannot authorize destructive default mappings.
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        PlanningRoutingLine.Get(PlanningRoutingLine."Worksheet Template Name", PlanningRoutingLine."Worksheet Batch Name",
            PlanningRoutingLine."Worksheet Line No.", PlanningRoutingLine."Operation No.");
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.AreEqual("Component Supply Method"::"Vendor-Supplied", PlanningComponent."Component Supply Method", 'Native-only method must survive.');
        Assert.IsTrue(PlanningRoutingLine."Transfer WIP Item", 'Old false cannot clear a native flag without ownership.');
        Assert.AreEqual(3, RequisitionLine."Base UM Qty/PL UM Qty", 'Old ratio defaults cannot clear native pricing.');

        // [GIVEN] P has an exact production reference but only native restoration values.
        LibraryWarehouse.CreateLocation(Location);
        LibraryWarehouse.CreateBin(Bin, Location.Code, CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Bin.Code)), '', '');
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::"Prod. Order";
        PlanningComponent."Orig. Location Code" := Location.Code;
        PlanningComponent."Orig. Bin Code" := Bin.Code;
        PlanningComponent.Modify(false);

        // [WHEN] A scoped phase inspects the standard manufacturing relationship.
        Migration.MigratePlanningComponents();

        // [THEN] Unowned native restoration fields are neither rejected nor mapped from legacy blanks.
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        Assert.AreEqual("Component Supply Method"::"Vendor-Supplied", PlanningComponent."Component Supply Method", 'Native method must survive exact standard references.');
        Assert.AreEqual(Location.Code, PlanningComponent."Orig. Location Code", 'Native original location must survive.');
        Assert.AreEqual(Bin.Code, PlanningComponent."Orig. Bin Code", 'Native original bin must survive without legacy restoration proof.');
    end;

    [Test]
    procedure ExactLegacyWorksheetOwnsFalsePlanningWIP()
    var
        RequisitionLine: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Positive pricing on the exact parent operation owns a valid false planning flag.
        Initialize();

        // [GIVEN] P has legacy pricing and owns the exact operation, whose old flag is false.
        CreateProductionScenario(false);
        CreatePlanningComponent();
        CreatePlanningRouting();
        CreateLegacyRequisition(RequisitionLine);
        RequisitionLine."Operation No." := PlanningRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := PlanningRoutingLine."No.";
        RequisitionLine."Prod. Order No." := ProdOrderComponent."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine.Modify(false);
        PlanningRoutingLine."Transfer WIP Item" := true;
        PlanningRoutingLine.Modify(false);

        // [WHEN] Integrated migration freezes that positive authority before mapping.
        Migration.RunMigration();

        // [THEN] Original false overwrites the conflicting flag without clearing the worksheet.
        PlanningRoutingLine.Get(PlanningRoutingLine."Worksheet Template Name", PlanningRoutingLine."Worksheet Batch Name",
            PlanningRoutingLine."Worksheet Line No.", PlanningRoutingLine."Operation No.");
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.IsFalse(PlanningRoutingLine."Transfer WIP Item", 'Owned false must be authoritative.');
        Assert.AreEqual(13, RequisitionLine.Quantity, 'The worksheet must not be regenerated.');
    end;

    [Test]
    procedure WIPRequisitionRequiresAndRetainsExactMigratedRouting()
    var
        RequisitionLine: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Old WIP worksheet work requires the exact migrated production operation.
        Initialize();

        // [GIVEN] R has original WIP and an exact Released production operation with the same flag.
        CreateProductionScenario(true);
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        CreatePlanningComponent();
        CreateLegacyRequisition(RequisitionLine);
        RequisitionLine."WIP Item" := true;
        RequisitionLine."Prod. Order No." := ProdOrderComponent."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine."Operation No." := ProdOrderRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := ProdOrderRoutingLine."No.";
        RequisitionLine.Modify(false);

        // [WHEN] Shared precheck and integrated migration run.
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();
        Migration.RunMigration();

        // [THEN] Carry-out's actual exact routing is migrated and manual worksheet work remains.
        ProdOrderRoutingLine.Get(ProdOrderRoutingLine.Status, ProdOrderRoutingLine."Prod. Order No.",
            ProdOrderRoutingLine."Routing Reference No.", ProdOrderRoutingLine."Routing No.", ProdOrderRoutingLine."Operation No.");
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.IsTrue(ProdOrderRoutingLine."Transfer WIP Item", 'Carry-out must find the actual migrated operation.');
        Assert.AreEqual(37, RequisitionLine."Direct Unit Cost", 'Manual cost must survive.');
        Assert.AreEqual(13, RequisitionLine.Quantity, 'Persisted worksheet quantity must survive.');
    end;

    [Test]
    procedure WIPRequisitionCannotSubstituteNativeFlagForOldRouting()
    var
        RequisitionLine: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A new WIP flag cannot replace missing required original WIP semantics.
        Initialize();

        // [GIVEN] R contains old WIP but its exact production operation has only a new flag.
        CreateProductionScenario(true);
        ProdOrderRoutingLine."Transfer WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        CreatePlanningComponent();
        CreateLegacyRequisition(RequisitionLine);
        RequisitionLine."WIP Item" := true;
        RequisitionLine."Prod. Order No." := ProdOrderComponent."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine."Operation No." := ProdOrderRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := ProdOrderRoutingLine."No.";
        RequisitionLine.Modify(false);

        // [WHEN] Authoritative migration checks the actual original operation.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] It identifies the exact worksheet row, retaining manual work and conflicting destinations.
        Assert.ExpectedError(StrSubstNo(UnresolvedRequisitionErr,
            RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No."));
        Assert.ExpectedErrorCode('Dialog');
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Assert.AreEqual(1, RequisitionLine."Base UM Qty/PL UM Qty", 'Rejection must precede all mappings.');
        Assert.AreEqual(37, RequisitionLine."Direct Unit Cost", 'Rejected work must remain intact.');
    end;

    [Test]
    procedure ActualWorksheetCarryOutRejectsCapturedExecutedLegacyOperation()
    var
        RequisitionLine: Record "Requisition Line";
        ProductionLine: Record "Prod. Order Line";
        Capacity: Record "Capacity Ledger Entry";
        WorkCenter: Record "Work Center";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        MakeOrder: Codeunit "Req. Wksh.-Make Order";
        HeaderCount: Integer;
        LineCount: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Mapped worksheet work cannot bypass existing executed-operation provenance.
        Initialize();

        // [GIVEN] R targets exact historical operation O with actual old WIP execution evidence.
        CreateProductionScenario(true);
        ProductionLine.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.");
        ProductionLine."Item No." := ProdOrderComponent."Item No.";
        ProductionLine.Modify(false);
        WorkCenter.Get(ProdOrderRoutingLine."No.");
        ProdOrderRoutingLine."Work Center No." := WorkCenter."No.";
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Modify(false);
        CreatePlanningComponent();
        CreateLegacyRequisition(RequisitionLine);
        RequisitionLine."Prod. Order No." := ProductionLine."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProductionLine."Line No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine."Operation No." := ProdOrderRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := WorkCenter."No.";
        RequisitionLine."Vendor No." := WorkCenter."Subcontractor No.";
        RequisitionLine."WIP Item" := true;
        RequisitionLine.Modify(false);
        Capacity."Entry No." := Capacity.GetLastEntryNo() + 2147483647;
        Capacity."Order Type" := Capacity."Order Type"::Production;
        Capacity."Order No." := ProductionLine."Prod. Order No.";
        Capacity."Order Line No." := ProductionLine."Line No.";
        Capacity."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        Capacity."Routing No." := ProdOrderRoutingLine."Routing No.";
        Capacity."Operation No." := ProdOrderRoutingLine."Operation No.";
        Capacity."Work Center No." := WorkCenter."No.";
        Capacity.Type := Capacity.Type::"Work Center";
        Capacity."No." := WorkCenter."No.";
        Capacity."Item No." := ProductionLine."Item No.";
        Capacity."Subcontractor No." := WorkCenter."Subcontractor No.";
        Capacity."Posting Date" := WorkDate();
        Capacity."WIP Item Qty." := 1;
        Capacity.Insert(false);
        Migration.RunMigration();
        DisableLegacyForConsumer();
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        HeaderCount := PurchaseHeader.Count();
        LineCount := PurchaseLine.Count();

        // [WHEN] The real worksheet purchase producer is called before header/line selection.
        Commit();
        asserterror MakeOrder.InsertPurchOrderLine(RequisitionLine, PurchaseHeader);

        // [THEN] Its existing provenance preflight rejects the actual executed operation before mutation.
        Assert.ExpectedError('Incompatible legacy WIP at root');
        Assert.ExpectedErrorCode('Dialog');
        Assert.AreEqual(HeaderCount, PurchaseHeader.Count(), 'Rejected carry-out must not create a header.');
        Assert.AreEqual(LineCount, PurchaseLine.Count(), 'Rejected carry-out must not create a purchase line.');
    end;

    [Test]
    procedure OwnedWorksheetMissingLocationProofPrecheckAndMigrationFlow()
    var
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Precheck then migration both reject P's missing original restoration location.
        Initialize();

        // [GIVEN] P has positive old WIP ownership and procurement true, but no production original snapshot.
        CreateProductionScenario(true);
        CreatePlanningComponent();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::" ";
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Consignment at Vendor";
        LibraryWarehouse.CreateLocation(Location);
        PlanningComponent."Orig. Location Code" := Location.Code;
        PlanningComponent.Modify(false);
        CreatePlanningRouting();
        PlanningRoutingLine."WIP Item" := true;
        PlanningRoutingLine.Modify(false);

        // [GIVEN] The same stored fixture survives both expected failure rollbacks.
        Commit();

        // [WHEN] Read-only precheck assesses the missing old restoration semantics.
        Commit();
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] A populated new method/location cannot replace missing original evidence.
        VerifyPlanningError();

        // [WHEN] Direct migration repeats the shared policy.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] It also rejects before mapping planning WIP.
        VerifyPlanningError();
        PlanningRoutingLine.Get(PlanningRoutingLine."Worksheet Template Name", PlanningRoutingLine."Worksheet Batch Name",
            PlanningRoutingLine."Worksheet Line No.", PlanningRoutingLine."Operation No.");
        Assert.IsFalse(PlanningRoutingLine."Transfer WIP Item", 'Missing derived proof must reject before any live mapping.');
        DeleteOwnedPlanningFlowFixture();
        Commit();
    end;

    [Test]
    procedure OwnedWorksheetMissingSubcontractorPrecheckAndMigrationFlow()
    var
        RequisitionLine: Record "Requisition Line";
        WorkCenter: Record "Work Center";
        Journal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Precheck then migration both preserve P when its subcontractor is missing.
        Initialize();

        // [GIVEN] P has no production reference and its own exact operation has old pricing but no subcontractor.
        CreateProductionScenario(false);
        CreatePlanningComponent();
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::" ";
        PlanningComponent."Ref. Order No." := '';
        PlanningComponent."Ref. Order Line No." := 0;
        PlanningComponent."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        PlanningComponent.Quantity := 17;
        PlanningComponent.Modify(false);
        CreatePlanningRouting();
        PlanningRoutingLine."Transfer WIP Item" := true;
        PlanningRoutingLine.Modify(false);
        CreateLegacyRequisition(RequisitionLine);
        RequisitionLine."Operation No." := PlanningRoutingLine."Operation No.";
        RequisitionLine."Work Center No." := PlanningRoutingLine."No.";
        RequisitionLine."Prod. Order No." := ProdOrderComponent."Prod. Order No.";
        RequisitionLine."Prod. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        RequisitionLine."Routing No." := ProdOrderRoutingLine."Routing No.";
        RequisitionLine."Routing Reference No." := ProdOrderRoutingLine."Routing Reference No.";
        RequisitionLine.Modify(false);
        WorkCenter.Get(PlanningRoutingLine."No.");
        WorkCenter."Subcontractor No." := '';
        WorkCenter.Modify(false);
        CreateJournal(Journal);
        Journal."Subcontr. Purch. Order Line" := 31000;
        Journal."Subc. Purch. Order Line No." := 41000;
        Journal.Modify(false);

        // [GIVEN] The same stored fixture survives both expected failure rollbacks.
        Commit();

        // [WHEN] The real public advisory evaluates the independently owned component.
        Commit();
        asserterror LegacySubcFeatureHandler.CheckCanDisableLegacySubcontracting();

        // [THEN] It identifies the exact component before changing setup or any mapped work.
        VerifyPlanningError();
        VerifyUnresolvedOwnedWorksheetUnchanged(RequisitionLine, Journal);

        // [WHEN] Authoritative migration independently repeats the shared eligibility and resolver.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Missing subcontractor semantics cannot silently complete migration.
        VerifyPlanningError();
        VerifyUnresolvedOwnedWorksheetUnchanged(RequisitionLine, Journal);
        Journal.Delete(false);
        DeleteOwnedPlanningFlowFixture();
        Commit();
    end;

    local procedure Initialize()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"IT Subc. Planning Migr. Tests");
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        ManufacturingSetup.Get();
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        ManufacturingSetup."Legacy Subcontracting" := true;
        ManufacturingSetup.Modify(false);
        Clear(Migration);
        Clear(ProdOrderComponent);
        Clear(ProdOrderRoutingLine);
        Clear(PlanningComponent);
        Clear(PlanningRoutingLine);
    end;

    local procedure CreateBlankLinkPlanningScenario()
    begin
        CreateProductionScenario(true);
        ProdOrderComponent."Routing Link Code" := '';
        ProdOrderComponent.Modify(false);
        CreatePlanningComponent();
    end;

    local procedure DeleteOwnedPlanningFlowFixture()
    var
        RequisitionLine: Record "Requisition Line";
        ProductionOrder: Record "Production Order";
    begin
        PlanningRoutingLine.Delete(false);
        PlanningComponent.Delete(false);
        RequisitionLine.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.");
        RequisitionLine.Delete(false);
        ProductionOrder.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.");
        ProductionOrder.Delete(true);
    end;

    local procedure CreateJournal(var Journal: Record "Item Journal Line")
    var
        JournalTemplate: Record "Item Journal Template";
        Batch: Record "Item Journal Batch";
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemJournalTemplate(JournalTemplate);
        LibraryInventory.CreateItemJournalBatch(Batch, JournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(Journal, JournalTemplate.Name, Batch.Name,
            Journal."Entry Type"::"Positive Adjmt.", Item."No.", 11);
    end;

    local procedure CreateCarryOutProposal(var Item: Record Item; var RequisitionLine: Record "Requisition Line")
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
        Location: Record Location;
        RequisitionWkshName: Record "Requisition Wksh. Name";
        Direction: Option Forward,Backward;
    begin
        CreateWorkCenter(WorkCenter, false);
        LibraryManufacturing.CalculateWorkCenterCalendar(WorkCenter, CalcDate('<-1M>', WorkDate()), CalcDate('<1M>', WorkDate()));
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Validate("Routing No.", RoutingHeader."No.");
        Item.Modify(true);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryPlanning.CreateRequisitionWkshName(RequisitionWkshName, LibraryPlanning.SelectRequisitionTemplateName());
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, RequisitionWkshName."Worksheet Template Name", RequisitionWkshName.Name);
        RequisitionLine.Validate(Type, RequisitionLine.Type::Item);
        RequisitionLine.Validate("No.", Item."No.");
        RequisitionLine.Validate(Quantity, 10);
        RequisitionLine.Validate("Location Code", Location.Code);
        RequisitionLine.Validate("Ending Date", WorkDate());
        RequisitionLine.Modify(true);
        LibraryPlanning.RefreshPlanningLine(RequisitionLine, Direction::Backward, true, true);
        RequisitionLine.Find();
        PlanningRoutingLine.SetRange("Worksheet Template Name", RequisitionLine."Worksheet Template Name");
        PlanningRoutingLine.SetRange("Worksheet Batch Name", RequisitionLine."Journal Batch Name");
        PlanningRoutingLine.SetRange("Worksheet Line No.", RequisitionLine."Line No.");
        PlanningRoutingLine.FindFirst();
        PlanningRoutingLine."WIP Item" := true;
        PlanningRoutingLine."Transfer Description" := 'KEEP';
        PlanningRoutingLine.Modify(false);
    end;

    local procedure CreateLegacyRequisition(var RequisitionLine: Record "Requisition Line")
    var
        StandardTask: Record "Standard Task";
        UnitOfMeasure: Record "Unit of Measure";
        Currency: Record Currency;
    begin
        LibraryManufacturing.CreateStandardTask(StandardTask);
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        LibraryERM.CreateCurrency(Currency);
        RequisitionLine.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.");
        RequisitionLine."Standard Task Code" := StandardTask.Code;
        RequisitionLine.Type := RequisitionLine.Type::Item;
        RequisitionLine."No." := ProdOrderComponent."Item No.";
        RequisitionLine."Currency Code" := Currency.Code;
        RequisitionLine."Base UM Qty/Pricelist UM Qty" := 2;
        RequisitionLine."Pricelist UM Qty/Base UM Qty" := 3;
        RequisitionLine."UoM for Pricelist" := UnitOfMeasure.Code;
        RequisitionLine."Pricelist Cost" := 19;
        RequisitionLine."Subc. Standard Task Code" := StandardTask.Code;
        RequisitionLine."Base UM Qty/PL UM Qty" := 1;
        RequisitionLine."PL UM Qty/Base UM Qty" := 1;
        RequisitionLine."Subc. UoM for Pricelist" := UnitOfMeasure.Code;
        RequisitionLine."Subc. Pricelist Cost" := 29;
        RequisitionLine."Direct Unit Cost" := 37;
        RequisitionLine."Accept Action Message" := true;
        RequisitionLine.Quantity := 13;
        RequisitionLine.Modify(false);
    end;

    local procedure DisableLegacyForConsumer()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        ManufacturingSetup."Legacy Subcontracting" := false;
        ManufacturingSetup.Modify(false);
    end;

    local procedure SetProductionRoutingReferenceZero()
    var
        ProductionLine: Record "Prod. Order Line";
    begin
        ProductionLine.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", ProdOrderComponent."Prod. Order Line No.");
        ProductionLine."Routing Reference No." := 0;
        ProductionLine.Modify(false);
        ProdOrderRoutingLine.Delete(false);
        ProdOrderRoutingLine."Routing Reference No." := 0;
        ProdOrderRoutingLine.Insert(false);
    end;

    local procedure VerifyBlockedJournal(Journal: Record "Item Journal Line"; WIPItem: Boolean; WIPQuantity: Decimal)
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        Journal.Get(Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
        ManufacturingSetup.Get();
        Assert.AreEqual(WIPItem, Journal."WIP Item", 'Old flag must survive rejection.');
        Assert.AreEqual(WIPQuantity, Journal."WIP Quantity", 'Old quantity must survive rejection.');
        Assert.AreEqual(11, Journal.Quantity, 'Journal must not be cleared or regenerated.');
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Rejection must retain legacy setup.');
    end;

    local procedure VerifyJournal(Journal: Record "Item Journal Line"; NativeJournal: Record "Item Journal Line")
    begin
        Assert.AreEqual('LEGACY-PO', Journal."Subc. Purch. Order No.", 'Original purchase reference must map without live documents.');
        Assert.AreEqual(23000, Journal."Subc. Purch. Order Line No.", 'Partial old purchase reference must map.');
        Assert.AreEqual(ProdOrderComponent."Prod. Order No.", Journal."Subc. Prod. Order No.", 'Production reference must map.');
        Assert.AreEqual(10000, Journal."Subc. Prod. Order Line No.", 'Production line must map.');
        Assert.AreEqual('10', Journal."Subc. Operation No.", 'Exact original operation must map.');
        Assert.AreEqual(11, Journal.Quantity, 'Protected quantity must survive.');
        Assert.AreEqual(ProdOrderComponent."Prod. Order No.", NativeJournal."Subc. Prod. Order No.", 'Native-only data must survive.');
        Assert.AreEqual('10', NativeJournal."Subc. Operation No.", 'Native-only journal must retain its populated operation.');
    end;

    local procedure VerifyJournalError(Journal: Record "Item Journal Line")
    begin
        Assert.ExpectedError(StrSubstNo(UnresolvedJournalTok,
            Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No."));
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyRequisition(var RequisitionLine: Record "Requisition Line"; NativeLine: Record "Requisition Line")
    begin
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        NativeLine.Get(NativeLine."Worksheet Template Name", NativeLine."Journal Batch Name", NativeLine."Line No.");
        Assert.AreEqual(RequisitionLine."Standard Task Code", RequisitionLine."Subc. Standard Task Code", 'Task must map.');
        Assert.AreEqual(2, RequisitionLine."Base UM Qty/PL UM Qty", 'Ratio one must not protect the destination.');
        Assert.AreEqual(3, RequisitionLine."PL UM Qty/Base UM Qty", 'Inverse ratio must map without division.');
        Assert.AreEqual(RequisitionLine."UoM for Pricelist", RequisitionLine."Subc. UoM for Pricelist", 'Unit must map.');
        Assert.AreEqual(19, RequisitionLine."Subc. Pricelist Cost", 'Price snapshot must map.');
        Assert.AreEqual(37, RequisitionLine."Direct Unit Cost", 'Manual unit cost must not be repriced.');
        Assert.AreEqual(13, RequisitionLine.Quantity, 'Manual quantity must survive.');
        Assert.IsTrue(RequisitionLine."Accept Action Message", 'Accepted action must survive.');
        Assert.AreEqual(NativeLine."Currency Code", RequisitionLine."Currency Code", 'Manual currency must survive.');
        Assert.AreEqual(1, NativeLine."Base UM Qty/PL UM Qty", 'Unowned initialized native ratio must survive.');
        Assert.AreEqual(29, NativeLine."Subc. Pricelist Cost", 'Native-only cost must survive.');
    end;

    local procedure CreateProductionScenario(Procurement: Boolean)
    begin
        CreateProductionScenarioWithStatus(Procurement, "Production Order Status"::Released);
    end;

    local procedure CreateProductionScenarioWithStatus(Procurement: Boolean; ProductionOrderStatus: Enum "Production Order Status")
    var
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        WorkCenter: Record "Work Center";
        RoutingLink: Record "Routing Link";
        Item: Record Item;
    begin
        CreateWorkCenter(WorkCenter, Procurement);
        LibraryInventory.CreateItem(Item);
        LibraryManufacturing.CreateRoutingLink(RoutingLink);
        ProductionOrder.Status := ProductionOrderStatus;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder.Insert(false);
        ProdOrderLine.Status := ProductionOrder.Status;
        ProdOrderLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderLine."Line No." := 10000;
        ProdOrderLine."Routing Reference No." := 70000;
        ProdOrderLine.Insert(false);
        ProdOrderRoutingLine.Status := ProductionOrder.Status;
        ProdOrderRoutingLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderRoutingLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        ProdOrderRoutingLine."Operation No." := '10';
        ProdOrderRoutingLine.Type := ProdOrderRoutingLine.Type::"Work Center";
        ProdOrderRoutingLine."No." := WorkCenter."No.";
        ProdOrderRoutingLine."Routing Link Code" := RoutingLink.Code;
        ProdOrderRoutingLine.Insert(false);
        ProdOrderComponent.Status := ProductionOrder.Status;
        ProdOrderComponent."Prod. Order No." := ProductionOrder."No.";
        ProdOrderComponent."Prod. Order Line No." := ProdOrderLine."Line No.";
        ProdOrderComponent."Line No." := 10000;
        ProdOrderComponent."Item No." := Item."No.";
        ProdOrderComponent."Routing Link Code" := RoutingLink.Code;
        ProdOrderComponent.Insert(false);
    end;

    local procedure CreateCoincidentAssembly()
    var
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
    begin
        AssemblyHeader."Document Type" := AssemblyHeader."Document Type"::Order;
        AssemblyHeader."No." := ProdOrderComponent."Prod. Order No.";
        AssemblyHeader."Item No." := ProdOrderComponent."Item No.";
        AssemblyHeader.Insert(false);
        AssemblyLine."Document Type" := AssemblyHeader."Document Type";
        AssemblyLine."Document No." := AssemblyHeader."No.";
        AssemblyLine."Line No." := ProdOrderComponent."Line No.";
        AssemblyLine.Type := AssemblyLine.Type::Item;
        AssemblyLine."No." := ProdOrderComponent."Item No.";
        AssemblyLine.Insert(false);
        PlanningComponent."Ref. Order Status" := AssemblyLine."Document Type";
        PlanningComponent.Modify(false);
    end;

    local procedure CreateWorkCenter(var WorkCenter: Record "Work Center"; Procurement: Boolean)
    var
        Vendor: Record Vendor;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        Vendor."Subcontractor Procurement" := Procurement;
        Vendor.Modify(false);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter."Subcontractor No." := Vendor."No.";
        WorkCenter.Modify(false);
    end;

    local procedure CreatePlanningComponent()
    var
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionWkshName: Record "Requisition Wksh. Name";
        RequisitionLine: Record "Requisition Line";
    begin
        ReqWkshTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(ReqWkshTemplate.Name));
        ReqWkshTemplate.Type := ReqWkshTemplate.Type::Planning;
        ReqWkshTemplate.Insert(false);
        LibraryPlanning.CreateRequisitionWkshName(RequisitionWkshName, ReqWkshTemplate.Name);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, ReqWkshTemplate.Name, RequisitionWkshName.Name);
        PlanningComponent."Worksheet Template Name" := ReqWkshTemplate.Name;
        PlanningComponent."Worksheet Batch Name" := RequisitionWkshName.Name;
        PlanningComponent."Worksheet Line No." := RequisitionLine."Line No.";
        PlanningComponent."Line No." := ProdOrderComponent."Line No.";
        PlanningComponent."Item No." := ProdOrderComponent."Item No.";
        PlanningComponent."Routing Link Code" := ProdOrderComponent."Routing Link Code";
        PlanningComponent."Ref. Order Type" := PlanningComponent."Ref. Order Type"::"Prod. Order";
        PlanningComponent."Ref. Order Status" := ProdOrderComponent.Status;
        PlanningComponent."Ref. Order No." := ProdOrderComponent."Prod. Order No.";
        PlanningComponent."Ref. Order Line No." := ProdOrderComponent."Prod. Order Line No.";
        PlanningComponent.Insert(false);
    end;

    local procedure CreatePlanningRouting()
    begin
        PlanningRoutingLine."Worksheet Template Name" := PlanningComponent."Worksheet Template Name";
        PlanningRoutingLine."Worksheet Batch Name" := PlanningComponent."Worksheet Batch Name";
        PlanningRoutingLine."Worksheet Line No." := PlanningComponent."Worksheet Line No.";
        PlanningRoutingLine."Operation No." := '10';
        PlanningRoutingLine.Type := PlanningRoutingLine.Type::"Work Center";
        PlanningRoutingLine."No." := ProdOrderRoutingLine."No.";
        PlanningRoutingLine."Routing Link Code" := PlanningComponent."Routing Link Code";
        PlanningRoutingLine.Insert(false);
    end;

    local procedure VerifyExpected(Method: Enum "Component Supply Method")
    begin
        Assert.AreEqual(Method, ExpectedMethod, 'Expected legacy-derived supply method.');
        Assert.AreEqual('', ExpectedLocation, 'Valid blank legacy original location must map as blank.');
        Assert.AreEqual('', ExpectedBin, 'No default bin may be inferred.');
    end;

    local procedure VerifyBlankLocationsPreserved(Vendor: Record Vendor; PurchaseHeader: Record "Purchase Header")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        Vendor.Get(Vendor."No.");
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        ManufacturingSetup.Get();
        Assert.AreEqual('', Vendor."Subcontracting Location Code", 'A blank legacy vendor location must remain blank.');
        Assert.AreEqual('', Vendor."Subc. Location Code", 'Precheck must not assign a new vendor location.');
        Assert.AreEqual('', PurchaseHeader."Subcontracting Location Code", 'A blank legacy header location must remain blank.');
        Assert.AreEqual('', PurchaseHeader."Subc. Location Code", 'Precheck must not assign a new header location.');
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Read-only precheck must retain legacy.');
    end;

    local procedure SetOriginalLocationAndBin()
    var
        Location: Record Location;
        Bin: Record Bin;
    begin
        LibraryWarehouse.CreateLocation(Location);
        Bin."Location Code" := Location.Code;
        Bin.Code := LibraryUtility.GenerateGUID();
        Bin.Insert(false);
        ProdOrderComponent."Original Location" := Location.Code;
        ProdOrderComponent."Subc. Original Location Code" := Location.Code;
        ProdOrderComponent."Subc. Orig. Bin Code" := Bin.Code;
        ProdOrderComponent.Modify(false);
    end;

    local procedure VerifyClearedOutputs()
    begin
        Assert.AreEqual("Component Supply Method"::Empty, ExpectedMethod, 'Failed method must be cleared.');
        Assert.AreEqual('', ExpectedLocation, 'Failed location must be cleared.');
        Assert.AreEqual('', ExpectedBin, 'Failed bin must be cleared.');
    end;

    local procedure VerifyPlanningError()
    begin
        Assert.ExpectedError(StrSubstNo(
            UnresolvedPlanningTok,
            PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No."));
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyUnresolvedOwnedWorksheetUnchanged(RequisitionLine: Record "Requisition Line"; Journal: Record "Item Journal Line")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        PlanningRoutingLine.Get(PlanningRoutingLine."Worksheet Template Name", PlanningRoutingLine."Worksheet Batch Name",
            PlanningRoutingLine."Worksheet Line No.", PlanningRoutingLine."Operation No.");
        RequisitionLine.Get(RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No.");
        Journal.Get(Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No.");
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Rejected migration must retain legacy setup.');
        Assert.AreEqual("Component Supply Method"::"Vendor-Supplied", PlanningComponent."Component Supply Method", 'Missing semantics must not map the method.');
        Assert.AreEqual(17, PlanningComponent.Quantity, 'The persisted component must survive unchanged.');
        Assert.IsFalse(PlanningRoutingLine."WIP Item", 'Old WIP false is not the independent ownership evidence.');
        Assert.IsTrue(PlanningRoutingLine."Transfer WIP Item", 'Rejected migration must not map the owned false flag.');
        Assert.IsFalse(RequisitionLine."WIP Item", 'Original pricing, not old WIP, establishes ownership.');
        Assert.AreEqual(2, RequisitionLine."Base UM Qty/Pricelist UM Qty", 'Original pricing must remain intact.');
        Assert.AreEqual(1, RequisitionLine."Base UM Qty/PL UM Qty", 'Rejection must precede requisition mapping.');
        Assert.AreEqual(29, RequisitionLine."Subc. Pricelist Cost", 'Conflicting destination price must remain unchanged.');
        Assert.AreEqual(37, RequisitionLine."Direct Unit Cost", 'Manual worksheet cost must survive.');
        Assert.AreEqual(13, RequisitionLine.Quantity, 'The worksheet must not be regenerated.');
        Assert.AreEqual(31000, Journal."Subcontr. Purch. Order Line", 'Original journal work must survive.');
        Assert.AreEqual(41000, Journal."Subc. Purch. Order Line No.", 'Rejection must precede journal mapping.');
    end;

    local procedure VerifySnapshotError(FieldName: Text; Disposition: Text)
    begin
        Assert.ExpectedError('Migration verification failed for');
        Assert.ExpectedError(FieldName);
        Assert.ExpectedError(Disposition);
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyUnchanged(Method: Enum "Component Supply Method")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ProdOrderComponent.Get(ProdOrderComponent.Status, ProdOrderComponent."Prod. Order No.", 10000, 10000);
        PlanningComponent.Get(PlanningComponent."Worksheet Template Name", PlanningComponent."Worksheet Batch Name",
            PlanningComponent."Worksheet Line No.", PlanningComponent."Line No.");
        ManufacturingSetup.Get();
        Assert.AreEqual(Method, ProdOrderComponent."Component Supply Method", 'Precheck must not write production.');
        Assert.AreEqual("Component Supply Method"::Empty, PlanningComponent."Component Supply Method", 'Precheck must not write planning.');
        Assert.AreEqual('', ProdOrderComponent."Subc. Original Location Code", 'Precheck must not write original location.');
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Failed/read-only precheck must retain legacy.');
    end;

    internal procedure SetPlanningCorruption(TemplateName: Code[10]; ProtectedField: Boolean)
    begin
        GuardedPlanningTemplate := TemplateName;
        CorruptProtectedField := ProtectedField;
        CorruptPlanningBin := false;
    end;

    internal procedure SetPlanningBinCorruption(TemplateName: Code[10])
    begin
        GuardedPlanningTemplate := TemplateName;
        CorruptPlanningBin := true;
    end;

    internal procedure SetCorruption(ProductionOrderNo: Code[20]; ProtectedField: Boolean)
    begin
        GuardedProductionOrderNo := ProductionOrderNo;
        CorruptProtectedField := ProtectedField;
    end;

    internal procedure SetPassiveCorruption(TriggerProductionOrderNo: Code[20]; PassiveOrderNo: Code[20])
    begin
        GuardedProductionOrderNo := TriggerProductionOrderNo;
        PassiveProductionOrderNo := PassiveOrderNo;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Prod. Order Component", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptConvertedComponent(var Rec: Record "Prod. Order Component"; var xRec: Record "Prod. Order Component"; RunTrigger: Boolean)
    var
        PassiveComponent: Record "Prod. Order Component";
    begin
        if Rec.IsTemporary() or (Rec."Prod. Order No." <> GuardedProductionOrderNo) then
            exit;
        Clear(GuardedProductionOrderNo);
        if PassiveProductionOrderNo <> '' then begin
            PassiveComponent.Get("Production Order Status"::Released, PassiveProductionOrderNo, 10000, 10000);
            PassiveComponent."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
            PassiveComponent.Modify(false);
            exit;
        end;
        if CorruptProtectedField then
            Rec.Description := 'CORRUPTED'
        else
            Rec."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Planning Component", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptConvertedPlanning(var Rec: Record "Planning Component"; var xRec: Record "Planning Component"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or (Rec."Worksheet Template Name" <> GuardedPlanningTemplate) then
            exit;
        Clear(GuardedPlanningTemplate);
        if CorruptPlanningBin then begin
            Rec."Orig. Bin Code" := '';
            Rec.Modify(false);
            exit;
        end;
        if CorruptProtectedField then
            Rec.Quantity += 1
        else
            Rec."Component Supply Method" := "Component Supply Method"::"Transfer to Vendor";
        Rec.Modify(false);
    end;

    var
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PlanningComponent: Record "Planning Component";
        PlanningRoutingLine: Record "Planning Routing Line";
        Migration: Codeunit "IT Subc. Migration";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryERM: Codeunit "Library - ERM";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        ExpectedMethod: Enum "Component Supply Method";
        ExpectedLocation: Code[10];
        ExpectedBin: Code[20];
        GuardedProductionOrderNo: Code[20];
        CorruptProtectedField: Boolean;
        PassiveProductionOrderNo: Code[20];
        GuardedPlanningTemplate: Code[10];
        CorruptPlanningBin: Boolean;
        UnresolvedRequisitionErr: Label 'Resolve legacy subcontracting routing for requisition line %1/%2/%3', Comment = '%1 = worksheet template name, %2 = journal batch name, %3 = line number';
        UnresolvedJournalTok: Label 'Resolve legacy WIP item journal %1/%2/%3', Comment = '%1 = journal template name, %2 = journal batch name, %3 = line number', Locked = true;
        UnresolvedPlanningTok: Label 'Resolve legacy subcontracting semantics for planning component %1/%2/%3/%4', Comment = '%1 = worksheet template name, %2 = worksheet batch name, %3 = worksheet line number, %4 = component line number', Locked = true;
}
#endif
