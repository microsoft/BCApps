#if not CLEAN28
namespace Microsoft.Manufacturing.Subcontracting.Migration.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.Dimension;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Planning;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.Subcontracting.Migration;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Customer;
using Microsoft.Utilities;
using System.Environment.Configuration;

// [FEATURE] [Subcontracting] [Italy] Migration of legacy orders and posted history
codeunit 149957 "IT Subc. History Migr. Tests"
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
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OriginalComponentTransferAllowsRealProductionOutput()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        TransferLine: Record "Transfer Line";
        Certificate: Record "Subc. WIP Record Provenance";
        OperationState: Record "Subc. WIP Operation State";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A shipped non-WIP component transfer does not poison finished-item output.
        Initialize();

        // [GIVEN] T ships a component different from the finished item of P.
        CreateOriginalComponentTransfer(Production, ProductionLine, Routing, Component, TransferLine);
        ShipOriginalComponentTransfer(TransferLine);

        // [WHEN] Original component work is migrated.
        Migration.RunMigration();

        // [THEN] T retains P's root, no root-wide uncertainty is created, and real output posts.
        Production.Get(Production.Status, Production."No.");
        Certificate.Get(Database::"Transfer Line", TransferLine.SystemId);
        Assert.AreEqual(Production."Subc. WIP Provenance Root", Certificate."Root ID", 'A component must retain its actual production root.');
        Assert.AreEqual(Component."Item No.", Certificate."Item No.", 'The transfer certificate must retain component identity.');
        OperationState.Get(Production."Subc. WIP Provenance Root", OperationState.Scope::Exact, ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", Routing."Operation No.");
        Assert.IsTrue(OperationState."Has Execution", 'Shipping must create a protected executed operation before output.');
        VerifyNoComponentRootUncertainty(Production);
        PostActualOrdinaryOutput(ProductionLine, 1);
        VerifyActualOrdinaryOutput(Production, ProductionLine, Routing, 1, 1);
        Assert.AreEqual(ProductionLine."Item No.", OperationState."Item No.", 'The protected operation must retain finished-item identity.');
        Assert.AreEqual(ProductionLine."Variant Code", OperationState."Variant Code", 'The protected operation must retain finished-item variant.');
        RollbackComponentTransferFixture(Production);
        RestorePremiumSetup();
        Commit();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingOriginalComponentKeepsTransferUncertain()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        TransferLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A deleted original component is not inferred from a finished-item order.
        Initialize();

        // [GIVEN] T references a component that is no longer present.
        CreateOriginalComponentTransfer(Production, ProductionLine, Routing, Component, TransferLine);
        Component.Delete(false);

        // [WHEN] The original history is migrated.
        Migration.RunMigration();

        // [THEN] Uncertainty survives and the production operation remains blocked.
        VerifyComponentRootUncertainty(Production, ProductionLine, Routing);
        RollbackComponentTransferFixture(Production);
        RestorePremiumSetup();
        Commit();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MismatchedOriginalComponentKeepsTransferUncertain()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        TransferLine: Record "Transfer Line";
        OtherItem: Record Item;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A component key with a different item cannot prove a historical transfer.
        Initialize();

        // [GIVEN] T's referenced component now identifies a different item.
        CreateOriginalComponentTransfer(Production, ProductionLine, Routing, Component, TransferLine);
        LibraryInventory.CreateItem(OtherItem);
        Component."Item No." := OtherItem."No.";
        Component.Modify(false);

        // [WHEN] The original history is migrated.
        Migration.RunMigration();

        // [THEN] A matching component number alone does not remove uncertainty.
        VerifyComponentRootUncertainty(Production, ProductionLine, Routing);
        RollbackComponentTransferFixture(Production);
        RestorePremiumSetup();
        Commit();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MismatchedComponentVariantKeepsTransferUncertain()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        TransferLine: Record "Transfer Line";
        ItemVariant: Record "Item Variant";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A component with a different variant cannot prove a historical transfer.
        Initialize();

        // [GIVEN] T and C have different valid variants of the same item.
        CreateOriginalComponentTransfer(Production, ProductionLine, Routing, Component, TransferLine);
        LibraryInventory.CreateItemVariant(ItemVariant, Component."Item No.");
        Component."Variant Code" := ItemVariant.Code;
        Component.Modify(false);

        // [WHEN] The original history is migrated.
        Migration.RunMigration();

        // [THEN] The item match cannot hide the variant mismatch.
        VerifyComponentRootUncertainty(Production, ProductionLine, Routing);
        RollbackComponentTransferFixture(Production);
        RestorePremiumSetup();
        Commit();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AmbiguousOriginalComponentsAreNotGuessed()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        OtherComponent: Record "Prod. Order Component";
        TransferLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Repeated component items without an exact component key remain uncertain.
        Initialize();

        // [GIVEN] Two components match T's item but its original component number is absent.
        CreateOriginalComponentTransfer(Production, ProductionLine, Routing, Component, TransferLine);
        OtherComponent := Component;
        OtherComponent."Line No." += 10000;
        OtherComponent.Insert(false);
        TransferLine."Prod. Order Comp. Line No." := 0;
        TransferLine.Modify(false);

        // [WHEN] The original history is migrated.
        Migration.RunMigration();

        // [THEN] Capture does not choose an arbitrary matching component.
        VerifyComponentRootUncertainty(Production, ProductionLine, Routing);
        RollbackComponentTransferFixture(Production);
        RestorePremiumSetup();
        Commit();
    end;

    [Test]
    procedure HistoricalItemReferencesMapWithoutLiveDocuments()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Orphan history maps all four references without validating live documents.
        Initialize();

        // [GIVEN] I has distinct historical references, negative quantity and existing native data.
        CreateItemLedgerEntry(Original);
        VerifyHistoricalItemDocumentsAbsent(Original);

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] Legacy authority wins and all protected history, including cost, survives.
        VerifyItemMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    procedure ProductionOnlyItemClearsConflictingPurchaseDestinations()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Production-only ownership includes valid blank purchase members.
        Initialize();

        // [GIVEN] I has only production history and conflicting native purchase destinations.
        CreateItemLedgerEntry(Original);
        Original."Subcontr. Purch. Order No." := '';
        Original."Subcontr. Purch. Order Line" := 0;
        Original.Modify(false);

        // [WHEN] The scoped phase runs independently.
        Migration.MigrateItemLedgerEntries();

        // [THEN] Both purchase members are cleared while production and protected history survive.
        VerifyItemMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    procedure ProductionNumberOnlyItemQualifies()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A historical production number alone establishes legacy ownership.
        Initialize();

        // [GIVEN] I has only a historical production number.
        CreateItemLedgerEntry(Original);
        Original."Subcontr. Purch. Order No." := '';
        Original."Subcontr. Purch. Order Line" := 0;
        Original."Prod. Order Line No." := 0;
        Original.Modify(false);

        // [WHEN] The scoped phase runs.
        Migration.MigrateItemLedgerEntries();

        // [THEN] All destinations use their original legacy members, including defaults.
        VerifyItemMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    procedure PurchaseLineOnlyItemQualifies()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A legacy purchase line alone establishes ownership.
        Initialize();

        // [GIVEN] I has only a legacy purchase line.
        CreateItemLedgerEntry(Original);
        Original."Subcontr. Purch. Order No." := '';
        Original."Prod. Order No." := '';
        Original."Prod. Order Line No." := 0;
        Original.Modify(false);

        // [WHEN] The scoped phase runs.
        Migration.MigrateItemLedgerEntries();

        // [THEN] The line maps and all other mapped members become their valid defaults.
        VerifyItemMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    procedure ProductionLineOnlyItemQualifiesAndNativeOnlyItemIsPreserved()
    var
        Original: Record "Item Ledger Entry";
        NativeOnly: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A production line alone qualifies but populated native destinations do not.
        Initialize();

        // [GIVEN] I has only a legacy production line and N has no legacy members.
        CreateItemLedgerEntry(Original);
        Original."Subcontr. Purch. Order No." := '';
        Original."Subcontr. Purch. Order Line" := 0;
        Original."Prod. Order No." := '';
        Original.Modify(false);
        CreateItemLedgerEntry(NativeOnly);
        NativeOnly."Subcontr. Purch. Order No." := '';
        NativeOnly."Subcontr. Purch. Order Line" := 0;
        NativeOnly."Prod. Order No." := '';
        NativeOnly."Prod. Order Line No." := 0;
        NativeOnly.Modify(false);

        // [WHEN] The complete migration runs.
        Migration.RunMigration();

        // [THEN] I maps, while N retains its exact native references and protected data.
        VerifyItemMapped(Original);
        VerifyItemDestinations(NativeOnly, NativeOnly."Subc. Purch. Order No.", NativeOnly."Subc. Purch. Order Line No.",
            NativeOnly."Subc. Prod. Order No.", NativeOnly."Subc. Prod. Order Line No.");
        RestorePremiumSetup();
    end;

    [Test]
    procedure PurchaseNumberOnlyItemQualifies()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A purchase number alone establishes legacy ownership.
        Initialize();

        // [GIVEN] I has only a historical purchase number.
        CreateItemLedgerEntry(Original);
        Original."Subcontr. Purch. Order Line" := 0;
        Original."Prod. Order No." := '';
        Original."Prod. Order Line No." := 0;
        Original.Modify(false);

        // [WHEN] The scoped phase runs.
        Migration.MigrateItemLedgerEntries();

        // [THEN] All four destinations reflect the original legacy members.
        VerifyItemMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    procedure HistoricalCapacityMapsWithZeroWIPQuantity()
    var
        Original: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Historical capacity references do not require a nonzero WIP quantity.
        Initialize();

        // [GIVEN] C has orphan purchase history, zero WIP and populated capacity/output history.
        CreateCapacityLedgerEntry(Original);
        VerifyHistoricalCapacityDocumentsAbsent(Original);

        // [WHEN] The full captured migration runs.
        Migration.RunMigration();

        // [THEN] All references map without changing capacity, output, documents or native WIP.
        VerifyCapacityMapped(Original);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure SubcontractorOnlyCapacityMapsDefaultPurchaseMembers()
    var
        Original: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Subcontractor-only evidence authorizes blank purchase members.
        Initialize();

        // [GIVEN] C has only a legacy subcontractor and conflicting purchase destinations.
        CreateCapacityLedgerEntry(Original);
        Original."Subcontr. Purch. Order No." := '';
        Original."Subcontr. Purch. Order Line" := 0;
        Original.Modify(false);

        // [WHEN] The scoped phase runs.
        Migration.MigrateCapacityLedgerEntries();

        // [THEN] The subcontractor maps and purchase destinations become blank and zero.
        VerifyCapacityMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    procedure PurchaseLineOnlyCapacityMapsAndNativeOnlyCapacityIsPreserved()
    var
        Original: Record "Capacity Ledger Entry";
        NativeOnly: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A capacity purchase line alone qualifies but native-only rows remain unchanged.
        Initialize();

        // [GIVEN] C has only a legacy purchase line; N has only new references and nonzero WIP.
        CreateCapacityLedgerEntry(Original);
        Original."Subcontractor No." := '';
        Original."Subcontr. Purch. Order No." := '';
        Original.Modify(false);
        CreateCapacityLedgerEntry(NativeOnly);
        NativeOnly."Subcontractor No." := '';
        NativeOnly."Subcontr. Purch. Order No." := '';
        NativeOnly."Subcontr. Purch. Order Line" := 0;
        NativeOnly."WIP Item Qty." := 9;
        NativeOnly.Modify(false);

        // [WHEN] The scoped phase runs.
        Migration.MigrateCapacityLedgerEntries();

        // [THEN] Only C maps; N retains its references and WIP history.
        VerifyCapacityMapped(Original);
        VerifyCapacityDestinations(NativeOnly, NativeOnly."Subc. Subcontractor No.",
            NativeOnly."Subc. Purch. Order No.", NativeOnly."Subc. Purch. Order Line No.");
        RestorePremiumSetup();
    end;

    [Test]
    procedure PurchaseNumberOnlyCapacityPreservesNonzeroWIPHistory()
    var
        Original: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Purchase-only capacity maps without manufacturing native WIP balances.
        Initialize();

        // [GIVEN] C has only a legacy purchase number and retained nonzero WIP history.
        CreateCapacityLedgerEntry(Original);
        Original."Subcontractor No." := '';
        Original."Subcontr. Purch. Order Line" := 0;
        Original."WIP Item Qty." := 7;
        Original.Modify(false);

        // [WHEN] The complete migration runs.
        Migration.RunMigration();

        // [THEN] References map and the legacy WIP quantity remains historical only.
        VerifyCapacityMapped(Original);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure BigIntegerLedgerKeysSurviveRepeatedIntegratedAndScopedRuns()
    var
        OriginalItem: Record "Item Ledger Entry";
        OriginalCapacity: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Keys above Integer range remain exact without duplicates on repeated runs.
        Initialize();

        // [GIVEN] I and C have BigInteger keys greater than 2147483647.
        CreateItemLedgerEntry(OriginalItem);
        CreateCapacityLedgerEntry(OriginalCapacity);

        // [WHEN] Integrated migration runs twice, followed by both independent scoped phases.
        Migration.RunMigration();
        Migration.RunMigration();
        Migration.MigrateItemLedgerEntries();
        Migration.MigrateCapacityLedgerEntries();

        // [THEN] The exact keys, values, identities and all ledger counts are unchanged.
        Assert.IsTrue(OriginalItem."Entry No." > 2147483647, 'ILE must exercise a BigInteger key.');
        Assert.IsTrue(OriginalCapacity."Entry No." > 2147483647, 'Capacity must exercise a BigInteger key.');
        VerifyItemMapped(OriginalItem);
        VerifyCapacityMapped(OriginalCapacity);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure CorruptedMappedItemFailsFrozenVerification()
    var
        Original: Record "Item Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A subscriber cannot self-validate a corrupted mapped historical reference.
        Initialize();

        // [GIVEN] A subscriber changes I's mapped reference after conversion.
        CreateItemLedgerEntry(Original);
        HistoryTests.SetItemCorruption(Original."Entry No.", false);
        BindSubscription(HistoryTests);

        // [WHEN] The scoped phase converts I.
        Commit();
        asserterror Migration.MigrateItemLedgerEntries();

        // [THEN] Frozen mapped verification rejects the value despite unchanged counts.
        VerifySnapshotError('Subc. Purch. Order No.', 'Mapped');
        UnbindSubscription(HistoryTests);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CorruptedProtectedItemFailsFrozenVerification()
    var
        Original: Record "Item Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A changed unmapped operation is rejected, not silently repaired.
        Initialize();

        // [GIVEN] A subscriber changes I's protected operation after conversion.
        CreateItemLedgerEntry(Original);
        HistoryTests.SetItemCorruption(Original."Entry No.", true);
        BindSubscription(HistoryTests);

        // [WHEN] The complete migration converts I.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Original protected verification rejects the operation with unchanged counts.
        VerifySnapshotError('Subc. Operation No.', 'Preserved');
        UnbindSubscription(HistoryTests);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CorruptedMappedCapacityFailsFrozenVerification()
    var
        Original: Record "Capacity Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Corrupt capacity destinations cannot become verification authority.
        Initialize();

        // [GIVEN] A subscriber changes C's mapped reference after conversion.
        CreateCapacityLedgerEntry(Original);
        HistoryTests.SetCapacityCorruption(Original."Entry No.", false);
        BindSubscription(HistoryTests);

        // [WHEN] The complete migration converts C.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Frozen mapped verification rejects the value despite unchanged counts.
        VerifySnapshotError('Subc. Purch. Order No.', 'Mapped');
        UnbindSubscription(HistoryTests);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CorruptedProtectedCapacityFailsFrozenVerification()
    var
        Original: Record "Capacity Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Capacity output history is independently protected from subscriber writes.
        Initialize();

        // [GIVEN] A subscriber changes C's output quantity after conversion.
        CreateCapacityLedgerEntry(Original);
        HistoryTests.SetCapacityCorruption(Original."Entry No.", true);
        BindSubscription(HistoryTests);

        // [WHEN] The scoped phase converts C.
        Commit();
        asserterror Migration.MigrateCapacityLedgerEntries();

        // [THEN] Original output verification rejects the change with unchanged counts.
        VerifySnapshotError('Output Quantity', 'Preserved');
        UnbindSubscription(HistoryTests);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CompletedWIPShipmentMapsReferencesWithoutNativeBalances()
    var
        Original: Record "Transfer Shipment Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Completed WIP shipment history maps without manufacturing native WIP balances.
        Initialize();

        // [GIVEN] S has distinct orphan legacy references and conflicting new metadata.
        CreateHistoricalShipment(Original);
        Original."WIP Item" := true;
        Original.Modify(false);

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] All approved fields map while identity, quantities and ledger counts survive.
        VerifyShipmentMapped(Original);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NonWIPReturnShipmentMapsDirectionAndReferences()
    var
        Original: Record "Transfer Shipment Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary completed return shipments retain their persisted direction.
        Initialize();

        // [GIVEN] S is a non-WIP historical return with all nine source references.
        CreateHistoricalShipment(Original);

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] References and direction map without changing posted history or balances.
        VerifyShipmentMapped(Original);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure HistoricalReceiptMapsOnlyActualLegacyMembers()
    var
        Original: Record "Transfer Receipt Line";
        Current: Record "Transfer Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A receipt maps its five actual references and return flag, not invented routing/WIP sources.
        Initialize();

        // [GIVEN] R has orphan legacy references and independently populated destination routing metadata.
        CreateHistoricalReceipt(Original);

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] Only approved members change and all unmapped metadata/posted quantities survive.
        Current.Get(Original."Document No.", Original."Line No.");
        VerifyReceiptMapped(Original, Current);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NewOnlyNativeShipmentRemainsUnchanged()
    var
        Original: Record "Transfer Shipment Line";
        Current: Record "Transfer Shipment Line";
        ShipmentHeader: Record "Transfer Shipment Header";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Populated native destinations never establish legacy authority over a new-only shipment.
        Initialize();

        // [GIVEN] N has native WIP metadata but no legacy source members.
        LibraryPurchase.CreateVendor(Vendor);
        CreateNativeShipmentHistory(Original, Vendor."No.");

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] Native references, flags, header source and quantities are not reset.
        Current.Get(Original."Document No.", Original."Line No.");
        VerifyNewOnlyShipment(Original, Current);
        ShipmentHeader.Get(Original."Document No.");
        VerifyNativeShipmentHeader(ShipmentHeader, Vendor."No.");
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure OrdinaryCustomerShipmentDoesNotBecomeSubcontracting()
    var
        ShipmentHeader: Record "Transfer Shipment Header";
        Original: Record "Transfer Shipment Line";
        Current: Record "Transfer Shipment Line";
        Customer: Record Customer;
        Item: Record Item;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A generic customer shipment is not reinterpreted from its Italian source fields.
        Initialize();

        // [GIVEN] C has an ordinary shipment without legacy subcontracting child evidence.
        LibrarySales.CreateCustomer(Customer);
        LibraryInventory.CreateItem(Item);
        ShipmentHeader."No." := LibraryUtility.GenerateGUID();
        ShipmentHeader."Source Type" := ShipmentHeader."Source Type"::Customer;
        ShipmentHeader."Source No." := Customer."No.";
        ShipmentHeader.Insert(false);
        Original."Document No." := ShipmentHeader."No.";
        Original."Line No." := 10000;
        Original."Item No." := Item."No.";
        Original.Quantity := 7;
        Original.Insert(false);

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] Generic source and quantity survive without invented subcontracting references.
        ShipmentHeader.Get(ShipmentHeader."No.");
        Current.Get(Original."Document No.", Original."Line No.");
        VerifyOrdinaryCustomerShipment(ShipmentHeader, Customer."No.", Original, Current);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure CompletedWIPPurchaseUsesRetainedReleasedRouting()
    var
        Original: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Completed WIP purchase classification uses the exact retained Released operation.
        Initialize();

        // [GIVEN] P is fully received and its exact retained operation has a successor.
        CreateCompletedWIPPurchase(Original, "Production Order Status"::Released, '20');

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] P becomes a classified WIP operation without changing received quantities or balances.
        VerifyCompletedPurchaseMapped(Original, "Subc. Purchase Line Type"::NotLastOperation);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure CompletedWIPPurchaseUsesRetainedFinishedRouting()
    var
        Original: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Finished history, not today's master routing, classifies a completed WIP purchase.
        Initialize();

        // [GIVEN] P is fully received and its only exact retained production routing is Finished.
        CreateCompletedWIPPurchase(Original, "Production Order Status"::Finished, '');

        // [WHEN] The complete captured migration runs.
        Migration.RunMigration();

        // [THEN] Its last-operation classification and WIP flag map without producing native WIP balances.
        VerifyCompletedPurchaseMapped(Original, "Subc. Purchase Line Type"::LastOperation);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure MissingHistoricalWIPRoutingRejectsBeforeWrites()
    var
        Original: Record "Purchase Line";
        Current: Record "Purchase Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Missing required historical classification is a blocker rather than a None fallback.
        Initialize();

        // [GIVEN] P is completed WIP but its retained exact operation has been removed.
        CreateCompletedWIPPurchase(Original, "Production Order Status"::Finished, '');
        ProdOrderRoutingLine.Get(
            "Production Order Status"::Finished, Original."Prod. Order No.",
            Original."Routing Reference No.", Original."Routing No.", Original."Operation No.");
        ProdOrderRoutingLine.Delete(false);

        // [WHEN] Authoritative migration tries to capture required classification.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The exact purchase key is diagnosed before any destination/ledger/disable write.
        Assert.ExpectedError(Original."Document No.");
        Assert.ExpectedError(Format(Original."Line No."));
        Assert.ExpectedErrorCode('Dialog');
        Current.Get(Original."Document Type", Original."Document No.", Original."Line No.");
        VerifyPurchaseUnchanged(Original, Current);
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OriginalLiveWIPReceiptHasExactOutputCertificate()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A real original live WIP source and exact posted output certify the receipt.
        Initialize();

        // [GIVEN] R has an original source and exact output including routing reference zero.
        CreateOriginalReceipt(true, Receipt, Source, Output);

        // [WHEN] The authoritative migrator assesses the originals.
        Migration.RunMigration();

        // [THEN] R retains positive WIP evidence without manufacturing a native balance.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyWIP, 'RCPT-LIVE-WIP', Output.SystemId);
        VerifyCapturedExactOperation(Receipt, true, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OriginalLiveNonWIPNeedsNoCapacityPurchaseFields()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Positive old pricing plus exact output proves non-WIP without old capacity PO fields.
        Initialize();

        // [GIVEN] R points to inventory output with the same entry number as its capacity output.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Output.Delete(false);
        Output."Entry No." := Receipt."Item Rcpt. Entry No.";
        Output.Insert(false);

        // [WHEN] Original evidence is captured and verified.
        Migration.RunMigration();

        // [THEN] R is non-WIP and its exact operation is not made uncertain by zero WIP quantities.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Output.SystemId);
        VerifyCapturedExactOperation(Receipt, false, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnchangedReceiptRetryVerifiesClosedGeneration()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        OriginalCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An unchanged retry verifies the same completed generation without reopening capture.
        Initialize();

        // [GIVEN] R has already crossed the original capture completion boundary.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Migration.RunMigration();
        OriginalCertificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);

        // [WHEN] The same legacy-enabled internal migration entry point is retried unchanged.
        Migration.RunMigration();

        // [THEN] R retains the original durable certificate, generation, root and compatibility.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Output.SystemId);
        VerifyRetriedCertificate(OriginalCertificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure NonFinalOutputCannotBorrowAnUnrelatedInventoryRegister()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Inventory: Record "Item Ledger Entry";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Non-final output cannot borrow the register of an unrelated inventory entry on capture or retry.
        Initialize();

        // [GIVEN] R points to consumption in the same register but not to the capacity entry itself.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Output."Last Output Line" := false;
        Output.Modify(false);
        Inventory.Get(Receipt."Item Rcpt. Entry No.");
        Inventory."Entry No." := Inventory.GetLastEntryNo() + Output."Entry No." + 1;
        Inventory."Entry Type" := Inventory."Entry Type"::Consumption;
        Inventory.Insert(false);
        ItemCount += 1;
        Receipt."Item Rcpt. Entry No." := Inventory."Entry No.";
        Receipt.Modify(false);

        // [WHEN] The original evidence is assessed twice without changes.
        Migration.RunMigration();
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Migration.RunMigration();

        // [THEN] Neither assessment grants compatibility or replaces the original certificate.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-INVENTORY-OUTPUT');
        VerifyRetriedCertificate(Certificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DeletedSourceReceiptRemainsUnproven()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Deleted live source is not inferred from retained posted output.
        Initialize();

        // [GIVEN] R's original live source was deleted.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Source.Delete(false);

        // [WHEN] History is migrated.
        Migration.RunMigration();

        // [THEN] R is retained with a deterministic restrictive certificate.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-LIVE-SOURCE');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RecreatedAfterReceiptSourceIsNotOriginal()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-number replacement after the receipt is not its original line incarnation.
        Initialize();

        // [GIVEN] P was recreated after R with identical business keys.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Source.Delete(false);
        Sleep(20);
        Source.Insert(false);

        // [WHEN] The migration assesses the original creation ordering.
        Migration.RunMigration();

        // [THEN] Number equality does not certify the replacement.
        VerifyUnprovenReceipt(Receipt, 'RCPT-SOURCE-AFTER-RECEIPT');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PartialReceiptIdentityIsAssessed()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Any real standard manufacturing member selects a partial receipt for assessment.
        Initialize();

        // [GIVEN] R has an operation but its production number is missing.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Receipt."Prod. Order No." := '';
        Receipt.Modify(false);

        // [WHEN] The migration enumerates receipt candidates.
        Migration.RunMigration();

        // [THEN] R is not omitted or guessed Native.
        VerifyUnprovenReceipt(Receipt, 'RCPT-PARTIAL-IDENTITY');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReceiptWithoutMatchingOutputIsUnproven()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A conclusive source does not replace the exact posted-output association.
        Initialize();

        // [GIVEN] R has no capacity output matching its posting date.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Output."Posting Date" += 1;
        Output.Modify(false);

        // [WHEN] The source and output are assessed.
        Migration.RunMigration();

        // [THEN] Unrelated output cannot certify R.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-MATCHING-OUTPUT');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompetingReceiptCannotClaimFirstCapacityMatch()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Competing: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Shared capacity relationships do not allocate to the first receipt line.
        Initialize();

        // [GIVEN] R and R2 have the same exact standard output relationship.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Competing := Receipt;
        Competing."Line No." += 10000;
        Competing.Insert(false);

        // [WHEN] Both original candidates are assessed.
        Migration.RunMigration();

        // [THEN] Both outcomes are deterministic ownership uncertainty.
        VerifyUnprovenReceipt(Receipt, 'RCPT-OUTPUT-OWNERSHIP');
        VerifyUnprovenReceipt(Competing, 'RCPT-OUTPUT-OWNERSHIP');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompetingReceiptWithZeroRegisterDoesNotProveSeparation()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Competing: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        InventoryOutput: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An unknown competing output register cannot prove disjoint receipt ownership.
        Initialize();

        // [GIVEN] R2 shares R's tuple but its actual inventory output has no register.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        InventoryOutput.Get(Receipt."Item Rcpt. Entry No.");
        InventoryOutput."Entry No." += 1;
        InventoryOutput."Item Register No." := 0;
        InventoryOutput.Insert(false);
        ItemCount += 1;
        Competing := Receipt;
        Competing."Line No." += 10000;
        Competing."Item Rcpt. Entry No." := InventoryOutput."Entry No.";
        Competing.Insert(false);

        // [WHEN] The migrator assesses the shared original output relationship.
        Migration.RunMigration();

        // [THEN] A nonzero register on R alone does not make either receipt compatible.
        VerifyUnprovenReceipt(Receipt, 'RCPT-OUTPUT-OWNERSHIP');
        VerifyUnprovenReceipt(Competing, 'RCPT-OUTPUT-OWNERSHIP');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompetingReceiptCannotBorrowUnrelatedInventoryRegister()
    var
        Receipt: Record "Purch. Rcpt. Line";
        OtherReceipt: Record "Purch. Rcpt. Line";
        Competing: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        OtherSource: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        OtherOutput: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Distinct registers only prove separation when both belong to the exact receipt tuple.
        Initialize();

        // [GIVEN] R2 shares R's tuple but points to a real output for another production order.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        CreateOriginalReceipt(false, OtherReceipt, OtherSource, OtherOutput);
        Competing := Receipt;
        Competing."Line No." += 10000;
        Competing."Item Rcpt. Entry No." := OtherReceipt."Item Rcpt. Entry No.";
        Competing.Insert(false);

        // [WHEN] Original competing ownership is resolved.
        Migration.RunMigration();

        // [THEN] The unrelated register cannot certify R, while its own original receipt remains compatible.
        VerifyUnprovenReceipt(Receipt, 'RCPT-OUTPUT-OWNERSHIP');
        VerifyUnprovenReceipt(Competing, 'RCPT-OUTPUT-OWNERSHIP');
        VerifyReceiptAssessment(OtherReceipt, "Subc. WIP Evidence State"::LegacyNonWIP,
            'RCPT-LIVE-NONWIP', OtherOutput.SystemId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ArchiveOnlyReceiptCannotAcquireOccurrenceProof()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A matching archive number and line do not establish the receipt's archive occurrence.
        Initialize();

        // [GIVEN] Only an archived version of P remains.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        CreateOriginalArchive(Source);
        Source.Delete(false);

        // [WHEN] Retained archive and receipt history are assessed.
        Migration.RunMigration();

        // [THEN] R remains Unproven, not LegacyWIP or Native by archive consensus.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-LIVE-SOURCE');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConflictingArchiveWIPPreventsNegativeCertificate()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Contradictory original archive WIP history prevents a false non-WIP certificate.
        Initialize();

        // [GIVEN] P was archived as WIP before the retained live flag became false.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        CreateOriginalArchive(Source);
        Source."WIP Item" := false;
        Source.Modify(false);

        // [WHEN] All original incarnations are assessed together.
        Migration.RunMigration();

        // [THEN] R has a precise conflict outcome and migration can retain the history.
        VerifyUnprovenReceipt(Receipt, 'RCPT-ARCHIVE-CONFLICT');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DefaultFalseAndNewPrefixAreNotOwnershipProof()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Default false, ratio one, new destinations and zero native balance do not prove origin.
        Initialize();

        // [GIVEN] P has only defaults and new-app metadata, with otherwise exact output.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Source."Pricelist Cost" := 0;
        Source."Base UM Qty/Pricelist UM Qty" := 1;
        Source."Pricelist UM Qty/Base UM Qty" := 1;
        Source."Subc. Prod. Order No." := Source."Prod. Order No.";
        Source.Modify(false);

        // [WHEN] The migration evaluates original legacy evidence.
        Migration.RunMigration();

        // [THEN] Neither defaults nor converted destinations certify R.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-LEGACY-PROOF');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SignedCapacityCancellationRetainsExecution()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Cancellation: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Net-zero old WIP capacity still proves exact operation execution.
        Initialize();

        // [GIVEN] Positive and cancelling old WIP capacity witnesses net to zero.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Output."WIP Item Qty." := 3;
        Output.Modify(false);
        Cancellation := Output;
        Cancellation."Entry No." += 1;
        Cancellation."WIP Item Qty." := -3;
        Cancellation."Output Quantity" := -3;
        Cancellation.Insert(false);
        CapacityCount += 1;

        // [WHEN] Each original execution witness is captured.
        Migration.RunMigration();

        // [THEN] Routing reference zero remains an exact restricted operation.
        VerifyCapturedExactOperation(Receipt, true, false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CorruptCapturedCertificateFailsWholeMigration()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-count certificate corruption cannot become its own expected value.
        Initialize();

        // [GIVEN] A table subscriber corrupts R's certificate after persistence.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        HistoryTests.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 1);
        BindSubscription(HistoryTests);

        // [WHEN] The whole migrator verifies its frozen expectations.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Completion is refused and legacy remains authoritative.
        VerifyCaptureFailure('RaiseInvariantError');
        UnbindSubscription(HistoryTests);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CorruptCapturedOperationFailsWholeMigration()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-count operation corruption fails independently frozen verification.
        Initialize();

        // [GIVEN] The persisted operation witness is corrupted.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        HistoryTests.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 2);
        BindSubscription(HistoryTests);

        // [WHEN] Original expected operations are verified.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The operation cannot verify against its corrupted persisted state.
        VerifyCaptureFailure('RaiseInvariantError');
        UnbindSubscription(HistoryTests);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CorruptCapturedRootFailsWholeMigration()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A root modified after assignment cannot redefine the original header expectation.
        Initialize();

        // [GIVEN] The assigned root is changed by a table event.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        HistoryTests.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 3);
        BindSubscription(HistoryTests);

        // [WHEN] The whole migrator checks the original incarnation.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The changed root cannot cross a successful completion boundary.
        VerifyCaptureFailure('RaiseInvariantError');
        UnbindSubscription(HistoryTests);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CandidateInsertedAfterCaptureFailsCompletion()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A missing candidate cannot escape verification merely because certificate counts agree.
        Initialize();

        // [GIVEN] R2 is inserted only after the original candidate inventory has frozen.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        HistoryTests.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 4);
        BindSubscription(HistoryTests);

        // [WHEN] Capture persistence starts and the original source coverage is verified.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Independent candidate enumeration refuses completion without disclosing the internal diagnostic.
        VerifyCaptureFailure('RaiseVerificationError');
        UnbindSubscription(HistoryTests);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UntouchedFamilyWithReferenceZeroIsUnused()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        FamilyLine: Record "Prod. Order Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Shared routing reference zero does not conflate executed and untouched family lines.
        Initialize();

        // [GIVEN] R executes line 10000 and line 20000 shares its real reference zero without execution.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        FamilyLine.Get("Production Order Status"::Finished, Source."Prod. Order No.", Source."Prod. Order Line No.");
        FamilyLine."Line No." := 20000;
        FamilyLine.Insert(false);

        // [WHEN] Complete original per-operation evidence is assessed.
        Migration.RunMigration();

        // [THEN] Only the exact executed family is restricted and the untouched capability remains unused.
        VerifyCapturedExactOperation(Receipt, true, false);
        VerifyUnusedCapturedLine(FamilyLine);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingReceiptOperationCapturesLineUncertainty()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A known original line with missing operation is an explicit Line scope, not reference zero.
        Initialize();

        // [GIVEN] R retains its original line but has lost its operation.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Receipt."Operation No." := '';
        Receipt.Modify(false);

        // [WHEN] The original incomplete tuple is captured.
        Migration.RunMigration();

        // [THEN] Restriction uses the smallest independently proven line scope.
        VerifyUnprovenReceipt(Receipt, 'RCPT-PARTIAL-IDENTITY');
        VerifyCapturedUncertainty(Source."Prod. Order No.", Source."Prod. Order Line No.", "Subc. WIP Operation Scope"::Line);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingReceiptLineCapturesRootUncertainty()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Missing family identity retains uncertainty at its proven original header only.
        Initialize();

        // [GIVEN] R retains its original production number but no family line.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Receipt."Prod. Order Line No." := 0;
        Receipt.Modify(false);

        // [WHEN] The original tuple cannot select one production line.
        Migration.RunMigration();

        // [THEN] An explicit Root scope is captured rather than adopting routing reference zero as wildcard.
        VerifyUnprovenReceipt(Receipt, 'RCPT-PARTIAL-IDENTITY');
        VerifyCapturedUncertainty(Source."Prod. Order No.", 0, "Subc. WIP Operation Scope"::Root);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReusedProductionHeaderDoesNotAdoptOldExecution()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Header: Record "Production Order";
        Line: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Old history cannot bind to a production-header replacement merely by recycled number.
        Initialize();

        // [GIVEN] A distinct production incarnation reuses all original business keys after R.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Header.Get("Production Order Status"::Finished, Source."Prod. Order No.");
        Line.Get(Header.Status, Header."No.", Source."Prod. Order Line No.");
        Routing.Get(Header.Status, Header."No.", 0, Source."Routing No.", Source."Operation No.");
        Routing.Delete(false);
        Line.Delete(false);
        Header.Delete(false);
        Sleep(20);
        Header.Insert(false);
        Line.Insert(false);
        Routing.Insert(false);

        // [WHEN] Both original posted history and current capability are captured.
        Migration.RunMigration();

        // [THEN] R remains detached and the replacement's capability is not poisoned.
        VerifyUnprovenReceipt(Receipt, 'RCPT-PRODUCTION-INCARNATION');
        VerifyUnusedCapturedLine(Line);
        VerifyReceiptRootIsDetached(Receipt, Header);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ZeroOutputDoesNotProveNonWIP()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Zero output and zero old WIP do not substitute for matching directional output.
        Initialize();

        // [GIVEN] R's sole capacity row has zero output and zero WIP.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Output."Output Quantity" := 0;
        Output.Modify(false);

        // [WHEN] The migrator checks the actual original posted relationship.
        Migration.RunMigration();

        // [THEN] Zero is absence of proof, not a negative certificate.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-MATCHING-OUTPUT');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingOriginalPurchaseHeaderIsUnproven()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Header: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An orphan historical source line cannot stand in for its missing original header.
        Initialize();

        // [GIVEN] P's header is missing but its retained line and R remain.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Header.Get(Source."Document Type", Source."Document No.");
        Header.Delete(false);

        // [WHEN] Original receipt ownership is assessed.
        Migration.RunMigration();

        // [THEN] R is retained without claiming a conclusive live incarnation.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-LIVE-HEADER');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingFinalInventoryOutputIsUnproven()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        InventoryOutput: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Last-operation capacity must associate to actual original inventory output.
        Initialize();

        // [GIVEN] R has capacity but the matching output register has no inventory entry.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        InventoryOutput.Get(Receipt."Item Rcpt. Entry No.");
        InventoryOutput."Entry Type" := InventoryOutput."Entry Type"::Consumption;
        InventoryOutput.Modify(false);

        // [WHEN] The complete standard output chain is checked.
        Migration.RunMigration();

        // [THEN] Capacity alone does not certify a broken last-operation relationship.
        VerifyUnprovenReceipt(Receipt, 'RCPT-NO-INVENTORY-OUTPUT');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnassociatedInventoryOutputRetainsLineUncertainty()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        InventoryOutput: Record "Item Ledger Entry";
        OtherVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Extra output cannot borrow a compatible capacity row's receipt provenance.
        Initialize();

        // [GIVEN] R has proven non-WIP output and another real output has a different vendor.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        LibraryPurchase.CreateVendor(OtherVendor);
        InventoryOutput.Get(Receipt."Item Rcpt. Entry No.");
        InventoryOutput."Entry No." += 1;
        InventoryOutput."Source No." := OtherVendor."No.";
        InventoryOutput.Insert(false);
        ItemCount += 1;

        // [WHEN] All original inventory outputs are assessed independently.
        Migration.RunMigration();

        // [THEN] R remains compatible, but the unassociated physical output is retained as line uncertainty.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Output.SystemId);
        VerifyCapturedUncertainty(Source."Prod. Order No.", Source."Prod. Order Line No.", "Subc. WIP Operation Scope"::Line);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ConflictingOriginalCapacityOwnershipIsUnproven()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Positive old WIP capacity contradicts a retained false source flag.
        Initialize();

        // [GIVEN] P says non-WIP while its actual receipt output carries old WIP execution.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Output."WIP Item Qty." := 3;
        Output.Modify(false);

        // [WHEN] Original source and output facts are assessed together.
        Migration.RunMigration();

        // [THEN] No false non-WIP certificate is persisted.
        VerifyUnprovenReceipt(Receipt, 'RCPT-OUTPUT-CONFLICT');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OrdinaryReceiptDoesNotReceiveCertificate()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary receipts remain outside the actual authoritative capture predicate.
        Initialize();

        // [GIVEN] R contains none of the six standard manufacturing members.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Receipt."Prod. Order No." := '';
        Receipt."Prod. Order Line No." := 0;
        Receipt."Routing Reference No." := 0;
        Receipt."Routing No." := '';
        Receipt."Operation No." := '';
        Receipt."Work Center No." := '';
        Receipt.Modify(false);

        // [WHEN] The actual migrator captures all original receipt candidates.
        Migration.RunMigration();

        // [THEN] R is neither newly restricted nor guessed Native.
        Assert.IsFalse(Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId), 'Ordinary receipt must remain uncertified.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure AlternateUOMFinishedOutputRemainsCompatible()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Three alternate units with ten base units each do not create false line uncertainty.
        Initialize();

        // [GIVEN] R has proven non-WIP output of thirty base units for three alternate units.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        SetReceiptAlternateUOM(Receipt, Source, Output);

        // [WHEN] Original finished quantities are reconciled with classified inventory output.
        Migration.RunMigration();

        // [THEN] R remains compatible and the finished line is not made uncertain.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Output.SystemId);
        VerifyNoCapturedLineUncertainty(Source);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsSurvivingParentVendorChange()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        OtherVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A surviving certified parent cannot contradict its receipt's vendor.
        Initialize();

        // [GIVEN] P keeps its original SystemId and false WIP flag but now names another real vendor.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        LibraryPurchase.CreateVendor(OtherVendor);
        Source."Buy-from Vendor No." := OtherVendor."No.";
        Source.Modify(false);

        // [WHEN] Original receipt proof is retained on retry.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] A surviving contradictory parent is rejected, not treated as absent evidence.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsSurvivingHeaderVendorChange()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        Header: Record "Purchase Header";
        OtherVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An available original purchase header must retain its receipt vendor relationship.
        Initialize();

        // [GIVEN] H survives with the same identity but its buy-from vendor has changed.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        LibraryPurchase.CreateVendor(OtherVendor);
        Header.Get(Source."Document Type", Source."Document No.");
        Header."Buy-from Vendor No." := OtherVendor."No.";
        Header.Modify(false);

        // [WHEN] The retained receipt is reassessed.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Header evidence cannot contradict the retained compatibility certificate.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsChangedCapacityWitnessVendor()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        OtherVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A surviving original capacity witness cannot acquire contradictory vendor ownership.
        Initialize();

        // [GIVEN] C's original SystemId now names another real subcontractor.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        LibraryPurchase.CreateVendor(OtherVendor);
        Output."Subcontractor No." := OtherVendor."No.";
        Output.Modify(false);

        // [WHEN] The prior receipt certificate is retained.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Available contradictory output evidence is not ignored.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsChangedCapacityWitnessTuple()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A surviving witness must still belong to the complete original receipt relationship.
        Initialize();

        // [GIVEN] C survives with its original SystemId but a different posting date.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Output."Posting Date" += 1;
        Output.Modify(false);

        // [WHEN] The original receipt certificate is retained.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The witness is contradictory rather than missing.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptSurvivesMissingCertifiedParent()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A preexisting missing source retains its immutable certificate and valid receipt proof.
        Initialize();

        // [GIVEN] P was certified before it was deleted; R and its original output still survive.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Source.Delete(false);

        // [WHEN] The same legacy-enabled internal migration entry point is retried.
        Migration.RunMigration();

        // [THEN] The absent parent is a retained tombstone, not a required physical target.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Output.SystemId);
        VerifyRetainedParentTombstone(Receipt, ParentCertificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure FrozenTombstoneCertificateCorruptionFails()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        Capture: Codeunit "IT Subc. WIP Capture";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Missing physical source does not waive frozen certificate equality.
        Initialize();

        // [GIVEN] The original absence and certificate are frozen before the persisted certificate is corrupted.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Source.Delete(false);
        Capture.CaptureOriginals();
        ParentCertificate."Evidence Code" := 'CORRUPTED';
        ParentCertificate.Modify(false);

        // [WHEN] The frozen attempt verifies the completed generation.
        Commit();
        asserterror Capture.BeginPersistence();

        // [THEN] The corrupt persisted certificate cannot become its own expectation.
        VerifyRejectedInvariant();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ContradictoryTombstoneStateCannotBeRetained()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A parent tombstone's state must remain consistent with its surviving certified child.
        Initialize();

        // [GIVEN] P is missing and its stored certificate has been changed from non-WIP to WIP.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Source.Delete(false);
        ParentCertificate."Evidence State" := ParentCertificate."Evidence State"::LegacyWIP;
        ParentCertificate.Modify(false);

        // [WHEN] The retry freezes original tombstone expectations.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Retained contradictory state is not laundered into a valid tombstone.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ParentDeletedAfterCaptureIsNotTombstone()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        Capture: Codeunit "IT Subc. WIP Capture";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A required physical parent cannot become a tombstone after the original presence freezes.
        Initialize();

        // [GIVEN] P is present during capture and deleted only afterward.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Capture.CaptureOriginals();
        Source.Delete(false);

        // [WHEN] The frozen attempt verifies live targets.
        Commit();
        asserterror Capture.BeginPersistence();

        // [THEN] Newly missing live identity remains an error.
        VerifyRejectedInvariant();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReceiptDeletedAfterCaptureIsNotTombstone()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        Capture: Codeunit "IT Subc. WIP Capture";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Receipt candidates always require their frozen original physical identities.
        Initialize();

        // [GIVEN] R is present during capture and deleted only afterward.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Capture.CaptureOriginals();
        Receipt.Delete(false);

        // [WHEN] The frozen attempt verifies receipt identity.
        Commit();
        asserterror Capture.BeginPersistence();

        // [THEN] A receipt is never an allowed purchase-source tombstone.
        VerifyRejectedInvariant();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingReceiptBeforeRetryCannotBeTombstone()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Preexisting receipt absence cannot use the purchase-source exception.
        Initialize();

        // [GIVEN] A previously certified receipt has been deleted before retry.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Receipt.Delete(false);

        // [WHEN] Original retained certificates are verified.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Missing candidate identity is still rejected.
        VerifyRejectedInvariant();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MissingParentAndReceiptCannotUseTombstoneException()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An absent source cannot waive identity without its surviving certified receipt anchor.
        Initialize();

        // [GIVEN] Both P and its certified receipt R are missing before retry.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Source.Delete(false);
        Receipt.Delete(false);

        // [WHEN] Original absence expectations are validated.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Missing receipt identity cannot be hidden behind its parent's tombstone.
        VerifyRejectedInvariant();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RecreatedSourceDoesNotReplaceRetainedParent()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        OtherVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A replacement with the same business keys is not the surviving original parent.
        Initialize();

        // [GIVEN] P is replaced by a new row without old ownership evidence, using another real vendor.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        LibraryPurchase.CreateVendor(OtherVendor);
        Source.Delete(false);
        Source."Pricelist Cost" := 0;
        Source."Buy-from Vendor No." := OtherVendor."No.";
        Source.Insert(false);

        // [WHEN] Retained original receipt ancestry is assessed.
        Migration.RunMigration();

        // [THEN] R keeps the absent original parent identity, not the same-key replacement.
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Output.SystemId);
        VerifyRetainedParentTombstone(Receipt, ParentCertificate);
        VerifyReplacementIsNotParent(Source, ParentCertificate);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsNonWitnessCapacityVendor()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        FirstOutput: Record "Capacity Ledger Entry";
        SecondOutput: Record "Capacity Ledger Entry";
        OtherVendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Matching output outside the selected witness cannot contradict retained receipt ownership.
        Initialize();

        // [GIVEN] R is certified using C1 while matching C2 later names another actual vendor.
        CreateCapturedTwoOutputReceipt(Receipt, Source, FirstOutput, SecondOutput);
        LibraryPurchase.CreateVendor(OtherVendor);
        SecondOutput."Subcontractor No." := OtherVendor."No.";
        SecondOutput.Modify(false);

        // [WHEN] The retained receipt is assessed on retry.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] C2's ownership contradiction rejects the immutable retained certificate.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsNonWitnessPurchaseOrder()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        FirstOutput: Record "Capacity Ledger Entry";
        SecondOutput: Record "Capacity Ledger Entry";
        OtherHeader: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A nonselected matching output cannot acquire a different purchase owner.
        Initialize();

        // [GIVEN] R is certified using C1 while matching C2 later points to another actual order P2.
        CreateCapturedTwoOutputReceipt(Receipt, Source, FirstOutput, SecondOutput);
        LibraryPurchase.CreatePurchHeader(OtherHeader, OtherHeader."Document Type"::Order, Source."Buy-from Vendor No.");
        SecondOutput."Subcontr. Purch. Order No." := OtherHeader."No.";
        SecondOutput.Modify(false);

        // [WHEN] The retained receipt is assessed on retry.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Contradictory purchase ownership is checked beyond the selected witness.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RetainedReceiptRejectsNonWitnessPurchaseLine()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        FirstOutput: Record "Capacity Ledger Entry";
        SecondOutput: Record "Capacity Ledger Entry";
        Header: Record "Purchase Header";
        OtherLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A matching purchase number cannot conceal a nonselected output's different purchase line.
        Initialize();

        // [GIVEN] R is certified using C1 while matching C2 later points to actual line P2 on the same order.
        CreateCapturedTwoOutputReceipt(Receipt, Source, FirstOutput, SecondOutput);
        Header.Get(Source."Document Type", Source."Document No.");
        LibraryPurchase.CreatePurchaseLine(OtherLine, Header, OtherLine.Type::Item, Source."No.", 1);
        SecondOutput."Subcontr. Purch. Order No." := Source."Document No.";
        SecondOutput."Subcontr. Purch. Order Line" := OtherLine."Line No.";
        SecondOutput.Modify(false);

        // [WHEN] The retained receipt is assessed on retry.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The complete applicable output set must retain the original purchase-line ownership.
        VerifyRetainedReceiptConflict();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompatibleTwoOutputReceiptRetainsCertificate()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        FirstOutput: Record "Capacity Ledger Entry";
        SecondOutput: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Multiple matching non-WIP outputs remain compatible with absent optional old ownership.
        Initialize();

        // [GIVEN] C1 and C2 share R's tuple and register with blank optional old vendor and purchase references.
        CreateCapturedTwoOutputReceipt(Receipt, Source, FirstOutput, SecondOutput);

        // [WHEN] Both unchanged matching outputs are reassessed on retry.
        Migration.RunMigration();

        // [THEN] R retains C1's trusted certificate without rejecting C2 or demanding optional old ownership.
        VerifyCompatibleTwoOutputReceipt(Receipt, FirstOutput, SecondOutput);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RestrictedReceiptUndoRejectsBeforeDeletedSourceLookup()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A deleted original PO cannot bypass early undo restriction.
        Initialize();

        // [GIVEN] R is certified WIP and its original live source has been removed.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Migration.RunMigration();
        Source.Delete(false);
        Receipt.SetRecFilter();
        UndoReceipt.SetHideDialog(true);

        // [WHEN] The real receipt undo entry is called.
        Commit();
        asserterror UndoReceipt.Run(Receipt);

        // [THEN] Provenance rejects before capacity reversal or source lookup.
        Assert.ExpectedError('Incompatible legacy WIP');
        Assert.ExpectedErrorCode('Dialog');
        VerifyUndoReceiptUnchanged(Receipt, Output);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnprovenReceiptDirectReopenRejects()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Direct source reopening reports uncertainty rather than inventing WIP.
        Initialize();

        // [GIVEN] R was assessed after its original source was removed.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Source.Delete(false);
        Migration.RunMigration();

        // [WHEN] A caller skips OnRun and directly reopens the source.
        Commit();
        asserterror UndoReceipt.UpdateOrderLine(Receipt);

        // [THEN] The uncertain certificate fails before a missing-PO lookup.
        Assert.ExpectedError('Original compatibility could not be established');
        Assert.ExpectedErrorCode('Dialog');
        VerifyUndoReceiptUnchanged(Receipt, Output);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompatibleNonWIPReceiptReopensItsSource()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
        OriginalReceived: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Compatible non-WIP inverse retains the standard source-update path.
        Initialize();

        // [GIVEN] R has conclusive non-WIP evidence and no native source-use dependency.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        OriginalReceived := Source."Quantity Received";

        // [WHEN] The real undo source-update API runs.
        UndoReceipt.UpdateOrderLine(Receipt);

        // [THEN] Standard received quantity is reversed without synthetic WIP.
        Source.GetBySystemId(Source.SystemId);
        Assert.AreEqual(OriginalReceived - Receipt.Quantity, Source."Quantity Received", 'Standard inverse must remain available.');
        VerifyUndoReceiptUnchanged(Receipt, Output);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompatibleNonWIPUndoStillChecksInvoicing()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        ParentCertificate: Record "Subc. WIP Record Provenance";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Provenance permission is not a bypass of standard invoiced receipt checks.
        Initialize();

        // [GIVEN] R is compatible but has an invoiced quantity.
        CreateCapturedNonWIPReceipt(Receipt, Source, Output, ParentCertificate);
        Receipt."Qty. Rcd. Not Invoiced" := 0;
        Receipt.Modify(false);
        Receipt.SetRecFilter();
        UndoReceipt.SetHideDialog(true);

        // [WHEN] The real undo entry runs.
        Commit();
        asserterror UndoReceipt.Run(Receipt);

        // [THEN] The standard invoicing prerequisite, not provenance, rejects R.
        Assert.ExpectedError('invoiced');
        Assert.ExpectedErrorCode('Dialog');
        VerifyUndoReceiptUnchanged(Receipt, Output);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnrelatedReceiptRetainsStandardUndoChecks()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary item receipts do not require a manufacturing certificate.
        Initialize();

        // [GIVEN] R is an ordinary correction with no manufacturing references.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        ClearReceiptManufacturingIdentity(Receipt);
        Receipt.Correction := true;
        Receipt.Modify(false);
        Migration.RunMigration();
        Receipt.SetRecFilter();
        UndoReceipt.SetHideDialog(true);

        // [WHEN] The real receipt undo entry checks R.
        Commit();
        asserterror UndoReceipt.Run(Receipt);

        // [THEN] Standard selection checks, not a missing certificate, reject R.
        Assert.ExpectedError('No lines with a quantity available for reversal');
        Assert.ExpectedErrorCode('Dialog');
        VerifyUndoReceiptUnchanged(Receipt, Output);
        RestorePremiumSetup();
    end;

    [Test]
    procedure ShipmentScopedThenIntegratedMappingIsStable()
    var
        Original: Record "Transfer Shipment Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Scoped posted mapping and complete capture agree on original reference authority.
        Initialize();

        // [GIVEN] S has conflicting destinations and orphan original references.
        CreateHistoricalShipment(Original);

        // [WHEN] Scoped and integrated phases repeat.
        Migration.MigrateTransferShipmentLines();
        Migration.RunMigration();
        Migration.MigrateTransferShipmentLines();
        Migration.RunMigration();

        // [THEN] Frozen certificate identity and posted values remain coherent.
        VerifyShipmentMapped(Original);
        VerifyTransferCertificate(Database::"Transfer Shipment Line", Original.SystemId,
            Original."Prod. Order No.", Original."Prod. Order Line No.", Original."Operation No.");
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ShipmentProductionOnlyClearsMappedDefaults()
    var
        Original: Record "Transfer Shipment Line";
        Current: Record "Transfer Shipment Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Production-only history owns mapped blanks, zeros and false.
        Initialize();

        // [GIVEN] S has only original production evidence and conflicting purchase/direction/WIP values.
        CreateHistoricalShipment(Original);
        Original."Subcontr. Purch. Order No." := '';
        Original."Subcontr. Purch. Order Line" := 0;
        Original."Return Order" := false;
        Original."Subc. Return Order" := true;
        Original."Transfer WIP Item" := true;
        Original.Modify(false);

        // [WHEN] The complete migration captures and maps S.
        Migration.RunMigration();

        // [THEN] Original defaults overwrite destinations without altering quantities.
        VerifyShipmentMapped(Original);
        Current.Get(Original."Document No.", Original."Line No.");
        Assert.AreEqual('', Current."Subc. Purch. Order No.", 'Mapped blank belongs to the source.');
        Assert.AreEqual(0, Current."Subc. Purch. Order Line No.", 'Mapped zero belongs to the source.');
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PostedHeaderUsesOriginalVendorAndUniqueChildPurchase()
    var
        Original: Record "Transfer Shipment Line";
        Header: Record "Transfer Shipment Header";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Posted report metadata derives from original vendor and unanimous child facts.
        Initialize();

        // [GIVEN] S is a historical return with a vendor and retained outbound/return addresses.
        CreateHistoricalShipment(Original);
        LibraryPurchase.CreateVendor(Vendor);
        Header.Get(Original."Document No.");
        Header."Source Type" := Header."Source Type"::Vendor;
        Header."Source No." := Vendor."No.";
        Header."Transfer-from Address" := 'FROM SNAPSHOT';
        Header."Transfer-to Address" := 'TO SNAPSHOT';
        Header.Modify(false);

        // [WHEN] Complete migration maps lines and header.
        Migration.RunMigration();

        // [THEN] Report source/PO/direction is justified, and addresses remain historical snapshots.
        Header.Get(Header."No.");
        VerifyShipmentHeader(Header, Vendor."No.", Original."Subcontr. Purch. Order No.",
            Original."Subcontr. Purch. Order Line", true);
        Assert.AreEqual('FROM SNAPSHOT', Header."Transfer-from Address", 'Outbound address is protected.');
        Assert.AreEqual('TO SNAPSHOT', Header."Transfer-to Address", 'Return address is protected.');
        VerifyShipmentReport(Header, Vendor."No.", Original."Subcontr. Purch. Order No.", 'FROM SNAPSHOT');
        RestorePremiumSetup();
    end;

    [Test]
    procedure MixedPostedChildrenCannotInventHeaderPurchase()
    var
        Original: Record "Transfer Shipment Line";
        Other: Record "Transfer Shipment Line";
        Header: Record "Transfer Shipment Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Mixed original child POs clear conflicting derived header PO metadata.
        Initialize();

        // [GIVEN] S has two different original purchase relationships.
        CreateHistoricalShipment(Original);
        Other := Original;
        Other."Line No." := 20000;
        Other."Subcontr. Purch. Order No." := 'ANOTHER-HISTORY-PO';
        Other.Insert(false);
        Header.Get(Original."Document No.");
        Header."Subcontr. Purch. Order No." := 'FAKE-PO';
        Header."Subcontr. PO Line No." := 999;
        Header.Modify(false);

        // [WHEN] Complete migration derives metadata from originals, not converted children.
        Migration.RunMigration();

        // [THEN] No arbitrary first child's purchase order becomes the header relationship.
        Header.Get(Header."No.");
        VerifyShipmentHeader(Header, '', '', 0, true);
        VerifyShipmentReport(Header, '', '', '');
        VerifyShipmentMapped(Original);
        VerifyShipmentMapped(Other);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CompletedArchiveMapsExactVersionClassificationAndWIP()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        Header: Record "Purchase Header Archive";
        OtherHeader: Record "Purchase Header Archive";
        OtherOccurrence: Record "Purchase Header Archive";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Exact archived occurrence/version maps completed WIP without cross-version FlowField leakage.
        Initialize();

        // [GIVEN] A has exact Finished routing and another empty version of the same archived order.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        CreateOriginalArchive(Source);
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        Archive."Subc. Prod. Comp. Line No." := 70000;
        Archive."Subc. Last Comp. Due Date" := 20261101D;
        Archive."Subc. Comp. Date Initialized" := true;
        Archive.Modify(false);
        Header.Get(Source."Document Type", Source."Document No.", 1, 1);
        Header."Subcontracting Location Code" := 'OLD-GONE';
        Header."Subc. Location Code" := 'CONFLICT';
        Header.Modify(false);
        OtherHeader := Header;
        OtherHeader."Version No." := 2;
        OtherHeader.Insert(false);
        OtherOccurrence := Header;
        OtherOccurrence."Doc. No. Occurrence" := 2;
        OtherOccurrence.Insert(false);

        // [WHEN] Complete and scoped archive mappings repeat.
        Migration.RunMigration();
        Migration.MigratePurchaseHeaderArchives();
        Migration.MigratePurchaseLineArchives();

        // [THEN] Only A's exact version is classified, with no manufactured balances.
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        Header.CalcFields("Subc. Order");
        OtherHeader.CalcFields("Subc. Order");
        OtherOccurrence.CalcFields("Subc. Order");
        Assert.AreEqual("Subc. Purchase Line Type"::LastOperation, Archive."Subc. Purchase Line Type", 'Exact Finished classification.');
        Assert.IsTrue(Archive."Transfer WIP Item", 'Archived WIP flag maps directly.');
        Assert.IsTrue(Header."Subc. Order", 'Classified archive is subcontracting.');
        Assert.IsFalse(OtherHeader."Subc. Order", 'Another version must not leak classification.');
        Assert.IsFalse(OtherOccurrence."Subc. Order", 'Another occurrence must not leak classification.');
        Header.Get(Header."Document Type", Header."No.", Header."Doc. No. Occurrence", Header."Version No.");
        Assert.AreEqual('OLD-GONE', Header."Subc. Location Code", 'Deleted archived location is a snapshot, not an active validation.');
        Assert.AreEqual(70000, Archive."Subc. Prod. Comp. Line No.", 'Destination-only component identity survives.');
        Assert.AreEqual(20261101D, Archive."Subc. Last Comp. Due Date", 'Destination-only date snapshot survives.');
        Assert.IsTrue(Archive."Subc. Comp. Date Initialized", 'Destination-only date state survives.');
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MigratedWIPShipmentUndoRejectsBeforeLedgerBypass()
    var
        Original: Record "Transfer Shipment Line";
        Current: Record "Transfer Shipment Line";
        UndoShipment: Codeunit "Undo Transfer Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual undo cannot exploit the newly mapped WIP flag to skip missing native ledgers.
        Initialize();

        // [GIVEN] S is fully migrated WIP history without native balances.
        CreateHistoricalShipment(Original);
        Original."WIP Item" := true;
        Original.Modify(false);
        Migration.RunMigration();
        Current.GetBySystemId(Original.SystemId);
        Current.SetRecFilter();
        UndoShipment.SetHideDialog(true);

        // [WHEN] The real public shipment inverse is invoked.
        Commit();
        asserterror UndoShipment.Run(Current);

        // [THEN] Durable original state rejects before the WIP ledger-check bypass.
        Assert.ExpectedError('Incompatible legacy WIP');
        Assert.ExpectedErrorCode('Dialog');
        VerifyShipmentMapped(Original);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure CorruptedMappedShipmentFailsScopedFrozenVerification()
    var
        Original: Record "Transfer Shipment Line";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A changed mapped shipment reference cannot verify against its own converted value.
        Initialize();

        // [GIVEN] A table observer changes S's mapped value after the actual write.
        CreateHistoricalShipment(Original);
        HistoryTests.SetShipmentCorruption(Original.SystemId, false);
        BindSubscription(HistoryTests);

        // [WHEN] Scoped mapping verifies S.
        Commit();
        asserterror Migration.MigrateTransferShipmentLines();

        // [THEN] Frozen mapped identity, not current values, is authoritative.
        VerifySnapshotError('Subc. Prod. Order No.', 'Mapped');
        UnbindSubscription(HistoryTests);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CorruptedProtectedShipmentFailsIntegratedFrozenVerification()
    var
        Original: Record "Transfer Shipment Line";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Protected posted quantities remain independently frozen with operational mappings enabled.
        Initialize();

        // [GIVEN] A table observer changes S's quantity after mapping.
        CreateHistoricalShipment(Original);
        HistoryTests.SetShipmentCorruption(Original.SystemId, true);
        BindSubscription(HistoryTests);

        // [WHEN] The complete migrator verifies mapped and preserved dispositions.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] A same-count quantity change cannot hide behind correct references.
        VerifySnapshotError('Quantity', 'Preserved');
        UnbindSubscription(HistoryTests);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CorruptedMappedCertificateIdentityFailsFrozenVerification()
    var
        Original: Record "Transfer Shipment Line";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Certificate/reference equality is not exempted when original physical identity changes.
        Initialize();

        // [GIVEN] S's certificate is corrupted independently after its actual Insert.
        CreateHistoricalShipment(Original);
        HistoryTests.SetCaptureFault(Original.SystemId, '', 5);
        BindSubscription(HistoryTests);

        // [WHEN] Complete migration verifies the frozen expected mapped certificate.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Mapped document values cannot legitimize the changed certificate identity.
        VerifyCaptureFailure('RaiseInvariantError');
        UnbindSubscription(HistoryTests);
    end;

    [Test]
    procedure MissingArchivedHistoricalRoutingRejectsExactVersion()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        Routing: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An archived-only operation cannot silently retain None when its exact routing has gone.
        Initialize();

        // [GIVEN] A retains WIP evidence but neither its live source nor required Finished operation.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        CreateOriginalArchive(Source);
        Source.Delete(false);
        Routing.SetRange("Prod. Order No.", Source."Prod. Order No.");
        Routing.DeleteAll(false);

        // [WHEN] Required historical classification is checked before any mapping.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The complete archive identity diagnoses the rejected original.
        Assert.ExpectedError(Source."Document No.");
        Assert.ExpectedError('Purchase Line Archive');
        Assert.ExpectedErrorCode('Dialog');
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        Assert.AreEqual("Subc. Purchase Line Type"::None, Archive."Subc. Purchase Line Type", 'No guessed classification.');
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure AmbiguousRetainedStatusesRejectBeforeClassification()
    var
        Source: Record "Purchase Line";
        Line: Record "Prod. Order Line";
        OtherLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        OtherRouting: Record "Prod. Order Routing Line";
        OtherProduction: Record "Production Order";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Released and Finished candidates cannot be reduced to the first matching operation.
        Initialize();

        // [GIVEN] P has two retained exact routing/line candidates.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Released, '');
        OtherProduction.Status := OtherProduction.Status::Finished;
        OtherProduction."No." := Source."Prod. Order No.";
        OtherProduction.Insert(false);
        Line.Get("Production Order Status"::Released, Source."Prod. Order No.", Source."Prod. Order Line No.");
        OtherLine := Line;
        OtherLine.Status := "Production Order Status"::Finished;
        OtherLine.Insert(false);
        Routing.Get(Line.Status, Line."Prod. Order No.", Line."Routing Reference No.", Line."Routing No.", Source."Operation No.");
        OtherRouting := Routing;
        OtherRouting.Status := OtherLine.Status;
        OtherRouting.Insert(false);

        // [WHEN] The migrator captures classification.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Ambiguity is diagnosed before WIP metadata is enabled.
        Assert.ExpectedError(Source."Document No.");
        Assert.ExpectedErrorCode('Dialog');
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NonWIPPurchaseOverwritesConflictingWIPFlag()
    var
        Source: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Original legacy pricing proves ownership of an authoritative false WIP value.
        Initialize();

        // [GIVEN] P is a retained non-WIP operation with a conflicting destination flag.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        Source."WIP Item" := false;
        Source."Pricelist Cost" := 8;
        Source."Transfer WIP Item" := true;
        Source.Modify(false);

        // [WHEN] The scoped and complete purchase phases map P.
        Migration.MigratePurchaseLines();
        Migration.RunMigration();

        // [THEN] False overwrites true without changing completed quantities.
        Source.GetBySystemId(Source.SystemId);
        Assert.IsFalse(Source."Transfer WIP Item", 'False is an authoritative mapped value.');
        Assert.AreEqual("Subc. Purchase Line Type"::LastOperation, Source."Subc. Purchase Line Type", 'Classification still maps.');
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure OpenNonWIPReturnMatchesNativeEquivalentFlowFields()
    var
        Migrated: Record "Prod. Order Component";
        Native: Record "Prod. Order Component";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Mapped return direction feeds the same return/in-transit FlowFields as native metadata.
        Initialize();

        // [GIVEN] T and N have equivalent persisted return work on distinct components.
        CreateEquivalentReturnComponents(Migrated, Native);

        // [WHEN] Scoped then integrated mapping preserves the open non-WIP work.
        Migration.MigrateTransferLines();
        Migration.RunMigration();
        Migrated.CalcFields("RetQtyInTransit (Base)", "RetQtyOnTransOrder (Base)", "Subc. Qty. in Transit (Base)");
        Native.CalcFields("RetQtyInTransit (Base)", "RetQtyOnTransOrder (Base)", "Subc. Qty. in Transit (Base)");

        // [THEN] Return/in-transit behavior matches native work and never becomes outbound.
        VerifyEquivalentReturnFlowFields(Migrated, Native);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ContradictoryActiveReturnRejectsBeforeAnyWrite()
    var
        Migrated: Record "Prod. Order Component";
        Native: Record "Prod. Order Component";
        Transfer: Record "Transfer Line";
        Header: Record "Transfer Header";
        FeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Active header/child direction disagreement is rejected instead of arbitrarily repaired.
        Initialize();

        // [GIVEN] T's original header contradicts its original return child.
        CreateEquivalentReturnComponents(Migrated, Native);
        Transfer.SetRange("Prod. Order No.", Migrated."Prod. Order No.");
        Transfer.FindFirst();
        Header.Get(Transfer."Document No.");
        Header."Return Order" := false;
        Header.Modify(false);

        // [WHEN] The real public read-only precheck asserts compatibility.
        Commit();
        asserterror FeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] It diagnoses the active header without conversion.
        Assert.ExpectedError(Header."No.");
        Assert.ExpectedError('conflicting original');
        Assert.ExpectedErrorCode('Dialog');

        // [WHEN] Scoped mapping independently reasserts the same policy.
        Commit();
        asserterror Migration.MigrateTransferLines();

        // [THEN] The exact active header blocks before references or direction are changed.
        Assert.ExpectedError(Header."No.");
        Assert.ExpectedError('conflicting original');
        Assert.ExpectedErrorCode('Dialog');
        Transfer.Get(Transfer."Document No.", Transfer."Line No.");
        Assert.AreEqual('', Transfer."Subc. Prod. Order No.", 'No mapping before complete expectations.');
        Assert.IsFalse(Transfer."Subc. Return Order", 'Contradictory direction cannot be guessed.');
        VerifyLegacyEnabled();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ReceiptScopedAndIntegratedRepeatRetainsUnmappedRouting()
    var
        Original: Record "Transfer Receipt Line";
        Current: Record "Transfer Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Receipt certificate identity changes only for its actual source fields across repeats.
        Initialize();

        // [GIVEN] R has original references but independent destination-only routing and WIP.
        CreateHistoricalReceipt(Original);

        // [WHEN] Scoped and complete phases repeat.
        Migration.MigrateTransferReceiptLines();
        Migration.RunMigration();
        Migration.MigrateTransferReceiptLines();
        Migration.RunMigration();

        // [THEN] Original references map and destination-only routing/WIP remain frozen.
        Current.GetBySystemId(Original.SystemId);
        VerifyReceiptMapped(Original, Current);
        VerifyTransferCertificate(Database::"Transfer Receipt Line", Original.SystemId,
            Original."Prod. Order No.", Original."Prod. Order Line No.", Original."Subc. Operation No.");
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MappedNonWIPTransferRetainsOriginalRestrictedOperationRoot()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Transfer: Record "Transfer Line";
        Header: Record "Transfer Header";
        Certificate: Record "Subc. WIP Record Provenance";
        SourceCertificate: Record "Subc. WIP Record Provenance";
        ReleaseTransfer: Codeunit "Release Transfer Document";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Mapping previously blank physical references cannot detach a non-WIP document from old restricted execution.
        Initialize();

        // [GIVEN] T references the exact original production operation of executed old WIP.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Header."No." := LibraryUtility.GenerateGUID();
        Header.Insert(false);
        Transfer."Document No." := Header."No.";
        Transfer."Line No." := 10000;
        Transfer."Item No." := Source."No.";
        Transfer."Subcontr. Purch. Order No." := Source."Document No.";
        Transfer."Subcontr. Purch. Order Line" := Source."Line No.";
        Transfer."Prod. Order No." := Source."Prod. Order No.";
        Transfer."Prod. Order Line No." := Source."Prod. Order Line No.";
        Transfer."Routing No." := Source."Routing No.";
        Transfer."Routing Reference No." := Source."Routing Reference No.";
        Transfer."Operation No." := Source."Operation No.";
        Transfer."Work Center No." := Source."Work Center No.";
        Transfer.Insert(false);
        Migration.RunMigration();

        // [WHEN] The actual transfer release tries to operate on that same root/operation.
        Commit();
        asserterror ReleaseTransfer.Release(Header);

        // [THEN] The original root restriction survives the planned physical reference transition.
        Assert.ExpectedError('Incompatible legacy WIP');
        Assert.ExpectedErrorCode('Dialog');
        Certificate.Get(Database::"Transfer Line", Transfer.SystemId);
        SourceCertificate.Get(Database::"Purchase Line", Source.SystemId);
        Assert.AreEqual(SourceCertificate."Root ID", Certificate."Root ID", 'Original cross-table lineage must not be replaced.');
        Assert.AreEqual(WIPCount, SubcontractorWIPLedgerEntry.Count(), 'No native WIP ledger is synthesized.');
        Header.Get(Header."No.");
        Assert.AreEqual(Header.Status::Open, Header.Status, 'Early rejection must not release the transfer.');
        RestorePremiumSetup();
    end;

    [Test]
    procedure OutboundHeaderReportUsesOriginalToAddress()
    var
        Original: Record "Transfer Shipment Line";
        Header: Record "Transfer Shipment Header";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A historical outbound shipment feeds the actual report-data provider without address reconstruction.
        Initialize();

        // [GIVEN] S has an original outbound direction, vendor, and both address snapshots.
        CreateHistoricalShipment(Original);
        Original."Return Order" := false;
        Original."Subc. Return Order" := true;
        Original.Modify(false);
        LibraryPurchase.CreateVendor(Vendor);
        Header.Get(Original."Document No.");
        Header."Source Type" := Header."Source Type"::Vendor;
        Header."Source No." := Vendor."No.";
        Header."Transfer-from Address" := 'FROM SNAPSHOT';
        Header."Transfer-to Address" := 'TO SNAPSHOT';
        Header.Modify(false);

        // [WHEN] Complete migration derives report metadata.
        Migration.RunMigration();

        // [THEN] The actual provider uses outbound TO, vendor identity and the unanimous original PO.
        Header.Get(Header."No.");
        VerifyShipmentHeader(Header, Vendor."No.", Original."Subcontr. Purch. Order No.",
            Original."Subcontr. Purch. Order Line", false);
        VerifyShipmentReport(Header, Vendor."No.", Original."Subcontr. Purch. Order No.", 'TO SNAPSHOT');
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure MigratedArchiveCannotBypassCopyGuardWithRecalculation()
    var
        Source: Record "Purchase Line";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        Current: Record "Purchase Line";
        CopyDocument: Codeunit "Copy Document Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Mapped completed WIP archive metadata cannot become fresh native operating work through Copy Document.
        Initialize();

        // [GIVEN] A has been migrated and T contains unrelated user work.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        CreateOriginalArchive(Source);
        LibraryPurchase.CreatePurchHeader(TargetHeader, TargetHeader."Document Type"::Order, Source."Buy-from Vendor No.");
        LibraryPurchase.CreatePurchaseLine(TargetLine, TargetHeader, TargetLine.Type::Item, Source."No.", 4);
        Migration.RunMigration();
        CopyDocument.SetProperties(true, true, false, false, true, false, false);
        CopyDocument.SetArchDocVal(1, 1);

        // [WHEN] The real archive copy requests Include Header and recalculation.
        Commit();
        asserterror CopyDocument.CopyPurchDoc("Purchase Document Type From"::"Arch. Order", Source."Document No.", TargetHeader);

        // [THEN] The original certificate rejects before target deletion, posting or laundering.
        Assert.ExpectedError('Incompatible legacy WIP');
        Assert.ExpectedErrorCode('Dialog');
        Current.Get(TargetLine."Document Type", TargetLine."Document No.", TargetLine."Line No.");
        Assert.AreEqual(TargetLine.SystemId, Current.SystemId, 'Target work cannot be deleted/reinserted.');
        Assert.AreEqual(TargetLine.Quantity, Current.Quantity, 'Target quantity is protected before copy commits.');
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure UnreceivedLegacyWIPPurchaseStillRejectsBeforeMapping()
    var
        Source: Record "Purchase Line";
        Current: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Completed-WIP mapping does not permit unreceived legacy WIP work.
        Initialize();

        // [GIVEN] P has unreceived WIP outstanding quantities.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Released, '');
        SetOutstandingWIP(Source, 0);

        // [WHEN] The purchase helper executes its conclusive prerequisite assertion.
        Commit();
        asserterror Migration.MigratePurchaseLines();

        // [THEN] Operational metadata and legacy setup remain unchanged.
        Assert.ExpectedError('still open purchase orders with WIP');
        Assert.ExpectedErrorCode('Dialog');
        Current.GetBySystemId(Source.SystemId);
        VerifyPurchaseUnchanged(Source, Current);
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PartiallyReceivedLegacyWIPPurchaseStillRejectsBeforeMapping()
    var
        Source: Record "Purchase Line";
        Current: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Partly received legacy WIP is not mistaken for completed retained history.
        Initialize();

        // [GIVEN] P is received in part with remaining old-WIP work.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Released, '');
        SetOutstandingWIP(Source, 1);

        // [WHEN] The complete migration asserts prerequisites under locks.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] There is no classification/WIP write or balance reconstruction.
        Assert.ExpectedError('still open purchase orders with WIP');
        Assert.ExpectedErrorCode('Dialog');
        Current.GetBySystemId(Source.SystemId);
        VerifyPurchaseUnchanged(Source, Current);
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure OutstandingLegacyWIPTransferStillRejectsBeforeMapping()
    var
        Header: Record "Transfer Header";
        Transfer: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] New completed transfer metadata does not reopen persisted outstanding old-WIP transfers.
        Initialize();

        // [GIVEN] T has nonzero original WIP outstanding quantity.
        Header."No." := LibraryUtility.GenerateGUID();
        Header.Insert(false);
        Transfer."Document No." := Header."No.";
        Transfer."Line No." := 10000;
        Transfer."WIP Item" := true;
        Transfer."WIP Outstanding Qty." := 3;
        Transfer.Insert(false);

        // [WHEN] The complete migration asserts prerequisites.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] It does not enable operational flags or alter old work.
        Assert.ExpectedError('still open transfer orders with WIP');
        Assert.ExpectedErrorCode('Dialog');
        Transfer.GetBySystemId(Transfer.SystemId);
        Assert.IsFalse(Transfer."Transfer WIP Item", 'No flag mapping before prerequisite success.');
        Assert.AreEqual(3, Transfer."WIP Outstanding Qty.", 'Old outstanding work is not recalculated.');
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ConflictingLiveWIPFlagsPlanOriginalSourceSelection()
    var
        Migrated: Record "Prod. Order Component";
        Native: Record "Prod. Order Component";
        Transfer: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] False original WIP mapping plans the physical source-selection identity before writing conflicting flags.
        Initialize();

        // [GIVEN] T's native destination flags select a different source operation than its old non-WIP return.
        CreateEquivalentReturnComponents(Migrated, Native);
        Transfer.SetRange("Prod. Order No.", Migrated."Prod. Order No.");
        Transfer.FindFirst();
        Transfer."Subc. Return Order" := true;
        Transfer."Transfer WIP Item" := true;
        Transfer."Subc. Operation No." := 'CONFLICT';
        Transfer.Modify(false);

        // [WHEN] The complete migrator freezes certificates before changing any live reference or flag.
        Migration.RunMigration();

        // [THEN] The expected certificate agrees with original previous-operation evidence, not the old conflicting destination.
        Transfer.GetBySystemId(Transfer.SystemId);
        VerifyPlannedTransferSourceSelection(Transfer);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NativePurchaseReferencesPreserveFlagsAndClassification()
    var
        Source: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Exact standard production references and old defaults cannot claim a native purchase.
        Initialize();

        // [GIVEN] P has new WIP/classification/location and no old purchase ownership evidence.
        CreateNativeOnlyPurchase(Source);

        // [WHEN] Scoped and integrated mapping repeat across a completed capture.
        Migration.MigratePurchaseLines();
        Migration.RunMigration();
        Migration.MigratePurchaseLines();
        Migration.RunMigration();

        // [THEN] Standard references do not authorize any legacy overwrite.
        VerifyPreservedNativePurchase(Source);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NativeArchiveVersionPreservesFlagsAndClassification()
    var
        Source: Record "Purchase Line";
        NativeArchive: Record "Purchase Line Archive";
        OtherOccurrence: Record "Purchase Line Archive";
        LegacyVersion: Record "Purchase Line Archive";
        Header: Record "Purchase Header Archive";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Old pricing in one archived version cannot claim native sibling versions or occurrences.
        Initialize();

        // [GIVEN] A1 and A2 are native snapshots; only version V2 has original legacy pricing proof.
        CreateNativeOnlyPurchase(Source);
        CreateOriginalArchive(Source);
        NativeArchive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        SetArchiveProtectedSnapshot(NativeArchive);
        Header.Get(Source."Document Type", Source."Document No.", 1, 1);
        Header."Version No." := 2;
        Header.Insert(false);
        LegacyVersion := NativeArchive;
        LegacyVersion."Version No." := Header."Version No.";
        LegacyVersion."Pricelist Cost" := 8;
        LegacyVersion.Insert(false);
        Header."Version No." := 1;
        Header."Doc. No. Occurrence" := 2;
        Header.Insert(false);
        OtherOccurrence := NativeArchive;
        OtherOccurrence."Doc. No. Occurrence" := Header."Doc. No. Occurrence";
        OtherOccurrence.Insert(false);

        // [WHEN] Both archive helpers and the complete migration repeat.
        Migration.MigratePurchaseLineArchives();
        Migration.MigratePurchaseHeaderArchives();
        Migration.RunMigration();
        Migration.MigratePurchaseLineArchives();
        Migration.RunMigration();

        // [THEN] Only V2 owns false WIP and classification; all native flags and exact header snapshots survive.
        VerifyPreservedNativeArchive(NativeArchive);
        VerifyPreservedNativeArchive(OtherOccurrence);
        VerifyLegacyNonWIPArchive(LegacyVersion);
        VerifyPreservedNativePurchase(Source);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure CurrentNativePurchaseAndArchiveCertificatesRemainUnchanged()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        PurchaseCertificate: Record "Subc. WIP Record Provenance";
        ArchiveCertificate: Record "Subc. WIP Record Provenance";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual Native purchase/archive certificates do not authorize clearing a flag outside physical certificate identity.
        Initialize();

        // [GIVEN] The real typed producer and archive descendant API certify P and A in the current generation.
        Migration.RunMigration();
        CreateNativeOnlyPurchase(Source);
        Source."Quantity Received" := 0;
        Source."Qty. Received (Base)" := 0;
        Source.Modify(false);
        ProductionLine.Get("Production Order Status"::Released, Source."Prod. Order No.", Source."Prod. Order Line No.");
        Routing.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.",
            ProductionLine."Routing No.", Source."Operation No.");
        Manager.CertifyFreshPurchaseLine(Source, ProductionLine, Routing);
        PurchaseCertificate.Get(Database::"Purchase Line", Source.SystemId);
        CreateOriginalArchive(Source);
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        Manager.RegisterPostedDescendant(Database::"Purchase Line", Source.SystemId, Database::"Purchase Line Archive", Archive.SystemId);
        ArchiveCertificate.Get(Database::"Purchase Line Archive", Archive.SystemId);

        // [WHEN] Scoped and full migration verification are retried.
        Migration.MigratePurchaseLines();
        Migration.MigratePurchaseLineArchives();
        Migration.RunMigration();
        Migration.RunMigration();

        // [THEN] Both real Native certificates and their unrepresented WIP/classification fields are unchanged.
        VerifyPreservedNativePurchase(Source);
        VerifyPreservedNativeArchive(Archive);
        VerifyPreservedNativeCertificate(PurchaseCertificate);
        VerifyPreservedNativeCertificate(ArchiveCertificate);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure LegacyWitnessOwnsFalsePurchaseAndArchiveWIP()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An exact original transfer witness proves old false ownership without old pricing or WIP true.
        Initialize();

        // [GIVEN] P and A have only default old local members but an exact old transfer relationship.
        CreateNativeOnlyPurchase(Source);
        CreateLegacyPurchaseTransferWitness(Source);
        CreateOriginalArchive(Source);
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");

        // [WHEN] Full and scoped phases apply the same positive legacy witness policy.
        Migration.RunMigration();
        Migration.MigratePurchaseLines();
        Migration.MigratePurchaseLineArchives();
        Migration.RunMigration();

        // [THEN] Both false WIP values overwrite conflicting true and gain consistent LegacyNonWIP provenance.
        VerifyLegacyNonWIPPurchase(Source);
        VerifyLegacyNonWIPArchive(Archive);
        VerifyLegacyPurchaseCertificates(Source, Archive);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NativePurchaseAndArchiveMissingRoutingDoNotBlock()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        Routing: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary native-only purchase/archive rows do not demand legacy historical classification.
        Initialize();

        // [GIVEN] P has no old ownership and its former historical routing is absent.
        CreateNativeOnlyPurchase(Source);
        CreateOriginalArchive(Source);
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        Routing.SetRange("Prod. Order No.", Source."Prod. Order No.");
        Routing.DeleteAll(false);

        // [WHEN] The complete migrator applies required historical checks only to positively owned legacy lines.
        Migration.RunMigration();

        // [THEN] Native fields remain intact instead of making the whole migration fail.
        VerifyPreservedNativePurchase(Source);
        VerifyPreservedNativeArchive(Archive);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PreservedNativePurchaseWIPCorruptionRejects()
    var
        Source: Record "Purchase Line";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-count corruption of an unmapped native WIP flag still fails full frozen verification.
        Initialize();

        // [GIVEN] A callback will clear P's preserved WIP flag after immutable expectations are frozen.
        CreateNativeOnlyPurchase(Source);
        HistoryTests.SetCaptureFault(Source.SystemId, '', 6);
        BindSubscription(HistoryTests);

        // [WHEN] The complete captured migration reaches persistence.
        Commit();
        asserterror Migration.RunMigration();
        UnbindSubscription(HistoryTests);

        // [THEN] A field absent from certificate identity is nevertheless protected by the original row snapshot.
        Assert.ExpectedError('Migration verification failed');
        Assert.ExpectedErrorCode('Dialog');
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PreservedNativeArchiveWIPCorruptionRejects()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Exact archive native WIP remains frozen even though no mapped flag or certificate identity would expose a change.
        Initialize();

        // [GIVEN] A callback will clear A's preserved WIP flag without changing row count.
        CreateNativeOnlyPurchase(Source);
        CreateOriginalArchive(Source);
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        HistoryTests.SetCaptureFault(Archive.SystemId, '', 7);
        BindSubscription(HistoryTests);

        // [WHEN] Complete migration starts persistence.
        Commit();
        asserterror Migration.RunMigration();
        UnbindSubscription(HistoryTests);

        // [THEN] Exact-version preserved fields still participate in full original/expected verification.
        Assert.ExpectedError('Migration verification failed');
        Assert.ExpectedErrorCode('Dialog');
        VerifyLegacyEnabled();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ArchiveOnlyVersionsRetainDistinctDeletedLocationSnapshots()
    var
        FirstSource: Record "Purchase Line";
        SecondSource: Record "Purchase Line";
        FirstLine: Record "Purchase Line Archive";
        SecondLine: Record "Purchase Line Archive";
        OtherOccurrence: Record "Purchase Line Archive";
        FirstHeader: Record "Purchase Header Archive";
        SecondHeader: Record "Purchase Header Archive";
        OtherHeader: Record "Purchase Header Archive";
        DeletedLocation: Record Location;
        OtherDeletedLocation: Record Location;
        CurrentLocation: Record Location;
        WorkCenter: Record "Work Center";
        Vendor: Record Vendor;
        Header: Record "Purchase Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Archive-only versions and occurrences retain exact original classification and deleted locations.
        Initialize();

        // [GIVEN] A1 and A2 belong to distinct exact operations with no surviving live purchase document.
        CreateCompletedWIPPurchase(FirstSource, "Production Order Status"::Finished, '');
        CreateCompletedWIPPurchase(SecondSource, "Production Order Status"::Released, '20');
        SetPurchaseNonWIP(SecondSource);
        SecondSource."Buy-from Vendor No." := FirstSource."Buy-from Vendor No.";
        SecondSource."Pay-to Vendor No." := FirstSource."Pay-to Vendor No.";
        SecondSource.Modify(false);
        WorkCenter.Get(SecondSource."Work Center No.");
        WorkCenter."Subcontractor No." := FirstSource."Buy-from Vendor No.";
        WorkCenter.Modify(false);
        CreateOriginalArchive(FirstSource);
        FirstLine.Get(FirstSource."Document Type", FirstSource."Document No.", 1, 1, FirstSource."Line No.");
        SetArchiveProtectedSnapshot(FirstLine);
        SetArchivedCommercialSnapshot(FirstLine);
        FirstHeader.Get(FirstSource."Document Type", FirstSource."Document No.", 1, 1);
        LibraryWarehouse.CreateLocation(DeletedLocation);
        LibraryWarehouse.CreateLocation(OtherDeletedLocation);
        LibraryWarehouse.CreateLocation(CurrentLocation);
        FirstHeader."Subcontracting Location Code" := DeletedLocation.Code;
        FirstHeader."Subc. Location Code" := 'CONFLICT';
        FirstHeader.Modify(false);
        SecondHeader := FirstHeader;
        SecondHeader."Version No." := 2;
        SecondHeader."Subcontracting Location Code" := OtherDeletedLocation.Code;
        SecondHeader.Insert(false);
        SecondLine.TransferFields(SecondSource);
        SecondLine."Document No." := FirstHeader."No.";
        SecondLine."Doc. No. Occurrence" := 1;
        SecondLine."Version No." := 2;
        SecondLine.Insert(false);
        SetArchiveProtectedSnapshot(SecondLine);
        SetArchivedCommercialSnapshot(SecondLine);
        OtherHeader := FirstHeader;
        OtherHeader."Doc. No. Occurrence" := 2;
        OtherHeader."Subcontracting Location Code" := '';
        OtherHeader.Insert(false);
        OtherOccurrence := FirstLine;
        OtherOccurrence."Doc. No. Occurrence" := 2;
        OtherOccurrence.Insert(false);
        Vendor.Get(FirstSource."Buy-from Vendor No.");
        Vendor."Subcontracting Location Code" := CurrentLocation.Code;
        Vendor.Modify(false);
        FirstSource.Delete(false);
        Header.Get(FirstSource."Document Type", FirstSource."Document No.");
        Header.Delete(false);
        SecondSource.Delete(false);
        Header.Get(SecondSource."Document Type", SecondSource."Document No.");
        Header.Delete(false);
        DeletedLocation.Delete(false);
        OtherDeletedLocation.Delete(false);

        // [WHEN] Complete migration and scoped archive mappings repeat.
        Migration.RunMigration();
        Migration.MigratePurchaseHeaderArchives();
        Migration.MigratePurchaseLineArchives();

        // [THEN] Historical locations are not revalidated and one operation/version cannot classify another.
        VerifyMappedArchive(FirstHeader, FirstLine, "Subc. Purchase Line Type"::LastOperation, true);
        VerifyMappedArchive(SecondHeader, SecondLine, "Subc. Purchase Line Type"::NotLastOperation, false);
        VerifyMappedArchive(OtherHeader, OtherOccurrence, "Subc. Purchase Line Type"::LastOperation, true);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ActualNonWIPArchiveStoreAndRestoreRetainsOldProof()
    var
        Source: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
        Output: Record "Capacity Ledger Entry";
        SourceHeader: Record "Purchase Header";
        Archive: Record "Purchase Line Archive";
        ArchiveHeader: Record "Purchase Header Archive";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        SourceCertificate: Record "Subc. WIP Record Provenance";
        ArchiveCertificate: Record "Subc. WIP Record Provenance";
        TargetCertificate: Record "Subc. WIP Record Provenance";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocument: Codeunit "Copy Document Mgt.";
        NextLineNo: Integer;
        LinesNotCopied: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real archive creation and supported non-WIP restore retain original operation and legacy proof.
        Initialize();

        // [GIVEN] P is positively legacy-owned non-WIP with an exact retained operation, not a native default.
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Migration.RunMigration();
        Source.Get(Source."Document Type", Source."Document No.", Source."Line No.");
        SourceHeader.Get(Source."Document Type", Source."Document No.");
        SourceCertificate.Get(Database::"Purchase Line", Source.SystemId);
        ArchiveManagement.StorePurchDocument(SourceHeader, false);
        ArchiveHeader.Get(SourceHeader."Document Type", SourceHeader."No.", SourceHeader."Doc. No. Occurrence", 1);
        Archive.Get(Source."Document Type", Source."Document No.", SourceHeader."Doc. No. Occurrence", 1, Source."Line No.");
        ArchiveCertificate.Get(Database::"Purchase Line Archive", Archive.SystemId);
        LibraryPurchase.CreatePurchHeader(TargetHeader, TargetHeader."Document Type"::Order, Source."Buy-from Vendor No.");
        CopyDocument.SetProperties(false, false, false, false, true, false, false);

        // [WHEN] Actual source-aware archive restore inserts T without recalculating the operation relationship.
        Assert.IsTrue(CopyDocument.CopyArchPurchLine(TargetHeader, TargetLine, ArchiveHeader, Archive, NextLineNo, LinesNotCopied, false), 'Supported non-WIP archive restores.');

        // [THEN] Both new descendants keep the old state/root and each actual source SystemId.
        TargetCertificate.Get(Database::"Purchase Line", TargetLine.SystemId);
        VerifyArchiveDescendant(SourceCertificate, ArchiveCertificate, Database::"Purchase Line", Source.SystemId);
        VerifyArchiveDescendant(ArchiveCertificate, TargetCertificate, Database::"Purchase Line Archive", Archive.SystemId);
        VerifyRestoredOperation(Source, Archive, TargetLine);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure ActualWIPArchiveStoresMetadataAndRejectsOperatingRestore()
    var
        Source: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
        Output: Record "Capacity Ledger Entry";
        Header: Record "Purchase Header";
        Archive: Record "Purchase Line Archive";
        ArchiveHeader: Record "Purchase Header Archive";
        TargetHeader: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        SourceCertificate: Record "Subc. WIP Record Provenance";
        ArchiveCertificate: Record "Subc. WIP Record Provenance";
        ArchiveManagement: Codeunit ArchiveManagement;
        CopyDocument: Codeunit "Copy Document Mgt.";
        NextLineNo: Integer;
        LinesNotCopied: Integer;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real archiving stores completed WIP metadata but cannot create an operable native copy.
        Initialize();

        // [GIVEN] P has original WIP receipt/output proof and the assessment is complete.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Migration.RunMigration();
        Source.Get(Source."Document Type", Source."Document No.", Source."Line No.");
        Header.Get(Source."Document Type", Source."Document No.");
        SourceCertificate.Get(Database::"Purchase Line", Source.SystemId);

        // [WHEN] Standard archiving creates a new archive incarnation from P.
        ArchiveManagement.StorePurchDocument(Header, false);

        // [THEN] Classification and WIP survive, together with the original restrictive parent proof.
        ArchiveHeader.Get(Header."Document Type", Header."No.", Header."Doc. No. Occurrence", 1);
        Archive.Get(Source."Document Type", Source."Document No.", Header."Doc. No. Occurrence", 1, Source."Line No.");
        ArchiveCertificate.Get(Database::"Purchase Line Archive", Archive.SystemId);
        Assert.IsTrue(Archive."Transfer WIP Item", 'Real archive creation retains true WIP.');
        Assert.AreEqual(Source."Subc. Purchase Line Type", Archive."Subc. Purchase Line Type", 'Real archive creation retains classification.');
        Assert.AreEqual("Subc. WIP Evidence State"::LegacyWIP, ArchiveCertificate."Evidence State", 'A new archive is not new native work.');
        Assert.AreEqual(SourceCertificate."Root ID", ArchiveCertificate."Root ID", 'Original operation root survives.');
        Assert.AreEqual(Source.SystemId, ArchiveCertificate."Parent SystemId", 'Actual source incarnation is retained.');
        LibraryPurchase.CreatePurchHeader(TargetHeader, TargetHeader."Document Type"::Order, Source."Buy-from Vendor No.");
        CopyDocument.SetProperties(false, false, false, false, true, false, false);

        // [WHEN] A direct operating copy attempts to restore the new archive.
        Commit();
        asserterror CopyDocument.CopyArchPurchLine(TargetHeader, TargetLine, ArchiveHeader, Archive, NextLineNo, LinesNotCopied, false);

        // [THEN] Restriction rejects before any target line is inserted.
        Assert.ExpectedError('Incompatible legacy WIP');
        Assert.ExpectedErrorCode('Dialog');
        TargetLine.SetRange("Document Type", TargetHeader."Document Type");
        TargetLine.SetRange("Document No.", TargetHeader."No.");
        Assert.RecordIsEmpty(TargetLine);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure FrozenArchiveStandardSnapshotCorruptionRejects()
    var
        Source: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        Current: Record "Purchase Line Archive";
        HistoryTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A mapped archived line cannot turn corruption of protected component metadata into its expectation.
        Initialize();

        // [GIVEN] A has protected 20551-20553 values and a real post-persistence fault subscriber.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        CreateOriginalArchive(Source);
        Archive.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        SetArchiveProtectedSnapshot(Archive);
        HistoryTests.SetCaptureFault(Archive.SystemId, '', 8);
        BindSubscription(HistoryTests);

        // [WHEN] The real migration modifies A and its after-modify subscriber corrupts a protected field.
        Commit();
        asserterror Migration.RunMigration();
        UnbindSubscription(HistoryTests);

        // [THEN] Frozen full-row verification fails and the original standard snapshots survive rollback.
        Assert.ExpectedError('Subc. Prod. Comp. Line No.');
        Assert.ExpectedErrorCode('Dialog');
        Current.GetBySystemId(Archive.SystemId);
        VerifyArchiveStandardSnapshot(Archive, Current);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    procedure FullPriceKeyUpsertRetainsNativePriceOnRepeat()
    var
        LegacyPrice: Record "Subcontractor Prices";
        ExistingPrice: Record "Subcontractor Price";
        NativePrice: Record "Subcontractor Price";
        OtherLegacyPrice: Record "Subcontractor Prices";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Compound keys distinguish nonblank variants and tasks, and repeat migration loses no native price.
        Initialize();

        // [GIVEN] P has all nine key members, a conflicting destination and an unrelated native variant.
        CreatePriceFixture(LegacyPrice, ExistingPrice, NativePrice);
        OtherLegacyPrice := LegacyPrice;
        OtherLegacyPrice."Standard Task Code" := '';
        OtherLegacyPrice."Direct Unit Cost" := 70;
        OtherLegacyPrice.Insert(false);

        // [WHEN] Both integrated and scoped conversion repeat the full-key upsert.
        Migration.RunMigration();
        Migration.MigrateSubcontractorPrices();
        Migration.RunMigration();

        // [THEN] Each original source key has its own immutable standard values and N is untouched.
        VerifyMappedPrice(LegacyPrice, ExistingPrice."IT Test Partner Value");
        VerifyMappedPrice(OtherLegacyPrice, '');
        Assert.IsTrue(ExistingPrice.GetBySystemId(ExistingPrice.SystemId), 'Full-key upsert preserves the existing incarnation.');
        VerifyPriceUnchanged(NativePrice);
        VerifyPriceCount(LegacyPrice."Item No.", 3);
        RestorePremiumSetup();
    end;

    [Test]
    procedure CustomPriceMappingPersistsOnInsertAndUpsert()
    var
        LegacyPrice: Record "Subcontractor Prices";
        ExistingPrice: Record "Subcontractor Price";
        NativePrice: Record "Subcontractor Price";
        PriceTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A typed partner callback can map only its extension field on insert and repeated update.
        Initialize();

        // [GIVEN] P has no destination; the test-app subscriber maps its partner field from the typed source.
        CreatePriceFixture(LegacyPrice, ExistingPrice, NativePrice);
        ExistingPrice.Delete(false);
        PriceTests.SetPriceFault(LegacyPrice."Item No.", 0);
        BindSubscription(PriceTests);

        // [WHEN] Actual integrated insert, scoped update and integrated update invoke the event.
        Migration.RunMigration();
        ExistingPrice.Get(LegacyPrice."Vendor No.", LegacyPrice."Item No.", LegacyPrice."Work Center No.",
            LegacyPrice."Variant Code", LegacyPrice."Standard Task Code", LegacyPrice."Start Date",
            LegacyPrice."Unit of Measure Code", LegacyPrice."Minimum Quantity", LegacyPrice."Currency Code");
        ExistingPrice."IT Test Partner Value" := 'CUSTOM-BEFORE-UPDATE';
        ExistingPrice.Modify(false);
        Migration.MigrateSubcontractorPrices();
        Migration.RunMigration();
        UnbindSubscription(PriceTests);

        // [THEN] Custom mapping survives frozen verification without exempting any standard value or N.
        LegacyPrice.GetBySystemId(LegacyPrice.SystemId);
        VerifyMappedPrice(LegacyPrice, 'PARTNER-' + Format(LegacyPrice."Direct Unit Cost", 0, 9));
        VerifyPriceUnchanged(NativePrice);
        VerifyPriceCount(LegacyPrice."Item No.", 2);
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceVendorKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot redirect the vendor key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(1);

        // [WHEN] The actual price callback changes the vendor.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceItemKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot redirect the item key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(2);

        // [WHEN] The actual price callback changes the item.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceWorkCenterKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot redirect the work-center key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(3);

        // [WHEN] The actual price callback changes the work center.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceVariantKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot clear the nonblank variant key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(4);

        // [WHEN] The actual price callback clears its variant.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceStandardTaskKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot clear the nonblank standard-task key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(5);

        // [WHEN] The actual price callback clears its task.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceStartingDateKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot change the starting-date key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(6);

        // [WHEN] The actual price callback changes its start.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceUOMKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot clear the nonblank UOM key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(7);

        // [WHEN] The actual price callback clears its UOM.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceMinimumQuantityKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot change the minimum-quantity key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(8);

        // [WHEN] The actual price callback changes its minimum quantity.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceCurrencyKeyMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot clear the nonblank currency key.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(9);

        // [WHEN] The actual price callback clears its currency.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceEndingDateMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot change the source-derived ending date.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(10);

        // [WHEN] The actual price callback changes its end.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceDirectUnitCostMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot change the source-derived cost.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(11);

        // [WHEN] The actual price callback changes its cost.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceMinimumAmountMutationRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The partner cannot change the source-derived minimum amount.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(12);

        // [WHEN] The actual price callback changes its minimum amount.
        Commit();
        AssertPriceMappingError('protected standard fields', 'Dialog');

        // [THEN] Conversion explicitly rejects and both destination rows roll back unchanged.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceSubscriberErrorRollsBack()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A subscriber error rolls back its writes and all earlier conversion work.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(13);

        // [WHEN] The callback writes N and errors.
        Commit();
        AssertPriceMappingError(PricePartnerErr, 'Dialog');

        // [THEN] No custom, native or mapped value leaks out of the failed attempt.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure PriceSubscriberCommitRollsBack()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A callback cannot commit its writes through the migration no-commit scope.
        Initialize();

        // [GIVEN] P has a full original key and an existing destination.
        CreatePriceRejectionCase(14);

        // [WHEN] The callback writes N and attempts Commit.
        Commit();
        AssertPriceMappingError('prohibited', 'DB:');

        // [THEN] The platform rejects the commit and the failed attempt is atomic.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NewPriceKeyMutationLeavesNoOrphan()
    var
        LegacyPrice: Record "Subcontractor Prices";
        ExistingPrice: Record "Subcontractor Price";
        NativePrice: Record "Subcontractor Price";
        PriceTests: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Redirecting a new row's key rejects before persistence without an orphan or native loss.
        Initialize();

        // [GIVEN] P has no destination and the subscriber clears its nonblank variant.
        CreatePriceFixture(LegacyPrice, ExistingPrice, NativePrice);
        ExistingPrice.Delete(false);
        PriceTests.SetPriceFault(LegacyPrice."Item No.", 4);
        BindSubscription(PriceTests);

        // [WHEN] The real scoped insert path raises the typed price callback.
        Commit();
        asserterror Migration.MigrateSubcontractorPrices();
        UnbindSubscription(PriceTests);

        // [THEN] No migrated row or duplicate is inserted and the native variant is untouched.
        Assert.ExpectedError('protected standard fields');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPriceUnchanged(NativePrice);
        VerifyPriceCount(LegacyPrice."Item No.", 1);
        RestorePremiumSetup();
    end;

    [Test]
    procedure PersistedPriceCorruptionCannotBecomeExpected()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-count corruption after persistence fails the original frozen standard expectation.
        Initialize();

        // [GIVEN] P permits custom mapping while standard expectations are frozen.
        CreatePriceRejectionCase(15);

        // [WHEN] An actual after-modify event changes its persisted cost.
        Commit();
        AssertPriceMappingError('Direct Unit Cost', 'Dialog');

        // [THEN] Integrated verification rejects rather than learning the changed cost.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    procedure NativePriceCustomCorruptionStillRejects()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The custom-field allowance applies only to original legacy-owned keys, not native-only prices.
        Initialize();

        // [GIVEN] P permits custom mapping but N's partner value is preserved.
        CreatePriceRejectionCase(16);

        // [WHEN] P's callback also changes N's custom field.
        Commit();
        AssertPriceMappingError('IT Test Partner Value', 'Dialog');

        // [THEN] Full-row native-only verification rejects and rolls back both rows.
        VerifyPriceMappingRolledBack();
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableMigratesHistoricalItemOnly()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The real setup action reaches all mappings with only orphan ILE history.
        Initialize();

        // [GIVEN] I has four old references and conflicting new references, without live documents.
        CreateItemLedgerEntry(Original);
        VerifyHistoricalItemDocumentsAbsent(Original);

        // [WHEN] The actual public setup disable action is confirmed.
        InvokePublicDisable();

        // [THEN] All four references map, protected history survives, and assessment precedes disable.
        VerifyItemMapped(Original);
        VerifyPublicDisableComplete();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableAssessesPartialReceiptOnly()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Assessment-only history cannot skip the migrator or be guessed Native.
        Initialize();

        // [GIVEN] R has only a standard manufacturing member, no legacy mapping source.
        CreateAssessmentOnlyReceipt(Receipt);

        // [WHEN] The actual public setup disable action is confirmed.
        InvokePublicDisable();

        // [THEN] R receives an exact Unproven certificate before the legacy flag changes.
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Assert.AreEqual(Certificate."Evidence State"::Unproven, Certificate."Evidence State", 'Partial identity cannot prove origin.');
        Assert.AreEqual('RCPT-PARTIAL-IDENTITY', Certificate."Evidence Code", 'Retain the deterministic assessment reason.');
        VerifyPublicDisableComplete();
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('DeclinePublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableCancellationRetainsOriginalHistory()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Cancellation at the actual migration confirmation cannot disable or map history.
        Initialize();

        // [GIVEN] I would otherwise require all four mappings.
        CreateItemLedgerEntry(Original);

        // [WHEN] The actual public action's migration confirmation is declined.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The flag, source values and assessment remain original.
        Assert.ExpectedError('Canceled by user');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptDisableAndChangeUnrelatedSetup,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisablePreservesSetupChangedDuringConfirmation()
    var
        Original: Record "Item Ledger Entry";
        Setup: Record "Manufacturing Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Final flag assignment must not overwrite the buffer refreshed during confirmation.
        Initialize();

        // [GIVEN] I requires migration; confirmation changes an unrelated setup field.
        CreateItemLedgerEntry(Original);

        // [WHEN] The actual action confirms and migrates.
        InvokePublicDisable();

        // [THEN] The fresh unrelated setting and converted history both survive.
        Setup.Get();
        Assert.AreEqual(090000T, Setup."Normal Starting Time", 'Final update must reread the entire setup record.');
        VerifyPublicDisableComplete();
        VerifyItemMapped(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptDisableAfterConcurrentFlagChange')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableRejectsAuthoritativeAlreadyDisabledState()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A second disable cannot convert after the authoritative legacy flag has changed.
        Initialize();

        // [GIVEN] I requires migration; the confirmation boundary changes the persisted flag.
        CreateItemLedgerEntry(Original);

        // [WHEN] The actual migration reacquires setup before any write.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The second attempt rejects and does not convert or create a generation.
        Assert.ExpectedError('Legacy Subcontracting is already disabled');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptDisableAndIntroduceWIPJournal')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableRechecksJournalPrerequisiteAfterConfirmation()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] New old-WIP posting work after confirmation rejects before conversion.
        Initialize();

        // [GIVEN] I passes advisory checks; confirmation introduces a persisted old-WIP journal.
        CreateItemLedgerEntry(Original);

        // [WHEN] The actual migration repeats prerequisites under its source locks.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] No mapping or assessment completion escapes the authoritative failure.
        Assert.ExpectedError('Resolve legacy WIP item journal');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableMappedCorruptionRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The real disable path cannot complete after same-count mapped-field corruption.
        Initialize();

        // [GIVEN] I's mapped destination is corrupted by the real table persistence event.
        CreateItemLedgerEntry(Original);
        Subscribers.SetItemCorruption(Original."Entry No.", false);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable action reaches final frozen verification.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The public flag and all original values are rolled back.
        Assert.ExpectedError('Mapped');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableProtectedCorruptionRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-count protected operation corruption is not hidden by correct mapped references.
        Initialize();

        // [GIVEN] I's unmapped destination operation is corrupted by the real table persistence event.
        CreateItemLedgerEntry(Original);
        Subscribers.SetItemCorruption(Original."Entry No.", true);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable action reaches final frozen verification.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The independent Preserved snapshot rejects and rolls back.
        Assert.ExpectedError('Preserved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableMissingRowRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A missing original row cannot complete public migration.
        Initialize();

        // [GIVEN] I will be deleted after its mapping write.
        CreateItemLedgerEntry(Original);
        Subscribers.SetItemRowFault(Original."Entry No.", 1);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable verifies the complete rowset.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Counts reject and all history remains original.
        Assert.ExpectedError('Migration verification failed');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableExtraRowRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An unexpected extra ledger row cannot complete public migration.
        Initialize();

        // [GIVEN] I's mapping write inserts another row.
        CreateItemLedgerEntry(Original);
        Subscribers.SetItemRowFault(Original."Entry No.", 2);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable verifies the complete rowset.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Counts reject and no manufactured ledger entry survives.
        Assert.ExpectedError('Migration verification failed');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableSameCountDifferentKeyRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Equal counts cannot hide a missing original and extra replacement key.
        Initialize();

        // [GIVEN] I is replaced at a different key after its mapping write.
        CreateItemLedgerEntry(Original);
        Subscribers.SetItemRowFault(Original."Entry No.", 3);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable verifies immutable membership.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The missing original key rejects despite equal counts.
        Assert.ExpectedError('missing');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableSameKeyDifferentIncarnationRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Equal keys, counts and values cannot hide a changed physical row identity.
        Initialize();

        // [GIVEN] I is deleted and recreated with another SystemId after mapping.
        CreateItemLedgerEntry(Original);
        Subscribers.SetItemRowFault(Original."Entry No.", 4);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable verifies original incarnations.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Frozen SystemId rejects the replacement independently of field equality.
        Assert.ExpectedError('SystemId');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicPrecheckRejectsWIPJournalWithoutConfirmation()
    var
        Journal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual interactive Pre-Check has the same journal blockers without migration UI.
        Initialize();

        // [GIVEN] J requires the old posting model.
        CreatePublicJournal(Journal);
        Journal."WIP Quantity" := -3;
        Journal.Modify(false);

        // [WHEN] The actual setup Pre-Check action runs without a confirmation/message handler.
        Commit();
        asserterror InvokePublicPrecheck();

        // [THEN] It reports the journal key, leaves legacy enabled and creates no assessment.
        Assert.ExpectedError(StrSubstNo('%1/%2/%3', Journal."Journal Template Name", Journal."Journal Batch Name", Journal."Line No."));
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicPrecheckUnchanged();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicPrecheckRejectsRequiredHistoricalClassification()
    var
        Source: Record "Purchase Line";
        Routing: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual Pre-Check rejects missing required history rather than reporting passed.
        Initialize();

        // [GIVEN] P is legacy-owned but its retained exact operation is missing.
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        Routing.Get("Production Order Status"::Finished, Source."Prod. Order No.", Source."Routing Reference No.",
            Source."Routing No.", Source."Operation No.");
        Routing.Delete(false);

        // [WHEN] The actual setup Pre-Check runs, without migration or success UI handlers.
        Commit();
        asserterror InvokePublicPrecheck();

        // [THEN] Required classification rejects with P's original identity and no writes.
        Assert.ExpectedError(Source."Document No.");
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicPrecheckUnchanged();
        VerifyPurchaseUnmapped(Source);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('PublicPrecheckPassedMessage')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicPrecheckForHistoryDoesNotConvert()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Successful actual Pre-Check never confirms migration or changes historical values.
        Initialize();

        // [GIVEN] I has all required legacy reference mappings.
        CreateItemLedgerEntry(Original);

        // [WHEN] Only the actual public Pre-Check action runs.
        InvokePublicPrecheck();

        // [THEN] The success message follows all checks but no conversion or generation.
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableMixedCompanyPreservesUserWorkAndNativeParity()
    var
        ActiveSource: Record "Purchase Line";
        HistoricalSource: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
        Capacity: Record "Capacity Ledger Entry";
        OriginalItem: Record "Item Ledger Entry";
        Shipment: Record "Transfer Shipment Line";
        TransferReceipt: Record "Transfer Receipt Line";
        CurrentTransferReceipt: Record "Transfer Receipt Line";
        Component: Record "Prod. Order Component";
        Planning: Record "Planning Component";
        PlanningRouting: Record "Planning Routing Line";
        Requisition: Record "Requisition Line";
        Journal: Record "Item Journal Line";
        ArchiveHeader: Record "Purchase Header Archive";
        ArchiveLine: Record "Purchase Line Archive";
        OtherArchiveHeader: Record "Purchase Header Archive";
        OtherArchiveLine: Record "Purchase Line Archive";
        LegacyPrice: Record "Subcontractor Prices";
        ExistingPrice: Record "Subcontractor Price";
        NativePrice: Record "Subcontractor Price";
        MigratedReturn: Record "Prod. Order Component";
        NativeReturn: Record "Prod. Order Component";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] One actual disable preserves mixed history, both procurement modes and persisted user work.
        Initialize();

        // [GIVEN] P uses consignment, while retained receipt R uses transfer-to-vendor procurement.
        CreateActivePlanningScenario(ActiveSource, Component, Planning, PlanningRouting, Requisition);
        CreateOriginalReceipt(false, Receipt, HistoricalSource, Capacity);
        CreateItemLedgerEntry(OriginalItem);
        CreateHistoricalShipment(Shipment);
        CreateHistoricalReceipt(TransferReceipt);
        CreateTwoOriginalArchiveVersions(ActiveSource, ArchiveHeader, ArchiveLine, OtherArchiveHeader, OtherArchiveLine);
        CreatePriceFixture(LegacyPrice, ExistingPrice, NativePrice);
        CreateEquivalentReturnComponents(MigratedReturn, NativeReturn);
        CreatePublicJournal(Journal);
        Journal."Subcontr. Purch. Order No." := ActiveSource."Document No.";
        Journal."Subcontr. Purch. Order Line" := ActiveSource."Line No.";
        Journal."Prod. Order No." := ActiveSource."Prod. Order No.";
        Journal."Prod. Order Line No." := ActiveSource."Prod. Order Line No.";
        Journal.Modify(false);

        // [WHEN] The real public disable confirms and executes every phase in one transaction.
        InvokePublicDisable();

        // [THEN] Frozen mappings and native-equivalent return FlowFields agree without manufacturing balances.
        VerifyPublicDisableComplete();
        VerifyItemMapped(OriginalItem);
        VerifyShipmentMapped(Shipment);
        CurrentTransferReceipt.Get(TransferReceipt."Document No.", TransferReceipt."Line No.");
        VerifyReceiptMapped(TransferReceipt, CurrentTransferReceipt);
        VerifyMappedArchive(ArchiveHeader, ArchiveLine, "Subc. Purchase Line Type"::LastOperation, false);
        VerifyMappedArchive(OtherArchiveHeader, OtherArchiveLine, "Subc. Purchase Line Type"::LastOperation, false);
        VerifyMappedPrice(LegacyPrice, ExistingPrice."IT Test Partner Value");
        VerifyPriceUnchanged(NativePrice);
        VerifyIntegratedPlanning(ActiveSource, Component, Planning, PlanningRouting, Requisition, Journal);
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', Capacity.SystemId);
        MigratedReturn.CalcFields("RetQtyInTransit (Base)", "RetQtyOnTransOrder (Base)", "Subc. Qty. in Transit (Base)");
        NativeReturn.CalcFields("RetQtyInTransit (Base)", "RetQtyOnTransOrder (Base)", "Subc. Qty. in Transit (Base)");
        VerifyEquivalentReturnFlowFields(MigratedReturn, NativeReturn);
        VerifyLedgerCounts();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicPrecheckRejectsUnresolvedPlanningWithoutSuccessUI()
    var
        Source: Record "Purchase Line";
        Component: Record "Prod. Order Component";
        Planning: Record "Planning Component";
        PlanningRouting: Record "Planning Routing Line";
        Requisition: Record "Requisition Line";
        Routing: Record "Prod. Order Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual Pre-Check uses prospective planning checks before any passed message.
        Initialize();

        // [GIVEN] C has original location authority but its operation has become unresolved.
        CreateActivePlanningScenario(Source, Component, Planning, PlanningRouting, Requisition);
        Source."Pricelist Cost" := 0;
        Source.Modify(false);
        Routing.Get(Component.Status, Source."Prod. Order No.", Source."Routing Reference No.",
            Source."Routing No.", Source."Operation No.");
        Routing.Delete(false);

        // [WHEN] The actual setup Pre-Check runs, without success or migration UI handlers.
        Commit();
        asserterror InvokePublicPrecheck();

        // [THEN] It identifies the exact planning component and leaves persisted work unchanged.
        Assert.ExpectedError(StrSubstNo('%1/%2/%3/%4', Planning."Worksheet Template Name",
            Planning."Worksheet Batch Name", Planning."Worksheet Line No.", Planning."Line No."));
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicPrecheckUnchanged();
        VerifyPlanningSourceUnchanged(Component, Planning, Requisition);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PrecheckRejectsMixedTransferChildrenAfterOrdinaryLine()
    var
        Migrated: Record "Prod. Order Component";
        Native: Record "Prod. Order Component";
        Transfer: Record "Transfer Line";
        Ordinary: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An ordinary first line must still participate when a later child identifies a legacy transfer.
        Initialize();

        // [GIVEN] T has a non-return line before its legacy return line, beside a separate native transfer.
        CreateEquivalentReturnComponents(Migrated, Native);
        Transfer.SetRange("Prod. Order No.", Migrated."Prod. Order No.");
        Transfer.FindFirst();
        Ordinary."Document No." := Transfer."Document No.";
        Ordinary."Line No." := Transfer."Line No." - 1;
        Ordinary."Item No." := Transfer."Item No.";
        Ordinary.Insert(false);

        // [WHEN] The precheck groups all active lines by document.
        Commit();
        asserterror Migration.CheckLegacyTransactionalData();

        // [THEN] T is reported and neither direction is written back.
        Assert.ExpectedError(Transfer."Document No.");
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicPrecheckUnchanged();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicPrecheckRejectsAmbiguousTransferWithoutSuccessUI()
    var
        Migrated: Record "Prod. Order Component";
        Native: Record "Prod. Order Component";
        Transfer: Record "Transfer Line";
        Header: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual Pre-Check rejects contradictory active direction without choosing a side.
        Initialize();

        // [GIVEN] T's original header disagrees with its persisted legacy return child.
        CreateEquivalentReturnComponents(Migrated, Native);
        Transfer.SetRange("Prod. Order No.", Migrated."Prod. Order No.");
        Transfer.FindFirst();
        Header.Get(Transfer."Document No.");
        Header."Return Order" := false;
        Header.Modify(false);

        // [WHEN] The actual setup Pre-Check runs with no UI handlers.
        Commit();
        asserterror InvokePublicPrecheck();

        // [THEN] It reports the active document, without mapping or generation.
        Assert.ExpectedError(Header."No.");
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicPrecheckUnchanged();
        Header.Get(Header."No.");
        Transfer.Get(Transfer."Document No.", Transfer."Line No.");
        Assert.IsFalse(Header."Return Order", 'Precheck must not repair header direction.');
        Assert.IsTrue(Transfer."Return Order", 'Precheck must preserve original child direction.');
        Assert.AreEqual('', Transfer."Subc. Prod. Order No.", 'Precheck must not map the child.');
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ActualMigratedNonWIPShipmentUndoMatchesNativeStock()
    var
        MigratedTransfer: Record "Transfer Header";
        NativeTransfer: Record "Transfer Header";
        MigratedShipment: Record "Transfer Shipment Line";
        NativeShipment: Record "Transfer Shipment Line";
        UndoMigrated: Codeunit "Undo Transfer Shipment";
        UndoNative: Codeunit "Undo Transfer Shipment";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real ordinary-stock shipment undo remains available after legacy reference migration.
        Initialize();

        // [GIVEN] T and N have actual stock postings, application entries and derived transfer lines.
        CreatePostedStockShipment(MigratedTransfer, MigratedShipment);
        CreatePostedStockShipment(NativeTransfer, NativeShipment);
        SetOriginalTransferPurchaseReferences(MigratedTransfer, MigratedShipment);
        CaptureCurrentLedgerCounts();

        // [WHEN] Actual disable maps T; both real standard undo codeunits then reverse their shipments.
        InvokePublicDisable();
        VerifyLedgerCounts();
        MigratedShipment.SetRecFilter();
        NativeShipment.SetRecFilter();
        UndoMigrated.SetHideDialog(true);
        UndoNative.SetHideDialog(true);
        UndoMigrated.Run(MigratedShipment);
        UndoNative.Run(NativeShipment);

        // [THEN] Stock, outstanding work and correction quantities match without lost mapped references.
        VerifyActualStockUndoParity(MigratedTransfer, MigratedShipment, NativeTransfer, NativeShipment);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableCertificateCorruptionRollsBack()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Public disable cannot accept a corrupted persisted certificate at equal counts.
        Initialize();

        // [GIVEN] R has original old WIP proof; a table event changes its persisted certificate.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Subscribers.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 1);
        BindSubscription(Subscribers);

        // [WHEN] The actual public action runs complete frozen verification.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Certificate conflict rolls back the flag, mappings and root assignment.
        VerifyInternalError('RaiseInvariantError');
        UnbindSubscription(Subscribers);
        VerifyPublicProvenanceRejected(Source);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableOperationCorruptionRollsBack()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Public disable cannot accept corrupted exact-operation facts at equal counts.
        Initialize();

        // [GIVEN] R's original exact operation is frozen before a table event corrupts persistence.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Subscribers.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 2);
        BindSubscription(Subscribers);

        // [WHEN] The actual public action checks operation equality and coverage.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Operation conflict rolls back the flag, mappings and root assignment.
        VerifyInternalError('RaiseInvariantError');
        UnbindSubscription(Subscribers);
        VerifyPublicProvenanceRejected(Source);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableRootCorruptionRollsBack()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Source: Record "Purchase Line";
        Output: Record "Capacity Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Public disable cannot redefine a root expectation from a changed production header.
        Initialize();

        // [GIVEN] R has original proof; a table event corrupts the assigned root.
        CreateOriginalReceipt(true, Receipt, Source, Output);
        Subscribers.SetCaptureFault(Receipt.SystemId, Source."Prod. Order No.", 3);
        BindSubscription(Subscribers);

        // [WHEN] The actual public action checks original incarnation/root equality.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Root conflict rolls back the flag, mappings and original header.
        VerifyInternalError('RaiseInvariantError');
        UnbindSubscription(Subscribers);
        VerifyPublicProvenanceRejected(Source);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableBackingValueCostCorruptionRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Preserving ILE fields alone cannot hide same-count corruption of its backing costs.
        Initialize();

        // [GIVEN] A real persistence event changes I's original Value Entry actual cost.
        CreateItemLedgerEntry(Original);
        Subscribers.SetProtectedLedgerFault(Original."Entry No.", 1, Original.SystemId);
        BindSubscription(Subscribers);

        // [WHEN] The actual public action verifies all original normal fields and rowsets.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Frozen backing costs reject and the original actual/expected costs survive.
        Assert.ExpectedError('Preserved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ScopedItemPhaseRejectsBackingValueCostCorruption()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An independently invoked phase retains the same backing-cost invariant.
        Initialize();

        // [GIVEN] I has an original cost row that an actual persistence event will corrupt.
        CreateItemLedgerEntry(Original);
        Subscribers.SetProtectedLedgerFault(Original."Entry No.", 1, Original.SystemId);
        BindSubscription(Subscribers);

        // [WHEN] The independently captured item-ledger phase runs.
        Commit();
        asserterror Migration.MigrateItemLedgerEntries();

        // [THEN] Scoped completion cannot waive the backing Value Entry snapshot.
        Assert.ExpectedError('Preserved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableRejectsManufacturedNativeWIPBalance()
    var
        Original: Record "Item Ledger Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A callback cannot manufacture native WIP balances while historical references map.
        Initialize();

        // [GIVEN] A real persistence event will insert a prohibited native WIP ledger row.
        CreateItemLedgerEntry(Original);
        Subscribers.SetProtectedLedgerFault(Original."Entry No.", 2, Original.SystemId);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable verifies the original native ledger rowset.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The extra balance rejects, rolls back and never completes assessment.
        Assert.ExpectedError('Migration verification failed');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure PublicDisableReservationCorruptionRollsBack()
    var
        Original: Record "Item Ledger Entry";
        Journal: Record "Item Journal Line";
        Reservation: Record "Reservation Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Same-count reservation quantity corruption is not an allowed migration side effect.
        Initialize();

        // [GIVEN] J has a persisted source-associated surplus reservation, frozen before I maps.
        CreateItemLedgerEntry(Original);
        CreatePublicJournal(Journal);
        CreateJournalReservation(Journal, Reservation);
        Subscribers.SetProtectedLedgerFault(Original."Entry No.", 3, Reservation.SystemId);
        BindSubscription(Subscribers);

        // [WHEN] The actual public disable encounters a corrupted original reservation.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Reservation and history quantities roll back independently of mapped destinations.
        Assert.ExpectedError('Preserved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyPublicDisableRejected(Original);
        Reservation.GetBySystemId(Reservation.SystemId);
        Assert.AreEqual(3, Reservation."Quantity (Base)", 'The original reservation quantity must survive.');
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('ConfirmDisableThenLoseMigrationApp')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DisableRechecksMigrationAppAfterRealConfirmation()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real migration confirmation cannot make its earlier installation check authoritative.
        Initialize();

        // [GIVEN] I requires migration; both real product apps are dependencies of this integration target.
        CreateItemLedgerEntry(Original);
        BindSubscription(DisablePrerequisiteSubscribers);

        // [WHEN] The real public migration confirmation removes migration-app availability.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] Authoritative prerequisites throw without another installation prompt or partial migration.
        Assert.ExpectedError('Install the IT Subcontracting Migration app before disabling');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(DisablePrerequisiteSubscribers);
        Assert.AreEqual(1, ConfirmationCount, 'Only the initial real migration confirmation may run.');
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('ConfirmDisableThenLoseSubcontractingApp')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DisableRechecksSubcontractingAppAfterRealConfirmation()
    var
        Original: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Primary-app availability must be repeated under authoritative migration locks.
        Initialize();

        // [GIVEN] I requires migration; both real product apps are dependencies of this integration target.
        CreateItemLedgerEntry(Original);
        BindSubscription(DisablePrerequisiteSubscribers);

        // [WHEN] The real public migration confirmation removes primary-app availability.
        Commit();
        asserterror InvokePublicDisable();

        // [THEN] The assertion rejects without install UI, a second attempt or partial data conversion.
        Assert.ExpectedError('Install the Subcontracting app before disabling');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(DisablePrerequisiteSubscribers);
        Assert.AreEqual(1, ConfirmationCount, 'Only the initial real migration confirmation may run.');
        VerifyPublicDisableRejected(Original);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure RoutingCostOrderRetainsSubcontractingBeforeFirstReceipt()
    var
        Worksheet: Record "Requisition Line";
        Source: Record "Purchase Line";
        ArchivedHeader: Record "Purchase Header Archive";
        ArchivedLine: Record "Purchase Line Archive";
        PostingSubscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A single unit priced from the routing is still a legacy order before any receipt or transfer.
        Initialize();

        // [GIVEN] P comes from legacy worksheet W with no price list or WIP.
        CreateActualReceiptWorksheet(Worksheet);
        PostingSubscribers.ConfigureReceiptFixtureTransaction(Worksheet."Worksheet Template Name", Worksheet."Journal Batch Name");
        BindSubscription(PostingSubscribers);
        CreateActualLegacyOrder(Worksheet, Source, 1);
        UnbindSubscription(PostingSubscribers);
        VerifyRoutingCostInputs(Source);
        CreateOriginalArchive(Source);
        ArchivedHeader.Get(Source."Document Type", Source."Document No.", 1, 1);
        ArchivedLine.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");

        // [WHEN] Legacy subcontracting is disabled before the first posting.
        InvokePublicDisable();

        // [THEN] Both P and its exact archived version are subcontracting orders.
        VerifyRoutingCostOrder(Source);
        VerifyMappedArchive(ArchivedHeader, ArchivedLine, Source."Subc. Purchase Line Type"::LastOperation, false);
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure InventoryCannotChooseBetweenArchivedOperations()
    var
        Source: Record "Purchase Line";
        Header: Record "Purchase Header Archive";
        OtherHeader: Record "Purchase Header Archive";
        FirstLine: Record "Purchase Line Archive";
        OtherLine: Record "Purchase Line Archive";
        Routing: Record "Prod. Order Routing Line";
        Movement: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A movement without an operation must not claim two different archived operations.
        Initialize();

        // [GIVEN] A and B share every inventory reference but represent different steps.
        CreateNativeOnlyPurchase(Source);
        CreateTwoOriginalArchiveVersions(Source, Header, FirstLine, OtherHeader, OtherLine);
        Routing.Get(Routing.Status::Released, Source."Prod. Order No.", Source."Routing Reference No.", Source."Routing No.", Source."Operation No.");
        Routing."Operation No." := '20';
        Routing.Insert(false);
        OtherLine."Operation No." := Routing."Operation No.";
        OtherLine.Modify(false);
        Movement."Entry No." := Movement.GetLastEntryNo() + 1;
        Movement."Item No." := Source."No.";
        Movement."Variant Code" := Source."Variant Code";
        Movement."Subcontr. Purch. Order No." := Source."Document No.";
        Movement."Subcontr. Purch. Order Line" := Source."Line No.";
        Movement."Prod. Order No." := Source."Prod. Order No.";
        Movement."Prod. Order Line No." := Source."Prod. Order Line No.";
        Movement.Insert(false);

        // [WHEN] Migration tries to infer ownership from the shared movement.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Neither archived line loses its original classification or WIP flag.
        Assert.ExpectedError('cannot be resolved uniquely');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPreservedNativeArchive(FirstLine);
        VerifyPreservedNativeArchive(OtherLine);
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReleasedOutputIgnoresSimulatedOrderButCorrectionDoesNotGuess()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Simulated: Record "Production Order";
        SimulatedLine: Record "Prod. Order Line";
        Vendor: Record Vendor;
        Journal: Record "Item Journal Line";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Normal output has a known status, unlike historical corrections.
        Initialize();

        // [GIVEN] Released order P and simulation S have identical line numbers.
        CreateActualOrdinaryProduction(Production, ProductionLine, Routing);
        Simulated.Status := Simulated.Status::Simulated;
        Simulated."No." := Production."No.";
        Simulated.Insert(false);
        SimulatedLine.Status := Simulated.Status;
        SimulatedLine."Prod. Order No." := Simulated."No.";
        SimulatedLine."Line No." := ProductionLine."Line No.";
        SimulatedLine."Item No." := ProductionLine."Item No.";
        SimulatedLine.Insert(false);
        CreateIndependentLegacyVendor(Vendor);
        InvokePublicDisable();

        // [WHEN] Normal output is posted and an ambiguous correction is attempted.
        PostActualOrdinaryOutput(ProductionLine, 3);
        Journal."Order Type" := Journal."Order Type"::Production;
        Journal."Entry Type" := Journal."Entry Type"::Output;
        Journal."Order No." := Production."No.";
        Journal."Order Line No." := ProductionLine."Line No.";
        Journal."Routing No." := Routing."Routing No.";
        Journal."Routing Reference No." := Routing."Routing Reference No.";
        Journal."Operation No." := Routing."Operation No.";
        Journal.Correction := true;
        Commit();
        asserterror Manager.AssertJournalCanPost(Journal);

        // [THEN] Only P received output. The ambiguous correction was rejected.
        Assert.ExpectedError('exact production or source document identity');
        Assert.ExpectedErrorCode('Dialog');
        VerifyActualOrdinaryOutput(Production, ProductionLine, Routing, 3, 1);
        SimulatedLine.GetBySystemId(SimulatedLine.SystemId);
        Assert.AreEqual(0, SimulatedLine."Finished Quantity", 'The simulation must not receive output.');
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure StaleLegacyJournalCannotInsertAfterDisable()
    var
        Original: Record "Item Ledger Entry";
        Journal: Record "Item Journal Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A legacy journal prepared before the switch cannot bypass conversion after it.
        Initialize();

        // [GIVEN] A writer prepared an unposted legacy line while the feature was enabled.
        CreateItemLedgerEntry(Original);
        CreatePublicJournal(Journal);
        Journal."Line No." += 10000;
        Journal."Subcontr. Purch. Order No." := Original."Subcontr. Purch. Order No.";

        // [WHEN] The insert resumes after the switch completed.
        InvokePublicDisable();
        Commit();
        asserterror Journal.Insert(false);

        // [THEN] The unmapped line is refused even without running the table trigger.
        Assert.ExpectedError('Legacy Subcontracting is disabled');
        Assert.ExpectedErrorCode('Dialog');
        VerifyPublicDisableComplete();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure UnrelatedValueChangeStillRejectsMigration()
    var
        Original: Record "Item Ledger Entry";
        Unrelated: Record "Value Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Verification covers unrelated costs even when no records are added or deleted.
        Initialize();

        // [GIVEN] V has no link to the item being migrated.
        CreateItemLedgerEntry(Original);
        Unrelated."Entry No." := Unrelated.GetLastEntryNo() + 1;
        Unrelated."Cost Amount (Actual)" := 10;
        Unrelated.Insert(false);
        Subscribers.SetProtectedLedgerFault(Original."Entry No.", 4, Unrelated.SystemId);
        BindSubscription(Subscribers);

        // [WHEN] A subscriber changes V during migration.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] The whole transaction rolls back.
        Assert.ExpectedError('Preserved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        Unrelated.GetBySystemId(Unrelated.SystemId);
        Assert.AreEqual(10, Unrelated."Cost Amount (Actual)", 'Unrelated costs must survive.');
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReplacedValueEntryWithSameKeyRejectsMigration()
    var
        Original: Record "Item Ledger Entry";
        Cost: Record "Value Entry";
        Subscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Replacing a cost row with an identical copy must not evade verification.
        Initialize();

        // [GIVEN] The original cost of I has a known identity.
        CreateItemLedgerEntry(Original);
        Cost.SetRange("Item Ledger Entry No.", Original."Entry No.");
        Cost.FindFirst();
        Subscribers.SetProtectedLedgerFault(Original."Entry No.", 5, Cost.SystemId);
        BindSubscription(Subscribers);

        // [WHEN] A subscriber deletes and reinserts the cost under the same key.
        Commit();
        asserterror Migration.RunMigration();

        // [THEN] Verification rejects the replacement and restores the original identity.
        Assert.ExpectedError('Preserved');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        Assert.IsTrue(Cost.GetBySystemId(Cost.SystemId), 'The original cost must survive.');
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ActualManufacturingReceiptUndoMatchesNativeWithoutOrphans()
    var
        Worksheet: Record "Requisition Line";
        MigratedSource: Record "Purchase Line";
        NativeSource: Record "Purchase Line";
        MigratedReceipt: Record "Purch. Rcpt. Line";
        NativeReceipt: Record "Purch. Rcpt. Line";
        OriginalOutput: Record "Item Ledger Entry";
        NativeOutput: Record "Item Ledger Entry";
        MigratedProof: Record "Subc. WIP Record Provenance";
        NativeProof: Record "Subc. WIP Record Provenance";
        PostingSubscribers: Codeunit "IT Subc. History Migr. Tests";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Real legacy non-WIP manufacturing receipt undo matches a newly posted native receipt.
        Initialize();

        // [GIVEN] L is received through real released production, subcontract worksheet and purchase/output posting.
        CreateActualReceiptWorksheet(Worksheet);
        PostingSubscribers.ConfigureReceiptFixtureTransaction(Worksheet."Worksheet Template Name", Worksheet."Journal Batch Name");
        BindSubscription(PostingSubscribers);
        CreateActualLegacyManufacturingReceipt(Worksheet, MigratedSource, MigratedReceipt, OriginalOutput);
        CaptureCurrentLedgerCounts();

        // [WHEN] Actual disable certifies L and N is then created and received through the native producer.
        InvokePublicDisable();
        VerifyLedgerCounts();
        VerifyActualLegacyReceiptReady(MigratedSource, MigratedReceipt, OriginalOutput, MigratedProof);
        CreateActualNativeReceiptWorksheet(Worksheet);
        PostingSubscribers.ConfigureReceiptFixtureTransaction(Worksheet."Worksheet Template Name", Worksheet."Journal Batch Name");
        CreateActualNativeManufacturingReceipt(NativeSource, NativeReceipt, NativeOutput);
        VerifyActualReceiptProof(NativeSource, NativeReceipt, NativeProof."Evidence State"::Native, NativeProof);
        UndoActualManufacturingReceipt(MigratedReceipt);
        UndoActualManufacturingReceipt(NativeReceipt);
        UnbindSubscription(PostingSubscribers);

        // [THEN] Both real undos reopen the same quantities, reverse output/capacity and retain resolvable references.
        VerifyActualManufacturingReceiptUndone(MigratedSource, MigratedReceipt, OriginalOutput);
        VerifyActualManufacturingReceiptUndone(NativeSource, NativeReceipt, NativeOutput);
        VerifyActualReceiptProofRetained(MigratedProof);
        VerifyActualReceiptProofRetained(NativeProof);
        VerifyActualMigratedOutputReferences(OriginalOutput, MigratedSource);
        Assert.AreEqual(WIPCount, SubcontractorWIPLedgerEntry.Count(), 'Neither non-WIP receipt undo may manufacture a WIP balance.');
        VerifyPublicDisableComplete();
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OriginalOrdinaryReleasedOrderPostsOutputAfterPublicDisable()
    var
        Production: Record "Production Order";
        OtherProduction: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        OtherLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        OtherRouting: Record "Prod. Order Routing Line";
        Vendor: Record Vendor;
        CapturedRoot: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Existing ordinary released work receives identity, not legacy evidence, before later real output.
        Initialize();

        // [GIVEN] P and Q are real internal Released orders, born rootless before an unrelated old vendor triggers migration.
        CreateActualOrdinaryProduction(Production, ProductionLine, Routing);
        CreateActualOrdinaryProduction(OtherProduction, OtherLine, OtherRouting);
        CreateIndependentLegacyVendor(Vendor);
        CaptureCurrentLedgerCounts();

        // [WHEN] The real public disable finishes and the ordinary Output journal posts for P.
        InvokePublicDisable();
        VerifyLedgerCounts();
        Production.GetBySystemId(Production.SystemId);
        CapturedRoot := Production."Subc. WIP Provenance Root";
        PostActualOrdinaryOutput(ProductionLine, 3);

        // [THEN] Real output, capacity and inventory exist without invented certificates, operation facts or native WIP.
        VerifyActualOrdinaryOutput(Production, ProductionLine, Routing, 3, 1);
        VerifyOrdinaryIdentityOnly(Production);
        VerifyOrdinaryIdentityOnly(OtherProduction);
        Assert.AreEqual(CapturedRoot, Production."Subc. WIP Provenance Root", 'Migration, not first output, must initialize the ordinary root.');
        Assert.AreNotEqual(Production."Subc. WIP Provenance Root", OtherProduction."Subc. WIP Provenance Root", 'Original header incarnations need distinct roots.');
        Vendor.Get(Vendor."No.");
        Assert.AreEqual(Vendor."Subcontracting Location Code", Vendor."Subc. Location Code", 'The independent genuine old source must actually migrate.');
        VerifyPublicDisableComplete();
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OriginalOrdinaryBackwardOrderFinishesAfterPublicDisable()
    var
        Production: Record "Production Order";
        Destination: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Vendor: Record Vendor;
        StatusManagement: Codeunit "Prod. Order Status Management";
        PostingSubscribers: Codeunit "IT Subc. History Migr. Tests";
        OriginalRoot: Guid;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Existing ordinary backward output survives the read-only status preflight and actually finishes.
        Initialize();

        // [GIVEN] P is a real rootless Released order with backward automatic output and no old WIP history.
        CreateActualOrdinaryProduction(Production, ProductionLine, Routing);
        Routing.Validate("Flushing Method", Routing."Flushing Method"::Backward);
        Routing.Modify(true);
        CreateIndependentLegacyVendor(Vendor);
        CaptureCurrentLedgerCounts();

        // [WHEN] Public disable completes, then the real status API automatically posts and moves P to Finished.
        InvokePublicDisable();
        VerifyLedgerCounts();
        Production.GetBySystemId(Production.SystemId);
        OriginalRoot := Production."Subc. WIP Provenance Root";
        PostingSubscribers.ConfigureOrdinaryStatusTransaction(Production.SystemId);
        BindSubscription(PostingSubscribers);
        StatusManagement.ChangeProdOrderStatus(Production, Destination, Production.Status::Finished, WorkDate(), false);
        UnbindSubscription(PostingSubscribers);

        // [THEN] The persisted Finished incarnation retains P's root and has actual output/capacity/inventory.
        VerifyOrdinaryIdentityOnly(Destination);
        Assert.AreEqual(Destination.Status::Finished, Destination.Status, 'The actual status transition must finish.');
        Assert.AreEqual(OriginalRoot, Destination."Subc. WIP Provenance Root", 'Status movement must preserve the captured identity root.');
        Assert.AreNotEqual(Production.SystemId, Destination.SystemId, 'The actual destination is a new status incarnation.');
        Assert.IsFalse(Production.GetBySystemId(Production.SystemId), 'The original Released header must actually be removed.');
        VerifyActualOrdinaryOutput(Destination, ProductionLine, Routing, 3, 1);
        VerifyPublicDisableComplete();
        RestorePremiumSetup();
    end;

    [Test]
    [HandlerFunctions('AcceptPublicDisable,RestartSessionHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure OrdinaryPostedHistoryDoesNotBecomeLegacyEvidence()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Identity coverage must not select unrelated real capacity/output/finished facts as uncertain legacy history.
        Initialize();

        // [GIVEN] P already has one real ordinary output, but only an independent old vendor requires migration.
        CreateActualOrdinaryProduction(Production, ProductionLine, Routing);
        PostActualOrdinaryOutput(ProductionLine, 1);
        VerifyActualOrdinaryOutput(Production, ProductionLine, Routing, 1, 1);
        Production.GetBySystemId(Production.SystemId);
        Assert.IsTrue(IsNullGuid(Production."Subc. WIP Provenance Root"), 'Pre-assessment ordinary posting must not initialize a provenance root.');
        CreateIndependentLegacyVendor(Vendor);
        CaptureCurrentLedgerCounts();

        // [WHEN] Public disable covers all original header identities without broadening evidence selection.
        InvokePublicDisable();

        // [THEN] No operation/certificate is manufactured from ordinary prior activity, and remaining output really posts.
        VerifyLedgerCounts();
        VerifyOrdinaryIdentityOnly(Production);
        PostActualOrdinaryOutput(ProductionLine, 2);
        VerifyActualOrdinaryOutput(Production, ProductionLine, Routing, 3, 2);
        VerifyOrdinaryIdentityOnly(Production);
        VerifyPublicDisableComplete();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure CompletedTransferAllowsOnlyItsOwnCostAdjustment()
    var
        Transfer: Record "Transfer Header";
        Shipment: Record "Transfer Shipment Line";
        Line: Record "Transfer Line";
        Adjustment: Record "Item Journal Line";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Adjust Cost can reference a completed transfer without reviving its deleted line.
        Initialize();

        // [GIVEN] T has posted shipment and receipt entries but no live source line.
        CreatePostedStockShipment(Transfer, Shipment);
        Transfer.Get(Shipment."Transfer Order No.");
        LibraryWarehouse.PostTransferOrder(Transfer, false, true);
        Assert.IsFalse(Line.Get(Shipment."Transfer Order No.", Shipment."Trans. Order Line No."), 'The completed transfer line must be gone.');
        CreateTransferAdjustment(Shipment, Adjustment);
        Migration.RunMigration();

        // [WHEN] The posting guard receives the original cost adjustment and then a different ledger reference.
        Manager.AssertJournalCanPost(Adjustment);
        Adjustment."Item Shpt. Entry No." += 1;
        Commit();
        asserterror Manager.AssertJournalCanPost(Adjustment);

        // [THEN] The value entry cannot authorize the unrelated target.
        VerifyValuationRejected();
        RestorePremiumSetup();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure SummedRevaluationRequiresMatchingPostedOutput()
    var
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Output: Record "Item Ledger Entry";
        Journal: Record "Item Journal Line";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Summed revaluation carries remaining output quantity, not an executing routing operation.
        Initialize();

        // [GIVEN] P has real routed output, and the batch values its remaining inventory.
        CreateActualOrdinaryProduction(Production, ProductionLine, Routing);
        Migration.RunMigration();
        PostActualOrdinaryOutput(ProductionLine, 1);
        Output.SetRange("Order Type", Output."Order Type"::Production);
        Output.SetRange("Order No.", Production."No.");
        Output.SetRange("Order Line No.", ProductionLine."Line No.");
        Output.SetRange("Entry Type", Output."Entry Type"::Output);
        Output.FindFirst();
        SetValuationSource(Journal, Output);
        Journal."Value Entry Type" := Journal."Value Entry Type"::Revaluation;
        Journal."Applies-to Entry" := Output."Entry No.";
        Journal.Quantity := Output."Remaining Quantity";
        Journal."Quantity (Base)" := Journal.Quantity;
        Journal."Invoiced Quantity" := Journal.Quantity;
        Journal."Invoiced Qty. (Base)" := Journal.Quantity;
        Assert.AreEqual(1, Journal.Quantity, 'Revaluation must carry nonzero quantity.');

        // [WHEN] The same guard receives a valid valuation and then an attempt to post new output.
        Manager.AssertJournalCanPost(Journal);
        Journal."Output Quantity" := 1;
        Commit();
        asserterror Manager.AssertJournalCanPost(Journal);

        // [THEN] Only the valuation can omit the actual routing identity.
        VerifyValuationRejected();
        VerifyActualOrdinaryOutput(Production, ProductionLine, Routing, 1, 1);
        RestorePremiumSetup();
    end;

    local procedure Initialize()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        RestorePremiumSetup();
        LibraryTestInitialize.OnTestInitialize(Codeunit::"IT Subc. History Migr. Tests");
        LibrarySetupStorage.Restore();
        Clear(LibrarySetupStorage);
        ManufacturingSetup.Get();
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        ManufacturingSetup."Legacy Subcontracting" := true;
        ManufacturingSetup.Modify(false);
        PreparePremiumSetup();
        Clear(Migration);
        Clear(GuardedItemEntryNo);
        Clear(GuardedShipmentSystemId);
        Clear(GuardedCapacityEntryNo);
        Clear(CorruptProtectedField);
        Clear(PriceFault);
        Clear(PriceFaultItemNo);
        Clear(RejectionLegacyPrice);
        Clear(RejectionExistingPrice);
        Clear(RejectionNativePrice);
        Clear(ItemRowFault);
        Clear(ItemRowFaultEntryNo);
        Clear(ProtectedLedgerFault);
        Clear(ProtectedLedgerFaultEntryNo);
        Clear(ProtectedLedgerSystemId);
        Clear(DisablePrerequisiteSubscribers);
        Clear(DisablePrerequisiteFault);
        Clear(ConfirmationCount);
        Clear(ReceiptFixtureTemplateName);
        Clear(ReceiptFixtureBatchName);
        Clear(OrdinaryStatusSystemId);
        ItemCount := ItemLedgerEntry.Count();
        CapacityCount := CapacityLedgerEntry.Count();
        ValueCount := ValueEntry.Count();
        WIPCount := SubcontractorWIPLedgerEntry.Count();
    end;

    local procedure CreateActualOrdinaryProduction(var Production: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var Routing: Record "Prod. Order Routing Line")
    var
        Location: Record Location;
        WorkCenter: Record "Work Center";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateActualReceiptProduction('', Location.Code, ProductionLine, Routing, 3);
        Routing.Validate("Flushing Method", Routing."Flushing Method"::Manual);
        Routing.Modify(true);
        Production.Get(ProductionLine.Status, ProductionLine."Prod. Order No.");
        WorkCenter.Get(Routing."No.");
        Assert.AreEqual(Production.Status::Released, Production.Status, 'Ordinary production must already be Released before assessment.');
        Assert.IsTrue(IsNullGuid(Production."Subc. WIP Provenance Root"), 'Do not manually initialize the original ordinary root.');
        Assert.AreEqual('', WorkCenter."Subcontractor No.", 'The real routing must be internal, not subcontracted.');
        Assert.IsFalse(Routing."WIP Item", 'No old WIP capability may select this ordinary order.');
        Assert.AreEqual(0, ProductionLine."Finished Quantity", 'The original ordinary order must have no fabricated execution.');
    end;

    local procedure CreateComponentTransferProduction(var Production: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var Routing: Record "Prod. Order Routing Line")
    var
        Item: Record Item;
        Location: Record Location;
        WorkCenter: Record "Work Center";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Flushing Method", WorkCenter."Flushing Method"::Manual);
        WorkCenter.Modify(true);
        LibraryManufacturing.CalculateWorkCenterCalendar(WorkCenter, CalcDate('<-1M>', WorkDate()), CalcDate('<1M>', WorkDate()));
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLineSetup(RoutingLine, RoutingHeader, WorkCenter."No.", '10', 1, 1);
        LibraryManufacturing.UpdateRoutingStatus(RoutingHeader, RoutingHeader.Status::Certified);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Validate("Routing No.", RoutingHeader."No.");
        Item.Modify(true);
        LibraryManufacturing.CreateProductionOrder(Production, Production.Status::Released, Production."Source Type"::Item, Item."No.", 3);
        Production.Validate("Location Code", Location.Code);
        Production.Validate("Due Date", WorkDate());
        Production.Modify(true);
        LibraryManufacturing.RefreshProdOrder(Production, false, true, true, true, false);
        ProductionLine.SetRange(Status, Production.Status);
        ProductionLine.SetRange("Prod. Order No.", Production."No.");
        Assert.RecordCount(ProductionLine, 1);
        ProductionLine.FindFirst();
        ProductionLine.Reset();
        Routing.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.",
            ProductionLine."Routing No.", RoutingLine."Operation No.");
        Routing.Validate("Flushing Method", Routing."Flushing Method"::Manual);
        Routing.Modify(true);
    end;

    local procedure CreateOriginalComponentTransfer(var Production: Record "Production Order"; var ProductionLine: Record "Prod. Order Line"; var Routing: Record "Prod. Order Routing Line"; var Component: Record "Prod. Order Component"; var TransferLine: Record "Transfer Line")
    var
        Item: Record Item;
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        TransferHeader: Record "Transfer Header";
    begin
        CreateComponentTransferProduction(Production, ProductionLine, Routing);
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(FromLocation);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(ToLocation);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);
        LibraryManufacturing.CreateProductionOrderComponent(Component, ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        Component.Validate("Item No.", Item."No.");
        Component."Routing Link Code" := Routing."Routing Link Code";
        Component.Modify(true);
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 1);
        TransferLine."Prod. Order No." := ProductionLine."Prod. Order No.";
        TransferLine."Prod. Order Line No." := ProductionLine."Line No.";
        TransferLine."Prod. Order Comp. Line No." := Component."Line No.";
        TransferLine."Routing Reference No." := ProductionLine."Routing Reference No.";
        TransferLine."Routing No." := ProductionLine."Routing No.";
        TransferLine."Operation No." := Routing."Operation No.";
        TransferLine."Work Center No." := Routing."Work Center No.";
        TransferLine.Modify(false);
        Assert.AreNotEqual(ProductionLine."Item No.", TransferLine."Item No.", 'The regression requires a distinct component item.');
    end;

    local procedure ShipOriginalComponentTransfer(var TransferLine: Record "Transfer Line")
    var
        JournalTemplate: Record "Item Journal Template";
        Batch: Record "Item Journal Batch";
        Journal: Record "Item Journal Line";
        TransferHeader: Record "Transfer Header";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        LibraryInventory.CreateItemJournalTemplate(JournalTemplate);
        LibraryInventory.CreateItemJournalBatch(Batch, JournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(Journal, JournalTemplate.Name, Batch.Name,
            Journal."Entry Type"::"Positive Adjmt.", TransferLine."Item No.", TransferLine.Quantity);
        Journal.Validate("Location Code", TransferLine."Transfer-from Code");
        Journal.Validate("Unit Amount", 10);
        Journal.Modify(false);
        LibraryInventory.PostItemJnlLineWithCheck(Journal);
        Journal.Delete(false);
        TransferHeader.Get(TransferLine."Document No.");
        PostShipment.SetHideValidationDialog(true);
        PostShipment.SetSuppressCommit(true);
        PostShipment.Run(TransferHeader);
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        Assert.AreEqual(TransferLine.Quantity, TransferLine."Quantity Shipped", 'The component must actually ship before migration.');
    end;

    local procedure VerifyNoComponentRootUncertainty(Production: Record "Production Order")
    var
        OperationState: Record "Subc. WIP Operation State";
    begin
        OperationState.SetRange("Root ID", Production."Subc. WIP Provenance Root");
        OperationState.SetRange(Scope, OperationState.Scope::Root);
        Assert.RecordIsEmpty(OperationState);
    end;

    local procedure RollbackComponentTransferFixture(var Production: Record "Production Order")
    begin
        // Standard manufacturing wrappers commit setup; do not let the next case commit this completed assessment.
        asserterror Error(ComponentFixtureRollbackErr);
        Assert.ExpectedError(ComponentFixtureRollbackErr);
        Assert.ExpectedErrorCode('Dialog');
        Production.GetBySystemId(Production.SystemId);
        Assert.IsTrue(IsNullGuid(Production."Subc. WIP Provenance Root"), 'Migration and posting must roll back with the component fixture.');
        Production.Delete(true);
    end;

    local procedure VerifyComponentRootUncertainty(var Production: Record "Production Order"; ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line")
    var
        OperationState: Record "Subc. WIP Operation State";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        Production.Get(Production.Status, Production."No.");
        OperationState.Get(Production."Subc. WIP Provenance Root", OperationState.Scope::Root, 0, 0, '', '');
        Assert.IsTrue(OperationState."Has Unproven History", 'Incomplete component evidence must remain restrictive.');
        asserterror Manager.AssertOperationCanUseWIP(Production."Subc. WIP Provenance Root", ProductionLine."Line No.",
            ProductionLine."Routing Reference No.", ProductionLine."Routing No.", Routing."Operation No.", '');
        Assert.ExpectedError('could not be established');
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure CreateIndependentLegacyVendor(var Vendor: Record Vendor)
    var
        Location: Record Location;
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryPurchase.CreateVendor(Vendor);
        Vendor.Validate("Subcontracting Location Code", Location.Code);
        Vendor.Modify(true);
    end;

    local procedure PostActualOrdinaryOutput(ProductionLine: Record "Prod. Order Line"; Quantity: Decimal)
    var
        JournalBatch: Record "Item Journal Batch";
        Journal: Record "Item Journal Line";
    begin
        LibraryManufacturing.CreateOutputJournalLine(JournalBatch, ProductionLine, WorkDate(), Quantity, 10);
        Journal.SetRange("Journal Template Name", JournalBatch."Journal Template Name");
        Journal.SetRange("Journal Batch Name", JournalBatch.Name);
        Assert.RecordCount(Journal, 1);
        Journal.FindFirst();
        Journal.Validate("Setup Time", 1);
        Journal.Validate("Run Time", Quantity);
        Journal.Modify(true);
        LibraryInventory.PostItemJnlLineWithCheck(Journal);
        Journal.Delete(true);
    end;

    local procedure VerifyActualOrdinaryOutput(Production: Record "Production Order"; OriginalLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; ExpectedQuantity: Decimal; ExpectedEntryCount: Integer)
    var
        ProductionLine: Record "Prod. Order Line";
        Item: Record Item;
        Output: Record "Item Ledger Entry";
        Capacity: Record "Capacity Ledger Entry";
    begin
        ProductionLine.Get(Production.Status, Production."No.", OriginalLine."Line No.");
        Assert.AreEqual(ExpectedQuantity, ProductionLine."Finished Quantity", 'Real posting must update finished production.');
        Assert.AreEqual(OriginalLine.Quantity - ExpectedQuantity, ProductionLine."Remaining Quantity", 'Real posting must update remaining production.');
        Output.SetRange("Order Type", Output."Order Type"::Production);
        Output.SetRange("Order No.", Production."No.");
        Output.SetRange("Order Line No.", OriginalLine."Line No.");
        Output.SetRange("Entry Type", Output."Entry Type"::Output);
        Output.SetRange("Item No.", OriginalLine."Item No.");
        Assert.RecordCount(Output, ExpectedEntryCount);
        Output.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQuantity, Output.Quantity, 'The real journal/status entry must post inventory output.');
        Capacity.SetRange("Order Type", Capacity."Order Type"::Production);
        Capacity.SetRange("Order No.", Production."No.");
        Capacity.SetRange("Order Line No.", OriginalLine."Line No.");
        Capacity.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        Capacity.SetRange("Routing No.", Routing."Routing No.");
        Capacity.SetRange("Operation No.", Routing."Operation No.");
        Capacity.SetRange("Work Center No.", Routing."Work Center No.");
        Capacity.SetRange(Subcontracting, false);
        Assert.RecordCount(Capacity, ExpectedEntryCount);
        Capacity.CalcSums("Output Quantity");
        Assert.AreEqual(ExpectedQuantity, Capacity."Output Quantity", 'Actual internal capacity must accompany output.');
        Item.Get(OriginalLine."Item No.");
        Item.CalcFields(Inventory);
        Assert.AreEqual(ExpectedQuantity, Item.Inventory, 'The uniquely created item must have actual inventory.');
        Assert.AreEqual(WIPCount, SubcontractorWIPLedgerEntry.Count(), 'Identity capture and ordinary output must not manufacture native WIP.');
    end;

    local procedure VerifyOrdinaryIdentityOnly(var Production: Record "Production Order")
    var
        Certificate: Record "Subc. WIP Record Provenance";
        Operation: Record "Subc. WIP Operation State";
    begin
        Production.GetBySystemId(Production.SystemId);
        Assert.IsFalse(IsNullGuid(Production."Subc. WIP Provenance Root"), 'All original header incarnations need a persisted root.');
        Certificate.SetRange("Root ID", Production."Subc. WIP Provenance Root");
        Assert.RecordIsEmpty(Certificate);
        Operation.SetRange("Root ID", Production."Subc. WIP Provenance Root");
        Assert.RecordIsEmpty(Operation);
    end;

    local procedure CreateActualReceiptWorksheet(var Worksheet: Record "Requisition Line")
    var
        WorksheetTemplate: Record "Req. Wksh. Template";
        Batch: Record "Requisition Wksh. Name";
    begin
        WorksheetTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(WorksheetTemplate.Name));
        WorksheetTemplate.Validate(Type, WorksheetTemplate.Type::"For. Labor");
        WorksheetTemplate.Insert(true);
        LibraryPlanning.CreateRequisitionWkshName(Batch, WorksheetTemplate.Name);
        Worksheet."Worksheet Template Name" := WorksheetTemplate.Name;
        Worksheet."Journal Batch Name" := Batch.Name;
    end;

    local procedure CreateActualNativeReceiptWorksheet(var Worksheet: Record "Requisition Line")
    var
        WorksheetTemplate: Record "Req. Wksh. Template";
        Batch: Record "Requisition Wksh. Name";
        Setup: Record "Manufacturing Setup";
    begin
        WorksheetTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(WorksheetTemplate.Name));
        WorksheetTemplate.Validate(Type, WorksheetTemplate.Type::Subcontracting);
        WorksheetTemplate.Validate("Page ID", Page::"Subc. Subcontracting Worksheet");
        WorksheetTemplate.Insert(true);
        LibraryPlanning.CreateRequisitionWkshName(Batch, WorksheetTemplate.Name);
        Clear(Worksheet);
        Worksheet."Worksheet Template Name" := WorksheetTemplate.Name;
        Worksheet."Journal Batch Name" := Batch.Name;
        Setup.Get();
        Setup.Validate("Subcontracting Template Name", WorksheetTemplate.Name);
        Setup.Validate("Subcontracting Batch Name", Batch.Name);
        Setup.Modify(true);
    end;

    local procedure CreateActualReceiptProduction(VendorNo: Code[20]; LocationCode: Code[10]; var ProductionLine: Record "Prod. Order Line"; var Routing: Record "Prod. Order Routing Line"; ProductionQuantity: Decimal)
    var
        WorkCenter: Record "Work Center";
        Item: Record Item;
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        Production: Record "Production Order";
    begin
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter.Validate("Subcontractor No.", VendorNo);
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Units);
        WorkCenter.Validate("Direct Unit Cost", 10);
        WorkCenter.Modify(true);
        LibraryManufacturing.CalculateWorkCenterCalendar(WorkCenter, CalcDate('<-1M>', WorkDate()), CalcDate('<1M>', WorkDate()));
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLineSetup(RoutingLine, RoutingHeader, WorkCenter."No.", '10', 1, 1);
        LibraryManufacturing.UpdateRoutingStatus(RoutingHeader, RoutingHeader.Status::Certified);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Validate("Routing No.", RoutingHeader."No.");
        Item.Modify(true);
        LibraryManufacturing.CreateProductionOrder(Production, Production.Status::Released, Production."Source Type"::Item, Item."No.", ProductionQuantity);
        Production.Validate("Location Code", LocationCode);
        Production.Validate("Due Date", WorkDate());
        Production.Modify(true);
        LibraryManufacturing.RefreshProdOrder(Production, false, true, true, true, false);
        ProductionLine.SetRange(Status, Production.Status);
        ProductionLine.SetRange("Prod. Order No.", Production."No.");
        ProductionLine.SetRange("Item No.", Item."No.");
        Assert.RecordCount(ProductionLine, 1);
        ProductionLine.FindFirst();
        ProductionLine.Reset();
        Routing.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.",
            ProductionLine."Routing No.", RoutingLine."Operation No.");
    end;

    local procedure CreateActualLegacyOrder(Worksheet: Record "Requisition Line"; var Source: Record "Purchase Line"; ProductionQuantity: Decimal)
    var
        Vendor: Record Vendor;
        Location: Record Location;
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
        CalculateSubcontracts: Report "Calculate Subcontracts";
        CarryOutSubcontracts: Report "Carry Out Action Msg. - Req.";
    begin
        LibraryPurchase.CreateVendor(Vendor);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Vendor.Validate(Subcontractor, true);
        Vendor.Validate("Subcontracting Location Code", Location.Code);
        Vendor.Validate("Subcontractor Procurement", true);
        Vendor.Modify(true);
        CreateActualReceiptProduction(Vendor."No.", Location.Code, ProductionLine, Routing, ProductionQuantity);
        WorkCenter.Get(Routing."No.");
        WorkCenter.SetRecFilter();
        CalculateSubcontracts.SetWkShLine(Worksheet);
        CalculateSubcontracts.SetTableView(WorkCenter);
        CalculateSubcontracts.UseRequestPage(false);
        CalculateSubcontracts.RunModal();
        Worksheet.SetRange("Worksheet Template Name", Worksheet."Worksheet Template Name");
        Worksheet.SetRange("Journal Batch Name", Worksheet."Journal Batch Name");
        Worksheet.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        Worksheet.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        Worksheet.SetRange("Operation No.", Routing."Operation No.");
        Assert.RecordCount(Worksheet, 1);
        Worksheet.FindFirst();
        Worksheet.Validate("Accept Action Message", true);
        Worksheet.Modify(true);
        CarryOutSubcontracts.SetReqWkshLine(Worksheet);
        CarryOutSubcontracts.SetHideDialog(true);
        CarryOutSubcontracts.SetSupressCommit(true);
        CarryOutSubcontracts.UseRequestPage(false);
        CarryOutSubcontracts.RunModal();
        FindActualReceiptPurchase(ProductionLine, Routing, Source);
    end;

    local procedure VerifyRoutingCostInputs(Source: Record "Purchase Line")
    begin
        Assert.AreEqual(1, Source.Quantity, 'One unit must be ordered.');
        Assert.IsFalse(Source."WIP Item", 'The operation must not use legacy WIP.');
        Assert.AreEqual(10, Source."Direct Unit Cost", 'The routing supplies the cost.');
        Assert.AreEqual(0, Source."Pricelist Cost", 'No price list applies.');
        Assert.AreEqual('', Source."UoM for Pricelist", 'No price list unit applies.');
        Assert.AreEqual(1, Source."Base UM Qty/Pricelist UM Qty", 'The base ratio must be neutral.');
        Assert.AreEqual(1, Source."Pricelist UM Qty/Base UM Qty", 'The price list ratio must be neutral.');
        Assert.AreEqual(0, Source."Quantity Received", 'No receipt may establish ownership.');
    end;

    local procedure VerifyRoutingCostOrder(Source: Record "Purchase Line")
    var
        Header: Record "Purchase Header";
        Certificate: Record "Subc. WIP Record Provenance";
        Manager: Codeunit "Subc. WIP Provenance Mgt.";
    begin
        Source.GetBySystemId(Source.SystemId);
        Header.Get(Source."Document Type", Source."Document No.");
        Header.CalcFields("Subc. Order");
        Assert.IsTrue(Header."Subc. Order", 'The original order must remain a subcontracting order.');
        Assert.AreEqual(Source."Subc. Purchase Line Type"::LastOperation, Source."Subc. Purchase Line Type", 'The last operation must be classified.');
        Certificate.Get(Database::"Purchase Line", Source.SystemId);
        Assert.AreEqual(Certificate."Evidence State"::LegacyNonWIP, Certificate."Evidence State", 'The order is proven non-WIP.');
        Manager.AssertPurchaseCanOperate(Source, 'post purchase');
    end;

    local procedure CreateActualLegacyManufacturingReceipt(Worksheet: Record "Requisition Line"; var Source: Record "Purchase Line"; var Receipt: Record "Purch. Rcpt. Line"; var Output: Record "Item Ledger Entry")
    begin
        CreateActualLegacyOrder(Worksheet, Source, 3);
        // This is an original unposted legacy price input, not a rewrite of posted evidence.
        Source.Validate("Pricelist Cost", 10);
        Source.Modify(true);
        PostActualManufacturingReceipt(Source, Receipt, Output);
        Assert.AreEqual(Source."Document No.", Output."Subcontr. Purch. Order No.", 'Real IT posting must supply the original PO witness.');
        Assert.AreEqual(Source."Line No.", Output."Subcontr. Purch. Order Line", 'Real IT posting must supply the original PO line witness.');
    end;

    local procedure CreateActualNativeManufacturingReceipt(var Source: Record "Purchase Line"; var Receipt: Record "Purch. Rcpt. Line"; var Output: Record "Item Ledger Entry")
    var
        Vendor: Record Vendor;
        Location: Record Location;
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Creator: Codeunit "Subc. Purchase Order Creator";
    begin
        LibraryPurchase.CreateVendor(Vendor);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Vendor.Validate("Subc. Location Code", Location.Code);
        Vendor.Modify(true);
        CreateActualReceiptProduction(Vendor."No.", Location.Code, ProductionLine, Routing, 3);
        Assert.AreEqual(1, Creator.CreateSubcontractingPurchaseOrderFromRoutingLine(Routing), 'The native producer must create exactly one subcontract order.');
        FindActualReceiptPurchase(ProductionLine, Routing, Source);
        PostActualManufacturingReceipt(Source, Receipt, Output);
    end;

    local procedure FindActualReceiptPurchase(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; var Source: Record "Purchase Line")
    begin
        Source.SetRange("Document Type", Source."Document Type"::Order);
        Source.SetRange(Type, Source.Type::Item);
        Source.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        Source.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        Source.SetRange("Operation No.", Routing."Operation No.");
        Assert.RecordCount(Source, 1);
        Source.FindFirst();
        Source.Reset();
    end;

    local procedure PostActualManufacturingReceipt(var Source: Record "Purchase Line"; var Receipt: Record "Purch. Rcpt. Line"; var Output: Record "Item Ledger Entry")
    var
        Header: Record "Purchase Header";
        PostPurchase: Codeunit "Purch.-Post";
    begin
        Source.Validate("Direct Unit Cost", 10);
        Source.Modify(true);
        Header.Get(Source."Document Type", Source."Document No.");
        Header.Validate(Receive, true);
        Header.Validate(Invoice, false);
        Header.Modify(true);
        PostPurchase.SetSuppressCommit(true);
        PostPurchase.Run(Header);
        Source.Get(Source."Document Type", Source."Document No.", Source."Line No.");
        Receipt.SetRange("Order No.", Source."Document No.");
        Receipt.SetRange("Order Line No.", Source."Line No.");
        Receipt.SetFilter(Quantity, '>0');
        Assert.RecordCount(Receipt, 1);
        Receipt.FindFirst();
        Receipt.Reset();
        VerifyActualManufacturingReceiptPosted(Source, Receipt, Output);
    end;

    local procedure UndoActualManufacturingReceipt(Receipt: Record "Purch. Rcpt. Line")
    var
        UndoReceipt: Codeunit "Undo Purchase Receipt Line";
    begin
        Receipt.SetRecFilter();
        UndoReceipt.SetHideDialog(true);
        UndoReceipt.Run(Receipt);
    end;

    local procedure VerifyActualManufacturingReceiptPosted(Source: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line"; var Output: Record "Item Ledger Entry")
    var
        Capacity: Record "Capacity Ledger Entry";
        Value: Record "Value Entry";
        Application: Record "Item Application Entry";
        ProductionLine: Record "Prod. Order Line";
        ItemRegister: Record "Item Register";
    begin
        Assert.AreEqual(3, Receipt.Quantity, 'The fixture must receive real, uninvoiced production output.');
        Assert.AreEqual(0, Receipt."Quantity Invoiced", 'Successful undo requires an uninvoiced receipt.');
        Assert.IsFalse(Receipt.Correction, 'The fixture must not already be reversed.');
        Assert.IsFalse(Source."WIP Item", 'This supported operation is non-WIP.');
        ProductionLine.Get(ProductionLine.Status::Released, Source."Prod. Order No.", Source."Prod. Order Line No.");
        Assert.AreEqual(3, ProductionLine."Finished Quantity", 'Receipt posting must finish real production quantity.');
        Output.SetRange("Item No.", Receipt."No.");
        // Subcontracting posts inventory against the production order and capacity against the receipt.
        Output.SetRange("Document No.", ProductionLine."Prod. Order No.");
        Output.SetRange("Order Type", Output."Order Type"::Production);
        Output.SetRange("Order No.", Receipt."Prod. Order No.");
        Output.SetRange("Order Line No.", Receipt."Prod. Order Line No.");
        Output.SetRange("Entry Type", Output."Entry Type"::Output);
        Assert.RecordCount(Output, 1);
        Output.FindFirst();
        Output.Reset();
        Assert.IsTrue(Output.Open, 'Only real open output can be undone.');
        Assert.AreEqual(3, Output."Remaining Quantity", 'Real posting, not a fixture write, supplies available quantity.');
        Assert.IsTrue(ItemRegister.Get(Output."Item Register No."), 'Real posting must own a persisted output register.');
        Capacity.SetRange("Document No.", Receipt."Document No.");
        Capacity.SetRange("Order No.", Receipt."Prod. Order No.");
        Capacity.SetRange("Order Line No.", Receipt."Prod. Order Line No.");
        Capacity.SetRange(Subcontracting, true);
        Assert.RecordCount(Capacity, 1);
        Capacity.FindFirst();
        Assert.AreEqual(Receipt."Operation No.", Capacity."Operation No.", 'The unique receipt capacity must belong to its operation.');
        Assert.AreEqual(Output."Item Register No.", Capacity."Item Register No.", 'The unique receipt capacity must belong to its output register.');
        Assert.IsTrue(Capacity."Last Output Line", 'A real last operation must post inventory as well as capacity.');
        Assert.AreEqual(3, Capacity."Output Quantity", 'Capacity and inventory output must agree.');
        Value.SetRange("Item Ledger Entry No.", Output."Entry No.");
        Assert.RecordIsNotEmpty(Value);
        Application.SetRange("Inbound Item Entry No.", Output."Entry No.");
        Assert.RecordIsNotEmpty(Application);
        Assert.AreEqual(Capacity."Entry No.", Receipt."Item Rcpt. Entry No.", 'Subcontracting receipts reference capacity, not the inventory entry.');
    end;

    local procedure VerifyActualReceiptProof(Source: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line"; State: Enum "Subc. WIP Evidence State"; var Proof: Record "Subc. WIP Record Provenance")
    var
        Production: Record "Production Order";
        Operation: Record "Subc. WIP Operation State";
    begin
        Proof.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Assert.AreEqual(State, Proof."Evidence State", 'Unexpected receipt origin: ' + Proof."Evidence Code");
        Assert.AreEqual(Database::"Purchase Line", Proof."Parent Table ID", 'Receipt proof must retain its live order source.');
        Assert.AreEqual(Source.SystemId, Proof."Parent SystemId", 'Receipt proof must retain the exact purchase incarnation.');
        Production.Get(Production.Status::Released, Receipt."Prod. Order No.");
        Assert.IsFalse(IsNullGuid(Proof."Root ID"), 'Actual production must have a durable root.');
        Assert.AreEqual(Production."Subc. WIP Provenance Root", Proof."Root ID", 'Receipt proof must resolve to its real production root.');
        Operation.Get(Proof."Root ID", Operation.Scope::Exact, Receipt."Prod. Order Line No.",
            Receipt."Routing Reference No.", Receipt."Routing No.", Receipt."Operation No.");
        Assert.IsTrue(Operation."Has Execution", 'Receipt posting must leave actual operation execution evidence.');
        Assert.IsFalse(Operation."Has Legacy WIP", 'Non-WIP receipt undo must not depend on bypassing old WIP.');
        Assert.IsFalse(Operation."Has Native WIP", 'The native control must also be non-WIP.');
        Assert.IsFalse(Operation."Has Unproven History", 'The positive cannot borrow an unknown operation.');
    end;

    local procedure VerifyActualLegacyReceiptReady(Source: Record "Purchase Line"; Receipt: Record "Purch. Rcpt. Line"; OriginalOutput: Record "Item Ledger Entry"; var Proof: Record "Subc. WIP Record Provenance")
    var
        Capacity: Record "Capacity Ledger Entry";
    begin
        VerifyActualReceiptProof(Source, Receipt, Proof."Evidence State"::LegacyNonWIP, Proof);
        Assert.AreEqual('RCPT-LIVE-NONWIP', Proof."Evidence Code", 'Positive proof must come from the complete posted chain.');
        Assert.AreEqual(Database::"Capacity Ledger Entry", Proof."Witness Table ID", 'Capture must retain the actual capacity witness.');
        Assert.IsTrue(Capacity.GetBySystemId(Proof."Witness SystemId"), 'Capacity witness must still exist.');
        Assert.AreEqual(OriginalOutput."Item Register No.", Capacity."Item Register No.", 'Witness must own the real output register.');
        VerifyActualMigratedOutputReferences(OriginalOutput, Source);
    end;

    local procedure VerifyActualMigratedOutputReferences(OriginalOutput: Record "Item Ledger Entry"; Source: Record "Purchase Line")
    var
        Current: Record "Item Ledger Entry";
    begin
        Current.Get(OriginalOutput."Entry No.");
        Assert.AreEqual(OriginalOutput.SystemId, Current.SystemId, 'Migration and undo must retain the original inventory incarnation.');
        Assert.AreEqual(Source."Document No.", Current."Subc. Purch. Order No.", 'The real old PO reference must remain mapped.');
        Assert.AreEqual(Source."Line No.", Current."Subc. Purch. Order Line No.", 'The real old PO line must remain mapped.');
        Assert.AreEqual(OriginalOutput."Subcontr. Purch. Order No.", Current."Subcontr. Purch. Order No.", 'Old audit references remain intact.');
        Assert.AreEqual(OriginalOutput."Subcontr. Purch. Order Line", Current."Subcontr. Purch. Order Line", 'Old audit line remains intact.');
        Assert.AreEqual(OriginalOutput."Prod. Order No.", Current."Subc. Prod. Order No.", 'Original production-reference authority remains mapped.');
        Assert.AreEqual(OriginalOutput."Prod. Order Line No.", Current."Subc. Prod. Order Line No.", 'Original production-line authority remains mapped.');
        Assert.AreEqual(OriginalOutput."Prod. Order No.", Current."Prod. Order No.", 'Old production audit reference remains intact.');
        Assert.AreEqual(OriginalOutput."Prod. Order Line No.", Current."Prod. Order Line No.", 'Old production audit line remains intact.');
        Assert.AreEqual(OriginalOutput."Order No.", Current."Order No.", 'Standard manufacturing identity remains intact.');
        Assert.AreEqual(OriginalOutput."Order Line No.", Current."Order Line No.", 'Standard manufacturing line remains intact.');
        Assert.AreEqual(OriginalOutput."Dimension Set ID", Current."Dimension Set ID", 'Undo must not replace original dimensions.');
    end;

    local procedure VerifyActualManufacturingReceiptUndone(Source: Record "Purchase Line"; OriginalReceipt: Record "Purch. Rcpt. Line"; OriginalOutput: Record "Item Ledger Entry")
    var
        CurrentSource: Record "Purchase Line";
        Header: Record "Purchase Header";
        Receipt: Record "Purch. Rcpt. Line";
        ProductionLine: Record "Prod. Order Line";
        Output: Record "Item Ledger Entry";
        ReversedOutput: Record "Item Ledger Entry";
        Capacity: Record "Capacity Ledger Entry";
        Item: Record Item;
        Application: Record "Item Application Entry";
        Value: Record "Value Entry";
    begin
        CurrentSource.GetBySystemId(Source.SystemId);
        Assert.IsTrue(Header.Get(CurrentSource."Document Type", CurrentSource."Document No."), 'Reopened order lines must retain their real header.');
        Assert.AreEqual(0, CurrentSource."Quantity Received", 'Undo must reopen the actual subcontract purchase quantity.');
        Assert.AreEqual(3, CurrentSource."Outstanding Quantity", 'Exactly the received quantity must become outstanding.');
        ProductionLine.Get(ProductionLine.Status::Released, Source."Prod. Order No.", Source."Prod. Order Line No.");
        Assert.AreEqual(0, ProductionLine."Finished Quantity", 'Undo must reverse actual finished production.');
        Assert.AreEqual(3, ProductionLine."Remaining Quantity", 'Actual production quantity must reopen.');
        Output.Get(OriginalOutput."Entry No.");
        Assert.AreEqual(OriginalOutput.SystemId, Output.SystemId, 'Both migrated and native undo must retain original output incarnations.');
        Item.Get(OriginalReceipt."No.");
        Item.CalcFields(Inventory);
        Assert.AreEqual(0, Item.Inventory, 'The real output and reversal must net to zero stock.');
        Receipt.GetBySystemId(OriginalReceipt.SystemId);
        Assert.IsTrue(Receipt.Correction, 'The actual original receipt must be marked reversed.');
        Receipt.SetRange("Document No.", OriginalReceipt."Document No.");
        Receipt.SetRange("Order No.", Source."Document No.");
        Receipt.SetRange("Order Line No.", Source."Line No.");
        Assert.RecordCount(Receipt, 2);
        Receipt.CalcSums(Quantity, "Quantity (Base)");
        Assert.AreEqual(0, Receipt.Quantity, 'Original plus real correction must net to zero.');
        Assert.AreEqual(0, Receipt."Quantity (Base)", 'Base receipt quantities must also reverse.');
        Receipt.FindSet();
        while Receipt.Quantity >= 0 do
            Assert.AreEqual(1, Receipt.Next(), 'A real negative receipt correction must exist.');
        Assert.AreEqual(-3, Receipt.Quantity, 'Exactly one real negative correction must exist.');
        Assert.AreEqual(OriginalReceipt."Prod. Order No.", Receipt."Prod. Order No.", 'Correction retains production navigation.');
        Assert.AreEqual(OriginalReceipt."Prod. Order Line No.", Receipt."Prod. Order Line No.", 'Correction retains the production line.');
        Assert.AreEqual(OriginalReceipt."Routing Reference No.", Receipt."Routing Reference No.", 'Correction retains routing reference.');
        Assert.AreEqual(OriginalReceipt."Routing No.", Receipt."Routing No.", 'Correction retains routing.');
        Assert.AreEqual(OriginalReceipt."Operation No.", Receipt."Operation No.", 'Correction retains operation.');
        Assert.AreEqual(OriginalReceipt."Work Center No.", Receipt."Work Center No.", 'Correction retains work center.');
        Assert.AreEqual(OriginalReceipt."Dimension Set ID", Receipt."Dimension Set ID", 'Correction retains original dimensions.');
        Output.SetRange("Item No.", OriginalOutput."Item No.");
        Output.SetRange("Order Type", Output."Order Type"::Production);
        Output.SetRange("Order No.", ProductionLine."Prod. Order No.");
        Output.SetRange("Order Line No.", ProductionLine."Line No.");
        Output.SetRange("Entry Type", Output."Entry Type"::Output);
        Assert.RecordCount(Output, 2);
        Output.CalcSums(Quantity, "Remaining Quantity");
        Assert.AreEqual(0, Output.Quantity, 'Real manufacturing output must reverse without residual quantity.');
        Assert.AreEqual(0, Output."Remaining Quantity", 'No unclosed output quantity may survive.');
        Output.SetRange(Open, true);
        Assert.RecordIsEmpty(Output);
        Output.SetRange(Open);
        Output.FindSet();
        while Output.Quantity >= 0 do
            Assert.AreEqual(1, Output.Next(), 'A real negative inventory correction must exist.');
        Assert.AreEqual(-3, Output.Quantity, 'A real corrective inventory entry must exist.');
        ReversedOutput := Output;
        Application.SetRange("Inbound Item Entry No.", OriginalOutput."Entry No.");
        Application.SetRange("Outbound Item Entry No.", ReversedOutput."Entry No.");
        Assert.RecordIsNotEmpty(Application);
        Application.FindFirst();
        Assert.AreEqual(3, Abs(Application.Quantity), 'The real correction must apply to the real original output.');
        Capacity.SetRange("Order Type", Capacity."Order Type"::Production);
        Capacity.SetRange("Order No.", ProductionLine."Prod. Order No.");
        Capacity.SetRange("Order Line No.", ProductionLine."Line No.");
        Capacity.SetRange("Operation No.", OriginalReceipt."Operation No.");
        Capacity.SetRange(Subcontracting, true);
        Assert.RecordCount(Capacity, 2);
        Capacity.CalcSums("Output Quantity");
        Assert.AreEqual(0, Capacity."Output Quantity", 'Real capacity output must reverse as it does natively.');
        Value.SetRange("Item No.", OriginalReceipt."No.");
        Value.SetFilter("Item Ledger Entry No.", '<>%1', 0);
        Assert.RecordIsNotEmpty(Value);
        Value.FindSet();
        repeat
            Assert.IsTrue(Output.Get(Value."Item Ledger Entry No."), 'No posted value entry may point at a missing inventory entry.');
            Assert.AreEqual(OriginalReceipt."No.", Output."Item No.", 'Value entries must not borrow a different item.');
        until Value.Next() = 0;
        VerifyActualReceiptApplicationsResolve(OriginalOutput."Entry No.", ReversedOutput."Entry No.");
    end;

    local procedure VerifyActualReceiptApplicationsResolve(OriginalEntryNo: BigInteger; ReversedEntryNo: BigInteger)
    var
        Application: Record "Item Application Entry";
        Output: Record "Item Ledger Entry";
    begin
        Application.SetFilter("Item Ledger Entry No.", '%1|%2', OriginalEntryNo, ReversedEntryNo);
        Application.SetFilter("Inbound Item Entry No.", '<>%1', 0);
        Application.FindSet();
        repeat
            Assert.IsTrue(Output.Get(Application."Inbound Item Entry No."), 'Application inbound endpoints must remain real.');
        until Application.Next() = 0;
        Application.SetRange("Inbound Item Entry No.");
        Application.SetFilter("Outbound Item Entry No.", '<>%1', 0);
        Application.FindSet();
        repeat
            Assert.IsTrue(Output.Get(Application."Outbound Item Entry No."), 'Application outbound endpoints must remain real.');
        until Application.Next() = 0;
    end;

    local procedure VerifyActualReceiptProofRetained(Original: Record "Subc. WIP Record Provenance")
    var
        Current: Record "Subc. WIP Record Provenance";
        Source: Record "Purchase Line";
        Receipt: Record "Purch. Rcpt. Line";
    begin
        Current.Get(Original."Table ID", Original."Record SystemId");
        Assert.AreEqual(Original."Evidence State", Current."Evidence State", 'Undo cannot relabel durable receipt origin.');
        Assert.AreEqual(Original."Root ID", Current."Root ID", 'Undo cannot detach a receipt from its original root.');
        Assert.AreEqual(Original."Generation ID", Current."Generation ID", 'Undo cannot replace assessment generation.');
        Assert.AreEqual(Original."Parent SystemId", Current."Parent SystemId", 'Undo cannot orphan the original purchase source.');
        Assert.IsTrue(Source.GetBySystemId(Current."Parent SystemId"), 'Retained receipt proof must still resolve its source.');
        Assert.IsTrue(Receipt.GetBySystemId(Current."Record SystemId"), 'Retained receipt proof must still resolve its receipt.');
    end;

    local procedure CreateAssessmentOnlyReceipt(var Receipt: Record "Purch. Rcpt. Line")
    var
        Header: Record "Purch. Rcpt. Header";
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        Header."No." := LibraryUtility.GenerateGUID();
        Header."Buy-from Vendor No." := Vendor."No.";
        Header.Insert(false);
        Receipt."Document No." := Header."No.";
        Receipt."Line No." := 10000;
        Receipt.Type := Receipt.Type::Item;
        Receipt."No." := Item."No.";
        Receipt."Buy-from Vendor No." := Vendor."No.";
        Receipt."Work Center No." := WorkCenter."No.";
        Receipt.Quantity := 3;
        Receipt."Quantity (Base)" := 3;
        Receipt.Insert(false);
    end;

    local procedure CreateActivePlanningScenario(var Source: Record "Purchase Line"; var Component: Record "Prod. Order Component"; var Planning: Record "Planning Component"; var PlanningRouting: Record "Planning Routing Line"; var Requisition: Record "Requisition Line")
    var
        Item: Record Item;
        Vendor: Record Vendor;
        Location: Record Location;
        Link: Record "Routing Link";
        Routing: Record "Prod. Order Routing Line";
        WorksheetTemplate: Record "Req. Wksh. Template";
        Batch: Record "Requisition Wksh. Name";
    begin
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Released, '');
        Vendor.Get(Source."Buy-from Vendor No.");
        Vendor."Subcontractor Procurement" := true;
        Vendor.Modify(false);
        Source."WIP Item" := false;
        Source."Pricelist Cost" := 8;
        Source."Quantity Received" := 0;
        Source."Qty. Received (Base)" := 0;
        Source."Outstanding Quantity" := Source.Quantity;
        Source."Outstanding Qty. (Base)" := Source."Quantity (Base)";
        Source."Qty. to Receive" := Source.Quantity;
        Source."Qty. to Receive (Base)" := Source."Quantity (Base)";
        Source.Modify(false);
        LibraryManufacturing.CreateRoutingLink(Link);
        Routing.Get("Production Order Status"::Released, Source."Prod. Order No.", Source."Routing Reference No.",
            Source."Routing No.", Source."Operation No.");
        Routing."WIP Item" := false;
        Routing."Routing Link Code" := Link.Code;
        Routing.Modify(false);
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.CreateLocation(Location);
        Component.Status := Routing.Status;
        Component."Prod. Order No." := Source."Prod. Order No.";
        Component."Prod. Order Line No." := Source."Prod. Order Line No.";
        Component."Line No." := 10000;
        Component."Item No." := Item."No.";
        Component."Routing Link Code" := Link.Code;
        Component."Original Location" := Location.Code;
        Component."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        Component.Quantity := 13;
        Component.Insert(false);
        WorksheetTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(WorksheetTemplate.Name));
        WorksheetTemplate.Type := WorksheetTemplate.Type::Planning;
        WorksheetTemplate.Insert(false);
        LibraryPlanning.CreateRequisitionWkshName(Batch, WorksheetTemplate.Name);
        LibraryPlanning.CreateRequisitionLine(Requisition, WorksheetTemplate.Name, Batch.Name);
        Requisition.Type := Requisition.Type::Item;
        Requisition."No." := Source."No.";
        Requisition."Operation No." := Source."Operation No.";
        Requisition."Work Center No." := Source."Work Center No.";
        Requisition."Prod. Order No." := Source."Prod. Order No.";
        Requisition."Prod. Order Line No." := Source."Prod. Order Line No.";
        Requisition."Routing Reference No." := Source."Routing Reference No.";
        Requisition."Routing No." := Source."Routing No.";
        Requisition."Base UM Qty/Pricelist UM Qty" := 1;
        Requisition."Pricelist UM Qty/Base UM Qty" := 1;
        Requisition."Pricelist Cost" := 20;
        Requisition."Base UM Qty/PL UM Qty" := 3;
        Requisition."PL UM Qty/Base UM Qty" := 3;
        Requisition."Direct Unit Cost" := 37;
        Requisition.Quantity := 13;
        Requisition.Modify(false);
        Planning."Worksheet Template Name" := WorksheetTemplate.Name;
        Planning."Worksheet Batch Name" := Batch.Name;
        Planning."Worksheet Line No." := Requisition."Line No.";
        Planning."Line No." := Component."Line No.";
        Planning."Item No." := Component."Item No.";
        Planning."Routing Link Code" := Link.Code;
        Planning."Ref. Order Type" := Planning."Ref. Order Type"::"Prod. Order";
        Planning."Ref. Order Status" := Component.Status;
        Planning."Ref. Order No." := Component."Prod. Order No.";
        Planning."Ref. Order Line No." := Component."Prod. Order Line No.";
        Planning."Component Supply Method" := "Component Supply Method"::"Vendor-Supplied";
        Planning.Quantity := 13;
        Planning.Insert(false);
        PlanningRouting."Worksheet Template Name" := WorksheetTemplate.Name;
        PlanningRouting."Worksheet Batch Name" := Batch.Name;
        PlanningRouting."Worksheet Line No." := Requisition."Line No.";
        PlanningRouting."Operation No." := Source."Operation No.";
        PlanningRouting.Type := PlanningRouting.Type::"Work Center";
        PlanningRouting."No." := Source."Work Center No.";
        PlanningRouting."Routing Link Code" := Link.Code;
        PlanningRouting."Transfer WIP Item" := true;
        PlanningRouting.Insert(false);
    end;

    local procedure CreateTwoOriginalArchiveVersions(Source: Record "Purchase Line"; var Header: Record "Purchase Header Archive"; var Line: Record "Purchase Line Archive"; var OtherHeader: Record "Purchase Header Archive"; var OtherLine: Record "Purchase Line Archive")
    begin
        CreateOriginalArchive(Source);
        Header.Get(Source."Document Type", Source."Document No.", 1, 1);
        Line.Get(Source."Document Type", Source."Document No.", 1, 1, Source."Line No.");
        OtherHeader := Header;
        OtherHeader."Version No." := 2;
        Clear(OtherHeader.SystemId);
        OtherHeader.Insert(false);
        OtherLine := Line;
        OtherLine."Version No." := 2;
        OtherLine."Direct Unit Cost" := 70;
        Clear(OtherLine.SystemId);
        OtherLine.Insert(false);
    end;

    local procedure CreatePublicJournal(var Journal: Record "Item Journal Line")
    var
        JournalTemplate: Record "Item Journal Template";
        Batch: Record "Item Journal Batch";
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemJournalTemplate(JournalTemplate);
        LibraryInventory.CreateItemJournalBatch(Batch, JournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(Journal, JournalTemplate.Name, Batch.Name,
            Journal."Entry Type"::"Positive Adjmt.", Item."No.", 3);
    end;

    local procedure CreatePostedStockShipment(var Transfer: Record "Transfer Header"; var Shipment: Record "Transfer Shipment Line")
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        Journal: Record "Item Journal Line";
        Line: Record "Transfer Line";
        PostShipment: Codeunit "TransferOrder-Post Shipment";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(FromLocation);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(ToLocation);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);
        CreatePublicJournal(Journal);
        Journal.Validate("Location Code", FromLocation.Code);
        Journal.Validate("Unit Amount", 10);
        Journal.Modify(false);
        LibraryInventory.PostItemJnlLineWithCheck(Journal);
        Journal.Delete(false);
        LibraryWarehouse.CreateTransferHeader(Transfer, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(Transfer, Line, Journal."Item No.", 3);
        PostShipment.SetHideValidationDialog(true);
        PostShipment.SetSuppressCommit(true);
        PostShipment.Run(Transfer);
        Shipment.SetRange("Transfer Order No.", Transfer."No.");
        Shipment.SetRange("Trans. Order Line No.", Line."Line No.");
        Shipment.FindFirst();
        Shipment.Reset();
    end;

    local procedure CreateTransferAdjustment(Shipment: Record "Transfer Shipment Line"; var Adjustment: Record "Item Journal Line")
    var
        Entry: Record "Item Ledger Entry";
        Original: Record "Value Entry";
    begin
        Entry.SetRange("Order Type", Entry."Order Type"::Transfer);
        Entry.SetRange("Order No.", Shipment."Transfer Order No.");
        Entry.SetRange("Document No.", Shipment."Document No.");
        Entry.SetRange("Entry Type", Entry."Entry Type"::Transfer);
        Entry.FindFirst();
        Original.SetRange("Item Ledger Entry No.", Entry."Entry No.");
        Original.SetRange("Entry Type", Original."Entry Type"::"Direct Cost");
        Original.FindFirst();
        SetValuationSource(Adjustment, Entry);
        Adjustment.Adjustment := true;
        Adjustment."Document Type" := Original."Document Type";
        Adjustment."Document No." := Original."Document No.";
        Adjustment."Document Line No." := Original."Document Line No.";
        Adjustment."Value Entry Type" := Original."Entry Type";
        Adjustment."Quantity (Base)" := Original."Valued Quantity";
        Adjustment."Invoiced Qty. (Base)" := Original."Invoiced Quantity";
        Adjustment."Applies-to Value Entry" := Original."Entry No.";
        Adjustment."Item Shpt. Entry No." := Entry."Entry No.";
    end;

    local procedure SetValuationSource(var Journal: Record "Item Journal Line"; Entry: Record "Item Ledger Entry")
    begin
        Journal."Order Type" := Entry."Order Type";
        Journal."Order No." := Entry."Order No.";
        Journal."Order Line No." := Entry."Order Line No.";
        Journal."Entry Type" := Entry."Entry Type";
        Journal."Item No." := Entry."Item No.";
        Journal."Location Code" := Entry."Location Code";
        Journal."Variant Code" := Entry."Variant Code";
    end;

    local procedure VerifyValuationRejected()
    begin
        Assert.ExpectedError('exact production or source document identity');
        Assert.ExpectedErrorCode('Dialog');
        Assert.AreEqual(WIPCount, SubcontractorWIPLedgerEntry.Count(), 'Valuation must not execute WIP.');
    end;

    local procedure CreateJournalReservation(Journal: Record "Item Journal Line"; var Reservation: Record "Reservation Entry")
    begin
        Reservation."Entry No." := Reservation.GetLastEntryNo() + 1;
        Reservation."Item No." := Journal."Item No.";
        Reservation."Source Type" := Database::"Item Journal Line";
        Reservation."Source Subtype" := Journal."Entry Type".AsInteger();
        Reservation."Source ID" := Journal."Journal Template Name";
        Reservation."Source Batch Name" := Journal."Journal Batch Name";
        Reservation."Source Ref. No." := Journal."Line No.";
        Reservation."Reservation Status" := Reservation."Reservation Status"::Surplus;
        Reservation.Positive := true;
        Reservation.Quantity := 3;
        Reservation."Quantity (Base)" := 3;
        Reservation."Qty. per Unit of Measure" := 1;
        Reservation.Insert(false);
    end;

    local procedure SetOriginalTransferPurchaseReferences(Transfer: Record "Transfer Header"; var Shipment: Record "Transfer Shipment Line")
    var
        Line: Record "Transfer Line";
    begin
        // Historical old PO references intentionally no longer have live purchase documents.
        Line.SetRange("Document No.", Transfer."No.");
        Line.FindSet();
        repeat
            Line."Subcontr. Purch. Order No." := 'HISTORICAL-STOCK-PO';
            Line."Subcontr. Purch. Order Line" := 10000;
            Line.Modify(false);
        until Line.Next() = 0;
        Shipment."Subcontr. Purch. Order No." := 'HISTORICAL-STOCK-PO';
        Shipment."Subcontr. Purch. Order Line" := 10000;
        Shipment.Modify(false);
    end;

    local procedure CaptureCurrentLedgerCounts()
    begin
        ItemCount := ItemLedgerEntry.Count();
        CapacityCount := CapacityLedgerEntry.Count();
        ValueCount := ValueEntry.Count();
        WIPCount := SubcontractorWIPLedgerEntry.Count();
    end;

    local procedure InvokePublicDisable()
    var
        SetupPage: TestPage "Manufacturing Setup";
    begin
        SetupPage.OpenEdit();
        SetupPage."Disable Legacy Subcontracting".Invoke();
        SetupPage.Close();
    end;

    local procedure InvokePublicPrecheck()
    var
        SetupPage: TestPage "Manufacturing Setup";
    begin
        SetupPage.OpenEdit();
        SetupPage."Pre Check Disable Legacy Subcontracting".Invoke();
        SetupPage.Close();
    end;

    internal procedure SetItemRowFault(EntryNo: BigInteger; Fault: Integer)
    begin
        ItemRowFaultEntryNo := EntryNo;
        ItemRowFault := Fault;
    end;

    internal procedure SetProtectedLedgerFault(EntryNo: BigInteger; Fault: Integer; LedgerSystemId: Guid)
    begin
        ProtectedLedgerFaultEntryNo := EntryNo;
        ProtectedLedgerFault := Fault;
        ProtectedLedgerSystemId := LedgerSystemId;
    end;

    local procedure VerifyPublicDisableComplete()
    var
        Setup: Record "Manufacturing Setup";
        Assessment: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get();
        Assessment.Get('');
        Assert.IsFalse(Setup."Legacy Subcontracting", 'Actual public action must disable legacy only after verification.');
        Assert.AreEqual(Assessment.State::Complete, Assessment.State, 'Assessment must complete in the disable transaction.');
        Assert.IsFalse(IsNullGuid(Assessment."Generation ID"), 'Complete assessment must have a generation.');
    end;

    local procedure VerifyPublicDisableRejected(Original: Record "Item Ledger Entry")
    begin
        VerifyItemDestinations(Original, Original."Subc. Purch. Order No.", Original."Subc. Purch. Order Line No.",
            Original."Subc. Prod. Order No.", Original."Subc. Prod. Order Line No.");
        VerifyPublicPrecheckUnchanged();
        VerifyLedgerCounts();
    end;

    local procedure VerifyPublicPrecheckUnchanged()
    var
        Setup: Record "Manufacturing Setup";
        Assessment: Record "Subc. WIP Provenance Setup";
    begin
        Setup.Get();
        Assert.IsTrue(Setup."Legacy Subcontracting", 'Rejected or advisory operation must retain legacy mode.');
        Assert.IsFalse(Assessment.Get(''), 'Rejected or advisory operation must not create an assessment generation.');
    end;

    local procedure VerifyPurchaseUnmapped(Original: Record "Purchase Line")
    var
        Current: Record "Purchase Line";
    begin
        Current.Get(Original."Document Type", Original."Document No.", Original."Line No.");
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Rejected precheck must preserve the purchase incarnation.');
        Assert.AreEqual(Original."Subc. Purchase Line Type", Current."Subc. Purchase Line Type", 'Rejected precheck must not classify P.');
        Assert.AreEqual(Original."Transfer WIP Item", Current."Transfer WIP Item", 'Rejected precheck must not map P.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Rejected precheck must preserve quantity.');
    end;

    local procedure VerifyPublicProvenanceRejected(OriginalSource: Record "Purchase Line")
    var
        Header: Record "Production Order";
    begin
        VerifyPublicPrecheckUnchanged();
        VerifyPurchaseUnmapped(OriginalSource);
        Header.Get("Production Order Status"::Finished, OriginalSource."Prod. Order No.");
        Assert.IsTrue(IsNullGuid(Header."Subc. WIP Provenance Root"), 'Rejected public migration must roll back root assignment.');
        VerifyLedgerCounts();
    end;

    local procedure VerifyIntegratedPlanning(OriginalSource: Record "Purchase Line"; OriginalComponent: Record "Prod. Order Component"; OriginalPlanning: Record "Planning Component"; OriginalRouting: Record "Planning Routing Line"; OriginalRequisition: Record "Requisition Line"; OriginalJournal: Record "Item Journal Line")
    var
        Source: Record "Purchase Line";
        Component: Record "Prod. Order Component";
        Planning: Record "Planning Component";
        Routing: Record "Planning Routing Line";
        Requisition: Record "Requisition Line";
        Journal: Record "Item Journal Line";
    begin
        Source.GetBySystemId(OriginalSource.SystemId);
        Component.GetBySystemId(OriginalComponent.SystemId);
        Planning.GetBySystemId(OriginalPlanning.SystemId);
        Routing.GetBySystemId(OriginalRouting.SystemId);
        Requisition.GetBySystemId(OriginalRequisition.SystemId);
        Journal.GetBySystemId(OriginalJournal.SystemId);
        Assert.AreEqual("Subc. Purchase Line Type"::LastOperation, Source."Subc. Purchase Line Type", 'Active non-WIP classification is original-operation-derived.');
        Assert.IsFalse(Source."Transfer WIP Item", 'Active non-WIP remains non-WIP.');
        Assert.AreEqual(OriginalSource.Quantity, Source.Quantity, 'Active PO quantity survives.');
        Assert.AreEqual(OriginalSource."Outstanding Quantity", Source."Outstanding Quantity", 'Active PO work survives.');
        Assert.AreEqual("Component Supply Method"::"Consignment at Vendor", Component."Component Supply Method", 'True original procurement maps consignment.');
        Assert.AreEqual("Component Supply Method"::"Consignment at Vendor", Planning."Component Supply Method", 'Planning consumes the frozen production expectation.');
        Assert.AreEqual(OriginalComponent."Original Location", Component."Subc. Original Location Code", 'Production restoration uses the original old snapshot.');
        Assert.AreEqual(OriginalComponent."Original Location", Planning."Orig. Location Code", 'Planning restoration uses the original old snapshot.');
        Assert.AreEqual(OriginalPlanning.Quantity, Planning.Quantity, 'Persisted planning work survives.');
        Assert.IsFalse(Routing."Transfer WIP Item", 'Owned original false overwrites new true.');
        Assert.AreEqual(OriginalRequisition."Base UM Qty/Pricelist UM Qty", Requisition."Base UM Qty/PL UM Qty", 'Original ratio one is authoritative.');
        Assert.AreEqual(OriginalRequisition."Pricelist UM Qty/Base UM Qty", Requisition."PL UM Qty/Base UM Qty", 'Original inverse ratio one is authoritative.');
        Assert.AreEqual(OriginalRequisition."Pricelist Cost", Requisition."Subc. Pricelist Cost", 'Original worksheet price maps without repricing.');
        Assert.AreEqual(OriginalRequisition."Direct Unit Cost", Requisition."Direct Unit Cost", 'Manual worksheet cost survives.');
        Assert.AreEqual(OriginalRequisition.Quantity, Requisition.Quantity, 'Worksheet rows are not regenerated.');
        Assert.AreEqual(OriginalJournal."Subcontr. Purch. Order No.", Journal."Subc. Purch. Order No.", 'Journal PO snapshot maps.');
        Assert.AreEqual(OriginalJournal."Subcontr. Purch. Order Line", Journal."Subc. Purch. Order Line No.", 'Journal PO line snapshot maps.');
        Assert.AreEqual(OriginalJournal."Prod. Order No.", Journal."Subc. Prod. Order No.", 'Journal production snapshot maps.');
        Assert.AreEqual(OriginalJournal."Prod. Order Line No.", Journal."Subc. Prod. Order Line No.", 'Journal production line snapshot maps.');
        Assert.AreEqual(OriginalJournal.Quantity, Journal.Quantity, 'Journal quantity survives.');
    end;

    local procedure VerifyPlanningSourceUnchanged(OriginalComponent: Record "Prod. Order Component"; OriginalPlanning: Record "Planning Component"; OriginalRequisition: Record "Requisition Line")
    var
        Component: Record "Prod. Order Component";
        Planning: Record "Planning Component";
        Requisition: Record "Requisition Line";
    begin
        Component.GetBySystemId(OriginalComponent.SystemId);
        Planning.GetBySystemId(OriginalPlanning.SystemId);
        Requisition.GetBySystemId(OriginalRequisition.SystemId);
        Assert.AreEqual(OriginalComponent."Component Supply Method", Component."Component Supply Method", 'Precheck cannot map production.');
        Assert.AreEqual(OriginalPlanning."Component Supply Method", Planning."Component Supply Method", 'Precheck cannot map planning.');
        Assert.AreEqual(OriginalPlanning.Quantity, Planning.Quantity, 'Precheck cannot clear planning.');
        Assert.AreEqual(OriginalRequisition."Base UM Qty/PL UM Qty", Requisition."Base UM Qty/PL UM Qty", 'Precheck cannot map worksheet ratios.');
        Assert.AreEqual(OriginalRequisition."Direct Unit Cost", Requisition."Direct Unit Cost", 'Precheck cannot reprice.');
    end;

    local procedure VerifyActualStockUndoParity(MigratedTransfer: Record "Transfer Header"; MigratedShipment: Record "Transfer Shipment Line"; NativeTransfer: Record "Transfer Header"; NativeShipment: Record "Transfer Shipment Line")
    var
        MigratedLine: Record "Transfer Line";
        NativeLine: Record "Transfer Line";
        MigratedItem: Record Item;
        NativeItem: Record Item;
        Correction: Record "Transfer Shipment Line";
    begin
        MigratedLine.Get(MigratedTransfer."No.", MigratedShipment."Trans. Order Line No.");
        NativeLine.Get(NativeTransfer."No.", NativeShipment."Trans. Order Line No.");
        MigratedItem.Get(MigratedShipment."Item No.");
        MigratedItem.SetRange("Location Filter", MigratedTransfer."Transfer-from Code");
        MigratedItem.CalcFields(Inventory);
        NativeItem.Get(NativeShipment."Item No.");
        NativeItem.SetRange("Location Filter", NativeTransfer."Transfer-from Code");
        NativeItem.CalcFields(Inventory);
        Assert.AreEqual(3, MigratedItem.Inventory, 'Actual undo returns all original stock.');
        Assert.AreEqual(NativeItem.Inventory, MigratedItem.Inventory, 'Migrated and native stock reversal agree.');
        Assert.AreEqual(0, MigratedLine."Quantity Shipped", 'Undo must reopen ordinary transfer work.');
        Assert.AreEqual(NativeLine."Outstanding Quantity", MigratedLine."Outstanding Quantity", 'Native-equivalent outstanding work.');
        Assert.AreEqual('HISTORICAL-STOCK-PO', MigratedLine."Subc. Purch. Order No.", 'Live mapped purchase reference survives undo.');
        Assert.AreEqual(10000, MigratedLine."Subc. Purch. Order Line No.", 'Live mapped line survives undo.');
        Correction.SetRange("Document No.", MigratedShipment."Document No.");
        Correction.FindSet();
        while Correction.Quantity <> -3 do
            Assert.AreEqual(1, Correction.Next(), 'A real negative shipment correction must exist.');
        Assert.IsTrue(Correction."Correction Line", 'The real standard inverse creates a correction line.');
        Assert.AreEqual('HISTORICAL-STOCK-PO', Correction."Subc. Purch. Order No.", 'Correction history retains mapped purchase identity.');
        Assert.AreEqual(10000, Correction."Subc. Purch. Order Line No.", 'Correction history retains mapped purchase line.');
        Assert.AreEqual('', Correction."Subc. Prod. Order No.", 'No production relationship may be manufactured.');
    end;

    local procedure CreatePriceFixture(var LegacyPrice: Record "Subcontractor Prices"; var ExistingPrice: Record "Subcontractor Price"; var NativePrice: Record "Subcontractor Price")
    var
        Vendor: Record Vendor;
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        StandardTask: Record "Standard Task";
        WorkCenter: Record "Work Center";
        Currency: Record Currency;
        Location: Record Location;
    begin
        LibraryPurchase.CreateVendor(Vendor);
        LibraryWarehouse.CreateLocation(Location);
        Vendor."Subcontracting Location Code" := Location.Code;
        Vendor.Modify(false);
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 10);
        LibraryManufacturing.CreateStandardTask(StandardTask);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter."Subcontractor No." := Vendor."No.";
        WorkCenter.Modify(false);
        LibraryERM.CreateCurrency(Currency);
        LegacyPrice."Vendor No." := Vendor."No.";
        LegacyPrice."Item No." := Item."No.";
        LegacyPrice."Work Center No." := WorkCenter."No.";
        LegacyPrice."Variant Code" := ItemVariant.Code;
        LegacyPrice."Standard Task Code" := StandardTask.Code;
        LegacyPrice."Start Date" := 20261101D;
        LegacyPrice."End Date" := 20261201D;
        LegacyPrice."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        LegacyPrice."Minimum Quantity" := 10;
        LegacyPrice."Currency Code" := Currency.Code;
        LegacyPrice."Direct Unit Cost" := 150;
        LegacyPrice."Minimum Amount" := 20;
        LegacyPrice.Insert(false);
        ExistingPrice."Vendor No." := LegacyPrice."Vendor No.";
        ExistingPrice."Item No." := LegacyPrice."Item No.";
        ExistingPrice."Work Center No." := LegacyPrice."Work Center No.";
        ExistingPrice."Variant Code" := LegacyPrice."Variant Code";
        ExistingPrice."Standard Task Code" := LegacyPrice."Standard Task Code";
        ExistingPrice."Starting Date" := LegacyPrice."Start Date";
        ExistingPrice."Unit of Measure Code" := LegacyPrice."Unit of Measure Code";
        ExistingPrice."Minimum Quantity" := LegacyPrice."Minimum Quantity";
        ExistingPrice."Currency Code" := LegacyPrice."Currency Code";
        ExistingPrice."Direct Unit Cost" := 1;
        ExistingPrice."Minimum Amount" := 1;
        ExistingPrice."IT Test Partner Value" := 'ORIGINAL';
        ExistingPrice.Insert(false);
        NativePrice := ExistingPrice;
        NativePrice."Variant Code" := '';
        NativePrice."Direct Unit Cost" := 90;
        NativePrice."IT Test Partner Value" := 'NATIVE';
        NativePrice.Insert(false);
    end;

    local procedure VerifyMappedPrice(LegacyPrice: Record "Subcontractor Prices"; PartnerValue: Text[50])
    var
        Price: Record "Subcontractor Price";
    begin
        Price.Get(LegacyPrice."Vendor No.", LegacyPrice."Item No.", LegacyPrice."Work Center No.",
            LegacyPrice."Variant Code", LegacyPrice."Standard Task Code", LegacyPrice."Start Date",
            LegacyPrice."Unit of Measure Code", LegacyPrice."Minimum Quantity", LegacyPrice."Currency Code");
        Assert.AreEqual(LegacyPrice."End Date", Price."Ending Date", 'Ending date is source-derived.');
        Assert.AreEqual(LegacyPrice."Direct Unit Cost", Price."Direct Unit Cost", 'Cost is source-derived.');
        Assert.AreEqual(LegacyPrice."Minimum Amount", Price."Minimum Amount", 'Minimum amount is source-derived.');
        Assert.AreEqual(PartnerValue, Price."IT Test Partner Value", 'Only partner fields may be customized.');
    end;

    local procedure VerifyPriceUnchanged(Original: Record "Subcontractor Price")
    var
        Current: Record "Subcontractor Price";
    begin
        Current.Get(Original."Vendor No.", Original."Item No.", Original."Work Center No.",
            Original."Variant Code", Original."Standard Task Code", Original."Starting Date",
            Original."Unit of Measure Code", Original."Minimum Quantity", Original."Currency Code");
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Price identity survives.');
        Assert.AreEqual(Original."Ending Date", Current."Ending Date", 'Original ending date survives.');
        Assert.AreEqual(Original."Direct Unit Cost", Current."Direct Unit Cost", 'Original cost survives.');
        Assert.AreEqual(Original."Minimum Amount", Current."Minimum Amount", 'Original minimum amount survives.');
        Assert.AreEqual(Original."IT Test Partner Value", Current."IT Test Partner Value", 'Original partner value survives.');
    end;

    local procedure VerifyPriceCount(ItemNo: Code[20]; ExpectedCount: Integer)
    var
        Price: Record "Subcontractor Price";
    begin
        Price.SetRange("Item No.", ItemNo);
        Assert.RecordCount(Price, ExpectedCount);
    end;

    local procedure CreatePriceRejectionCase(Fault: Integer)
    begin
        CreatePriceFixture(RejectionLegacyPrice, RejectionExistingPrice, RejectionNativePrice);
        PriceFault := Fault;
    end;

    local procedure AssertPriceMappingError(ExpectedError: Text; ExpectedCode: Text)
    var
        Setup: Record "Subc. WIP Provenance Setup";
        OriginalSetup: Record "Subc. WIP Provenance Setup";
        ManufacturingSetup: Record "Manufacturing Setup";
        PriceTests: Codeunit "IT Subc. History Migr. Tests";
        HadSetup: Boolean;
    begin
        HadSetup := OriginalSetup.Get();
        PriceTests.SetPriceFault(RejectionLegacyPrice."Item No.", PriceFault);
        BindSubscription(PriceTests);
        asserterror Migration.RunMigration();
        UnbindSubscription(PriceTests);
        Assert.ExpectedError(ExpectedError);
        Assert.ExpectedErrorCode(ExpectedCode);
        Assert.AreEqual(HadSetup, Setup.Get(), 'Failed conversion cannot leave a new assessment setup.');
        Assert.AreEqual(OriginalSetup.State, Setup.State, 'Assessment completion rolls back.');
        Assert.AreEqual(OriginalSetup."Generation ID", Setup."Generation ID", 'Assessment generation rolls back.');
        ManufacturingSetup.Get();
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Failed conversion must leave legacy enabled.');
    end;

    local procedure VerifyPriceMappingRolledBack()
    var
        CurrentLegacyPrice: Record "Subcontractor Prices";
    begin
        VerifyPriceUnchanged(RejectionExistingPrice);
        VerifyPriceUnchanged(RejectionNativePrice);
        VerifyPriceCount(RejectionLegacyPrice."Item No.", 2);
        CurrentLegacyPrice.Get(RejectionLegacyPrice."Vendor No.", RejectionLegacyPrice."Item No.",
            RejectionLegacyPrice."Standard Task Code", RejectionLegacyPrice."Work Center No.",
            RejectionLegacyPrice."Variant Code", RejectionLegacyPrice."Start Date", RejectionLegacyPrice."Unit of Measure Code",
            RejectionLegacyPrice."Minimum Quantity", RejectionLegacyPrice."Currency Code");
        Assert.AreEqual(RejectionLegacyPrice."End Date", CurrentLegacyPrice."End Date", 'Legacy ending date is unchanged.');
        Assert.AreEqual(RejectionLegacyPrice."Direct Unit Cost", CurrentLegacyPrice."Direct Unit Cost", 'Legacy cost is unchanged.');
        Assert.AreEqual(RejectionLegacyPrice."Minimum Amount", CurrentLegacyPrice."Minimum Amount", 'Legacy minimum amount is unchanged.');
        VerifyPriceVendorRolledBack(RejectionLegacyPrice."Vendor No.");
    end;

    local procedure VerifyPriceVendorRolledBack(VendorNo: Code[20])
    var
        Vendor: Record Vendor;
    begin
        Vendor.Get(VendorNo);
        Assert.AreEqual('', Vendor."Subc. Location Code", 'Earlier vendor mapping rolls back with the price hook.');
    end;

    local procedure SetPurchaseNonWIP(var Source: Record "Purchase Line")
    var
        Routing: Record "Prod. Order Routing Line";
    begin
        Source."WIP Item" := false;
        Source."Pricelist Cost" := 8;
        Source.Modify(false);
        Routing.Get(Routing.Status::Released, Source."Prod. Order No.", Source."Routing Reference No.",
            Source."Routing No.", Source."Operation No.");
        Routing."WIP Item" := false;
        Routing.Modify(false);
    end;

    local procedure VerifyMappedArchive(OriginalHeader: Record "Purchase Header Archive"; OriginalLine: Record "Purchase Line Archive"; ExpectedClassification: Enum "Subc. Purchase Line Type"; ExpectedWIP: Boolean)
    var
        Header: Record "Purchase Header Archive";
        Line: Record "Purchase Line Archive";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Header.Get(OriginalHeader."Document Type", OriginalHeader."No.", OriginalHeader."Doc. No. Occurrence", OriginalHeader."Version No.");
        Line.Get(OriginalLine."Document Type", OriginalLine."Document No.", OriginalLine."Doc. No. Occurrence", OriginalLine."Version No.", OriginalLine."Line No.");
        Header.CalcFields("Subc. Order");
        Assert.IsTrue(Header."Subc. Order", 'This exact version is classified from its own operation.');
        Assert.AreEqual(OriginalHeader."Subcontracting Location Code", Header."Subc. Location Code", 'Deleted or blank historical location is authoritative.');
        Assert.AreEqual(ExpectedClassification, Line."Subc. Purchase Line Type", 'Exact retained operation classification.');
        Assert.AreEqual(ExpectedWIP, Line."Transfer WIP Item", 'Exact original archived WIP.');
        VerifyArchiveStandardSnapshot(OriginalLine, Line);
        Certificate.Get(Database::"Purchase Line Archive", Line.SystemId);
        Assert.AreEqual(Line."Doc. No. Occurrence", Certificate."Doc. No. Occurrence", 'Certificate uses the exact occurrence.');
        Assert.AreEqual(Line."Version No.", Certificate."Version No.", 'Certificate uses the exact version.');
        Assert.AreEqual(Line."Prod. Order No.", Certificate."Prod. Order No.", 'No sibling operation ancestry.');
        Assert.AreEqual(Line."Operation No.", Certificate."Operation No.", 'Original exact operation survives.');
    end;

    local procedure VerifyArchiveStandardSnapshot(Original: Record "Purchase Line Archive"; Current: Record "Purchase Line Archive")
    begin
        Assert.AreEqual(Original.RecordId(), Current.RecordId(), 'Full archive key survives.');
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Archive incarnation survives.');
        Assert.AreEqual(Original."Prod. Order No.", Current."Prod. Order No.", 'Standard production order survives.');
        Assert.AreEqual(Original."Prod. Order Line No.", Current."Prod. Order Line No.", 'Standard production line survives.');
        Assert.AreEqual(Original."Routing No.", Current."Routing No.", 'Standard routing survives.');
        Assert.AreEqual(Original."Routing Reference No.", Current."Routing Reference No.", 'Standard routing reference survives.');
        Assert.AreEqual(Original."Operation No.", Current."Operation No.", 'Standard operation survives.');
        Assert.AreEqual(Original."Work Center No.", Current."Work Center No.", 'Standard work center survives.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Archived quantity survives.');
        Assert.AreEqual(Original."Direct Unit Cost", Current."Direct Unit Cost", 'Archived standard cost survives.');
        Assert.AreEqual(Original."Line Amount", Current."Line Amount", 'Archived commercial amount survives.');
        Assert.AreEqual(Original."Line Discount %", Current."Line Discount %", 'Archived commercial discount survives.');
        Assert.AreEqual(Original."Expected Receipt Date", Current."Expected Receipt Date", 'Archived receipt date survives.');
        Assert.AreEqual(Original."Pricelist Cost", Current."Pricelist Cost", 'Archived old price survives.');
        Assert.AreEqual(Original."Subc. Prod. Comp. Line No.", Current."Subc. Prod. Comp. Line No.", '20551 is preserved.');
        Assert.AreEqual(Original."Subc. Last Comp. Due Date", Current."Subc. Last Comp. Due Date", '20552 is preserved.');
        Assert.AreEqual(Original."Subc. Comp. Date Initialized", Current."Subc. Comp. Date Initialized", '20553 is preserved.');
    end;

    local procedure SetArchivedCommercialSnapshot(var Archive: Record "Purchase Line Archive")
    begin
        Archive."Direct Unit Cost" := 150;
        Archive."Line Amount" := 450;
        Archive."Line Discount %" := 10;
        Archive."Expected Receipt Date" := 20261115D;
        Archive.Modify(false);
    end;

    local procedure VerifyArchiveDescendant(Source: Record "Subc. WIP Record Provenance"; Target: Record "Subc. WIP Record Provenance"; SourceTableID: Integer; SourceSystemId: Guid)
    begin
        Assert.AreEqual("Subc. WIP Evidence State"::LegacyNonWIP, Source."Evidence State", 'Original positive old proof is non-WIP.');
        Assert.AreEqual(Source."Evidence State", Target."Evidence State", 'Copy cannot promote old proof to native.');
        Assert.AreEqual(Source."Root ID", Target."Root ID", 'Operation root survives.');
        Assert.AreEqual(Source."Generation ID", Target."Generation ID", 'Original assessment survives.');
        Assert.AreEqual(SourceTableID, Target."Parent Table ID", 'Parent table is source-aware.');
        Assert.AreEqual(SourceSystemId, Target."Parent SystemId", 'Parent is the actual source incarnation.');
        Assert.AreEqual(Source."Operation No.", Target."Operation No.", 'Exact operation survives.');
    end;

    local procedure VerifyRestoredOperation(Source: Record "Purchase Line"; Archive: Record "Purchase Line Archive"; Target: Record "Purchase Line")
    begin
        Assert.AreEqual(Source."Subc. Purchase Line Type", Archive."Subc. Purchase Line Type", 'Real archive stores classification.');
        Assert.AreEqual(Source."Transfer WIP Item", Archive."Transfer WIP Item", 'Real archive stores WIP metadata.');
        Assert.AreEqual(Archive."Subc. Purchase Line Type", Target."Subc. Purchase Line Type", 'Restore retains classification.');
        Assert.AreEqual(Archive."Transfer WIP Item", Target."Transfer WIP Item", 'Restore retains non-WIP state.');
        Assert.AreEqual(Source."Prod. Order No.", Target."Prod. Order No.", 'Standard production order survives restore.');
        Assert.AreEqual(Source."Prod. Order Line No.", Target."Prod. Order Line No.", 'Standard production line survives restore.');
        Assert.AreEqual(Source."Routing No.", Target."Routing No.", 'Standard routing survives restore.');
        Assert.AreEqual(Source."Routing Reference No.", Target."Routing Reference No.", 'Standard routing reference survives restore.');
        Assert.AreEqual(Source."Operation No.", Target."Operation No.", 'Standard operation survives restore.');
        Assert.AreEqual(Source."Work Center No.", Target."Work Center No.", 'Standard work center survives restore.');
    end;

    procedure SetPriceFault(ItemNo: Code[20]; Fault: Integer)
    begin
        PriceFaultItemNo := ItemNo;
        PriceFault := Fault;
    end;

    local procedure CreateNativeOnlyPurchase(var Source: Record "Purchase Line")
    var
        Header: Record "Purchase Header";
        Location: Record Location;
        Routing: Record "Prod. Order Routing Line";
    begin
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Released, '');
        Source."WIP Item" := false;
        Source."Pricelist Cost" := 0;
        Source."UoM for Pricelist" := '';
        Source."Base UM Qty/Pricelist UM Qty" := 1;
        Source."Pricelist UM Qty/Base UM Qty" := 1;
        Source."Transfer WIP Item" := true;
        Source."Subc. Purchase Line Type" := "Subc. Purchase Line Type"::NotLastOperation;
        Source.Modify(false);
        Routing.Get("Production Order Status"::Released, Source."Prod. Order No.", Source."Routing Reference No.",
            Source."Routing No.", Source."Operation No.");
        Routing."WIP Item" := false;
        Routing."Transfer WIP Item" := true;
        Routing.Modify(false);
        LibraryWarehouse.CreateLocation(Location);
        Header.Get(Source."Document Type", Source."Document No.");
        Header."Subc. Location Code" := Location.Code;
        Header.Modify(false);
    end;

    local procedure CreateLegacyPurchaseTransferWitness(Source: Record "Purchase Line")
    var
        Header: Record "Transfer Header";
        Transfer: Record "Transfer Line";
    begin
        Header."No." := LibraryUtility.GenerateGUID();
        Header.Insert(false);
        Transfer."Document No." := Header."No.";
        Transfer."Line No." := 10000;
        Transfer."Item No." := Source."No.";
        Transfer."Variant Code" := Source."Variant Code";
        Transfer."Subcontr. Purch. Order No." := Source."Document No.";
        Transfer."Subcontr. Purch. Order Line" := Source."Line No.";
        Transfer."Prod. Order No." := Source."Prod. Order No.";
        Transfer."Prod. Order Line No." := Source."Prod. Order Line No.";
        Transfer."Routing No." := Source."Routing No.";
        Transfer."Routing Reference No." := Source."Routing Reference No.";
        Transfer."Operation No." := Source."Operation No.";
        Transfer."Work Center No." := Source."Work Center No.";
        Transfer.Insert(false);
    end;

    local procedure SetArchiveProtectedSnapshot(var Archive: Record "Purchase Line Archive")
    begin
        Archive."Subc. Prod. Comp. Line No." := 70000;
        Archive."Subc. Last Comp. Due Date" := 20261101D;
        Archive."Subc. Comp. Date Initialized" := true;
        Archive.Modify(false);
    end;

    local procedure VerifyPreservedNativePurchase(Original: Record "Purchase Line")
    var
        Current: Record "Purchase Line";
        Header: Record "Purchase Header";
    begin
        Current.GetBySystemId(Original.SystemId);
        Header.Get(Current."Document Type", Current."Document No.");
        Assert.IsTrue(Current."Transfer WIP Item", 'Old false is not ownership evidence.');
        Assert.AreEqual(Original."Subc. Purchase Line Type", Current."Subc. Purchase Line Type", 'Native classification is not reconstructed.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Native quantity remains unchanged.');
        Assert.AreEqual(Original."Quantity Received", Current."Quantity Received", 'Native received quantity remains unchanged.');
        Assert.AreEqual(Original."Direct Unit Cost", Current."Direct Unit Cost", 'Native pricing is protected.');
        Assert.AreNotEqual('', Header."Subc. Location Code", 'A native child cannot clear native header location.');
    end;

    local procedure VerifyPreservedNativeArchive(Original: Record "Purchase Line Archive")
    var
        Current: Record "Purchase Line Archive";
        Header: Record "Purchase Header Archive";
    begin
        Current.Get(Original."Document Type", Original."Document No.", Original."Doc. No. Occurrence", Original."Version No.", Original."Line No.");
        Header.Get(Current."Document Type", Current."Document No.", Current."Doc. No. Occurrence", Current."Version No.");
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Exact archive identity is protected.');
        Assert.IsTrue(Current."Transfer WIP Item", 'Native archive WIP cannot be cleared from old defaults.');
        Assert.AreEqual(Original."Subc. Purchase Line Type", Current."Subc. Purchase Line Type", 'Native archive classification survives.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Archived quantity is protected.');
        Assert.AreEqual(Original."Direct Unit Cost", Current."Direct Unit Cost", 'Archived pricing is protected.');
        Assert.AreEqual(Original."Subc. Prod. Comp. Line No.", Current."Subc. Prod. Comp. Line No.", 'Destination-only component survives.');
        Assert.AreEqual(Original."Subc. Last Comp. Due Date", Current."Subc. Last Comp. Due Date", 'Destination-only date survives.');
        Assert.AreEqual(Original."Subc. Comp. Date Initialized", Current."Subc. Comp. Date Initialized", 'Destination-only initialization survives.');
        Assert.AreNotEqual('', Header."Subc. Location Code", 'Another version cannot clear this native header snapshot.');
    end;

    local procedure VerifyLegacyNonWIPPurchase(Original: Record "Purchase Line")
    var
        Current: Record "Purchase Line";
    begin
        Current.GetBySystemId(Original.SystemId);
        Assert.IsFalse(Current."Transfer WIP Item", 'Positive old ownership authorizes authoritative false.');
        Assert.AreEqual("Subc. Purchase Line Type"::LastOperation, Current."Subc. Purchase Line Type", 'Owned legacy classification maps from exact retained routing.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Metadata migration never creates execution.');
    end;

    local procedure VerifyLegacyNonWIPArchive(Original: Record "Purchase Line Archive")
    var
        Current: Record "Purchase Line Archive";
    begin
        Current.GetBySystemId(Original.SystemId);
        Assert.IsFalse(Current."Transfer WIP Item", 'Exact positive old ownership authorizes archived false.');
        Assert.AreEqual("Subc. Purchase Line Type"::LastOperation, Current."Subc. Purchase Line Type", 'Owned exact archive classification maps.');
        Assert.AreEqual(Original."Subc. Prod. Comp. Line No.", Current."Subc. Prod. Comp. Line No.", 'Destination-only component remains protected.');
        Assert.AreEqual(Original."Subc. Last Comp. Due Date", Current."Subc. Last Comp. Due Date", 'Destination-only date remains protected.');
        Assert.AreEqual(Original."Subc. Comp. Date Initialized", Current."Subc. Comp. Date Initialized", 'Destination-only initialization remains protected.');
    end;

    local procedure VerifyLegacyPurchaseCertificates(Source: Record "Purchase Line"; Archive: Record "Purchase Line Archive")
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Certificate.Get(Database::"Purchase Line", Source.SystemId);
        Assert.AreEqual(Certificate."Evidence State"::LegacyNonWIP, Certificate."Evidence State", 'Witness-owned live flags agree with provenance.');
        Certificate.Get(Database::"Purchase Line Archive", Archive.SystemId);
        Assert.AreEqual(Certificate."Evidence State"::LegacyNonWIP, Certificate."Evidence State", 'Witness-owned archive flags agree with provenance.');
    end;

    local procedure VerifyPreservedNativeCertificate(Original: Record "Subc. WIP Record Provenance")
    var
        Current: Record "Subc. WIP Record Provenance";
    begin
        VerifyRetriedCertificate(Original);
        Current.Get(Original."Table ID", Original."Record SystemId");
        Assert.AreEqual(Current."Evidence State"::Native, Current."Evidence State", 'Native certificates cannot be relabeled legacy.');
        Assert.AreEqual(Original."Evidence Code", Current."Evidence Code", 'Original trusted producer remains authoritative.');
        Assert.AreEqual(Original."Parent Table ID", Current."Parent Table ID", 'Ancestry table remains unchanged.');
        Assert.AreEqual(Original."Parent SystemId", Current."Parent SystemId", 'Ancestry identity remains unchanged.');
        Assert.AreEqual(Original."Witness Table ID", Current."Witness Table ID", 'Witness table remains unchanged.');
        Assert.AreEqual(Original."Witness SystemId", Current."Witness SystemId", 'Witness identity remains unchanged.');
        Assert.AreEqual(Original."Source Used by Native WIP", Current."Source Used by Native WIP", 'Native source restrictions remain unchanged.');
    end;

    local procedure VerifyPlannedTransferSourceSelection(Transfer: Record "Transfer Line")
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Certificate.Get(Database::"Transfer Line", Transfer.SystemId);
        Assert.IsFalse(Transfer."Transfer WIP Item", 'False old WIP overwrites a conflicting true.');
        Assert.AreEqual(Transfer."Prev. Operation No.", Certificate."Source Operation No.", 'Non-WIP source selection is frozen from original previous operation.');
        Assert.AreEqual('', Certificate."Operation No.", 'Mapped original blank operation is authoritative.');
    end;

    local procedure VerifyTransferCertificate(TableID: Integer; RecordSystemId: Guid; ProductionNo: Code[20]; LineNo: Integer; OperationNo: Code[10])
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Certificate.Get(TableID, RecordSystemId);
        Assert.AreEqual(ProductionNo, Certificate."Prod. Order No.", 'Certificate uses frozen mapped identity.');
        Assert.AreEqual(LineNo, Certificate."Prod. Order Line No.", 'Certificate line identity maps.');
        Assert.AreEqual(OperationNo, Certificate."Operation No.", 'Certificate operation identity maps.');
    end;

    local procedure SetOutstandingWIP(var Source: Record "Purchase Line"; ReceivedQuantity: Decimal)
    begin
        Source."Quantity Received" := ReceivedQuantity;
        Source."Qty. Received (Base)" := ReceivedQuantity;
        Source."Outstanding Quantity" := Source.Quantity - ReceivedQuantity;
        Source."Outstanding Qty. (Base)" := Source."Quantity (Base)" - ReceivedQuantity;
        Source.Modify(false);
    end;

    local procedure CreateEquivalentReturnComponents(var Migrated: Record "Prod. Order Component"; var Native: Record "Prod. Order Component")
    var
        Item: Record Item;
        Production: Record "Production Order";
        Line: Record "Prod. Order Line";
        Header: Record "Transfer Header";
        Transfer: Record "Transfer Line";
        NativeHeader: Record "Transfer Header";
        NativeTransfer: Record "Transfer Line";
    begin
        LibraryInventory.CreateItem(Item);
        Production.Status := Production.Status::Released;
        Production."No." := LibraryUtility.GenerateGUID();
        Production.Insert(false);
        Line.Status := Production.Status;
        Line."Prod. Order No." := Production."No.";
        Line."Line No." := 10000;
        Line."Item No." := Item."No.";
        Line.Insert(false);
        Migrated.Status := Line.Status;
        Migrated."Prod. Order No." := Line."Prod. Order No.";
        Migrated."Prod. Order Line No." := Line."Line No.";
        Migrated."Line No." := 10000;
        Migrated."Item No." := Item."No.";
        Migrated.Insert(false);
        Native := Migrated;
        Native."Line No." := 20000;
        Native.Insert(false);
        Header."No." := LibraryUtility.GenerateGUID();
        Header."Return Order" := true;
        Header.Insert(false);
        Transfer."Document No." := Header."No.";
        Transfer."Line No." := 10000;
        Transfer."Item No." := Item."No.";
        Transfer."Prod. Order No." := Migrated."Prod. Order No.";
        Transfer."Prod. Order Line No." := Migrated."Prod. Order Line No.";
        Transfer."Prod. Order Comp. Line No." := Migrated."Line No.";
        Transfer."Return Order" := true;
        Transfer."Qty. in Transit (Base)" := 2;
        Transfer."Outstanding Qty. (Base)" := 4;
        Transfer.Insert(false);
        NativeHeader."No." := LibraryUtility.GenerateGUID();
        NativeHeader."Subc. Return Order" := true;
        NativeHeader.Insert(false);
        NativeTransfer."Document No." := NativeHeader."No.";
        NativeTransfer."Line No." := 10000;
        NativeTransfer."Item No." := Item."No.";
        NativeTransfer."Subc. Prod. Order No." := Native."Prod. Order No.";
        NativeTransfer."Subc. Prod. Order Line No." := Native."Prod. Order Line No.";
        NativeTransfer."Subc. Prod. Ord. Comp Line No." := Native."Line No.";
        NativeTransfer."Subc. Return Order" := true;
        NativeTransfer."Qty. in Transit (Base)" := 2;
        NativeTransfer."Outstanding Qty. (Base)" := 4;
        NativeTransfer.Insert(false);
    end;

    local procedure VerifyEquivalentReturnFlowFields(Migrated: Record "Prod. Order Component"; Native: Record "Prod. Order Component")
    begin
        Assert.AreEqual(2, Migrated."RetQtyInTransit (Base)", 'Migrated return has its original transit quantity.');
        Assert.AreEqual(4, Migrated."RetQtyOnTransOrder (Base)", 'Migrated return has its original outstanding quantity.');
        Assert.AreEqual(Native."RetQtyInTransit (Base)", Migrated."RetQtyInTransit (Base)", 'Native-equivalent return transit.');
        Assert.AreEqual(Native."RetQtyOnTransOrder (Base)", Migrated."RetQtyOnTransOrder (Base)", 'Native-equivalent return work.');
        Assert.AreEqual(Native."Subc. Qty. in Transit (Base)", Migrated."Subc. Qty. in Transit (Base)", 'Return is not outbound.');
        Assert.AreEqual(0, Migrated."Subc. Qty. in Transit (Base)", 'No invented outbound quantity.');
    end;

    internal procedure SetShipmentCorruption(ShipmentSystemId: Guid; ProtectedField: Boolean)
    begin
        GuardedShipmentSystemId := ShipmentSystemId;
        CorruptProtectedField := ProtectedField;
    end;

    local procedure VerifyShipmentHeader(Header: Record "Transfer Shipment Header"; VendorNo: Code[20]; PurchaseNo: Code[20]; PurchaseLineNo: Integer; ReturnOrder: Boolean)
    begin
        Assert.AreEqual("Transfer Source Type"::Subcontracting, Header."Subc. Source Type", 'Original children justify source type.');
        Assert.AreEqual(VendorNo, Header."Source ID", 'Only original vendor is a source ID.');
        Assert.AreEqual(PurchaseNo, Header."Subcontr. Purch. Order No.", 'Unanimous original child PO.');
        Assert.AreEqual(PurchaseLineNo, Header."Subcontr. PO Line No.", 'Unanimous original child PO line.');
        Assert.AreEqual(ReturnOrder, Header."Subc. Return Order", 'Unanimous original child direction.');
    end;

    local procedure VerifyShipmentReport(Header: Record "Transfer Shipment Header"; VendorNo: Code[20]; PurchaseNo: Code[20]; ExpectedAddress: Text[100])
    var
        ShipmentData: Codeunit "Subc. Transfer Shipment Data";
        SubcontractorNo: Code[20];
        SubcontractorName: Text[100];
        AddressValue: Text[100];
        AddressLines: array[8] of Text[100];
        ActualPurchaseNo: Code[20];
    begin
        ShipmentData.GetHeaderData(Header, SubcontractorNo, SubcontractorName, AddressValue, AddressLines, ActualPurchaseNo);
        Assert.AreEqual(VendorNo, SubcontractorNo, 'Report uses original vendor identity.');
        Assert.AreEqual(PurchaseNo, ActualPurchaseNo, 'Report cannot invent a mixed-child PO.');
        Assert.AreEqual(ExpectedAddress, AddressValue, 'Report selects the correct original directional address.');
        Assert.AreEqual(ExpectedAddress, AddressLines[1], 'Report address lines use the same snapshot.');
    end;

    local procedure VerifyUndoReceiptUnchanged(Original: Record "Purch. Rcpt. Line"; OriginalOutput: Record "Capacity Ledger Entry")
    var
        Current: Record "Purch. Rcpt. Line";
        CurrentOutput: Record "Capacity Ledger Entry";
    begin
        Current.GetBySystemId(Original.SystemId);
        CurrentOutput.GetBySystemId(OriginalOutput.SystemId);
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'No receipt quantity may change.');
        Assert.AreEqual(Original."Quantity (Base)", Current."Quantity (Base)", 'No base quantity may change.');
        Assert.AreEqual(Original.Correction, Current.Correction, 'No correction may be posted.');
        Assert.AreEqual(OriginalOutput."Output Quantity", CurrentOutput."Output Quantity", 'No capacity output may reverse.');
        Assert.AreEqual(CapacityCount, CapacityLedgerEntry.Count(), 'No capacity entry may be created.');
        Assert.AreEqual(WIPCount, SubcontractorWIPLedgerEntry.Count(), 'No native WIP may be synthesized.');
    end;

    local procedure ClearReceiptManufacturingIdentity(var Receipt: Record "Purch. Rcpt. Line")
    begin
        Receipt."Prod. Order No." := '';
        Receipt."Prod. Order Line No." := 0;
        Receipt."Routing Reference No." := 0;
        Receipt."Routing No." := '';
        Receipt."Operation No." := '';
        Receipt."Work Center No." := '';
    end;

    local procedure CreateCapturedNonWIPReceipt(var Receipt: Record "Purch. Rcpt. Line"; var Source: Record "Purchase Line"; var Output: Record "Capacity Ledger Entry"; var ParentCertificate: Record "Subc. WIP Record Provenance")
    begin
        CreateOriginalReceipt(false, Receipt, Source, Output);
        Migration.RunMigration();
        ParentCertificate.Get(Database::"Purchase Line", Source.SystemId);
    end;

    local procedure CreateCapturedTwoOutputReceipt(var Receipt: Record "Purch. Rcpt. Line"; var Source: Record "Purchase Line"; var FirstOutput: Record "Capacity Ledger Entry"; var SecondOutput: Record "Capacity Ledger Entry")
    begin
        CreateOriginalReceipt(false, Receipt, Source, FirstOutput);
        FirstOutput."Output Quantity" := 1;
        FirstOutput.Modify(false);
        SecondOutput := FirstOutput;
        SecondOutput."Entry No." := SecondOutput.GetLastEntryNo() + 1;
        SecondOutput."Output Quantity" := 2;
        SecondOutput.Insert(false);
        CapacityCount += 1;
        Migration.RunMigration();
        VerifyCompatibleTwoOutputReceipt(Receipt, FirstOutput, SecondOutput);
        SecondOutput.Get(SecondOutput."Entry No.");
    end;

    local procedure CreateOriginalReceipt(WIP: Boolean; var Receipt: Record "Purch. Rcpt. Line"; var Source: Record "Purchase Line"; var Output: Record "Capacity Ledger Entry")
    var
        ReceiptHeader: Record "Purch. Rcpt. Header";
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        RoutingHeader: Record "Routing Header";
        ItemRegister: Record "Item Register";
        InventoryOutput: Record "Item Ledger Entry";
    begin
        CreateCompletedWIPPurchase(Source, "Production Order Status"::Finished, '');
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        ProductionLine.Get("Production Order Status"::Finished, Source."Prod. Order No.", Source."Prod. Order Line No.");
        ProductionLine."Routing Reference No." := 0;
        ProductionLine."Routing No." := RoutingHeader."No.";
        ProductionLine.Modify(false);
        Routing.Get("Production Order Status"::Finished, Source."Prod. Order No.", Source."Routing Reference No.", '', Source."Operation No.");
        Routing.Delete(false);
        Routing."Routing Reference No." := 0;
        Routing."Routing No." := RoutingHeader."No.";
        Routing.Insert(false);
        Routing."WIP Item" := WIP;
        Routing.Modify(false);
        Source."Routing Reference No." := 0;
        Source."Routing No." := RoutingHeader."No.";
        Source."WIP Item" := WIP;
        Source."Pricelist Cost" := 8;
        Source.Modify(false);
        ReceiptHeader."No." := LibraryUtility.GenerateGUID();
        ReceiptHeader."Buy-from Vendor No." := Source."Buy-from Vendor No.";
        ReceiptHeader."Posting Date" := WorkDate();
        ReceiptHeader.Insert(false);
        Receipt."Document No." := ReceiptHeader."No.";
        Receipt."Line No." := 10000;
        Receipt.Type := Receipt.Type::Item;
        Receipt."No." := Source."No.";
        Receipt."Buy-from Vendor No." := Source."Buy-from Vendor No.";
        Receipt."Order No." := Source."Document No.";
        Receipt."Order Line No." := Source."Line No.";
        Receipt."Prod. Order No." := Source."Prod. Order No.";
        Receipt."Prod. Order Line No." := Source."Prod. Order Line No.";
        Receipt."Routing Reference No." := 0;
        Receipt."Routing No." := Source."Routing No.";
        Receipt."Operation No." := Source."Operation No.";
        Receipt."Work Center No." := Source."Work Center No.";
        Receipt."Posting Date" := ReceiptHeader."Posting Date";
        Receipt.Quantity := 3;
        Receipt."Quantity (Base)" := 3;
        Receipt.Insert(false);
        ItemRegister."No." := ItemRegister.GetLastEntryNo() + 2147483647;
        ItemRegister."No." += 1;
        ItemRegister.Insert(false);
        Output."Entry No." := Output.GetLastEntryNo() + 2147483647;
        Output."Entry No." += 1;
        Output."Order Type" := Output."Order Type"::Production;
        Output."Order No." := Receipt."Prod. Order No.";
        Output."Order Line No." := Receipt."Prod. Order Line No.";
        Output."Routing Reference No." := 0;
        Output."Routing No." := Receipt."Routing No.";
        Output."Operation No." := Receipt."Operation No.";
        Output."Work Center No." := Receipt."Work Center No.";
        Output."Item No." := Receipt."No.";
        Output."Document No." := Receipt."Document No.";
        Output."Posting Date" := Receipt."Posting Date";
        Output.Subcontracting := true;
        Output."Output Quantity" := 3;
        Output."Last Output Line" := true;
        Output."Item Register No." := ItemRegister."No.";
        Output.Insert(false);
        CapacityCount += 1;
        InventoryOutput."Entry No." := InventoryOutput.GetLastEntryNo() + 2147483647;
        InventoryOutput."Entry No." += 1;
        InventoryOutput."Entry Type" := InventoryOutput."Entry Type"::Output;
        InventoryOutput."Order Type" := InventoryOutput."Order Type"::Production;
        InventoryOutput."Order No." := Receipt."Prod. Order No.";
        InventoryOutput."Order Line No." := Receipt."Prod. Order Line No.";
        InventoryOutput."Item Register No." := Output."Item Register No.";
        InventoryOutput."Document No." := Receipt."Document No.";
        InventoryOutput."Posting Date" := Receipt."Posting Date";
        InventoryOutput."Item No." := Receipt."No.";
        InventoryOutput."Source Type" := InventoryOutput."Source Type"::Vendor;
        InventoryOutput."Source No." := Receipt."Buy-from Vendor No.";
        InventoryOutput.Quantity := 3;
        InventoryOutput.Insert(false);
        ItemCount += 1;
        Receipt."Item Rcpt. Entry No." := InventoryOutput."Entry No.";
        Receipt.Modify(false);
    end;

    local procedure CreateOriginalArchive(Source: Record "Purchase Line")
    var
        SourceHeader: Record "Purchase Header";
        Header: Record "Purchase Header Archive";
        Line: Record "Purchase Line Archive";
    begin
        SourceHeader.Get(Source."Document Type", Source."Document No.");
        Header.TransferFields(SourceHeader);
        Header."Doc. No. Occurrence" := 1;
        Header."Version No." := 1;
        Header.Insert(false);
        Line.TransferFields(Source);
        Line."Doc. No. Occurrence" := Header."Doc. No. Occurrence";
        Line."Version No." := Header."Version No.";
        Line.Insert(false);
    end;

    local procedure SetReceiptAlternateUOM(var Receipt: Record "Purch. Rcpt. Line"; var Source: Record "Purchase Line"; var Output: Record "Capacity Ledger Entry")
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        Line: Record "Prod. Order Line";
        InventoryOutput: Record "Item Ledger Entry";
    begin
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Source."No.", 10);
        Source."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        Source."Qty. per Unit of Measure" := ItemUnitOfMeasure."Qty. per Unit of Measure";
        Source."Quantity (Base)" := 30;
        Source."Qty. Received (Base)" := 30;
        Source."Qty. to Invoice (Base)" := 30;
        Source.Modify(false);
        Line.Get("Production Order Status"::Finished, Source."Prod. Order No.", Source."Prod. Order Line No.");
        Line."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        Line."Qty. per Unit of Measure" := ItemUnitOfMeasure."Qty. per Unit of Measure";
        Line."Qty. Rounding Precision (Base)" := 0.00001;
        Line.Quantity := 3;
        Line."Quantity (Base)" := 30;
        Line."Finished Quantity" := 3;
        Line."Finished Qty. (Base)" := 30;
        Line.Modify(false);
        Receipt."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        Receipt."Qty. per Unit of Measure" := ItemUnitOfMeasure."Qty. per Unit of Measure";
        Receipt."Quantity (Base)" := 30;
        Receipt.Modify(false);
        Output."Output Quantity" := 30;
        Output.Modify(false);
        InventoryOutput.Get(Receipt."Item Rcpt. Entry No.");
        InventoryOutput.Quantity := 30;
        InventoryOutput."Unit of Measure Code" := ItemUnitOfMeasure.Code;
        InventoryOutput."Qty. per Unit of Measure" := ItemUnitOfMeasure."Qty. per Unit of Measure";
        InventoryOutput.Modify(false);
    end;

    local procedure VerifyCompatibleTwoOutputReceipt(Receipt: Record "Purch. Rcpt. Line"; FirstOutput: Record "Capacity Ledger Entry"; SecondOutput: Record "Capacity Ledger Entry")
    begin
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::LegacyNonWIP, 'RCPT-LIVE-NONWIP', FirstOutput.SystemId);
        Assert.AreNotEqual(FirstOutput.SystemId, SecondOutput.SystemId, 'Both matching output entries must actually exist.');
        Assert.AreEqual(FirstOutput."Item Register No.", SecondOutput."Item Register No.", 'Both matching outputs must share the receipt register.');
        Assert.AreEqual('', SecondOutput."Subcontractor No.", 'Missing optional old vendor is not contradictory ownership.');
        Assert.AreEqual('', SecondOutput."Subcontr. Purch. Order No.", 'Missing optional old purchase number is not contradictory ownership.');
        Assert.AreEqual(0, SecondOutput."Subcontr. Purch. Order Line", 'Missing optional old purchase line is not contradictory ownership.');
    end;

    local procedure VerifyNoCapturedLineUncertainty(Source: Record "Purchase Line")
    var
        Header: Record "Production Order";
        State: Record "Subc. WIP Operation State";
    begin
        Header.Get("Production Order Status"::Finished, Source."Prod. Order No.");
        Assert.IsFalse(State.Get(Header."Subc. WIP Provenance Root", State.Scope::Line, Source."Prod. Order Line No.", 0, '', ''),
            'Classified base output must reconcile with finished base quantity.');
        State.Get(Header."Subc. WIP Provenance Root", State.Scope::Exact, Source."Prod. Order Line No.",
            Source."Routing Reference No.", Source."Routing No.", Source."Operation No.");
        Assert.IsTrue(State."Has Legacy Non-WIP", 'The actual output must retain compatible non-WIP proof.');
        Assert.IsFalse(State."Has Unproven History", 'Alternate UOM does not imply uncertain history.');
    end;

    local procedure VerifyInternalError(ExpectedProcedure: Text)
    begin
        Assert.IsTrue(StrPos(GetLastErrorCallStack(), ExpectedProcedure) > 0, 'Unexpected source of the internal migration error.');
        Assert.ExpectedError('An error has occurred');
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyRejectedInvariant()
    begin
        VerifyInternalError('RaiseInvariantError');
        VerifyLegacyEnabled();
    end;

    local procedure VerifyRejectedCapture(Diagnostic: Text)
    begin
        Assert.ExpectedError(Diagnostic);
        Assert.ExpectedErrorCode('Dialog');
        VerifyLegacyEnabled();
    end;

    local procedure VerifyRetainedReceiptConflict()
    begin
        VerifyRejectedCapture('Retained WIP certificate conflicts with original evidence');
    end;

    local procedure VerifyRetainedParentTombstone(Receipt: Record "Purch. Rcpt. Line"; Original: Record "Subc. WIP Record Provenance")
    var
        Current: Record "Subc. WIP Record Provenance";
        ReceiptCertificate: Record "Subc. WIP Record Provenance";
        Source: Record "Purchase Line";
    begin
        Current.Get(Original."Table ID", Original."Record SystemId");
        ReceiptCertificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Absent source certificate identity must survive.');
        Assert.AreEqual(Original."Generation ID", Current."Generation ID", 'Tombstone generation must survive.');
        Assert.AreEqual(Original."Root ID", Current."Root ID", 'Tombstone root must survive.');
        Assert.AreEqual(Original."Evidence State", Current."Evidence State", 'Retained restrictions must survive.');
        Assert.AreEqual(Original."Evidence Code", Current."Evidence Code", 'Immutable evidence must survive.');
        Assert.AreEqual(Original."Record SystemId", ReceiptCertificate."Parent SystemId", 'Receipt ancestry must retain the original parent.');
        Assert.IsFalse(Source.GetBySystemId(Original."Record SystemId"), 'The original physical source must actually be missing.');
    end;

    local procedure VerifyReplacementIsNotParent(Source: Record "Purchase Line"; Original: Record "Subc. WIP Record Provenance")
    var
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Assert.AreNotEqual(Original."Record SystemId", Source.SystemId, 'Replacement must have a different physical identity.');
        Certificate.Get(Database::"Purchase Line", Source.SystemId);
        Assert.AreEqual(Certificate."Evidence State"::Unproven, Certificate."Evidence State", 'The replacement cannot inherit the original evidence.');
        Assert.AreEqual('FRESH-DRAFT', Certificate."Evidence Code", 'The replacement must retain its own insertion marker.');
        Assert.IsTrue(IsNullGuid(Certificate."Root ID"), 'The replacement cannot inherit the original production root.');
    end;

    local procedure VerifyReceiptAssessment(Receipt: Record "Purch. Rcpt. Line"; State: Enum "Subc. WIP Evidence State"; Reason: Code[30]; WitnessSystemId: Guid)
    var
        Certificate: Record "Subc. WIP Record Provenance";
        Setup: Record "Subc. WIP Provenance Setup";
    begin
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Assert.AreEqual(State, Certificate."Evidence State", 'Original receipt state.');
        Assert.AreEqual(Reason, Certificate."Evidence Code", 'Deterministic original evidence reason.');
        Assert.AreEqual(WitnessSystemId, Certificate."Witness SystemId", 'Actual original output witness.');
        Setup.Get('');
        Assert.AreEqual(Setup.State::Complete, Setup.State, 'Complete follows original value verification.');
        VerifyLedgerCounts();
    end;

    local procedure VerifyUnprovenReceipt(Receipt: Record "Purch. Rcpt. Line"; Reason: Code[30])
    var
        EmptyWitness: Guid;
    begin
        VerifyReceiptAssessment(Receipt, "Subc. WIP Evidence State"::Unproven, Reason, EmptyWitness);
    end;

    local procedure VerifyRetriedCertificate(Original: Record "Subc. WIP Record Provenance")
    var
        Current: Record "Subc. WIP Record Provenance";
    begin
        Current.Get(Original."Table ID", Original."Record SystemId");
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Retry cannot replace a durable certificate.');
        Assert.AreEqual(Original."Generation ID", Current."Generation ID", 'Retry cannot reopen a different generation.');
        Assert.AreEqual(Original."Root ID", Current."Root ID", 'Retry cannot allocate a replacement provenance root.');
    end;

    local procedure VerifyCapturedExactOperation(Receipt: Record "Purch. Rcpt. Line"; LegacyWIP: Boolean; Unproven: Boolean)
    var
        Certificate: Record "Subc. WIP Record Provenance";
        State: Record "Subc. WIP Operation State";
    begin
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        State.Get(Certificate."Root ID", State.Scope::Exact, Receipt."Prod. Order Line No.", 0,
            Receipt."Routing No.", Receipt."Operation No.");
        Assert.IsTrue(State."Has Execution", 'Actual signed execution must survive.');
        Assert.AreEqual(LegacyWIP, State."Has Legacy WIP", 'Exact legacy WIP fact.');
        Assert.AreEqual(Unproven, State."Has Unproven History", 'Exact uncertainty fact.');
    end;

    local procedure VerifyCaptureFailure(ExpectedProcedure: Text)
    var
        Setup: Record "Subc. WIP Provenance Setup";
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        VerifyInternalError(ExpectedProcedure);
        ManufacturingSetup.Get();
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Failed verification cannot disable legacy.');
        Assert.IsFalse(Setup.Get(''), 'An error must roll back even the Capturing boundary.');
    end;

    local procedure VerifyUnusedCapturedLine(Line: Record "Prod. Order Line")
    var
        Header: Record "Production Order";
        State: Record "Subc. WIP Operation State";
    begin
        Header.Get(Line.Status, Line."Prod. Order No.");
        State.Get(Header."Subc. WIP Provenance Root", State.Scope::Exact, Line."Line No.", 0, Line."Routing No.", '10');
        Assert.IsTrue(State."Unused Capability at Capture", 'Complete original inventory proves untouched capability.');
        Assert.IsFalse(State."Has Execution", 'Capability alone does not assert execution.');
        Assert.IsFalse(State."Has Legacy WIP", 'Another incarnation or family cannot poison this operation.');
        Assert.IsFalse(State."Has Unproven History", 'No unresolved witness belongs to this family.');
    end;

    local procedure VerifyCapturedUncertainty(ProductionNo: Code[20]; LineNo: Integer; Scope: Enum "Subc. WIP Operation Scope")
    var
        Header: Record "Production Order";
        State: Record "Subc. WIP Operation State";
    begin
        Header.Get("Production Order Status"::Finished, ProductionNo);
        State.Get(Header."Subc. WIP Provenance Root", Scope, LineNo, 0, '', '');
        Assert.IsTrue(State."Has Unproven History", 'The explicitly proven scope must remain uncertain.');
        Assert.IsFalse(State."Unused Capability at Capture", 'Uncertain history is not unused capability.');
    end;

    local procedure VerifyReceiptRootIsDetached(Receipt: Record "Purch. Rcpt. Line"; OriginalHeader: Record "Production Order")
    var
        Header: Record "Production Order";
        Certificate: Record "Subc. WIP Record Provenance";
    begin
        Header.Get(OriginalHeader.Status, OriginalHeader."No.");
        Certificate.Get(Database::"Purch. Rcpt. Line", Receipt.SystemId);
        Assert.AreNotEqual(Header."Subc. WIP Provenance Root", Certificate."Root ID", 'Recycled number is not retained identity.');
        Assert.IsFalse(IsNullGuid(Certificate."Root ID"), 'Detached history still retains a durable root.');
    end;

    internal procedure SetCaptureFault(ReceiptSystemId: Guid; ProductionNo: Code[20]; Fault: Integer)
    begin
        FaultReceiptSystemId := ReceiptSystemId;
        FaultProductionNo := ProductionNo;
        CaptureFault := Fault;
    end;

    local procedure CreateCapacityLedgerEntry(var Original: Record "Capacity Ledger Entry")
    var
        Item: Record Item;
        Vendor: Record Vendor;
    begin
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        Original.Init();
        Original."Entry No." := Original.GetLastEntryNo() + 2147483647;
        Original."Entry No." += 1;
        Original."Item No." := Item."No.";
        Original."Subcontractor No." := Vendor."No.";
        // Historical purchase references intentionally have no live document.
        Original."Subcontr. Purch. Order No." := 'HISTORY-CAP-PO';
        Original."Subcontr. Purch. Order Line" := 40000;
        Original."Subc. Subcontractor No." := 'CONFLICT-VENDOR';
        Original."Subc. Purch. Order No." := 'CONFLICT-CAP-PO';
        Original."Subc. Purch. Order Line No." := 90000;
        Original.Quantity := 8;
        Original."Invoiced Quantity" := 6;
        Original."Setup Time" := 2;
        Original."Run Time" := 5;
        Original."Stop Time" := 1;
        Original."Output Quantity" := 11;
        Original."Scrap Quantity" := 3;
        Original."Concurrent Capacity" := 2;
        Original."WIP Item Qty." := 0;
        Original."Order Type" := Original."Order Type"::Production;
        Original."Order No." := 'HISTORY-CAP-PROD';
        Original."Order Line No." := 50000;
        Original."Routing Reference No." := 60000;
        Original."Operation No." := '70';
        Original."Document No." := 'HISTORY-CAP-DOC';
        Original."Shipping Document No." := 'HISTORY-SHIP';
        Original."External Document No." := 'HISTORY-CAP-EXT';
        Original.Description := 'Retained capacity history';
        Original."Posting Date" := DMY2Date(12, 3, 2020);
        Original."Document Date" := DMY2Date(11, 3, 2020);
        Original."Dimension Set ID" := CreateDimensionSet();
        Original.Insert(false);
        CapacityCount += 1;
    end;

    local procedure CreateCompletedWIPPurchase(var Original: Record "Purchase Line"; ProductionOrderStatus: Enum "Production Order Status"; NextOperationNo: Code[30])
    var
        Item: Record Item;
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
        PurchaseHeader: Record "Purchase Header";
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        WorkCenter."Subcontractor No." := Vendor."No.";
        WorkCenter.Modify(false);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryPurchase.CreatePurchaseLine(Original, PurchaseHeader, Original.Type::Item, Item."No.", 3);
        ProductionOrder.Status := ProductionOrderStatus;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder.Insert(false);
        ProdOrderLine.Status := ProductionOrder.Status;
        ProdOrderLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderLine."Line No." := 10000;
        ProdOrderLine."Item No." := Item."No.";
        ProdOrderLine."Routing Reference No." := 70000;
        ProdOrderLine.Insert(false);
        ProdOrderRoutingLine.Status := ProductionOrder.Status;
        ProdOrderRoutingLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderRoutingLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        ProdOrderRoutingLine."Operation No." := '10';
        ProdOrderRoutingLine.Type := ProdOrderRoutingLine.Type::"Work Center";
        ProdOrderRoutingLine."No." := WorkCenter."No.";
        ProdOrderRoutingLine."Work Center No." := WorkCenter."No.";
        ProdOrderRoutingLine."Next Operation No." := NextOperationNo;
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Insert(false);
        Original."Prod. Order No." := ProductionOrder."No.";
        Original."Prod. Order Line No." := ProdOrderLine."Line No.";
        Original."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        Original."Operation No." := ProdOrderRoutingLine."Operation No.";
        Original."Work Center No." := WorkCenter."No.";
        Original."WIP Item" := true;
        Original."Quantity Received" := Original.Quantity;
        Original."Qty. Received (Base)" := Original."Quantity (Base)";
        Original."Outstanding Quantity" := 0;
        Original."Outstanding Qty. (Base)" := 0;
        Original."Qty. to Receive" := 0;
        Original."Qty. to Receive (Base)" := 0;
        Original.Modify(false);
    end;

    local procedure CreateDimensionSet(): Integer
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
    begin
        LibraryDimension.CreateDimension(Dimension);
        LibraryDimension.CreateDimensionValue(DimensionValue, Dimension.Code);
        exit(LibraryDimension.CreateDimSet(0, Dimension.Code, DimensionValue.Code));
    end;

    local procedure CreateHistoricalReceipt(var Original: Record "Transfer Receipt Line")
    var
        ReceiptHeader: Record "Transfer Receipt Header";
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        ReceiptHeader."No." := LibraryUtility.GenerateGUID();
        ReceiptHeader.Insert(false);
        Original."Document No." := ReceiptHeader."No.";
        Original."Line No." := 10000;
        Original."Item No." := Item."No.";
        // Posted references deliberately have no live purchase/production documents to validate.
        Original."Subcontr. Purch. Order No." := 'HISTORY-RCPT-PO';
        Original."Subcontr. Purch. Order Line" := 20000;
        Original."Prod. Order No." := 'HISTORY-RCPT-PROD';
        Original."Prod. Order Line No." := 30000;
        Original."Prod. Order Comp. Line No." := 40000;
        Original."Return Order" := true;
        Original."Subc. Purch. Order No." := 'CONFLICT-RCPT-PO';
        Original."Subc. Purch. Order Line No." := 80000;
        Original."Subc. Prod. Order No." := 'CONFLICT-RCPT-PROD';
        Original."Subc. Prod. Order Line No." := 90000;
        Original."Subc. Prod. Ord. Comp Line No." := 100000;
        Original."Subc. Routing No." := 'KEEP-ROUTING';
        Original."Subc. Routing Reference No." := 110000;
        Original."Subc. Operation No." := 'KEEP-OP';
        Original."Subc. Work Center No." := 'KEEP-CENTER';
        Original."Transfer WIP Item" := true;
        Original.Quantity := -3;
        Original."Quantity (Base)" := -3;
        Original."Dimension Set ID" := CreateDimensionSet();
        Original.Insert(false);
    end;

    local procedure CreateNativeShipmentHistory(var Original: Record "Transfer Shipment Line"; VendorNo: Code[20])
    var
        ShipmentHeader: Record "Transfer Shipment Header";
    begin
        // Seed only the surviving posted records. Posting would also create the source and ledger evidence this case excludes.
        ShipmentHeader."No." := LibraryUtility.GenerateGUID();
        ShipmentHeader."Subc. Source Type" := "Transfer Source Type"::Subcontracting;
        ShipmentHeader."Source ID" := VendorNo;
        ShipmentHeader.Insert(false);
        Original."Document No." := ShipmentHeader."No.";
        Original."Line No." := 10000;
        Original."Subc. Purch. Order No." := 'NATIVE-PO';
        Original."Subc. Purch. Order Line No." := 20000;
        Original."Subc. Prod. Order No." := 'NATIVE-PRODUCTION';
        Original."Subc. Prod. Order Line No." := 30000;
        Original."Subc. Operation No." := '40';
        Original."Subc. Return Order" := true;
        Original."Transfer WIP Item" := true;
        Original.Quantity := 5;
        Original.Insert(false);
    end;

    local procedure CreateHistoricalShipment(var Original: Record "Transfer Shipment Line")
    var
        ShipmentHeader: Record "Transfer Shipment Header";
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        ShipmentHeader."No." := LibraryUtility.GenerateGUID();
        ShipmentHeader.Insert(false);
        Original."Document No." := ShipmentHeader."No.";
        Original."Line No." := 10000;
        Original."Item No." := Item."No.";
        // Historical tuples are snapshots, not requests to recreate deleted related documents.
        Original."Subcontr. Purch. Order No." := 'HISTORY-SHPT-PO';
        Original."Subcontr. Purch. Order Line" := 20000;
        Original."Prod. Order No." := 'HISTORY-SHPT-PROD';
        Original."Prod. Order Line No." := 30000;
        Original."Prod. Order Comp. Line No." := 40000;
        Original."Routing No." := 'HISTORY-ROUTING';
        Original."Routing Reference No." := 50000;
        Original."Work Center No." := 'HISTORY-CENTER';
        Original."Operation No." := '60';
        Original."Return Order" := true;
        Original."Subc. Purch. Order No." := 'CONFLICT-SHPT-PO';
        Original."Subc. Purch. Order Line No." := 80000;
        Original."Subc. Prod. Order No." := 'CONFLICT-SHPT-PROD';
        Original."Subc. Prod. Order Line No." := 90000;
        Original."Subc. Prod. Ord. Comp Line No." := 100000;
        Original."Subc. Routing No." := 'CONFLICT-ROUTING';
        Original."Subc. Routing Reference No." := 110000;
        Original."Subc. Work Center No." := 'CONFLICT-CENTER';
        Original."Subc. Operation No." := 'CONFLICT';
        Original.Quantity := -3;
        Original."Quantity (Base)" := -3;
        Original."Dimension Set ID" := CreateDimensionSet();
        Original.Insert(false);
    end;

    local procedure CreateItemLedgerEntry(var Original: Record "Item Ledger Entry")
    var
        Item: Record Item;
        CostEntry: Record "Value Entry";
    begin
        LibraryInventory.CreateItem(Item);
        Original.Init();
        Original."Entry No." := Original.GetLastEntryNo() + 2147483647;
        Original."Entry No." += 1;
        Original."Item No." := Item."No.";
        // These are retained orphan references, not requests to validate or recreate live documents.
        Original."Subcontr. Purch. Order No." := 'HISTORY-ITEM-PO';
        Original."Subcontr. Purch. Order Line" := 20000;
        Original."Prod. Order No." := 'HISTORY-ITEM-PROD';
        Original."Prod. Order Line No." := 10000;
        Original."Subc. Purch. Order No." := 'CONFLICT-ITEM-PO';
        Original."Subc. Purch. Order Line No." := 80000;
        Original."Subc. Prod. Order No." := 'CONFLICT-ITEM-PROD';
        Original."Subc. Prod. Order Line No." := 90000;
        Original."Subc. Operation No." := 'KEEP-OP';
        Original."Order Type" := Original."Order Type"::Production;
        Original."Order No." := 'HISTORY-STD-PROD';
        Original."Order Line No." := 60000;
        Original."Prod. Order Comp. Line No." := 70000;
        Original.Quantity := -3;
        Original."Remaining Quantity" := -2;
        Original."Invoiced Quantity" := -1;
        Original."Posting Date" := DMY2Date(10, 3, 2020);
        Original."Document Date" := DMY2Date(9, 3, 2020);
        Original."Document No." := 'HISTORY-ITEM-DOC';
        Original."External Document No." := 'HISTORY-ITEM-EXT';
        Original.Description := 'Retained item history';
        Original."Dimension Set ID" := CreateDimensionSet();
        Original.Insert(false);
        CostEntry."Entry No." := CostEntry.GetLastEntryNo() + 1;
        CostEntry."Item Ledger Entry No." := Original."Entry No.";
        CostEntry."Item No." := Item."No.";
        CostEntry."Cost Amount (Actual)" := -90;
        CostEntry."Cost Amount (Expected)" := -30;
        CostEntry."Posting Date" := Original."Posting Date";
        CostEntry.Insert(false);
        ItemCount += 1;
        ValueCount += 1;
    end;

    local procedure PreparePremiumSetup()
    var
        ApplicationAreaSetup: Record "Application Area Setup";
        ExperienceTierSetup: Record "Experience Tier Setup";
        TempPremiumApplicationAreaSetup: Record "Application Area Setup" temporary;
    begin
        OriginalApplicationAreas := ApplicationArea();
        SaveApplicationAreaSetup(CopyStr(CompanyName(), 1, MaxStrLen(ApplicationAreaSetup."Company Name")), '');
        // The current user's override takes precedence over every profile without changing any profile.
        SaveApplicationAreaSetup('', CopyStr(UserId(), 1, MaxStrLen(ApplicationAreaSetup."User ID")));
        TempTouchedExperienceTierSetup."Company Name" := CopyStr(CompanyName(), 1, MaxStrLen(TempTouchedExperienceTierSetup."Company Name"));
        TempTouchedExperienceTierSetup.Insert(false);
        ExperienceTierSetup.SetRange("Company Name", CompanyName());
        while ExperienceTierSetup.FindFirst() do begin
            TempOriginalExperienceTierSetup := ExperienceTierSetup;
            TempOriginalExperienceTierSetup.Insert(false, true);
            ExperienceTierSetup.Delete(false);
        end;

        ApplicationAreaMgmtFacade.SaveExperienceTierCurrentCompany(ExperienceTierSetup.FieldCaption(Premium));
        ApplicationAreaMgmtFacade.RefreshExperienceTierCurrentCompany();
        ApplicationAreaMgmtFacade.GetPremiumExperienceAppAreas(TempPremiumApplicationAreaSetup);
        ApplicationAreaSetup := TempPremiumApplicationAreaSetup;
        ApplicationAreaSetup."Company Name" := '';
        ApplicationAreaSetup."Profile ID" := '';
        ApplicationAreaSetup."User ID" := CopyStr(UserId(), 1, MaxStrLen(ApplicationAreaSetup."User ID"));
        ApplicationAreaSetup.Insert(false);
        ApplicationAreaMgmtFacade.SetupApplicationArea();
    end;

    local procedure RestorePremiumSetup()
    var
        ApplicationAreaSetup: Record "Application Area Setup";
        ExperienceTierSetup: Record "Experience Tier Setup";
    begin
        while TempTouchedApplicationAreaSetup.FindFirst() do begin
            ApplicationAreaSetup.SetRange("Company Name", TempTouchedApplicationAreaSetup."Company Name");
            ApplicationAreaSetup.SetRange("Profile ID", TempTouchedApplicationAreaSetup."Profile ID");
            ApplicationAreaSetup.SetRange("User ID", TempTouchedApplicationAreaSetup."User ID");
            ApplicationAreaSetup.DeleteAll(false);
            TempTouchedApplicationAreaSetup.Delete(false);
        end;
        while TempOriginalApplicationAreaSetup.FindFirst() do begin
            ApplicationAreaSetup := TempOriginalApplicationAreaSetup;
            ApplicationAreaSetup.Insert(false, true);
            TempOriginalApplicationAreaSetup.Delete(false);
        end;
        while TempTouchedExperienceTierSetup.FindFirst() do begin
            ExperienceTierSetup.SetRange("Company Name", TempTouchedExperienceTierSetup."Company Name");
            ExperienceTierSetup.DeleteAll(false);
            TempTouchedExperienceTierSetup.Delete(false);
            ApplicationArea(OriginalApplicationAreas);
        end;
        while TempOriginalExperienceTierSetup.FindFirst() do begin
            ExperienceTierSetup := TempOriginalExperienceTierSetup;
            ExperienceTierSetup.Insert(false, true);
            TempOriginalExperienceTierSetup.Delete(false);
        end;
    end;

    local procedure SaveApplicationAreaSetup(Company: Text[30]; UserName: Code[50])
    var
        ApplicationAreaSetup: Record "Application Area Setup";
    begin
        TempTouchedApplicationAreaSetup."Company Name" := Company;
        TempTouchedApplicationAreaSetup."Profile ID" := '';
        TempTouchedApplicationAreaSetup."User ID" := UserName;
        TempTouchedApplicationAreaSetup.Insert(false);
        ApplicationAreaSetup.SetRange("Company Name", Company);
        ApplicationAreaSetup.SetRange("Profile ID", '');
        ApplicationAreaSetup.SetRange("User ID", UserName);
        while ApplicationAreaSetup.FindFirst() do begin
            TempOriginalApplicationAreaSetup := ApplicationAreaSetup;
            TempOriginalApplicationAreaSetup.Insert(false, true);
            ApplicationAreaSetup.Delete(false);
        end;
    end;

    internal procedure SetCapacityCorruption(EntryNo: BigInteger; ProtectedField: Boolean)
    begin
        GuardedCapacityEntryNo := EntryNo;
        CorruptProtectedField := ProtectedField;
    end;

    internal procedure SetItemCorruption(EntryNo: BigInteger; ProtectedField: Boolean)
    begin
        GuardedItemEntryNo := EntryNo;
        CorruptProtectedField := ProtectedField;
    end;

    local procedure VerifyCapacityDestinations(Original: Record "Capacity Ledger Entry"; SubcontractorNo: Code[20]; PurchaseOrderNo: Code[20]; PurchaseOrderLineNo: Integer)
    var
        Current: Record "Capacity Ledger Entry";
    begin
        Current.Get(Original."Entry No.");
        Assert.AreEqual(SubcontractorNo, Current."Subc. Subcontractor No.", 'Subcontractor must use frozen authority.');
        Assert.AreEqual(PurchaseOrderNo, Current."Subc. Purch. Order No.", 'Purchase number must use frozen authority.');
        Assert.AreEqual(PurchaseOrderLineNo, Current."Subc. Purch. Order Line No.", 'Purchase line must use frozen authority.');
        VerifyCapacityPreserved(Original, Current);
    end;

    local procedure VerifyCapacityMapped(Original: Record "Capacity Ledger Entry")
    begin
        VerifyCapacityDestinations(Original, Original."Subcontractor No.",
            Original."Subcontr. Purch. Order No.", Original."Subcontr. Purch. Order Line");
    end;

    local procedure VerifyCapacityPreserved(Original: Record "Capacity Ledger Entry"; Current: Record "Capacity Ledger Entry")
    begin
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Capacity identity must survive.');
        Assert.AreEqual(Original."Entry No.", Current."Entry No.", 'BigInteger key must survive.');
        Assert.AreEqual(Original."Item No.", Current."Item No.", 'Item must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Capacity quantity must survive.');
        Assert.AreEqual(Original."Invoiced Quantity", Current."Invoiced Quantity", 'Invoiced quantity must survive.');
        Assert.AreEqual(Original."Setup Time", Current."Setup Time", 'Setup time must survive.');
        Assert.AreEqual(Original."Run Time", Current."Run Time", 'Run time must survive.');
        Assert.AreEqual(Original."Stop Time", Current."Stop Time", 'Stop time must survive.');
        Assert.AreEqual(Original."Output Quantity", Current."Output Quantity", 'Output must survive.');
        Assert.AreEqual(Original."Scrap Quantity", Current."Scrap Quantity", 'Scrap must survive.');
        Assert.AreEqual(Original."Concurrent Capacity", Current."Concurrent Capacity", 'Concurrent capacity must survive.');
        Assert.AreEqual(Original."WIP Item Qty.", Current."WIP Item Qty.", 'Legacy WIP quantity must survive.');
        Assert.AreEqual(Original."Order Type", Current."Order Type", 'Order type must survive.');
        Assert.AreEqual(Original."Order No.", Current."Order No.", 'Production order must survive.');
        Assert.AreEqual(Original."Order Line No.", Current."Order Line No.", 'Production line must survive.');
        Assert.AreEqual(Original."Routing Reference No.", Current."Routing Reference No.", 'Routing reference must survive.');
        Assert.AreEqual(Original."Operation No.", Current."Operation No.", 'Operation must survive.');
        Assert.AreEqual(Original."Document No.", Current."Document No.", 'Document must survive.');
        Assert.AreEqual(Original."Shipping Document No.", Current."Shipping Document No.", 'Shipping document must survive.');
        Assert.AreEqual(Original."External Document No.", Current."External Document No.", 'External document must survive.');
        Assert.AreEqual(Original.Description, Current.Description, 'Description must survive.');
        Assert.AreEqual(Original."Posting Date", Current."Posting Date", 'Posting date must survive.');
        Assert.AreEqual(Original."Document Date", Current."Document Date", 'Document date must survive.');
        Assert.AreEqual(Original."Dimension Set ID", Current."Dimension Set ID", 'Dimensions must survive.');
        Assert.AreEqual(Original."Subcontractor No.", Current."Subcontractor No.", 'Legacy subcontractor must survive.');
        Assert.AreEqual(Original."Subcontr. Purch. Order No.", Current."Subcontr. Purch. Order No.", 'Legacy purchase number must survive.');
        Assert.AreEqual(Original."Subcontr. Purch. Order Line", Current."Subcontr. Purch. Order Line", 'Legacy purchase line must survive.');
    end;

    local procedure VerifyItemDestinations(Original: Record "Item Ledger Entry"; PurchaseOrderNo: Code[20]; PurchaseOrderLineNo: Integer; ProductionOrderNo: Code[20]; ProductionOrderLineNo: Integer)
    var
        Current: Record "Item Ledger Entry";
    begin
        Current.Get(Original."Entry No.");
        Assert.AreEqual(PurchaseOrderNo, Current."Subc. Purch. Order No.", 'Purchase number must use frozen authority.');
        Assert.AreEqual(PurchaseOrderLineNo, Current."Subc. Purch. Order Line No.", 'Purchase line must use frozen authority.');
        Assert.AreEqual(ProductionOrderNo, Current."Subc. Prod. Order No.", 'Production number must use frozen authority.');
        Assert.AreEqual(ProductionOrderLineNo, Current."Subc. Prod. Order Line No.", 'Production line must use frozen authority.');
        VerifyItemPreserved(Original, Current);
    end;

    local procedure VerifyHistoricalCapacityDocumentsAbsent(Original: Record "Capacity Ledger Entry")
    var
        PurchaseHeader: Record "Purchase Header";
        ProductionOrder: Record "Production Order";
    begin
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Order);
        PurchaseHeader.SetRange("No.", Original."Subcontr. Purch. Order No.");
        ProductionOrder.SetRange("No.", Original."Order No.");
        Assert.IsTrue(PurchaseHeader.IsEmpty(), 'The fixture must exercise an orphan capacity purchase reference.');
        Assert.IsTrue(ProductionOrder.IsEmpty(), 'The fixture must exercise orphan capacity production history.');
    end;

    local procedure VerifyHistoricalItemDocumentsAbsent(Original: Record "Item Ledger Entry")
    var
        PurchaseHeader: Record "Purchase Header";
        ProductionOrder: Record "Production Order";
    begin
        PurchaseHeader.SetRange("Document Type", PurchaseHeader."Document Type"::Order);
        PurchaseHeader.SetRange("No.", Original."Subcontr. Purch. Order No.");
        ProductionOrder.SetRange("No.", Original."Prod. Order No.");
        Assert.IsTrue(PurchaseHeader.IsEmpty(), 'The fixture must exercise an orphan item purchase reference.');
        Assert.IsTrue(ProductionOrder.IsEmpty(), 'The fixture must exercise an orphan item production reference.');
    end;

    local procedure VerifyItemMapped(Original: Record "Item Ledger Entry")
    begin
        VerifyItemDestinations(Original, Original."Subcontr. Purch. Order No.", Original."Subcontr. Purch. Order Line",
            Original."Prod. Order No.", Original."Prod. Order Line No.");
    end;

    local procedure VerifyItemPreserved(Original: Record "Item Ledger Entry"; Current: Record "Item Ledger Entry")
    begin
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Item identity must survive.');
        Assert.AreEqual(Original."Entry No.", Current."Entry No.", 'BigInteger key must survive.');
        Assert.AreEqual(Original."Item No.", Current."Item No.", 'Item must survive.');
        Assert.AreEqual(Original."Subc. Operation No.", Current."Subc. Operation No.", 'Unmapped operation must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Quantity -3 must survive.');
        Assert.AreEqual(Original."Remaining Quantity", Current."Remaining Quantity", 'Remaining quantity must survive.');
        Assert.AreEqual(Original."Invoiced Quantity", Current."Invoiced Quantity", 'Invoiced quantity must survive.');
        Assert.AreEqual(Original."Order Type", Current."Order Type", 'Standard order type must survive.');
        Assert.AreEqual(Original."Order No.", Current."Order No.", 'Standard order number must survive.');
        Assert.AreEqual(Original."Order Line No.", Current."Order Line No.", 'Standard order line must survive.');
        Assert.AreEqual(Original."Prod. Order Comp. Line No.", Current."Prod. Order Comp. Line No.", 'Component line must survive.');
        Assert.AreEqual(Original."Posting Date", Current."Posting Date", 'Posting date must survive.');
        Assert.AreEqual(Original."Document Date", Current."Document Date", 'Document date must survive.');
        Assert.AreEqual(Original."Document No.", Current."Document No.", 'Document number must survive.');
        Assert.AreEqual(Original."External Document No.", Current."External Document No.", 'External document must survive.');
        Assert.AreEqual(Original.Description, Current.Description, 'Description must survive.');
        Assert.AreEqual(Original."Dimension Set ID", Current."Dimension Set ID", 'Dimensions must survive.');
        Assert.AreEqual(Original."Subcontr. Purch. Order No.", Current."Subcontr. Purch. Order No.", 'Legacy purchase number must survive.');
        Assert.AreEqual(Original."Subcontr. Purch. Order Line", Current."Subcontr. Purch. Order Line", 'Legacy purchase line must survive.');
        Assert.AreEqual(Original."Prod. Order No.", Current."Prod. Order No.", 'Legacy production number must survive.');
        Assert.AreEqual(Original."Prod. Order Line No.", Current."Prod. Order Line No.", 'Legacy production line must survive.');
        Current.CalcFields("Cost Amount (Actual)", "Cost Amount (Expected)");
        Assert.AreEqual(-90, Current."Cost Amount (Actual)", 'Actual cost must survive.');
        Assert.AreEqual(-30, Current."Cost Amount (Expected)", 'Expected cost must survive.');
    end;

    local procedure VerifyLedgerCounts()
    begin
        Assert.AreEqual(ItemCount, ItemLedgerEntry.Count(), 'No item ledger entries may be created or removed.');
        Assert.AreEqual(CapacityCount, CapacityLedgerEntry.Count(), 'No capacity entries may be created or removed.');
        Assert.AreEqual(ValueCount, ValueEntry.Count(), 'No value entries may be created or removed.');
        Assert.AreEqual(WIPCount, SubcontractorWIPLedgerEntry.Count(), 'No native WIP entries may be created or removed.');
    end;

    local procedure VerifyCompletedPurchaseMapped(Original: Record "Purchase Line"; ExpectedType: Enum "Subc. Purchase Line Type")
    var
        Current: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
    begin
        Current.Get(Original."Document Type", Original."Document No.", Original."Line No.");
        PurchaseHeader.Get(Current."Document Type", Current."Document No.");
        PurchaseHeader.CalcFields("Subc. Order");
        Assert.AreEqual(ExpectedType, Current."Subc. Purchase Line Type", 'Exact retained routing must classify completed WIP.');
        Assert.IsTrue(Current."Transfer WIP Item", 'Completed legacy WIP flag must map with durable safeguards.');
        Assert.IsTrue(PurchaseHeader."Subc. Order", 'Mapped completed operations must classify their live purchase header.');
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Purchase identity must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Completed purchase quantity must survive.');
        Assert.AreEqual(Original."Quantity Received", Current."Quantity Received", 'Received quantity must survive.');
        Assert.AreEqual(Original."Qty. Received (Base)", Current."Qty. Received (Base)", 'Received base quantity must survive.');
        Assert.AreEqual(Original."Outstanding Quantity", Current."Outstanding Quantity", 'Outstanding quantity must survive.');
        Assert.AreEqual(Original."WIP Item", Current."WIP Item", 'Legacy WIP source must survive.');
    end;

    local procedure VerifyLegacyEnabled()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Rejected capture must retain legacy enabled.');
    end;

    local procedure VerifyNativeShipmentHeader(ShipmentHeader: Record "Transfer Shipment Header"; VendorNo: Code[20])
    begin
        Assert.AreEqual("Transfer Source Type"::Subcontracting, ShipmentHeader."Subc. Source Type", 'Native source type must survive.');
        Assert.AreEqual(VendorNo, ShipmentHeader."Source ID", 'Native source ID must survive.');
    end;

    local procedure VerifyNewOnlyShipment(Original: Record "Transfer Shipment Line"; Current: Record "Transfer Shipment Line")
    begin
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Native shipment identity must survive.');
        Assert.AreEqual(Original."Subc. Purch. Order No.", Current."Subc. Purch. Order No.", 'Native purchase number must survive.');
        Assert.AreEqual(Original."Subc. Purch. Order Line No.", Current."Subc. Purch. Order Line No.", 'Native purchase line must survive.');
        Assert.AreEqual(Original."Subc. Prod. Order No.", Current."Subc. Prod. Order No.", 'Native production number must survive.');
        Assert.AreEqual(Original."Subc. Prod. Order Line No.", Current."Subc. Prod. Order Line No.", 'Native production line must survive.');
        Assert.AreEqual(Original."Subc. Operation No.", Current."Subc. Operation No.", 'Native operation must survive.');
        Assert.AreEqual(Original."Subc. Return Order", Current."Subc. Return Order", 'Native return direction must survive.');
        Assert.AreEqual(Original."Transfer WIP Item", Current."Transfer WIP Item", 'Native WIP flag must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Native quantity must survive.');
    end;

    local procedure VerifyOrdinaryCustomerShipment(ShipmentHeader: Record "Transfer Shipment Header"; CustomerNo: Code[20]; Original: Record "Transfer Shipment Line"; Current: Record "Transfer Shipment Line")
    begin
        Assert.AreEqual(ShipmentHeader."Source Type"::Customer, ShipmentHeader."Source Type", 'Generic customer source type must survive.');
        Assert.AreEqual(CustomerNo, ShipmentHeader."Source No.", 'Generic customer source number must survive.');
        Assert.AreEqual("Transfer Source Type"::Empty, ShipmentHeader."Subc. Source Type", 'No subcontracting source may be invented.');
        Assert.AreEqual('', ShipmentHeader."Source ID", 'No subcontracting source ID may be invented.');
        Assert.AreEqual('', ShipmentHeader."Subcontr. Purch. Order No.", 'No header purchase reference may be invented.');
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Ordinary shipment identity must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Ordinary quantity must survive.');
        Assert.AreEqual('', Current."Subc. Purch. Order No.", 'No line purchase reference may be invented.');
        Assert.IsFalse(Current."Transfer WIP Item", 'An ordinary shipment must not become WIP.');
    end;

    local procedure VerifyPurchaseUnchanged(Original: Record "Purchase Line"; Current: Record "Purchase Line")
    begin
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Rejected capture must preserve purchase identity.');
        Assert.AreEqual(Original."Subc. Purchase Line Type", Current."Subc. Purchase Line Type", 'Rejected capture must not classify P.');
        Assert.AreEqual(Original."Transfer WIP Item", Current."Transfer WIP Item", 'Rejected capture must not activate native WIP.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Rejected capture must preserve quantity.');
        Assert.AreEqual(Original."Quantity Received", Current."Quantity Received", 'Rejected capture must preserve received quantity.');
        Assert.AreEqual(Original."Outstanding Quantity", Current."Outstanding Quantity", 'Rejected capture must preserve outstanding quantity.');
    end;

    local procedure VerifyReceiptMapped(Original: Record "Transfer Receipt Line"; Current: Record "Transfer Receipt Line")
    begin
        Assert.AreEqual(Original."Subcontr. Purch. Order No.", Current."Subc. Purch. Order No.", 'Receipt purchase number must map.');
        Assert.AreEqual(Original."Subcontr. Purch. Order Line", Current."Subc. Purch. Order Line No.", 'Receipt purchase line must map.');
        Assert.AreEqual(Original."Prod. Order No.", Current."Subc. Prod. Order No.", 'Receipt production number must map.');
        Assert.AreEqual(Original."Prod. Order Line No.", Current."Subc. Prod. Order Line No.", 'Receipt production line must map.');
        Assert.AreEqual(Original."Prod. Order Comp. Line No.", Current."Subc. Prod. Ord. Comp Line No.", 'Receipt component line must map.');
        Assert.AreEqual(Original."Return Order", Current."Subc. Return Order", 'Receipt return direction must map.');
        Assert.AreEqual(Original."Subc. Routing No.", Current."Subc. Routing No.", 'No receipt routing source exists; preserve destination.');
        Assert.AreEqual(Original."Subc. Routing Reference No.", Current."Subc. Routing Reference No.", 'Unmapped receipt routing reference must survive.');
        Assert.AreEqual(Original."Subc. Operation No.", Current."Subc. Operation No.", 'Unmapped receipt operation must survive.');
        Assert.AreEqual(Original."Subc. Work Center No.", Current."Subc. Work Center No.", 'Unmapped receipt work center must survive.');
        Assert.AreEqual(Original."Transfer WIP Item", Current."Transfer WIP Item", 'No receipt WIP source exists; preserve destination.');
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Receipt identity must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Receipt quantity must survive.');
        Assert.AreEqual(Original."Quantity (Base)", Current."Quantity (Base)", 'Receipt base quantity must survive.');
        Assert.AreEqual(Original."Dimension Set ID", Current."Dimension Set ID", 'Receipt dimensions must survive.');
    end;

    local procedure VerifyShipmentMapped(Original: Record "Transfer Shipment Line")
    var
        Current: Record "Transfer Shipment Line";
    begin
        Current.Get(Original."Document No.", Original."Line No.");
        Assert.AreEqual(Original."Subcontr. Purch. Order No.", Current."Subc. Purch. Order No.", 'Shipment purchase number must map.');
        Assert.AreEqual(Original."Subcontr. Purch. Order Line", Current."Subc. Purch. Order Line No.", 'Shipment purchase line must map.');
        Assert.AreEqual(Original."Prod. Order No.", Current."Subc. Prod. Order No.", 'Shipment production number must map.');
        Assert.AreEqual(Original."Prod. Order Line No.", Current."Subc. Prod. Order Line No.", 'Shipment production line must map.');
        Assert.AreEqual(Original."Prod. Order Comp. Line No.", Current."Subc. Prod. Ord. Comp Line No.", 'Shipment component line must map.');
        Assert.AreEqual(Original."Routing No.", Current."Subc. Routing No.", 'Shipment routing number must map.');
        Assert.AreEqual(Original."Routing Reference No.", Current."Subc. Routing Reference No.", 'Shipment routing reference must map.');
        Assert.AreEqual(Original."Work Center No.", Current."Subc. Work Center No.", 'Shipment work center must map.');
        Assert.AreEqual(Original."Operation No.", Current."Subc. Operation No.", 'Shipment operation must map.');
        Assert.AreEqual(Original."Return Order", Current."Subc. Return Order", 'Shipment return direction must map.');
        Assert.AreEqual(Original."WIP Item", Current."Transfer WIP Item", 'Shipment WIP flag must map only with durable enforcement.');
        Assert.AreEqual(Original.SystemId, Current.SystemId, 'Shipment identity must survive.');
        Assert.AreEqual(Original.Quantity, Current.Quantity, 'Shipment quantity must survive.');
        Assert.AreEqual(Original."Quantity (Base)", Current."Quantity (Base)", 'Shipment base quantity must survive.');
        Assert.AreEqual(Original."Dimension Set ID", Current."Dimension Set ID", 'Shipment dimensions must survive.');
        Assert.AreEqual(Original."Subcontr. Purch. Order No.", Current."Subcontr. Purch. Order No.", 'Legacy shipment source must survive.');
        Assert.AreEqual(Original."WIP Item", Current."WIP Item", 'Legacy shipment WIP source must survive.');
    end;

    local procedure VerifySnapshotError(FieldName: Text; Disposition: Text)
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        Assert.ExpectedError('Migration verification failed');
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(FieldName);
        Assert.ExpectedError(Disposition);
        VerifyLedgerCounts();
        ManufacturingSetup.Get();
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'A failed conversion must not disable legacy.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"IT Subc. Migration", 'OnMigrateSubcontractorPricesOnAfterMapSubcontractorPrice', '', false, false)]
    local procedure MapPartnerPrice(LegacySubcontractorPrice: Record "Subcontractor Prices"; var SubcontractorPrice: Record "Subcontractor Price")
    var
        NativePrice: Record "Subcontractor Price";
    begin
        if LegacySubcontractorPrice."Item No." <> PriceFaultItemNo then
            exit;
        SubcontractorPrice."IT Test Partner Value" := 'PARTNER-' + Format(LegacySubcontractorPrice."Direct Unit Cost", 0, 9);
        case PriceFault of
            1:
                SubcontractorPrice."Vendor No." := '';
            2:
                SubcontractorPrice."Item No." := '';
            3:
                SubcontractorPrice."Work Center No." := '';
            4:
                SubcontractorPrice."Variant Code" := '';
            5:
                SubcontractorPrice."Standard Task Code" := '';
            6:
                SubcontractorPrice."Starting Date" += 1;
            7:
                SubcontractorPrice."Unit of Measure Code" := '';
            8:
                SubcontractorPrice."Minimum Quantity" += 1;
            9:
                SubcontractorPrice."Currency Code" := '';
            10:
                SubcontractorPrice."Ending Date" += 1;
            11:
                SubcontractorPrice."Direct Unit Cost" += 1;
            12:
                SubcontractorPrice."Minimum Amount" += 1;
            13, 14, 16:
                begin
                    NativePrice.Get(SubcontractorPrice."Vendor No.", SubcontractorPrice."Item No.",
                        SubcontractorPrice."Work Center No.", '', SubcontractorPrice."Standard Task Code",
                        SubcontractorPrice."Starting Date", SubcontractorPrice."Unit of Measure Code",
                        SubcontractorPrice."Minimum Quantity", SubcontractorPrice."Currency Code");
                    NativePrice."IT Test Partner Value" := 'FORBIDDEN';
                    NativePrice.Modify(false);
                    case PriceFault of
                        13:
                            Error(PricePartnerErr);
                        14:
                            Commit();
                    end;
                end;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line Archive", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptArchivedStandardSnapshot(var Rec: Record "Purchase Line Archive"; var xRec: Record "Purchase Line Archive"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or (CaptureFault <> 8) or (Rec.SystemId <> FaultReceiptSystemId) then
            exit;
        CaptureFault := 0;
        Rec."Subc. Prod. Comp. Line No." += 1;
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Subcontractor Price", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptPersistedPrice(var Rec: Record "Subcontractor Price"; var xRec: Record "Subcontractor Price"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or (Rec."Item No." <> PriceFaultItemNo) or (PriceFault <> 15) then
            exit;
        PriceFault := 0;
        Rec."Direct Unit Cost" += 1;
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Item Ledger Entry", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptConvertedItem(var Rec: Record "Item Ledger Entry"; var xRec: Record "Item Ledger Entry"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or (Rec."Entry No." <> GuardedItemEntryNo) then
            exit;
        Clear(GuardedItemEntryNo);
        if CorruptProtectedField then
            Rec."Subc. Operation No." := 'CORRUPTED'
        else
            Rec."Subc. Purch. Order No." := 'CORRUPTED';
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Capacity Ledger Entry", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptConvertedCapacity(var Rec: Record "Capacity Ledger Entry"; var xRec: Record "Capacity Ledger Entry"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or (Rec."Entry No." <> GuardedCapacityEntryNo) then
            exit;
        Clear(GuardedCapacityEntryNo);
        if CorruptProtectedField then
            Rec."Output Quantity" += 1
        else
            Rec."Subc. Purch. Order No." := 'CORRUPTED';
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Subc. WIP Record Provenance", 'OnAfterInsertEvent', '', false, false)]
    local procedure CorruptCapturedCertificate(var Rec: Record "Subc. WIP Record Provenance"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or not (CaptureFault in [1, 5]) or (Rec."Record SystemId" <> FaultReceiptSystemId) then
            exit;
        if CaptureFault = 5 then
            Rec."Operation No." := 'CORRUPTED'
        else
            Rec."Evidence Code" := 'CORRUPTED';
        CaptureFault := 0;
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Transfer Shipment Line", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptConvertedShipment(var Rec: Record "Transfer Shipment Line"; var xRec: Record "Transfer Shipment Line"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or IsNullGuid(GuardedShipmentSystemId) or (Rec.SystemId <> GuardedShipmentSystemId) then
            exit;
        Clear(GuardedShipmentSystemId);
        if CorruptProtectedField then
            Rec.Quantity += 1
        else
            Rec."Subc. Prod. Order No." := 'CORRUPTED';
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Subc. WIP Provenance Setup", 'OnAfterInsertEvent', '', false, false)]
    local procedure CorruptPreservedNativePurchaseFlag(var Rec: Record "Subc. WIP Provenance Setup"; RunTrigger: Boolean)
    var
        PurchaseLine: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
    begin
        if Rec.IsTemporary() or not (CaptureFault in [6, 7]) then
            exit;
        if CaptureFault = 6 then begin
            PurchaseLine.GetBySystemId(FaultReceiptSystemId);
            PurchaseLine."Transfer WIP Item" := false;
            PurchaseLine.Modify(false);
        end else begin
            Archive.GetBySystemId(FaultReceiptSystemId);
            Archive."Transfer WIP Item" := false;
            Archive.Modify(false);
        end;
        CaptureFault := 0;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Subc. WIP Operation State", 'OnAfterInsertEvent', '', false, false)]
    local procedure CorruptCapturedOperation(var Rec: Record "Subc. WIP Operation State"; RunTrigger: Boolean)
    var
        Header: Record "Production Order";
    begin
        if Rec.IsTemporary() or (CaptureFault <> 2) then
            exit;
        Header.SetRange("No.", FaultProductionNo);
        Header.SetRange("Subc. WIP Provenance Root", Rec."Root ID");
        if Header.IsEmpty() then
            exit;
        CaptureFault := 0;
        Rec."Evidence Code" := 'CORRUPTED';
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Production Order", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptCapturedRoot(var Rec: Record "Production Order"; var xRec: Record "Production Order"; RunTrigger: Boolean)
    begin
        if Rec.IsTemporary() or (CaptureFault <> 3) or (Rec."No." <> FaultProductionNo) or
           IsNullGuid(Rec."Subc. WIP Provenance Root")
        then
            exit;
        CaptureFault := 0;
        Rec."Subc. WIP Provenance Root" := CreateGuid();
        Rec.Modify(false);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Subc. WIP Provenance Setup", 'OnAfterInsertEvent', '', false, false)]
    local procedure InsertOmittedReceipt(var Rec: Record "Subc. WIP Provenance Setup"; RunTrigger: Boolean)
    var
        Receipt: Record "Purch. Rcpt. Line";
    begin
        if Rec.IsTemporary() or (CaptureFault <> 4) then
            exit;
        CaptureFault := 0;
        Receipt.GetBySystemId(FaultReceiptSystemId);
        Receipt."Line No." += 20000;
        Receipt.Insert(false);
    end;

    var
        RejectionLegacyPrice: Record "Subcontractor Prices";
        RejectionExistingPrice: Record "Subcontractor Price";
        RejectionNativePrice: Record "Subcontractor Price";
        ItemLedgerEntry: Record "Item Ledger Entry";
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        ValueEntry: Record "Value Entry";
        SubcontractorWIPLedgerEntry: Record "Subcontractor WIP Ledger Entry";
        TempOriginalApplicationAreaSetup: Record "Application Area Setup" temporary;
        TempTouchedApplicationAreaSetup: Record "Application Area Setup" temporary;
        TempOriginalExperienceTierSetup: Record "Experience Tier Setup" temporary;
        TempTouchedExperienceTierSetup: Record "Experience Tier Setup" temporary;
        Migration: Codeunit "IT Subc. Migration";
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryDimension: Codeunit "Library - Dimension";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryERM: Codeunit "Library - ERM";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
        DisablePrerequisiteSubscribers: Codeunit "IT Subc. History Migr. Tests";
        FaultReceiptSystemId: Guid;
        FaultProductionNo: Code[20];
        CaptureFault: Integer;
        OriginalApplicationAreas: Text;
        ItemCount: Integer;
        CapacityCount: Integer;
        ValueCount: Integer;
        WIPCount: Integer;
        GuardedItemEntryNo: BigInteger;
        GuardedShipmentSystemId: Guid;
        GuardedCapacityEntryNo: BigInteger;
        CorruptProtectedField: Boolean;
        PriceFaultItemNo: Code[20];
        PriceFault: Integer;
        ItemRowFault: Integer;
        ItemRowFaultEntryNo: BigInteger;
        ProtectedLedgerFaultEntryNo: BigInteger;
        ProtectedLedgerFault: Integer;
        ProtectedLedgerSystemId: Guid;
        DisablePrerequisiteFault: Integer;
        ConfirmationCount: Integer;
        ReceiptFixtureTemplateName: Code[10];
        ReceiptFixtureBatchName: Code[10];
        OrdinaryStatusSystemId: Guid;
        PricePartnerErr: Label 'PRICE-PARTNER-ERROR', Locked = true;
        ComponentFixtureRollbackErr: Label 'Rolling back the component-transfer test fixture.';

    internal procedure ConfigureOrdinaryStatusTransaction(SourceSystemId: Guid)
    begin
        OrdinaryStatusSystemId := SourceSystemId;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Prod. Order Status Management", OnAfterChangeStatusOnProdOrder, '', false, false)]
    local procedure SuppressOrdinaryStatusCommit(var SuppressCommit: Boolean; xProductionOrder: Record "Production Order")
    begin
        if IsNullGuid(OrdinaryStatusSystemId) or (xProductionOrder.SystemId <> OrdinaryStatusSystemId) then
            exit;
        SuppressCommit := true;
    end;

    internal procedure ConfigureReceiptFixtureTransaction(TemplateName: Code[10]; BatchName: Code[10])
    begin
        ReceiptFixtureTemplateName := TemplateName;
        ReceiptFixtureBatchName := BatchName;
    end;

    [EventSubscriber(ObjectType::Report, Report::"Carry Out Action Msg. - Req.", 'OnUseOneJnlOnBeforeSetReqWkshMakeOrdersParameters', '', false, false)]
    local procedure SuppressActualReceiptFixtureCommit(var ReqLine: Record "Requisition Line"; var ReqWkshMakeOrders: Codeunit "Req. Wksh.-Make Order"; PurchOrderHeader: Record "Purchase Header"; EndOrderDate: Date; PrintOrders: Boolean; var SuppressCommit: Boolean; var IsHandled: Boolean)
    begin
        if (ReqLine."Worksheet Template Name" <> ReceiptFixtureTemplateName) or
           (ReqLine."Journal Batch Name" <> ReceiptFixtureBatchName) or (ReceiptFixtureTemplateName = '')
        then
            exit;
        // Only transaction ownership changes; the standard order producer and every guard still execute.
        SuppressCommit := true;
    end;

    internal procedure SetDisablePrerequisiteFault(Fault: Integer)
    begin
        DisablePrerequisiteFault := Fault;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnCheckIsITMigrationAppInstalled', '', false, false)]
    local procedure LoseMigrationAppAfterConfirmation(var Result: Boolean)
    begin
        if DisablePrerequisiteFault = 1 then
            Result := false;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnCheckIsSubcontractingAppInstalled', '', false, false)]
    local procedure LoseSubcontractingAppAfterConfirmation(var Result: Boolean)
    begin
        if DisablePrerequisiteFault = 2 then
            Result := false;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Item Ledger Entry", 'OnAfterModifyEvent', '', false, false)]
    local procedure CorruptProtectedLedgerState(var Rec: Record "Item Ledger Entry"; var xRec: Record "Item Ledger Entry"; RunTrigger: Boolean)
    var
        Cost: Record "Value Entry";
        NativeWIP: Record "Subcontractor WIP Ledger Entry";
        Reservation: Record "Reservation Entry";
        Fault: Integer;
    begin
        if Rec.IsTemporary() or (Rec."Entry No." <> ProtectedLedgerFaultEntryNo) or (ProtectedLedgerFault = 0) then
            exit;
        Fault := ProtectedLedgerFault;
        Clear(ProtectedLedgerFault);
        case Fault of
            1:
                begin
                    Cost.SetRange("Item Ledger Entry No.", Rec."Entry No.");
                    Cost.FindFirst();
                    Cost."Cost Amount (Actual)" += 1;
                    Cost.Modify(false);
                end;
            2:
                begin
                    NativeWIP."Entry No." := NativeWIP.GetNextEntryNo();
                    NativeWIP."Item No." := Rec."Item No.";
                    NativeWIP."Quantity (Base)" := 3;
                    NativeWIP.Insert(false);
                end;
            3:
                begin
                    Reservation.GetBySystemId(ProtectedLedgerSystemId);
                    Reservation."Quantity (Base)" += 1;
                    Reservation.Modify(false);
                end;
            4:
                begin
                    Cost.GetBySystemId(ProtectedLedgerSystemId);
                    Cost."Cost Amount (Actual)" += 1;
                    Cost.Modify(false);
                end;
            5:
                begin
                    Cost.GetBySystemId(ProtectedLedgerSystemId);
                    Cost.Delete(false);
                    Cost.Insert(false);
                end;
        end;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Item Ledger Entry", 'OnAfterModifyEvent', '', false, false)]
    local procedure ChangeMappedItemRowset(var Rec: Record "Item Ledger Entry"; var xRec: Record "Item Ledger Entry"; RunTrigger: Boolean)
    var
        Replacement: Record "Item Ledger Entry";
        Fault: Integer;
    begin
        if Rec.IsTemporary() or (Rec."Entry No." <> ItemRowFaultEntryNo) or (ItemRowFault = 0) then
            exit;
        Fault := ItemRowFault;
        Clear(ItemRowFault);
        Replacement := Rec;
        if Fault in [1, 3, 4] then
            Rec.Delete(false);
        if Fault = 1 then
            exit;
        if Fault in [2, 3] then
            Replacement."Entry No." := Replacement.GetLastEntryNo() + 1;
        Clear(Replacement.SystemId);
        Replacement.Insert(false);
    end;

    [SessionSettingsHandler]
    procedure RestartSessionHandler(var SessionSettings: SessionSettings): Boolean
    begin
        exit(false);
    end;

    [ConfirmHandler]
    procedure AcceptPublicDisable(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmDisableThenLoseMigrationApp(Question: Text[1024]; var Reply: Boolean)
    begin
        ConfirmationCount += 1;
        DisablePrerequisiteSubscribers.SetDisablePrerequisiteFault(1);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmDisableThenLoseSubcontractingApp(Question: Text[1024]; var Reply: Boolean)
    begin
        ConfirmationCount += 1;
        DisablePrerequisiteSubscribers.SetDisablePrerequisiteFault(2);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure DeclinePublicDisable(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [ConfirmHandler]
    procedure AcceptDisableAndChangeUnrelatedSetup(Question: Text[1024]; var Reply: Boolean)
    var
        Setup: Record "Manufacturing Setup";
    begin
        Setup.Get();
        Setup."Normal Starting Time" := 090000T;
        Setup.Modify(false);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure AcceptDisableAfterConcurrentFlagChange(Question: Text[1024]; var Reply: Boolean)
    var
        Setup: Record "Manufacturing Setup";
    begin
        Setup.Get();
        Setup."Legacy Subcontracting" := false;
        Setup.Modify(false);
        Reply := true;
    end;

    [ConfirmHandler]
    procedure AcceptDisableAndIntroduceWIPJournal(Question: Text[1024]; var Reply: Boolean)
    var
        Journal: Record "Item Journal Line";
    begin
        CreatePublicJournal(Journal);
        Journal."WIP Item" := true;
        Journal.Modify(false);
        Reply := true;
    end;

    [MessageHandler]
    procedure PublicPrecheckPassedMessage(Message: Text[1024])
    begin
    end;
}
#endif
