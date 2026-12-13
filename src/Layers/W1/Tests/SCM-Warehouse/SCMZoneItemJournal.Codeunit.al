// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Warehouse.Tests;

using Microsoft.Finance.Dimension;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Foundation.NoSeries;
using Microsoft.Inventory.Counting.Document;
using Microsoft.Inventory.Counting.History;
using Microsoft.Inventory.Counting.Journal;
using Microsoft.Inventory.Counting.Recording;
using Microsoft.Inventory.Document;
using Microsoft.Inventory.History;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Tracking;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.InternalDocument;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Ledger;
using Microsoft.Warehouse.Setup;
using Microsoft.Warehouse.Structure;

codeunit 137935 "SCM Zone Item Journal"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Warehouse] [Item Journal] [Zone] [348232]
        IsInitialized := false;
    end;

    var
        Location: Record Location;
        EnabledBin: Record Bin;
        DisabledBin: Record Bin;
        DestinationBin: Record Bin;
        Item: Record Item;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        Assert: Codeunit Assert;
        IsInitialized: Boolean;
        CountingDocumentNo: Code[20];
        SerialNoRequiredErr: Label 'You must assign a serial number for item %1.', Comment = '%1 = Item No.';
        BinMustNotBeErr: Label '%1 must not be %2', Comment = '%1 = Bin Code field caption, %2 = Bin Code';

    [Test]
    procedure NewDirectedZoneIsDisabledByDefault()
    var
        Zone: Record Zone;
    begin
        // [SCENARIO 348232] New directed zone is disabled by default.
        Initialize();

        // [GIVEN] A directed warehouse location.

        // [WHEN] Create a new zone without setting its journal authorization.
        LibraryWarehouse.CreateZone(Zone, '', Location.Code, '', '', '', 0, false);

        // [THEN] Verify direct item journals are disabled by default.
        Zone.TestField("Allow Item Journal", false);
    end;

    [Test]
    procedure AuthorizationIsPerZone()
    var
        WMSManagement: Codeunit "WMS Management";
        EnabledBinAuthorized: Boolean;
        DisabledBinAuthorized: Boolean;
        AdjustmentBinAuthorized: Boolean;
        BlankBinAuthorized: Boolean;
    begin
        // [SCENARIO 348232] Authorization is per zone.
        Initialize();

        // [GIVEN] Enabled, disabled, adjustment, and blank bins at the same directed location.

        // [WHEN] Evaluate authorization separately for each bin.
        EnabledBinAuthorized := WMSManagement.IsItemJournalBinEnabled(Location.Code, EnabledBin.Code);
        DisabledBinAuthorized := WMSManagement.IsItemJournalBinEnabled(Location.Code, DisabledBin.Code);
        AdjustmentBinAuthorized := WMSManagement.IsItemJournalBinEnabled(Location.Code, Location."Adjustment Bin Code");
        BlankBinAuthorized := WMSManagement.IsItemJournalBinEnabled(Location.Code, '');

        // [THEN] Verify authorization does not leak to disabled, adjustment, or blank bins.
        Assert.IsTrue(EnabledBinAuthorized, 'Enabled zone must authorize its bin.');
        Assert.IsFalse(DisabledBinAuthorized, 'Authorization must not leak to another zone.');
        Assert.IsFalse(AdjustmentBinAuthorized, 'The adjustment bin is not a direct bin.');
        Assert.IsFalse(BlankBinAuthorized, 'A blank bin must not authorize posting.');
    end;

    [Test]
    procedure NonDirectedZoneCannotBeEnabled()
    var
        BasicLocation: Record Location;
        Zone: Record Zone;
    begin
        // [SCENARIO 348232] Non directed zone cannot be enabled.
        Initialize();

        // [GIVEN] A new zone at a non-directed location.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(BasicLocation);
        LibraryWarehouse.CreateZone(Zone, 'BASIC', BasicLocation.Code, '', '', '', 0, false);
        Commit();

        // [WHEN] Attempt to enable direct item journals.
        asserterror Zone.Validate("Allow Item Journal", true);

        // [THEN] Verify the directed-location error and unchanged authorization.
        Assert.ExpectedError(BasicLocation.FieldCaption("Directed Put-away and Pick"));
        Zone.Get(BasicLocation.Code, Zone.Code);
        Zone.TestField("Allow Item Journal", false);
    end;

    [Test]
    procedure NonDirectedZoneControlIsReadOnly()
    var
        BasicLocation: Record Location;
        Zone: Record Zone;
        Zones: TestPage Zones;
    begin
        // [SCENARIO 348232] Non directed zone control is read only.
        Initialize();

        // [GIVEN] A zone at a non-directed location.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(BasicLocation);
        LibraryWarehouse.CreateZone(Zone, 'BASIC', BasicLocation.Code, '', '', '', 0, false);

        // [WHEN] Open the Zones page for editing.
        Zones.OpenEdit();
        Zones.GoToRecord(Zone);

        // [THEN] Verify the authorization control is read-only and false.
        Assert.IsFalse(Zones."Allow Item Journal".Editable(), 'Non-directed zones must not expose an editable authorization.');
        Zones."Allow Item Journal".AssertEquals(false);
        Zones.Close();
    end;

    [Test]
    procedure BinSelectionDerivesZone()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Selecting an authorized operational bin derives the journal's zone.
        Initialize();

        // [GIVEN] An item journal line at a directed location with no bin selected.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, '');

        // [WHEN] The user selects a bin in an enabled zone.
        ItemJournalLine.Validate("Bin Code", EnabledBin.Code);

        // [THEN] The line identifies the selected bin's zone.
        ItemJournalLine.TestField("Zone Code", EnabledBin."Zone Code");
    end;

    [Test]
    procedure DisabledBinIsRejectedAtEntry()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Disabled bin is rejected at entry.
        Initialize();

        // [GIVEN] An item journal ItemJournalLine without an operational bin.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, '');

        // [WHEN] Select a bin in a disabled zone.
        asserterror ItemJournalLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] Verify the authorization error and unchanged inventories.
        Assert.ExpectedError('Allow Item Journal');
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure ManufacturingEntriesCanUseDisabledZoneBin()
    var
        ItemJournalLine: Record "Item Journal Line";
        ManufacturingBin: Record Bin;
        BinTypeCode: Code[10];
    begin
        Initialize();
        BinTypeCode := LibraryWarehouse.SelectBinType(false, false, true, false);
        LibraryWarehouse.CreateBin(ManufacturingBin, Location.Code, 'MFG-BIN', DisabledBin."Zone Code", BinTypeCode);

        ItemJournalLine."Entry Type" := ItemJournalLine."Entry Type"::Consumption;
        ItemJournalLine."Item No." := Item."No.";
        ItemJournalLine."Location Code" := Location.Code;
        ItemJournalLine.Validate("Bin Code", ManufacturingBin.Code);
        ItemJournalLine.TestField("Bin Code", ManufacturingBin.Code);

        Clear(ItemJournalLine);
        ItemJournalLine."Entry Type" := ItemJournalLine."Entry Type"::Output;
        ItemJournalLine."Item No." := Item."No.";
        ItemJournalLine."Location Code" := Location.Code;
        ItemJournalLine.Validate("Bin Code", ManufacturingBin.Code);
        ItemJournalLine.TestField("Bin Code", ManufacturingBin.Code);
    end;

    [Test]
    procedure ManufacturingConsumptionCannotUseAdjustmentBin()
    var
        ItemJournalLine: Record "Item Journal Line";
        AdjustmentBin: Record Bin;
        Zone: Record Zone;
    begin
        Initialize();
        Location.TestField("Adjustment Bin Code");
        AdjustmentBin.Get(Location.Code, Location."Adjustment Bin Code");
        Zone.Get(Location.Code, AdjustmentBin."Zone Code");
        Zone.TestField("Allow Item Journal", false);

        ItemJournalLine."Entry Type" := ItemJournalLine."Entry Type"::Consumption;
        ItemJournalLine."Item No." := Item."No.";
        ItemJournalLine."Location Code" := Location.Code;
        asserterror ItemJournalLine.Validate("Bin Code", Location."Adjustment Bin Code");
        Assert.ExpectedError('Adjustment Bin Code');
    end;

    [Test]
    procedure ChangingZoneClearsBin()
    var
        Zone: Record Zone;
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Changing zone clears bin.
        Initialize();

        // [GIVEN] A ItemJournalLine with an enabled bin and another enabled zone.
        SetZoneEnabled(DisabledBin, true);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, EnabledBin.Code);
        Zone.Get(Location.Code, DisabledBin."Zone Code");

        // [WHEN] Change the ItemJournalLine to the other zone.
        ItemJournalLine.Validate("Zone Code", Zone.Code);

        // [THEN] Verify the old bin is cleared.
        ItemJournalLine.TestField("Bin Code", '');
    end;

    [Test]
    procedure ClearingLocationClearsZoneAndBin()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Clearing location clears zone and bin.
        Initialize();

        // [GIVEN] A journal ItemJournalLine with an authorized location, zone, and bin.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, EnabledBin.Code);

        // [WHEN] Clear the location.
        ItemJournalLine.Validate("Location Code", '');

        // [THEN] Verify both zone and bin are cleared.
        ItemJournalLine.TestField("Bin Code", '');
        ItemJournalLine.TestField("Zone Code", '');
    end;

    [Test]
    procedure BinFromAnotherZoneIsRejected()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Bin from another zone is rejected.
        Initialize();

        // [GIVEN] A ItemJournalLine restricted to one zone, with another enabled zone available.
        SetZoneEnabled(DisabledBin, true);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, EnabledBin.Code);

        // [WHEN] Select a bin from the other zone.
        asserterror ItemJournalLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] Verify a zone-mismatch error, not an authorization error.
        Assert.ExpectedError('Zone Code');
    end;

    [Test]
    procedure FieldChangeCheckAcceptsEnabledBin()
    var
        ItemJournalLine: Record "Item Journal Line";
        OldLine: Record "Item Journal Line";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] Interactive bin and quantity changes remain possible in an enabled zone.
        Initialize();

        // [GIVEN] An ordinary positive adjustment at a directed location.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, '');
        OldLine := ItemJournalLine;

        // [WHEN] The page-level warehouse check is applied after selecting the bin and changing quantity.
        ItemJournalLine.Validate("Bin Code", EnabledBin.Code);
        WMSManagement.CheckItemJnlLineFieldChange(ItemJournalLine, OldLine, CopyStr(ItemJournalLine.FieldCaption("Bin Code"), 1, 30));
        OldLine := ItemJournalLine;
        ItemJournalLine.Validate(Quantity, 10);
        WMSManagement.CheckItemJnlLineFieldChange(ItemJournalLine, OldLine, CopyStr(ItemJournalLine.FieldCaption(Quantity), 1, 30));

        // [THEN] The new quantity is accepted without the legacy directed-location error.
        ItemJournalLine.TestField(Quantity, 10);
    end;

    [Test]
    procedure PositiveAdjustmentUpdatesBothLedgers()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] A positive adjustment updates item and warehouse inventory in one posting.
        Initialize();

        // [GIVEN] Ten units on a journal ItemJournalLine for an authorized operational bin.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);

        // [WHEN] The batch is posted through the standard journal posting pipeline.
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers contain ten units and no second warehouse adjustment is required.
        VerifyInventory(10, 10, 0);
        VerifyLastWarehouseEntry(EnabledBin, 10, 10, Item."Base Unit of Measure", 1);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure NegativeAdjustmentUpdatesBothLedgers()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] A direct negative adjustment decreases the selected operational bin.
        Initialize();

        // [GIVEN] Ten units established through the existing two-stage warehouse process.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 4, EnabledBin.Code);

        // [WHEN] Four units are posted as a direct decrease.
        PostJournal(ItemJournalLine);

        // [THEN] Item and warehouse inventories both contain six units without a residual adjustment.
        VerifyInventory(6, 6, 0);
        VerifyLastWarehouseEntry(EnabledBin, -4, -4, Item."Base Unit of Measure", 1);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure PurchaseJournalUpdatesBothLedgers()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Purchase journal updates both ledgers.
        Initialize();

        // [GIVEN] A purchase journal increase of ten in an enabled bin.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 10, EnabledBin.Code);

        // [WHEN] Post the journal batch.
        PostJournal(ItemJournalLine);

        // [THEN] Verify ten units in both ledgers.
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure SaleJournalUpdatesBothLedgers()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Sale journal updates both ledgers.
        Initialize();

        // [GIVEN] Ten physical units and a sale journal decrease of four.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Sale, 4, EnabledBin.Code);

        // [WHEN] Post the journal batch.
        PostJournal(ItemJournalLine);

        // [THEN] Verify six units remain in both ledgers.
        VerifyInventory(6, 6, 0);
    end;

    [Test]
    procedure BlankDirectBinCannotPost()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Blank direct bin cannot post.
        Initialize();

        // [GIVEN] A direct journal increase at a directed location with no bin.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, '');
        Commit();

        // [WHEN] Attempt to post the journal.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the required-bin error, no ledger changes, and an editable source ItemJournalLine.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(0, 0, 0);
        Assert.IsTrue(ItemJournalLine.Get(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name", ItemJournalLine."Line No."), 'Rejected line must remain editable.');
    end;

    [Test]
    procedure DisabledAfterEntryCannotPost()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Posting rechecks authorization changed after journal entry.
        Initialize();

        // [GIVEN] A valid ItemJournalLine whose zone is subsequently disabled.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] The previously valid ItemJournalLine is posted.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Posting fails without committing either inventory effect.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure ImportedDisabledBinCannotPost()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Imported disabled bin cannot post.
        Initialize();

        // [GIVEN] An imported disabled bin assigned without field validation.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, '');
        ItemJournalLine."Bin Code" := DisabledBin.Code;
        ItemJournalLine."Zone Code" := DisabledBin."Zone Code";
        ItemJournalLine.Modify();
        Commit();

        // [WHEN] Attempt to post the imported journal.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify posting rejects the disabled bin without changing either ledger.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure ImportedBinCannotPostWhenAllZonesDisabled()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        Initialize();
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, '');
        ItemJournalLine."Bin Code" := EnabledBin.Code;
        ItemJournalLine."Zone Code" := EnabledBin."Zone Code";
        ItemJournalLine.Modify();
        SetZoneEnabled(EnabledBin, false);
        Commit();

        asserterror PostJournal(ItemJournalLine);

        Assert.ExpectedError('Bin Code');
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure ImportedMismatchedZoneCannotPost()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Imported mismatched zone cannot post.
        Initialize();

        // [GIVEN] An authorized bin with an imported, mismatched zone code.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);
        ItemJournalLine."Zone Code" := DisabledBin."Zone Code";
        ItemJournalLine.Modify();
        Commit();

        // [WHEN] Attempt to post the mismatched journal.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the zone-mismatch error and no partial posting.
        Assert.ExpectedError('Zone Code');
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure SameLocationReclassification()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] A same-location reclassification moves bin stock without changing location inventory.
        Initialize();

        // [GIVEN] Ten units in the source bin and a transfer of four to another authorized bin.
        SeedStock(EnabledBin, 10);
        CreateTransfer(ItemJournalLine, DestinationBin, 4);

        // [WHEN] The reclassification journal is posted.
        PostJournal(ItemJournalLine);

        // [THEN] Warehouse stock moves between the selected bins and net item inventory remains ten.
        VerifyInventory(10, 6, 4);
        VerifyLastWarehouseEntry(EnabledBin, -4, -4, Item."Base Unit of Measure", 1);
        VerifyLastWarehouseEntry(DestinationBin, 4, 4, Item."Base Unit of Measure", 1);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure BetweenLocationReclassification()
    var
        NewLocation: Record Location;
        NewBin: Record Bin;
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Between location reclassification.
        Initialize();

        // [GIVEN] Ten units and a transfer of three to another enabled directed location.
        SeedStock(EnabledBin, 10);
        CreateOtherDirectedLocation(NewLocation, NewBin);
        CreateTransfer(ItemJournalLine, NewBin, 3);

        // [WHEN] Post the cross-location reclassification.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both locations and bins reflect the transfer exactly.
        VerifyInventory(7, 7, 0);
        Assert.AreEqual(3, LedgerQuantity(NewLocation.Code), 'Destination item ledger quantity.');
        Assert.AreEqual(3, BinQuantity(NewBin), 'Destination warehouse quantity.');
        VerifyLastWarehouseEntry(EnabledBin, -3, -3, Item."Base Unit of Measure", 1);
        VerifyLastWarehouseEntry(NewBin, 3, 3, Item."Base Unit of Measure", 1);
    end;

    [Test]
    procedure ReclassificationDestinationDerivesZone()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification destination derives zone.
        Initialize();

        // [GIVEN] An enabled source bin and an enabled destination bin.

        // [WHEN] Select the destination bin on a reclassification.
        CreateTransfer(ItemJournalLine, DestinationBin, 1);

        // [THEN] Verify the destination zone is derived from the bin.
        ItemJournalLine.TestField("New Zone Code", DestinationBin."Zone Code");
    end;

    [Test]
    procedure ReclassificationDisabledDestinationAtEntry()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification disabled destination at entry.
        Initialize();

        // [GIVEN] A reclassification with its destination zone restriction cleared.
        CreateTransfer(ItemJournalLine, DestinationBin, 1);
        ItemJournalLine.Validate("New Zone Code", '');

        // [WHEN] Select a destination bin in a disabled zone.
        asserterror ItemJournalLine.Validate("New Bin Code", DisabledBin.Code);

        // [THEN] Verify the destination authorization error.
        Assert.ExpectedError('Allow Item Journal');
    end;

    [Test]
    procedure ReclassificationDirectedDestinationBeforeBin()
    var
        BasicLocation: Record Location;
        ItemJournalLine: Record "Item Journal Line";
        xItemJournalLine: Record "Item Journal Line";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] A directed destination can be selected on a reclassification before its bin.
        Initialize();

        // [GIVEN] A reclassification from a location without directed put-away and pick.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(BasicLocation);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Transfer, "Item Ledger Entry Type"::Transfer, 1, '');
        ItemJournalLine.Validate("Location Code", BasicLocation.Code);
        xItemJournalLine := ItemJournalLine;

        // [WHEN] Select the directed destination, which clears its bin, and run the page's location check.
        ItemJournalLine.Validate("New Location Code", Location.Code);
        WMSManagement.CheckItemJnlLineLocation(ItemJournalLine, xItemJournalLine);

        // [THEN] The destination bin can then be selected.
        ItemJournalLine.Validate("New Bin Code", DestinationBin.Code);
        ItemJournalLine.TestField("New Zone Code", DestinationBin."Zone Code");

        // [WHEN] No zone at the destination allows item journals.
        ItemJournalLine."New Bin Code" := '';
        ItemJournalLine."New Zone Code" := '';
        SetZoneEnabled(EnabledBin, false);
        asserterror WMSManagement.CheckItemJnlLineLocation(ItemJournalLine, xItemJournalLine);

        // [THEN] The existing directed-location restriction applies.
        Assert.ExpectedError('You cannot reclassify');
    end;

    [Test]
    procedure SameLocationReclassificationKeepsDestinationZone()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] On a same-location reclassification, the destination zone follows the destination bin copied from the source bin.
        Initialize();

        // [GIVEN] Two enabled zones with stock in BIN-02, and a same-location reclassification to BIN-03 in the first zone.
        SetZoneEnabled(DisabledBin, true);
        SeedStock(DisabledBin, 1);
        CreateTransfer(ItemJournalLine, DestinationBin, 1);
        ItemJournalLine.TestField("New Zone Code", DestinationBin."Zone Code");

        // [WHEN] Select a source bin in the second zone, which also becomes the destination bin.
        ItemJournalLine.Validate("Zone Code", DisabledBin."Zone Code");
        ItemJournalLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] The destination zone matches the copied destination bin.
        ItemJournalLine.TestField("New Bin Code", DisabledBin.Code);
        ItemJournalLine.TestField("New Zone Code", DisabledBin."Zone Code");
    end;

    [Test]
    procedure ReclassificationDestinationRecheckedAtPosting()
    var
        NewLocation: Record Location;
        NewBin: Record Bin;
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification destination rechecked at posting.
        Initialize();

        // [GIVEN] A valid transfer whose destination zone is disabled after entry.
        SeedStock(EnabledBin, 10);
        CreateOtherDirectedLocation(NewLocation, NewBin);
        CreateTransfer(ItemJournalLine, NewBin, 3);
        SetZoneEnabled(NewBin, false);
        Commit();

        // [WHEN] Attempt to post the transfer.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the destination-bin error and no movement in either location.
        Assert.ExpectedError('New Bin Code');
        VerifyInventory(10, 10, 0);
        Assert.AreEqual(0, LedgerQuantity(NewLocation.Code), 'Failed transfer must not create destination inventory.');
        Assert.AreEqual(0, BinQuantity(NewBin), 'Failed transfer must not create destination warehouse stock.');
    end;

    [Test]
    procedure ReclassificationSourceRecheckedAtPosting()
    var
        NewLocation: Record Location;
        NewBin: Record Bin;
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification source rechecked at posting.
        Initialize();

        // [GIVEN] A valid transfer whose source zone is disabled after entry.
        SeedStock(EnabledBin, 10);
        CreateOtherDirectedLocation(NewLocation, NewBin);
        CreateTransfer(ItemJournalLine, NewBin, 3);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to post the transfer.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify destination authorization cannot authorize the source.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        Assert.AreEqual(0, BinQuantity(NewBin), 'Destination authorization must not authorize the source.');
    end;

    [Test]
    procedure ReclassificationBlankDestinationCannotPost()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification blank destination cannot post.
        Initialize();

        // [GIVEN] A transfer with an imported blank destination bin.
        SeedStock(EnabledBin, 10);
        CreateTransfer(ItemJournalLine, DestinationBin, 3);
        ItemJournalLine."New Bin Code" := '';
        ItemJournalLine.Modify();
        Commit();

        // [WHEN] Attempt to post the transfer.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the required destination-bin error and unchanged inventories.
        Assert.ExpectedError('New Bin Code');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure AlternativeUnitRetainsWarehouseQuantities()
    var
        UnitOfMeasure: Record "Item Unit of Measure";
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Alternative unit retains warehouse quantities.
        Initialize();

        // [GIVEN] An item with five base units per alternative unit.
        LibraryInventory.CreateItemUnitOfMeasureCode(UnitOfMeasure, Item."No.", 5);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 4, EnabledBin.Code);
        ItemJournalLine.Validate("Unit of Measure Code", UnitOfMeasure.Code);
        ItemJournalLine.Validate(Quantity, 4);
        ItemJournalLine.Modify(true);

        // [WHEN] Post alternative-unit increases and decreases.
        PostJournal(ItemJournalLine);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 2, EnabledBin.Code);
        ItemJournalLine.Validate("Unit of Measure Code", UnitOfMeasure.Code);
        ItemJournalLine.Validate(Quantity, 2);
        ItemJournalLine.Modify(true);
        PostJournal(ItemJournalLine);

        // [THEN] Verify warehouse unit quantities, base quantities, and remaining inventory.
        VerifyLastWarehouseEntry(EnabledBin, -2, -10, UnitOfMeasure.Code, 5);
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure VariantAndPostingDateArePreserved()
    var
        Variant: Record "Item Variant";
        ItemJournalLine: Record "Item Journal Line";
        ItemEntry: Record "Item Ledger Entry";
        WarehouseEntry: Record "Warehouse Entry";
    begin
        // [SCENARIO 348232] Variant and posting date are preserved.
        Initialize();

        // [GIVEN] A positive adjustment with an item variant and a past posting date.
        LibraryInventory.CreateItemVariant(Variant, Item."No.");
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);
        ItemJournalLine.Validate("Variant Code", Variant.Code);
        ItemJournalLine.Validate("Bin Code", EnabledBin.Code);
        ItemJournalLine.Validate("Posting Date", WorkDate() - 1);
        ItemJournalLine.Modify(true);

        // [WHEN] Post the journal batch.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the variant and posting/registering date in both ledgers.
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntry.FindLast();
        ItemEntry.TestField("Variant Code", Variant.Code);
        ItemEntry.TestField("Posting Date", WorkDate() - 1);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Bin Code", EnabledBin.Code);
        WarehouseEntry.FindLast();
        WarehouseEntry.TestField("Variant Code", Variant.Code);
        WarehouseEntry.TestField("Registering Date", WorkDate() - 1);
    end;

    [Test]
    procedure SerialReclassificationRetainsIdentity()
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TempOtherItemTrackingSetup: Record "Item Tracking Setup";
        WarehouseEntry: Record "Warehouse Entry";
        ItemEntry: Record "Item Ledger Entry";
    begin
        // [SCENARIO 348232] Serial Reclassification Retains Identity.
        Initialize();

        // [GIVEN] Two serial-tracked units and a reclassification of one unit to another enabled bin.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        TempOtherItemTrackingSetup := TempItemTrackingSetup;
        TempOtherItemTrackingSetup."Serial No." := 'SERIAL-02';
        PostTrackedStock(TempOtherItemTrackingSetup, 1);
        CreateTransfer(ItemJournalLine, DestinationBin, 1);
        CreateReclassificationTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked reclassification journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the exact Tracking identity in both ledgers and quantities remaining in each bin.
        VerifyInventory(2, 1, 1);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Bin Code", DestinationBin.Code);
        WarehouseEntry.FindLast();
        WarehouseEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        WarehouseEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        WarehouseEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
        WarehouseEntry.TestField("Qty. (Base)", 1);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntry.SetRange("Location Code", Location.Code);
        ItemEntry.SetRange("Serial No.", TempItemTrackingSetup."Serial No.");
        ItemEntry.SetRange(Open, true);
        ItemEntry.FindFirst();
        ItemEntry.TestField("Remaining Quantity", 1);
        ItemEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        ItemEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
        WarehouseEntry.SetRange("Bin Code", EnabledBin.Code);
        WarehouseEntry.SetRange("Serial No.", TempOtherItemTrackingSetup."Serial No.");
        WarehouseEntry.CalcSums("Qty. (Base)");
        Assert.AreEqual(1, WarehouseEntry."Qty. (Base)", 'The other serial number must remain in the source bin.');
    end;

    [Test]
    procedure LotReclassificationRetainsIdentity()
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        WarehouseEntry: Record "Warehouse Entry";
        ItemEntry: Record "Item Ledger Entry";
    begin
        // [SCENARIO 348232] Lot Reclassification Retains Identity.
        Initialize();

        // [GIVEN] 10 tracked units and a reclassification of 4 units to another enabled bin.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 10);
        CreateTransfer(ItemJournalLine, DestinationBin, 4);
        CreateReclassificationTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 4);

        // [WHEN] Post the tracked reclassification journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the exact Tracking identity in both ledgers and quantities remaining in each bin.
        VerifyInventory(10, 6, 4);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Bin Code", DestinationBin.Code);
        WarehouseEntry.FindLast();
        WarehouseEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        WarehouseEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        WarehouseEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
        WarehouseEntry.TestField("Qty. (Base)", 4);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntry.FindLast();
        ItemEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        ItemEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        ItemEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
    end;

    [Test]
    procedure PackageReclassificationRetainsIdentity()
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        WarehouseEntry: Record "Warehouse Entry";
        ItemEntry: Record "Item Ledger Entry";
    begin
        // [SCENARIO 348232] Package Reclassification Retains Identity.
        Initialize();

        // [GIVEN] 10 tracked units and a reclassification of 4 units to another enabled bin.
        SetItemTracking(TempItemTrackingSetup, false, false, true);
        PostTrackedStock(TempItemTrackingSetup, 10);
        CreateTransfer(ItemJournalLine, DestinationBin, 4);
        CreateReclassificationTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 4);

        // [WHEN] Post the tracked reclassification journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the exact Tracking identity in both ledgers and quantities remaining in each bin.
        VerifyInventory(10, 6, 4);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Bin Code", DestinationBin.Code);
        WarehouseEntry.FindLast();
        WarehouseEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        WarehouseEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        WarehouseEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
        WarehouseEntry.TestField("Qty. (Base)", 4);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntry.FindLast();
        ItemEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        ItemEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        ItemEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
    end;

    [Test]
    procedure InsufficientBinStockCannotPost()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Insufficient bin stock cannot post.
        Initialize();

        // [GIVEN] Ten units in each of two bins and a decrease of eleven from just one bin.
        SeedStock(EnabledBin, 10);
        SeedStock(DestinationBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 11, EnabledBin.Code);
        Commit();

        // [WHEN] Post a decrease exceeding stock in the selected bin.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify other-bin stock cannot satisfy the decrease and neither bin changes.
        Assert.ExpectedError('available');
        VerifyInventory(20, 10, 10);
    end;

    [Test]
    procedure InboundBlockRejectsIncrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Inbound Block Rejects Increase.
        Initialize();

        // [GIVEN] Ten units in an enabled bin, a two-unit adjustment, and the specified directional movement block.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 2, EnabledBin.Code);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::Inbound);
        EnabledBin.Modify(true);
        Commit();

        // [WHEN] Post the adjustment in the requested movement direction.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the movement-block error and no partial item or warehouse posting.
        Assert.ExpectedError('Block Movement');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure OutboundBlockRejectsDecrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Outbound Block Rejects Decrease.
        Initialize();

        // [GIVEN] Ten units in an enabled bin, a two-unit adjustment, and the specified directional movement block.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 2, EnabledBin.Code);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::Outbound);
        EnabledBin.Modify(true);
        Commit();

        // [WHEN] Post the adjustment in the requested movement direction.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the movement-block error and no partial item or warehouse posting.
        Assert.ExpectedError('Block Movement');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure AllMovementBlockRejectsIncrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] All Movement Block Rejects Increase.
        Initialize();

        // [GIVEN] Ten units in an enabled bin, a two-unit adjustment, and the specified directional movement block.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 2, EnabledBin.Code);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::All);
        EnabledBin.Modify(true);
        Commit();

        // [WHEN] Post the adjustment in the requested movement direction.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the movement-block error and no partial item or warehouse posting.
        Assert.ExpectedError('Block Movement');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure AllMovementBlockRejectsDecrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] All Movement Block Rejects Decrease.
        Initialize();

        // [GIVEN] Ten units in an enabled bin, a two-unit adjustment, and the specified directional movement block.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 2, EnabledBin.Code);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::All);
        EnabledBin.Modify(true);
        Commit();

        // [WHEN] Post the adjustment in the requested movement direction.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the movement-block error and no partial item or warehouse posting.
        Assert.ExpectedError('Block Movement');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure InboundBlockAllowsDecrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Inbound Block Allows Decrease.
        Initialize();

        // [GIVEN] Ten units in an enabled bin, a two-unit adjustment, and the specified directional movement block.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 2, EnabledBin.Code);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::Inbound);
        EnabledBin.Modify(true);

        // [WHEN] Post the adjustment in the requested movement direction.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both inventories change to 8 units.
        VerifyInventory(8, 8, 0);
    end;

    [Test]
    procedure OutboundBlockAllowsIncrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Outbound Block Allows Increase.
        Initialize();

        // [GIVEN] Ten units in an enabled bin, a two-unit adjustment, and the specified directional movement block.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 2, EnabledBin.Code);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::Outbound);
        EnabledBin.Modify(true);

        // [WHEN] Post the adjustment in the requested movement direction.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both inventories change to 12 units.
        VerifyInventory(12, 12, 0);
    end;

    [Test]
    procedure DedicatedBinAllowsAdjustment()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Dedicated bin allows adjustment.
        Initialize();

        // [GIVEN] An enabled bin marked Dedicated.
        EnabledBin.Validate(Dedicated, true);
        EnabledBin.Modify(true);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);

        // [WHEN] Post an increase followed by a decrease in the dedicated bin.
        PostJournal(ItemJournalLine);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 4, EnabledBin.Code);
        PostJournal(ItemJournalLine);

        // [THEN] Verify Dedicated alone does not block the adjustments.
        VerifyInventory(6, 6, 0);
    end;

    [Test]
    procedure OutstandingPickProtectsAssignedQuantity()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Journal decreases cannot consume quantities assigned to a warehouse pick.
        Initialize();

        // [GIVEN] Ten physical units with six assigned to an actual outstanding pick.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);
        Assert.AreEqual(4, AvailableQuantity(), 'Six picked units must leave exactly four available.');
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 5, EnabledBin.Code);
        Commit();

        // [WHEN] A decrease larger than the four available units is posted.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Both ledgers are unchanged, and reducing the decrease to four permits posting.
        Assert.ExpectedError('available');
        VerifyInventory(10, 10, 0);
        ItemJournalLine.Get(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name", ItemJournalLine."Line No.");
        ItemJournalLine.Validate(Quantity, 4);
        ItemJournalLine.Modify(true);
        PostJournal(ItemJournalLine);
        VerifyInventory(6, 6, 0);
    end;

    [Test]
    procedure UnpostedOrdinaryJournalDoesNotReserveBin()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Unposted ordinary journal does not reserve bin.
        Initialize();

        // [GIVEN] Ten physical units in an enabled bin.
        SeedStock(EnabledBin, 10);

        // [WHEN] Create, but do not post, an ordinary decrease of seven.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 7, EnabledBin.Code);

        // [THEN] Verify all ten units remain available.
        Assert.AreEqual(10, AvailableQuantity(), 'An ordinary unposted decrease must not reserve warehouse quantity.');
    end;

    [Test]
    procedure UnpostedReclassificationDoesNotReserveBin()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Unposted reclassification does not reserve bin.
        Initialize();

        // [GIVEN] Ten physical units in an enabled bin.
        SeedStock(EnabledBin, 10);

        // [WHEN] Create, but do not post, a transfer of seven.
        CreateTransfer(ItemJournalLine, DestinationBin, 7);

        // [THEN] Verify an ordinary reclassification does not reserve bin stock.
        Assert.AreEqual(10, AvailableQuantity(), 'An unposted reclassification must not reserve warehouse quantity.');
    end;

    [Test]
    procedure OrdinaryJournalDoesNotPreventPickCreation()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Ordinary journal does not prevent pick creation.
        Initialize();

        // [GIVEN] Ten units and an unposted ordinary decrease of seven.
        SeedStock(EnabledBin, 10);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Negative Adjmt.", 7, EnabledBin.Code);

        // [WHEN] Create an actual outstanding warehouse pick for six units.
        CreateOutstandingPick(6);

        // [THEN] Verify four units remain available regardless of the unposted journal.
        Assert.AreEqual(4, AvailableQuantity(), 'Pick creation must ignore an ordinary unposted adjustment.');
    end;

    [Test]
    procedure PhysicalJournalPostsShortage()
    var
        ItemJournalLine: Record "Item Journal Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ItemRegister: Record "Item Register";
        ItemEntryCount: Integer;
    begin
        // [SCENARIO 348232] Physical Journal Posts Shortage.
        Initialize();

        // [GIVEN] Ten physical units and a calculated inventory journal with a recorded count of 8.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        ItemJournalLine.TestField("Qty. (Calculated)", 10);
        SetCount(ItemJournalLine, 8);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemEntry.Count();

        // [WHEN] Post the physical inventory journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both inventories, exact count history, ItemRegister linkage, and zero-difference behavior.
        VerifyInventory(8, 8, 0);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysicalEntry.Count(), 'One count history entry is required, including for a zero difference.');
        PhysicalEntry.FindFirst();
        PhysicalEntry.TestField("Qty. (Calculated)", 10);
        PhysicalEntry.TestField("Qty. (Phys. Inventory)", 8);
        PhysicalEntry.TestField("Posting Date", WorkDate());
        ItemRegister.SetFilter("From Phys. Inventory Entry No.", '<=%1', PhysicalEntry."Entry No.");
        ItemRegister.SetFilter("To Phys. Inventory Entry No.", '>=%1', PhysicalEntry."Entry No.");
        Assert.RecordIsNotEmpty(ItemRegister);
        Assert.AreEqual(ItemEntryCount + 1, ItemEntry.Count(), 'A shortage must create one item quantity adjustment.');
        VerifyNoAdjustmentRemains();
        Assert.AreEqual(1, PhysicalEntry.Count(), 'Reconciliation must not duplicate count history.');
    end;

    [Test]
    procedure PhysicalJournalPostsIncrease()
    var
        ItemJournalLine: Record "Item Journal Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ItemRegister: Record "Item Register";
        ItemEntryCount: Integer;
    begin
        // [SCENARIO 348232] Physical Journal Posts Increase.
        Initialize();

        // [GIVEN] Ten physical units and a calculated inventory journal with a recorded count of 12.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        ItemJournalLine.TestField("Qty. (Calculated)", 10);
        SetCount(ItemJournalLine, 12);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemEntry.Count();

        // [WHEN] Post the physical inventory journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both inventories, exact count history, ItemRegister linkage, and zero-difference behavior.
        VerifyInventory(12, 12, 0);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysicalEntry.Count(), 'One count history entry is required, including for a zero difference.');
        PhysicalEntry.FindFirst();
        PhysicalEntry.TestField("Qty. (Calculated)", 10);
        PhysicalEntry.TestField("Qty. (Phys. Inventory)", 12);
        PhysicalEntry.TestField("Posting Date", WorkDate());
        ItemRegister.SetFilter("From Phys. Inventory Entry No.", '<=%1', PhysicalEntry."Entry No.");
        ItemRegister.SetFilter("To Phys. Inventory Entry No.", '>=%1', PhysicalEntry."Entry No.");
        Assert.RecordIsNotEmpty(ItemRegister);
        Assert.AreEqual(ItemEntryCount + 1, ItemEntry.Count(), 'An increase must create one item quantity adjustment.');
        VerifyNoAdjustmentRemains();
        Assert.AreEqual(1, PhysicalEntry.Count(), 'Reconciliation must not duplicate count history.');
    end;

    [Test]
    procedure PhysicalJournalPostsZeroDifferenceHistory()
    var
        ItemJournalLine: Record "Item Journal Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ItemRegister: Record "Item Register";
        ItemEntryCount: Integer;
    begin
        // [SCENARIO 348232] Physical Journal Posts Zero Difference History.
        Initialize();

        // [GIVEN] Ten physical units and a calculated inventory journal with a recorded count of 10.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        ItemJournalLine.TestField("Qty. (Calculated)", 10);
        SetCount(ItemJournalLine, 10);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemEntry.Count();

        // [WHEN] Post the physical inventory journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both inventories, exact count history, ItemRegister linkage, and zero-difference behavior.
        VerifyInventory(10, 10, 0);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysicalEntry.Count(), 'One count history entry is required, including for a zero difference.');
        PhysicalEntry.FindFirst();
        PhysicalEntry.TestField("Qty. (Calculated)", 10);
        PhysicalEntry.TestField("Qty. (Phys. Inventory)", 10);
        PhysicalEntry.TestField("Posting Date", WorkDate());
        ItemRegister.SetFilter("From Phys. Inventory Entry No.", '<=%1', PhysicalEntry."Entry No.");
        ItemRegister.SetFilter("To Phys. Inventory Entry No.", '>=%1', PhysicalEntry."Entry No.");
        Assert.RecordIsNotEmpty(ItemRegister);
        Assert.AreEqual(ItemEntryCount, ItemEntry.Count(), 'A zero count difference must not create an item quantity adjustment.');
        VerifyNoAdjustmentRemains();
        Assert.AreEqual(1, PhysicalEntry.Count(), 'Reconciliation must not duplicate count history.');
    end;

    [Test]
    procedure CalculateInventoryUsesPhysicalNotAvailableQuantity()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Calculate inventory uses physical not available quantity.
        Initialize();

        // [GIVEN] Ten physical units with six assigned to an outstanding pick.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);

        // [WHEN] Calculate physical inventory.
        CalculatePhysicalJournal(ItemJournalLine);

        // [THEN] Verify the calculated quantity is ten, not four available units.
        ItemJournalLine.TestField("Qty. (Calculated)", 10);
        ItemJournalLine.TestField("Zone Code", EnabledBin."Zone Code");
        Assert.AreEqual(4, AvailableQuantity(), 'A zero difference must not change availability.');
    end;

    [Test]
    procedure CalculateInventoryExcludesDisabledZone()
    var
        ItemJournalLine: Record "Item Journal Line";
        OtherLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Calculate inventory excludes disabled zone.
        Initialize();

        // [GIVEN] Stock in both enabled and disabled zones.
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);

        // [WHEN] Calculate physical inventory.
        CalculatePhysicalJournal(ItemJournalLine);

        // [THEN] Verify enabled-bin stock is counted and disabled-bin lines are absent.
        ItemJournalLine.TestField("Qty. (Calculated)", 10);
        OtherLine.SetRange("Journal Template Name", ItemJournalLine."Journal Template Name");
        OtherLine.SetRange("Journal Batch Name", ItemJournalLine."Journal Batch Name");
        OtherLine.SetRange("Bin Code", DisabledBin.Code);
        Assert.RecordIsEmpty(OtherLine);
    end;

    [Test]
    procedure PhysicalShortageUpdatesAfterEditingAndDeletion()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Physical shortage updates after editing and deletion.
        Initialize();

        // [GIVEN] A physical inventory journal calculated from ten units.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);

        // [WHEN] Record, edit, and delete an unposted shortage.
        SetCount(ItemJournalLine, 8);

        // [THEN] Verify availability follows each current shortage and is restored on deletion.
        Assert.AreEqual(8, AvailableQuantity(), 'A pending shortage of two must reduce availability.');
        SetCount(ItemJournalLine, 7);
        Assert.AreEqual(7, AvailableQuantity(), 'An edited shortage must replace the old shortage.');
        ItemJournalLine.Delete(true);
        Assert.AreEqual(10, AvailableQuantity(), 'Deleting a pending count must release its shortage.');
    end;

    [Test]
    procedure PendingPositiveAndZeroCountsDoNotAddAvailability()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Pending positive and zero counts do not add availability.
        Initialize();

        // [GIVEN] A physical inventory journal calculated from ten units.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);

        // [WHEN] Record an increase, then a zero difference, without posting.
        SetCount(ItemJournalLine, 12);

        // [THEN] Verify neither unposted count adds available stock.
        Assert.AreEqual(10, AvailableQuantity(), 'Unposted increases are not warehouse stock.');
        SetCount(ItemJournalLine, 10);
        Assert.AreEqual(10, AvailableQuantity(), 'Zero difference must not affect warehouse availability.');
    end;

    [Test]
    procedure PendingShortageProtectsFurtherPicking()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Pending shortage protects further picking.
        Initialize();

        // [GIVEN] Ten units, six assigned to a pick, and a pending shortage of two.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);
        CalculatePhysicalJournal(ItemJournalLine);

        // [WHEN] Record the physical shortage.
        SetCount(ItemJournalLine, 8);

        // [THEN] Two units remain available after deducting the pick and pending shortage.
        Assert.AreEqual(2, AvailableQuantity(), 'Ten physical minus six picked minus two shortage must leave two.');

        // [WHEN] Post the recorded shortage.
        PostJournal(ItemJournalLine);

        // [THEN] Posting replaces the pending deduction instead of applying it again.
        Assert.AreEqual(2, AvailableQuantity(), 'Posting must replace, not double-deduct, the shortage.');
        VerifyInventory(8, 8, 0);
    end;

    [Test]
    procedure PhysicalJournalCountsAlternativeUnitBinContent()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] The physical inventory journal counts bin content in the warehouse unit of measure that holds it.
        Initialize();

        // [GIVEN] Four BOX of five base units each, held only as BOX bin content.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 4, ItemUnitOfMeasure.Code);

        // [WHEN] Calculate Inventory for the enabled bin.
        CalculatePhysicalJournal(ItemJournalLine);

        // [THEN] The line counts BOX, not the base unit.
        ItemJournalLine.TestField("Unit of Measure Code", ItemUnitOfMeasure.Code);
        ItemJournalLine.TestField("Qty. (Calculated)", 4);

        // [WHEN] Count three BOX and post.
        SetCount(ItemJournalLine, 3);
        PostJournal(ItemJournalLine);

        // [THEN] One BOX of five base units is removed from the BOX bin content.
        VerifyInventory(15, 15, 0);
        VerifyLastWarehouseEntry(EnabledBin, -1, -5, ItemUnitOfMeasure.Code, 5);
    end;

    [Test]
    procedure PhysicalShortageCannotConsumeOutstandingPick()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Physical shortage cannot consume outstanding pick.
        Initialize();

        // [GIVEN] Ten units, six assigned to a pick, and a count of three.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);
        CalculatePhysicalJournal(ItemJournalLine);
        SetCount(ItemJournalLine, 3);
        Commit();

        // [WHEN] Post the seven-unit shortage.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the shortage cannot consume picked stock and both ledgers are unchanged.
        Assert.ExpectedError('available');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure PhysicalJournalAuthorizationRechecked()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Physical journal authorization rechecked.
        Initialize();

        // [GIVEN] A physical count whose zone is disabled after calculation.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        SetCount(ItemJournalLine, 8);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to post the count.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the authorization recheck and unchanged inventories.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure ZeroDifferenceStillRequiresAuthorization()
    var
        ItemJournalLine: Record "Item Journal Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] Zero difference still requires authorization.
        Initialize();

        // [GIVEN] A zero-difference physical count whose zone is disabled before posting.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        SetCount(ItemJournalLine, 10);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to post the zero-difference count.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify authorization is still required and no count history is posted.
        Assert.ExpectedError('Bin Code');
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(PhysicalEntry);
    end;

    [Test]
    procedure DirectCountBinCannotBeCleared()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] A direct bin count can't be turned into a location-level count by clearing its bin or zone.
        Initialize();

        // [GIVEN] A calculated physical count for an enabled bin.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        Commit();

        // [WHEN] Clear the bin of the direct count.
        asserterror ItemJournalLine.Validate("Bin Code", '');

        // [THEN] The bin remains required.
        Assert.ExpectedError('Bin Code');

        // [WHEN] Clear the zone, which would also clear the bin.
        ItemJournalLine.Find();
        asserterror ItemJournalLine.Validate("Zone Code", '');

        // [THEN] The bin remains required.
        Assert.ExpectedError('Bin Code');
    end;

    [Test]
    procedure DirectCountKeepsIdentityAfterZoneDisabled()
    var
        ItemJournalLine: Record "Item Journal Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] A direct count is still a direct count after its zone, the last enabled zone, is disabled.
        Initialize();

        // [GIVEN] A calculated count for an enabled bin whose zone is then disabled.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        SetCount(ItemJournalLine, 8);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Clear the bin of the direct count.
        asserterror ItemJournalLine.Validate("Bin Code", '');

        // [THEN] The bin remains required.
        Assert.ExpectedError('Bin Code');

        // [WHEN] The bin is cleared without validation and the count is posted.
        ItemJournalLine.Find();
        ItemJournalLine."Bin Code" := '';
        ItemJournalLine.Modify();
        Commit();
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Posting doesn't treat it as an adjustment-bin count, and no ledger or count history is posted.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(PhysicalEntry);
    end;

    [Test]
    procedure UnvalidatedBinWithoutEnabledZoneUsesAdjustmentBin()
    var
        ItemJournalLine: Record "Item Journal Line";
        AdjustmentBin: Record Bin;
    begin
        // [SCENARIO 348232] Without an enabled zone, a bin assigned without validation keeps the existing adjustment-bin posting.
        Initialize();

        // [GIVEN] No enabled zone at the location and a line whose bin was assigned without validation.
        SetZoneEnabled(EnabledBin, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, '');
        ItemJournalLine."Bin Code" := Location."Adjustment Bin Code";
        ItemJournalLine.Modify();
        Commit();

        // [WHEN] Post the journal.
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers are updated through the adjustment bin.
        AdjustmentBin.Get(Location.Code, Location."Adjustment Bin Code");
        Assert.AreEqual(10, LedgerQuantity(Location.Code), 'Legacy item posting must remain supported.');
        Assert.AreEqual(10, BinQuantity(AdjustmentBin), 'Legacy warehouse adjustment-bin posting must remain supported.');
    end;

    [Test]
    procedure ValidatedBinWithoutEnabledZoneUsesAdjustmentBin()
    var
        ItemJournalLine: Record "Item Journal Line";
        AdjustmentBin: Record Bin;
    begin
        // [SCENARIO 348232] Without an enabled zone, a bin validated in code keeps the existing adjustment-bin posting.
        Initialize();

        // [GIVEN] No enabled zone at the location.
        SetZoneEnabled(EnabledBin, false);

        // [WHEN] A line whose bin is validated in code, as existing inventory-seeding code does, is posted.
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);
        ItemJournalLine.TestField("Zone Code", '');
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers are updated through the adjustment bin.
        AdjustmentBin.Get(Location.Code, Location."Adjustment Bin Code");
        Assert.AreEqual(10, LedgerQuantity(Location.Code), 'Legacy item posting must remain supported.');
        Assert.AreEqual(10, BinQuantity(AdjustmentBin), 'Legacy warehouse adjustment-bin posting must remain supported.');
        Assert.AreEqual(0, BinQuantity(EnabledBin), 'A location without an enabled zone must not post directly to the bin.');
    end;

    [Test]
    procedure MixedZoneLocationLevelCountPostsWithoutCountingPeriod()
    var
        ItemJournalLine: Record "Item Journal Line";
        LocationLevelLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Calculate Inventory reconciliation lines for stock outside enabled zones still post at a mixed-zone location.
        Initialize();

        // [GIVEN] Stock in an enabled and a disabled zone, and an item without a counting period.
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);
        Item.TestField("Phys Invt Counting Period Code", '');

        // [GIVEN] Calculate Inventory creates a direct bin line and a blank-bin location-level line.
        CalculatePhysicalJournal(ItemJournalLine);
        LocationLevelLine.SetRange("Journal Template Name", ItemJournalLine."Journal Template Name");
        LocationLevelLine.SetRange("Journal Batch Name", ItemJournalLine."Journal Batch Name");
        LocationLevelLine.SetRange("Item No.", Item."No.");
        LocationLevelLine.SetRange("Bin Code", '');
        Assert.RecordIsNotEmpty(LocationLevelLine);

        // [WHEN] Post the zero-difference counts.
        PostJournal(ItemJournalLine);

        // [THEN] Both lines post and both warehouse zones keep their stock.
        LocationLevelLine.SetRange("Bin Code");
        Assert.RecordIsEmpty(LocationLevelLine);
        VerifyInventory(13, 10, 0);
        Assert.AreEqual(3, BinQuantity(DisabledBin), 'Disabled-zone warehouse quantity.');
    end;

    [Test]
    procedure GetBinContentExcludesDisabledZone()
    var
        ItemJournalLine: Record "Item Journal Line";
        ItemJournalBatch: Record "Item Journal Batch";
        BinContent: Record "Bin Content";
        GetBinContent: Report "Whse. Get Bin Content";
    begin
        // [SCENARIO 348232] Get bin content excludes disabled zone.
        Initialize();

        // [GIVEN] Stock in enabled and disabled zones and a fresh item journal ItemJournalBatch.
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);
        CreateBatch(ItemJournalBatch, "Item Journal Template Type"::Item);
        ItemJournalLine."Journal Template Name" := ItemJournalBatch."Journal Template Name";
        ItemJournalLine."Journal Batch Name" := ItemJournalBatch.Name;
        ItemJournalLine."Posting Date" := WorkDate();
        GetBinContent.InitializeItemJournalLine(ItemJournalLine);
        BinContent.SetRange("Location Code", Location.Code);
        BinContent.SetRange("Item No.", Item."No.");
        GetBinContent.SetTableView(BinContent);
        GetBinContent.UseRequestPage(false);

        // [WHEN] Run Get Bin Content for the item and location.
        GetBinContent.RunModal();

        // [THEN] Verify only enabled bins are inserted, with their derived zone.
        ItemJournalLine.SetRange("Journal Template Name", ItemJournalBatch."Journal Template Name");
        ItemJournalLine.SetRange("Journal Batch Name", ItemJournalBatch.Name);
        ItemJournalLine.SetRange("Bin Code", EnabledBin.Code);
        Assert.RecordIsNotEmpty(ItemJournalLine);
        ItemJournalLine.FindFirst();
        ItemJournalLine.TestField("Zone Code", EnabledBin."Zone Code");
        ItemJournalLine.SetRange("Bin Code", DisabledBin.Code);
        Assert.RecordIsEmpty(ItemJournalLine);
    end;

    [Test]
    procedure InventoryReceiptPostsSelectedBinAndZone()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
    begin
        // [SCENARIO 348232] Inventory Receipt Posts Selected Bin And Zone.
        Initialize();

        // [GIVEN] Ten physical units and a 2-unit inventory document.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 2);
        InvtDocumentHeader.Validate(Correction, false);
        InvtDocumentHeader.Modify(true);

        // [WHEN] Post the inventory document through its standard posting codeunit.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify 12 units in both inventories and the exact bin and zone on the posted document.
        VerifyInventory(12, 12, 0);
        ReceiptLine.Get(InvtDocumentHeader."Posting No.", InvtDocumentLine."Line No.");
        ReceiptLine.TestField("Item No.", Item."No.");
        ReceiptLine.TestField("Location Code", Location.Code);
        ReceiptLine.TestField("Bin Code", EnabledBin.Code);
        ReceiptLine.TestField("Zone Code", EnabledBin."Zone Code");
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure InventoryShipmentPostsSelectedBinAndZone()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Inventory Shipment Posts Selected Bin And Zone.
        Initialize();

        // [GIVEN] Ten physical units and a 4-unit inventory document.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 4);
        InvtDocumentHeader.Validate(Correction, false);
        InvtDocumentHeader.Modify(true);

        // [WHEN] Post the inventory document through its standard posting codeunit.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify 6 units in both inventories and the exact bin and zone on the posted document.
        VerifyInventory(6, 6, 0);
        ShipmentLine.Get(InvtDocumentHeader."Posting No.", InvtDocumentLine."Line No.");
        ShipmentLine.TestField("Item No.", Item."No.");
        ShipmentLine.TestField("Location Code", Location.Code);
        ShipmentLine.TestField("Bin Code", EnabledBin.Code);
        ShipmentLine.TestField("Zone Code", EnabledBin."Zone Code");
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure InventoryReceiptCorrectionDecreasesSelectedBin()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
    begin
        // [SCENARIO 348232] Inventory Receipt Correction Decreases Selected Bin.
        Initialize();

        // [GIVEN] Ten physical units and a 2-unit inventory document marked as a correction.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 2);
        InvtDocumentHeader.Validate(Correction, true);
        InvtDocumentHeader.Modify(true);

        // [WHEN] Post the inventory document through its standard posting codeunit.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify 8 units in both inventories and the exact bin and zone on the posted document.
        VerifyInventory(8, 8, 0);
        ReceiptLine.Get(InvtDocumentHeader."Posting No.", InvtDocumentLine."Line No.");
        ReceiptLine.TestField("Item No.", Item."No.");
        ReceiptLine.TestField("Location Code", Location.Code);
        ReceiptLine.TestField("Bin Code", EnabledBin.Code);
        ReceiptLine.TestField("Zone Code", EnabledBin."Zone Code");
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure InventoryShipmentCorrectionIncreasesSelectedBin()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Inventory Shipment Correction Increases Selected Bin.
        Initialize();

        // [GIVEN] Ten physical units and a 4-unit inventory document marked as a correction.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 4);
        InvtDocumentHeader.Validate(Correction, true);
        InvtDocumentHeader.Modify(true);

        // [WHEN] Post the inventory document through its standard posting codeunit.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify 14 units in both inventories and the exact bin and zone on the posted document.
        VerifyInventory(14, 14, 0);
        ShipmentLine.Get(InvtDocumentHeader."Posting No.", InvtDocumentLine."Line No.");
        ShipmentLine.TestField("Item No.", Item."No.");
        ShipmentLine.TestField("Location Code", Location.Code);
        ShipmentLine.TestField("Bin Code", EnabledBin.Code);
        ShipmentLine.TestField("Zone Code", EnabledBin."Zone Code");
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure InventoryReceiptRejectsDisabledBinAtEntry()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
    begin
        // [SCENARIO 348232] Inventory Receipt Rejects Disabled Bin At Entry.
        Initialize();

        // [GIVEN] An inventory document with no explicit zone restriction.
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 2);
        InvtDocumentLine.Validate("Zone Code", '');

        // [WHEN] Select a bin whose zone does not allow item journals.
        asserterror InvtDocumentLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] The document line rejects the disabled bin and inventories are unchanged.
        Assert.ExpectedError(StrSubstNo(BinMustNotBeErr, InvtDocumentLine.FieldCaption("Bin Code"), DisabledBin.Code));
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure InventoryShipmentRejectsDisabledBinAtEntry()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
    begin
        // [SCENARIO 348232] Inventory Shipment Rejects Disabled Bin At Entry.
        Initialize();

        // [GIVEN] Stock in the enabled and disabled zones and a shipment with no explicit zone restriction.
        SeedStock(EnabledBin, 2);
        SeedStock(DisabledBin, 2);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 2);
        InvtDocumentLine.Validate("Zone Code", '');

        // [WHEN] Select a stocked bin whose zone does not allow item journals.
        asserterror InvtDocumentLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] The document line rejects the disabled bin and inventories are unchanged.
        Assert.ExpectedError(StrSubstNo(BinMustNotBeErr, InvtDocumentLine.FieldCaption("Bin Code"), DisabledBin.Code));
        VerifyInventory(4, 2, 0);
    end;

    [Test]
    procedure InventoryReceiptRechecksZoneAtPosting()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Inventory Receipt Rechecks Zone At Posting.
        Initialize();

        // [GIVEN] A valid document whose zone is disabled after entry.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 2);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to post the invalid inventory document.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the bin error, no ledger or posted document changes, and a correctable source document.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        Assert.IsTrue(InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No."), 'Failed document must remain correctable.');
        ReceiptLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        ShipmentLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    [Test]
    procedure InventoryShipmentRechecksZoneAtPosting()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Inventory Shipment Rechecks Zone At Posting.
        Initialize();

        // [GIVEN] A valid document whose zone is disabled after entry.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 2);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to post the invalid inventory document.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the bin error, no ledger or posted document changes, and a correctable source document.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        Assert.IsTrue(InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No."), 'Failed document must remain correctable.');
        ReceiptLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        ShipmentLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    [Test]
    procedure ImportedReceiptDisabledBinCannotPost()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Imported Receipt Disabled Bin Cannot Post.
        Initialize();

        // [GIVEN] A document with an imported disabled bin that bypasses field validation.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 2);
        InvtDocumentLine."Bin Code" := DisabledBin.Code;
        InvtDocumentLine."Zone Code" := DisabledBin."Zone Code";
        InvtDocumentLine.Modify();
        Commit();

        // [WHEN] Attempt to post the invalid inventory document.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the bin error, no ledger or posted document changes, and a correctable source document.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        Assert.IsTrue(InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No."), 'Failed document must remain correctable.');
        ReceiptLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        ShipmentLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    [Test]
    procedure ImportedShipmentDisabledBinCannotPost()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Imported Shipment Disabled Bin Cannot Post.
        Initialize();

        // [GIVEN] A document with an imported disabled bin that bypasses field validation.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 2);
        InvtDocumentLine."Bin Code" := DisabledBin.Code;
        InvtDocumentLine."Zone Code" := DisabledBin."Zone Code";
        InvtDocumentLine.Modify();
        Commit();

        // [WHEN] Attempt to post the invalid inventory document.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the bin error, no ledger or posted document changes, and a correctable source document.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        Assert.IsTrue(InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No."), 'Failed document must remain correctable.');
        ReceiptLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        ShipmentLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    [Test]
    procedure BlankReceiptBinCannotPost()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Blank Receipt Bin Cannot Post.
        Initialize();

        // [GIVEN] A document with an imported blank operational bin.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 2);
        InvtDocumentLine."Bin Code" := '';
        InvtDocumentLine."Zone Code" := '';
        InvtDocumentLine.Modify();
        Commit();

        // [WHEN] Attempt to post the invalid inventory document.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the bin error, no ledger or posted document changes, and a correctable source document.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        Assert.IsTrue(InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No."), 'Failed document must remain correctable.');
        ReceiptLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        ShipmentLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    [Test]
    procedure BlankShipmentBinCannotPost()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReceiptLine: Record "Invt. Receipt Line";
        ShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] Blank Shipment Bin Cannot Post.
        Initialize();

        // [GIVEN] A document with an imported blank operational bin.
        SeedStock(EnabledBin, 10);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 2);
        InvtDocumentLine."Bin Code" := '';
        InvtDocumentLine."Zone Code" := '';
        InvtDocumentLine.Modify();
        Commit();

        // [WHEN] Attempt to post the invalid inventory document.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the bin error, no ledger or posted document changes, and a correctable source document.
        Assert.ExpectedError('Bin Code');
        VerifyInventory(10, 10, 0);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        Assert.IsTrue(InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No."), 'Failed document must remain correctable.');
        ReceiptLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        ShipmentLine.SetRange("Document No.", InvtDocumentHeader."Posting No.");
        Assert.RecordIsEmpty(ReceiptLine);
        Assert.RecordIsEmpty(ShipmentLine);
    end;

    [Test]
    procedure InventoryShipmentProtectsOutstandingPick()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
    begin
        // [SCENARIO 348232] Inventory shipment protects outstanding pick.
        Initialize();

        // [GIVEN] Ten units, six assigned to a pick, and a shipment for five.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, InvtDocumentHeader."Document Type"::Shipment, 5);
        Commit();

        // [WHEN] Attempt the shipment, then reduce it to four and post again.
        asserterror LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify the first post fails and the corrected shipment leaves six in both ledgers.
        Assert.ExpectedError('available');
        VerifyInventory(10, 10, 0);
        InvtDocumentLine.Get(InvtDocumentLine."Document Type", InvtDocumentLine."Document No.", InvtDocumentLine."Line No.");
        InvtDocumentLine.Validate(Quantity, 4);
        InvtDocumentLine.Modify(true);
        InvtDocumentHeader.Get(InvtDocumentHeader."Document Type", InvtDocumentHeader."No.");
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);
        VerifyInventory(6, 6, 0);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderCalculationExcludesDisabledBins()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order calculation excludes disabled bins.
        Initialize();

        // [GIVEN] Stock in enabled and disabled zones.
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);

        // [WHEN] Calculate physical order lines using the standard report.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');

        // [THEN] Verify physical quantities and zones, with no disabled-bin PhysInvtOrderLine.
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 10);
        PhysInvtOrderLine.TestField("Zone Code", EnabledBin."Zone Code");
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        PhysInvtOrderLine.SetRange("Bin Code", DisabledBin.Code);
        Assert.RecordIsEmpty(PhysInvtOrderLine);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderCalculationHonorsZoneFilter()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order calculation honors zone filter.
        Initialize();

        // [GIVEN] Stock in two enabled zones and a filter for only the first.
        SetZoneEnabled(DisabledBin, true);
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);

        // [WHEN] Calculate physical order lines for the selected zone.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, EnabledBin."Zone Code");

        // [THEN] Verify only that zone is represented, with the physical quantity.
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.AreEqual(1, PhysInvtOrderLine.Count(), 'The calculation must respect the selected zone.');
        PhysInvtOrderLine.FindFirst();
        PhysInvtOrderLine.TestField("Bin Code", EnabledBin.Code);
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 10);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderCanContainMultipleEnabledZones()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order can contain multiple enabled zones.
        Initialize();

        // [GIVEN] Stock in two enabled zones at the same location.
        SetZoneEnabled(DisabledBin, true);
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);

        // [WHEN] Calculate physical order lines without a zone filter.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');

        // [THEN] Verify both enabled zones are represented with their own quantities.
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.AreEqual(2, PhysInvtOrderLine.Count(), 'Both authorized zones must be counted.');
        PhysInvtOrderLine.SetRange("Bin Code", DisabledBin.Code);
        PhysInvtOrderLine.FindFirst();
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 3);
        PhysInvtOrderLine.TestField("Zone Code", DisabledBin."Zone Code");
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderUsesPhysicalNotAvailableStock()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order uses physical not available stock.
        Initialize();

        // [GIVEN] Ten physical units with six assigned to an outstanding pick.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);

        // [WHEN] Calculate the physical order expected quantity.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');

        // [THEN] Verify ten expected units and four available units.
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 10);
        Assert.AreEqual(4, AvailableQuantity(), 'An open order must not reserve warehouse quantity.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderPostsShortage()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PostedLine: Record "Pstd. Phys. Invt. Order Line";
        PostedRecording: Record "Pstd. Phys. Invt. Record Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ItemEntryCount: Integer;
    begin
        // [SCENARIO 348232] Physical Order Posts Shortage.
        Initialize();

        // [GIVEN] Ten physical units and a finished physical order whose recording counts 8 units.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemEntry.Count();

        // [WHEN] Post the finished physical inventory order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify both inventories, count history, and the posted order and recording bin and zone.
        VerifyInventory(8, 8, 0);
        PostedLine.Get(PhysInvtOrderHeader."Posting No.", PhysInvtOrderLine."Line No.");
        PostedLine.TestField("Item No.", Item."No.");
        PostedLine.TestField("Bin Code", EnabledBin.Code);
        PostedLine.TestField("Zone Code", EnabledBin."Zone Code");
        PostedLine.TestField("Qty. Expected (Base)", 10);
        PostedLine.TestField("Qty. Recorded (Base)", 8);
        PostedRecording.SetCurrentKey("Order No.", "Order Line No.");
        PostedRecording.SetRange("Order No.", PhysInvtOrderHeader."Posting No.");
        PostedRecording.SetRange("Order Line No.", PhysInvtOrderLine."Line No.");
        PostedRecording.FindFirst();
        PostedRecording.TestField("Item No.", Item."No.");
        PostedRecording.TestField("Bin Code", EnabledBin.Code);
        PostedRecording.TestField("Zone Code", EnabledBin."Zone Code");
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysicalEntry.Count(), 'Physical orders must preserve standard count history.');
        Assert.AreEqual(ItemEntryCount + 1, ItemEntry.Count(), 'An order shortage must create one item quantity adjustment.');
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderPostsIncrease()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PostedLine: Record "Pstd. Phys. Invt. Order Line";
        PostedRecording: Record "Pstd. Phys. Invt. Record Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ItemEntryCount: Integer;
    begin
        // [SCENARIO 348232] Physical Order Posts Increase.
        Initialize();

        // [GIVEN] Ten physical units and a finished physical order whose recording counts 12 units.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 12);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemEntry.Count();

        // [WHEN] Post the finished physical inventory order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify both inventories, count history, and the posted order and recording bin and zone.
        VerifyInventory(12, 12, 0);
        PostedLine.Get(PhysInvtOrderHeader."Posting No.", PhysInvtOrderLine."Line No.");
        PostedLine.TestField("Item No.", Item."No.");
        PostedLine.TestField("Bin Code", EnabledBin.Code);
        PostedLine.TestField("Zone Code", EnabledBin."Zone Code");
        PostedLine.TestField("Qty. Expected (Base)", 10);
        PostedLine.TestField("Qty. Recorded (Base)", 12);
        PostedRecording.SetCurrentKey("Order No.", "Order Line No.");
        PostedRecording.SetRange("Order No.", PhysInvtOrderHeader."Posting No.");
        PostedRecording.SetRange("Order Line No.", PhysInvtOrderLine."Line No.");
        PostedRecording.FindFirst();
        PostedRecording.TestField("Item No.", Item."No.");
        PostedRecording.TestField("Bin Code", EnabledBin.Code);
        PostedRecording.TestField("Zone Code", EnabledBin."Zone Code");
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysicalEntry.Count(), 'Physical orders must preserve standard count history.');
        Assert.AreEqual(ItemEntryCount + 1, ItemEntry.Count(), 'An order increase must create one item quantity adjustment.');
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderPostsZeroDifferenceHistory()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PostedLine: Record "Pstd. Phys. Invt. Order Line";
        PostedRecording: Record "Pstd. Phys. Invt. Record Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        ItemEntryCount: Integer;
    begin
        // [SCENARIO 348232] Physical Order Posts Zero Difference History.
        Initialize();

        // [GIVEN] Ten physical units and a finished physical order whose recording counts 10 units.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 10);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemEntry.Count();

        // [WHEN] Post the finished physical inventory order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify both inventories, count history, and the posted order and recording bin and zone.
        VerifyInventory(10, 10, 0);
        PostedLine.Get(PhysInvtOrderHeader."Posting No.", PhysInvtOrderLine."Line No.");
        PostedLine.TestField("Item No.", Item."No.");
        PostedLine.TestField("Bin Code", EnabledBin.Code);
        PostedLine.TestField("Zone Code", EnabledBin."Zone Code");
        PostedLine.TestField("Qty. Expected (Base)", 10);
        PostedLine.TestField("Qty. Recorded (Base)", 10);
        PostedRecording.SetCurrentKey("Order No.", "Order Line No.");
        PostedRecording.SetRange("Order No.", PhysInvtOrderHeader."Posting No.");
        PostedRecording.SetRange("Order Line No.", PhysInvtOrderLine."Line No.");
        PostedRecording.FindFirst();
        PostedRecording.TestField("Item No.", Item."No.");
        PostedRecording.TestField("Bin Code", EnabledBin.Code);
        PostedRecording.TestField("Zone Code", EnabledBin."Zone Code");
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysicalEntry.Count(), 'Physical orders must preserve standard count history.');
        Assert.AreEqual(ItemEntryCount, ItemEntry.Count(), 'A zero count difference must not create item quantity entries.');
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure PhysicalOrderRejectsDisabledBinAtEntry()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order rejects disabled bin at entry.
        Initialize();

        // [GIVEN] A new physical order PhysInvtOrderLine at a directed location.
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        PhysInvtOrderHeader.Validate("Location Code", Location.Code);
        PhysInvtOrderHeader.Modify(true);
        LibraryInventory.CreatePhysInvtOrderLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.", Item."No.");
        PhysInvtOrderLine.Validate("Location Code", Location.Code);

        // [WHEN] Select a disabled-zone bin on the order PhysInvtOrderLine.
        asserterror PhysInvtOrderLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] Verify the zone-authorization error.
        Assert.ExpectedError('Allow Item Journal');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure RecordingRejectsDisabledBinAtEntry()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Recording: Record "Phys. Invt. Record Header";
        RecordingLine: Record "Phys. Invt. Record Line";
    begin
        // [SCENARIO 348232] Recording rejects disabled bin at entry.
        Initialize();

        // [GIVEN] A physical order recording PhysInvtOrderLine with its zone restriction cleared.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, PhysInvtOrderHeader."No.");
        LibraryInventory.CreatePhysInvtRecordLine(RecordingLine, PhysInvtOrderLine, Recording."Recording No.", 8);
        RecordingLine.Validate("Location Code", Location.Code);
        RecordingLine.Validate("Zone Code", '');

        // [WHEN] Select a disabled-zone bin on the recording.
        asserterror RecordingLine.Validate("Bin Code", DisabledBin.Code);

        // [THEN] Verify the recording enforces zone authorization.
        Assert.ExpectedError('Allow Item Journal');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderFinishRechecksAuthorization()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order finish rechecks authorization.
        Initialize();

        // [GIVEN] A recorded physical order whose zone is subsequently disabled.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to finish the order.
        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] Verify the authorization error, open order status, and unchanged ledgers.
        Assert.ExpectedError('Allow Item Journal');
        PhysInvtOrderHeader.Get(PhysInvtOrderHeader."No.");
        PhysInvtOrderHeader.TestField(Status, PhysInvtOrderHeader.Status::Open);
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderPostingRechecksAuthorization()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order posting rechecks authorization.
        Initialize();

        // [GIVEN] A finished physical order whose zone is subsequently disabled.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Attempt to post the finished order.
        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify the authorization error and unchanged inventories.
        Assert.ExpectedError('Allow Item Journal');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure FinishedOrderShortageIsReleasedOnReopen()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Finished order shortage is released on reopen.
        Initialize();

        // [GIVEN] Ten physical units and a finished recording that counts eight.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        Assert.AreEqual(10, AvailableQuantity(), 'Finished recordings alone must not reduce availability.');

        // [WHEN] Finish, reopen, finish again, and post the physical order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] Verify shortage protection is released and restored once through each lifecycle transition.
        Assert.AreEqual(8, AvailableQuantity(), 'Finishing the order must protect its shortage.');
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Reopen", PhysInvtOrderHeader);
        Assert.AreEqual(10, AvailableQuantity(), 'Reopening must release the pending shortage.');
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Assert.AreEqual(8, AvailableQuantity(), 'Finishing again must restore the shortage once.');
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);
        Assert.AreEqual(8, AvailableQuantity(), 'Posting must not double-deduct the shortage.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure FinishedOrderShortageProtectsAlternativeUnitStock()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        BinContent: Record "Bin Content";
    begin
        // [SCENARIO 348232] A base-unit order shortage reduces the availability of stock held in another unit of measure.
        Initialize();

        // [GIVEN] Four BOX of five base units each, held only as BOX bin content.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 4, ItemUnitOfMeasure.Code);

        // [GIVEN] A base-unit order whose recording counts fifteen of the twenty base units.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 20);
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 15);

        // [WHEN] Finish the order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] The five-unit shortage is withheld from the BOX stock available to take.
        BinContent.Get(Location.Code, EnabledBin.Code, Item."No.", '', ItemUnitOfMeasure.Code);
        Assert.AreEqual(15, BinContent.CalcQtyAvailToTake(0), 'A base-unit order shortage must protect stock held in another unit.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderShortagePostsFromAlternativeUnitStock()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] A base-unit order shortage posts against the warehouse unit of measure that holds the stock.
        Initialize();

        // [GIVEN] Four BOX of five base units each, held only as BOX bin content.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 4, ItemUnitOfMeasure.Code);

        // [GIVEN] A finished base-unit order whose recording counts fifteen of the twenty base units.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 15);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [WHEN] Post the order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] One BOX of five base units is removed from the BOX bin content.
        VerifyInventory(15, 15, 0);
        VerifyLastWarehouseEntry(EnabledBin, -1, -5, ItemUnitOfMeasure.Code, 5);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure SplitPhysicalOrderShortageProtectsOutstandingPick()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(8);
        SeedStock(EnabledBin, 2, ItemUnitOfMeasure.Code);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 20);
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 5);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Commit();

        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        Assert.ExpectedError('available');
        VerifyInventory(20, 20, 0);
        PhysInvtOrderHeader.Get(PhysInvtOrderHeader."No.");
        PhysInvtOrderHeader.TestField(Status, PhysInvtOrderHeader.Status::Finished);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure SplitPhysicalOrderShortageKeepsStockForOutstandingPick()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        BinContent: Record "Bin Content";
    begin
        // [SCENARIO 348232] A base-unit order shortage is taken from stock that isn't assigned to a pick, so the pick can still be registered in its unit.
        Initialize();

        // [GIVEN] Ten PCS fully assigned to an outstanding pick and two free BOX of five PCS each in the same bin.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(10);
        SeedStock(EnabledBin, 2, ItemUnitOfMeasure.Code);

        // [GIVEN] A finished base-unit order whose recording counts fifteen of the twenty base units.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 20);
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 15);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [WHEN] Post the order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] One free BOX is removed, and the ten PCS assigned to the pick remain in their unit.
        VerifyInventory(15, 15, 0);
        VerifyLastWarehouseEntry(EnabledBin, -1, -5, ItemUnitOfMeasure.Code, 5);
        BinContent.Get(Location.Code, EnabledBin.Code, Item."No.", '', Item."Base Unit of Measure");
        BinContent.CalcFields("Quantity (Base)");
        Assert.AreEqual(10, BinContent."Quantity (Base)", 'Stock assigned to the outstanding pick must remain in its unit.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure FinishedOrderLineZoneCannotBeChanged()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] The zone of a finished physical order line can't be changed, so its bin and expected quantity stay intact.
        Initialize();

        // [GIVEN] A finished physical order for an enabled bin.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        PhysInvtOrderLine.Get(PhysInvtOrderLine."Document No.", PhysInvtOrderLine."Line No.");
        Commit();

        // [WHEN] Clear the zone of the line.
        asserterror PhysInvtOrderLine.Validate("Zone Code", '');

        // [THEN] The order status check rejects the change, and the line keeps its bin.
        Assert.ExpectedError('Status');
        PhysInvtOrderLine.Get(PhysInvtOrderLine."Document No.", PhysInvtOrderLine."Line No.");
        PhysInvtOrderLine.TestField("Bin Code", EnabledBin.Code);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderShortageCountsBreakbulkPickOnce()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        ActivityLine: Record "Warehouse Activity Line";
    begin
        // [SCENARIO 348232] The demand of a breakbulk pick is counted once across units, so a shortage that leaves the picked quantity in the bin can post.
        Initialize();

        // [GIVEN] A location that allows breakbulk, and two BOX of five PCS each.
        Location.Validate("Allow Breakbulk", true);
        Location.Modify(true);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 2, ItemUnitOfMeasure.Code);

        // [GIVEN] An outstanding pick of five PCS that breaks one BOX.
        CreateInternalPick(5);
        ActivityLine.SetRange("Activity Type", ActivityLine."Activity Type"::Pick);
        ActivityLine.SetRange("Item No.", Item."No.");
        ActivityLine.SetRange("Bin Code", EnabledBin.Code);
        ActivityLine.SetRange("Action Type", ActivityLine."Action Type"::Take);
        ActivityLine.SetRange("Unit of Measure Code", ItemUnitOfMeasure.Code);
        ActivityLine.SetFilter("Breakbulk No.", '<>0');
        Assert.RecordIsNotEmpty(ActivityLine);

        // [GIVEN] A finished base-unit order whose recording counts five of the ten base units.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 10);
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 5);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [WHEN] Post the order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] The BOX that the pick doesn't need is removed.
        VerifyInventory(5, 5, 0);
        VerifyLastWarehouseEntry(EnabledBin, -1, -5, ItemUnitOfMeasure.Code, 5);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderLotShortageCannotTakePickedLot()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Recording: Record "Phys. Invt. Record Header";
    begin
        // [SCENARIO 348232] A lot shortage can't take stock of that lot that is assigned to a pick, even when another lot has free stock.
        Initialize();

        // [GIVEN] Ten units in each of two lots, and an outstanding pick of the ten units of LOT-01.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 10);
        TempItemTrackingSetup."Lot No." := 'LOT-02';
        PostTrackedStock(TempItemTrackingSetup, 10);
        CreateOutstandingPick(10);
        AssignPickLot('LOT-01');

        // [GIVEN] A finished order whose recording counts five of LOT-01 and ten of LOT-02.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, PhysInvtOrderHeader."No.");
        CreateLotRecordingLine(Recording, PhysInvtOrderLine, 'LOT-01', 5);
        CreateLotRecordingLine(Recording, PhysInvtOrderLine, 'LOT-02', 10);
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", Recording);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Commit();

        // [WHEN] Attempt to post the order.
        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] The picked LOT-01 stock is protected, and both ledgers are unchanged.
        Assert.ExpectedError('available');
        VerifyInventory(20, 20, 0);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure SplitPhysicalOrderShortageRecalculatesWeightAndCubage()
    var
        BaseUnitOfMeasure: Record "Item Unit of Measure";
        BoxUnitOfMeasure: Record "Item Unit of Measure";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        WarehouseEntry: Record "Warehouse Entry";
    begin
        Initialize();
        BaseUnitOfMeasure.Get(Item."No.", Item."Base Unit of Measure");
        BaseUnitOfMeasure.Validate(Weight, 2);
        BaseUnitOfMeasure.Validate(Cubage, 3);
        BaseUnitOfMeasure.Modify(true);
        LibraryInventory.CreateItemUnitOfMeasureCode(BoxUnitOfMeasure, Item."No.", 5);
        BoxUnitOfMeasure.Validate(Weight, 13);
        BoxUnitOfMeasure.Validate(Cubage, 17);
        BoxUnitOfMeasure.Modify(true);
        Location.Validate("Bin Capacity Policy", Location."Bin Capacity Policy"::"Allow More Than Max. Capacity");
        Location.Modify(true);
        SeedStock(EnabledBin, 10);
        SeedStock(EnabledBin, 2, BoxUnitOfMeasure.Code);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        VerifyInventory(8, 8, 0);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Bin Code", EnabledBin.Code);
        WarehouseEntry.SetRange("Source Type", Database::"Phys. Invt. Order Line");
        WarehouseEntry.SetRange("Unit of Measure Code", BoxUnitOfMeasure.Code);
        WarehouseEntry.FindLast();
        WarehouseEntry.TestField("Qty. (Base)", -2);
        WarehouseEntry.TestField(Weight, -5.2);
        WarehouseEntry.TestField(Cubage, -6.8);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure FinishedOrderProtectsLotShortageOffsetByAnotherLot()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Recording: Record "Phys. Invt. Record Header";
        BinContent: Record "Bin Content";
    begin
        // [SCENARIO 348232] A lot shortage is protected even when another lot's gain makes the order line's net difference zero.
        Initialize();

        // [GIVEN] Five units in each of two lots.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 5);
        TempItemTrackingSetup."Lot No." := 'LOT-02';
        PostTrackedStock(TempItemTrackingSetup, 5);

        // [GIVEN] A recording that counts two of LOT-01 and eight of LOT-02.
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, PhysInvtOrderHeader."No.");
        CreateLotRecordingLine(Recording, PhysInvtOrderLine, 'LOT-01', 2);
        CreateLotRecordingLine(Recording, PhysInvtOrderLine, 'LOT-02', 8);
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", Recording);

        // [WHEN] Finish the order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] The order line has a three-unit shortage despite the zero net difference.
        PhysInvtOrderLine.Get(PhysInvtOrderLine."Document No.", PhysInvtOrderLine."Line No.");
        PhysInvtOrderLine.TestField("Neg. Qty. (Base)", 3);

        // [THEN] The LOT-01 shortage is withheld from the LOT-01 stock available to take.
        BinContent.Get(Location.Code, EnabledBin.Code, Item."No.", '', Item."Base Unit of Measure");
        BinContent.SetRange("Lot No. Filter", 'LOT-01');
        Assert.AreEqual(2, BinContent.CalcQtyAvailToTake(0), 'A lot shortage must be protected when another lot offsets it.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderShortageProtectsOutstandingPick()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Physical order shortage protects outstanding pick.
        Initialize();

        // [GIVEN] Ten physical units, six picked units, and a finished order counting three.
        SeedStock(EnabledBin, 10);
        CreateOutstandingPick(6);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 3);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Commit();

        // [WHEN] Attempt to post the seven-unit order shortage.
        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify picked stock is protected and both ledgers remain unchanged.
        Assert.ExpectedError('available');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure LegacyWarehouseFlowWithEnabledZone()
    begin
        // [SCENARIO 348232] Legacy warehouse flow with enabled zone.
        Initialize();

        // [GIVEN] An enabled operational zone at a directed location.

        // [WHEN] Register a warehouse adjustment and post Calculate Whse. Adjustment lines.
        SeedStock(EnabledBin, 10);

        // [THEN] Verify both ledgers reconcile once with no outstanding adjustment.
        VerifyInventory(10, 10, 0);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure LegacyWarehouseFlowWithDisabledZone()
    begin
        // [SCENARIO 348232] Legacy warehouse flow with disabled zone.
        Initialize();

        // [GIVEN] No operational zone at the directed location is enabled.
        SetZoneEnabled(EnabledBin, false);

        // [WHEN] Run the legacy warehouse journal and calculated adjustment process.
        SeedStock(DisabledBin, 10);

        // [THEN] Verify legacy posting still updates both ledgers and reconciles fully.
        Assert.AreEqual(10, LedgerQuantity(Location.Code), 'Legacy item posting must remain supported.');
        Assert.AreEqual(10, BinQuantity(DisabledBin), 'Legacy warehouse posting must remain supported.');
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure DirectedLocationWithoutEnabledZoneUsesAdjustmentBin()
    var
        ItemJournalLine: Record "Item Journal Line";
        AdjustmentBin: Record Bin;
    begin
        Initialize();
        SetZoneEnabled(EnabledBin, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, '');
        Commit();

        PostJournal(ItemJournalLine);

        Location.TestField("Adjustment Bin Code");
        AdjustmentBin.Get(Location.Code, Location."Adjustment Bin Code");
        Assert.AreEqual(10, LedgerQuantity(Location.Code), 'Legacy item posting must remain supported.');
        Assert.AreEqual(10, BinQuantity(AdjustmentBin), 'Legacy warehouse adjustment-bin posting must remain supported.');
    end;

    [Test]
    procedure DirectedLocationWithoutEnabledZoneAcceptsEmptyDocuments()
    var
        InvtDocumentHeader: Record "Invt. Document Header";
    begin
        Initialize();
        SetZoneEnabled(EnabledBin, false);

        LibraryInventory.CreateInvtDocument(InvtDocumentHeader, InvtDocumentHeader."Document Type"::Receipt, Location.Code);
        InvtDocumentHeader.TestField("Location Code", Location.Code);
        LibraryInventory.CreateInvtDocument(InvtDocumentHeader, InvtDocumentHeader."Document Type"::Shipment, Location.Code);
        InvtDocumentHeader.TestField("Location Code", Location.Code);
    end;

    [Test]
    procedure NonDirectedLocationPostingIsUnchanged()
    var
        BasicLocation: Record Location;
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Non directed location posting is unchanged.
        Initialize();

        // [GIVEN] A non-directed location and an item journal with no bin.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(BasicLocation);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, '');
        ItemJournalLine.Validate("Location Code", BasicLocation.Code);
        ItemJournalLine.Modify(true);

        // [WHEN] Post the ordinary item journal.
        PostJournal(ItemJournalLine);

        // [THEN] Verify direct-zone authorization is not required.
        Assert.AreEqual(10, LedgerQuantity(BasicLocation.Code), 'Non-directed posting must not require zone authorization.');
    end;

    [Test]
    procedure DimensionsArePreservedInItemPosting()
    var
        Dimension: Record Dimension;
        DimensionValue: Record "Dimension Value";
        ItemJournalLine: Record "Item Journal Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        LibraryDimension: Codeunit "Library - Dimension";
        DimensionSetID: Integer;
    begin
        // [SCENARIO 348232] Dimensions are preserved in item posting.
        Initialize();

        // [GIVEN] A direct positive adjustment with a dimension set.
        LibraryDimension.CreateDimension(Dimension);
        LibraryDimension.CreateDimensionValue(DimensionValue, Dimension.Code);
        DimensionSetID := LibraryDimension.CreateDimSet(0, Dimension.Code, DimensionValue.Code);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);
        ItemJournalLine.Validate("Dimension Set ID", DimensionSetID);
        ItemJournalLine.Modify(true);

        // [WHEN] Post the item journal batch.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the dimension set on the item ledger and related value ItemLedgerEntry.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.FindLast();
        ItemLedgerEntry.TestField("Dimension Set ID", DimensionSetID);
        ValueEntry.SetRange("Item Ledger Entry No.", ItemLedgerEntry."Entry No.");
        ValueEntry.FindFirst();
        ValueEntry.TestField("Dimension Set ID", DimensionSetID);
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure WarehouseClassMismatchRejectsReceiving()
    var
        WarehouseClass: Record "Warehouse Class";
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Warehouse Class Mismatch Rejects Receiving.
        Initialize();

        // [GIVEN] A location that checks warehouse classes and an item with a different class from the bin.
        LibraryWarehouse.CreateWarehouseClass(WarehouseClass);
        Item.Validate("Warehouse Class Code", WarehouseClass.Code);
        Item.Modify(true);
        Location.Validate("Check Whse. Class", true);
        Location.Modify(true);

        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 2, EnabledBin.Code);
        Commit();

        // [WHEN] Post the direct increase.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the warehouse-class error and no partial posting.
        Assert.ExpectedError('Warehouse Class Code');
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure MatchingWarehouseClassAllowsReceiving()
    var
        WarehouseClass: Record "Warehouse Class";
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Matching Warehouse Class Allows Receiving.
        Initialize();

        // [GIVEN] A location that checks warehouse classes and an item with the same class as the bin.
        LibraryWarehouse.CreateWarehouseClass(WarehouseClass);
        Item.Validate("Warehouse Class Code", WarehouseClass.Code);
        Item.Modify(true);
        Location.Validate("Check Whse. Class", true);
        Location.Modify(true);
        EnabledBin.Validate("Warehouse Class Code", WarehouseClass.Code);
        EnabledBin.Modify(true);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 2, EnabledBin.Code);

        // [WHEN] Post the direct increase.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the increase reaches both ledgers.
        VerifyInventory(2, 2, 0);
    end;

    [Test]
    procedure ProhibitedCapacityRollsBackItemAndWarehouseEntries()
    var
        ItemJournalLine: Record "Item Journal Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        WarehouseEntry: Record "Warehouse Entry";
    begin
        // [SCENARIO 348232] Prohibited capacity rolls back item and warehouse entries.
        Initialize();

        // [GIVEN] A maximum capacity of five and an increase of six.
        ConfigureCapacity(5, Location."Bin Capacity Policy"::"Prohibit More Than Max. Cap.");
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 6, EnabledBin.Code);
        Commit();

        // [WHEN] Post the over-capacity journal.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the bin error and no item or warehouse entries.
        Assert.ExpectedError(EnabledBin.Code);
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemLedgerEntry);
        Assert.RecordIsEmpty(WarehouseEntry);
    end;

    [Test]
    procedure CombinedBatchIncreasesRespectCapacity()
    var
        ItemJournalLine: Record "Item Journal Line";
        SecondLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Combined batch increases respect capacity.
        Initialize();

        // [GIVEN] Two three-unit increases in one batch and maximum capacity five.
        ConfigureCapacity(5, Location."Bin Capacity Policy"::"Prohibit More Than Max. Cap.");
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 3, EnabledBin.Code);
        LibraryInventory.CreateItemJournalLine(
            SecondLine, ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name", ItemJournalLine."Entry Type", Item."No.", 0);
        SecondLine.Validate("Posting Date", ItemJournalLine."Posting Date");
        SecondLine.Validate("Document No.", ItemJournalLine."Document No.");
        SecondLine.Validate("Location Code", Location.Code);
        SecondLine.Validate("Bin Code", EnabledBin.Code);
        SecondLine.Validate(Quantity, 3);
        SecondLine.Modify(true);
        Commit();

        // [WHEN] Post the combined six-unit batch.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify capacity is checked cumulatively and the entire batch remains unposted.
        Assert.ExpectedError(EnabledBin.Code);
        VerifyInventory(0, 0, 0);
        ItemJournalLine.SetRange("Journal Template Name", ItemJournalLine."Journal Template Name");
        ItemJournalLine.SetRange("Journal Batch Name", ItemJournalLine."Journal Batch Name");
        Assert.AreEqual(2, ItemJournalLine.Count(), 'The whole failed batch must remain unposted.');
    end;

    [Test]
    procedure NeverCheckCapacityAllowsIncrease()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Never check capacity allows increase.
        Initialize();

        // [GIVEN] A maximum capacity of five with capacity checking disabled.
        ConfigureCapacity(5, Location."Bin Capacity Policy"::"Never Check Capacity");
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 6, EnabledBin.Code);

        // [WHEN] Post an increase of six.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both ledgers contain six units.
        VerifyInventory(6, 6, 0);
    end;

    [Test]
    [HandlerFunctions('AcceptCapacityConfirmation')]
    procedure AllowOverCapacityUsesConfirmation()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Allow over capacity uses confirmation.
        Initialize();

        // [GIVEN] A maximum capacity of five and the allow-over-capacity policy.
        ConfigureCapacity(5, Location."Bin Capacity Policy"::"Allow More Than Max. Capacity");
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 6, EnabledBin.Code);

        // [WHEN] Post six units and accept only the expected capacity confirmation.
        PostJournal(ItemJournalLine);

        // [THEN] Verify both ledgers reflect the confirmed increase.
        VerifyInventory(6, 6, 0);
    end;

    [Test]
    procedure ReclassificationChecksDestinationInboundBlock()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification checks destination inbound block.
        Initialize();

        // [GIVEN] A transfer of four whose destination is blocked for inbound movement.
        SeedStock(EnabledBin, 10);
        CreateTransfer(ItemJournalLine, DestinationBin, 4);
        DestinationBin.Validate("Block Movement", DestinationBin."Block Movement"::Inbound);
        DestinationBin.Modify(true);
        Commit();

        // [WHEN] Post the reclassification.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the movement-block error and no partial transfer.
        Assert.ExpectedError('Block Movement');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure ReclassificationChecksSourceOutboundBlock()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification checks source outbound block.
        Initialize();

        // [GIVEN] A transfer of four whose source is blocked for outbound movement.
        SeedStock(EnabledBin, 10);
        CreateTransfer(ItemJournalLine, DestinationBin, 4);
        EnabledBin.Get(EnabledBin."Location Code", EnabledBin.Code);
        EnabledBin.Validate("Block Movement", EnabledBin."Block Movement"::Outbound);
        EnabledBin.Modify(true);
        Commit();

        // [WHEN] Post the reclassification.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Verify the movement-block error and no partial transfer.
        Assert.ExpectedError('Block Movement');
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure ClearingDestinationLocationClearsDestinationContext()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Clearing destination location clears destination context.
        Initialize();

        // [GIVEN] A reclassification with a destination location, bin, and zone.
        CreateTransfer(ItemJournalLine, DestinationBin, 1);

        // [WHEN] Clear the destination location.
        ItemJournalLine.Validate("New Location Code", '');

        // [THEN] Verify destination bin and zone are both cleared.
        ItemJournalLine.TestField("New Bin Code", '');
        ItemJournalLine.TestField("New Zone Code", '');
    end;

    [Test]
    procedure ChangingDestinationZoneClearsDestinationBin()
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Changing destination zone clears destination bin.
        Initialize();

        // [GIVEN] A reclassification with an enabled destination bin and another enabled zone.
        SetZoneEnabled(DisabledBin, true);
        CreateTransfer(ItemJournalLine, DestinationBin, 1);

        // [WHEN] Change the destination zone.
        ItemJournalLine.Validate("New Zone Code", DisabledBin."Zone Code");

        // [THEN] Verify the old destination bin is cleared.
        ItemJournalLine.TestField("New Bin Code", '');
    end;

    [Test]
    procedure PhysicalJournalSerialShortageRetainsIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] Physical Journal Serial Shortage Retains Identity.
        Initialize();

        // [GIVEN] One tracked unit in an enabled bin and a physical inventory journal count of zero.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalJournal(ItemJournalLine);
        ItemJournalLine.TestField("Qty. (Calculated)", 1);
        SetCount(ItemJournalLine, 0);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked physical count.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the tracked decrease in both ledgers, physical count history, and no reconciliation remainder.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.RecordIsNotEmpty(PhysicalEntry);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure PhysicalJournalLotShortageRetainsIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] Physical Journal Lot Shortage Retains Identity.
        Initialize();

        // [GIVEN] One tracked unit in an enabled bin and a physical inventory journal count of zero.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalJournal(ItemJournalLine);
        ItemJournalLine.TestField("Qty. (Calculated)", 1);
        SetCount(ItemJournalLine, 0);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked physical count.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the tracked decrease in both ledgers, physical count history, and no reconciliation remainder.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.RecordIsNotEmpty(PhysicalEntry);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure PhysicalJournalPackageShortageRetainsIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] Physical Journal Package Shortage Retains Identity.
        Initialize();

        // [GIVEN] One tracked unit in an enabled bin and a physical inventory journal count of zero.
        SetItemTracking(TempItemTrackingSetup, false, false, true);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalJournal(ItemJournalLine);
        ItemJournalLine.TestField("Qty. (Calculated)", 1);
        SetCount(ItemJournalLine, 0);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked physical count.
        PostJournal(ItemJournalLine);

        // [THEN] Verify the tracked decrease in both ledgers, physical count history, and no reconciliation remainder.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        Assert.RecordIsNotEmpty(PhysicalEntry);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure InventoryReceiptSerialTracking()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [SCENARIO 348232] Inventory Receipt Serial Tracking.
        Initialize();

        // [GIVEN] A tracked item and a one-unit inventory document for an enabled bin.
        SetItemTracking(TempItemTrackingSetup, true, false, false);

        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 1);
        LibraryItemTracking.CreateItemReceiptItemTracking(ReservationEntry, InvtDocumentLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked inventory document.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify exact tracked quantity and identity in the item and warehouse ledgers.
        VerifyInventory(1, 1, 0);
        VerifyLastTracking(TempItemTrackingSetup, 1);
    end;

    [Test]
    procedure InventoryReceiptLotTracking()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [SCENARIO 348232] Inventory Receipt Lot Tracking.
        Initialize();

        // [GIVEN] A tracked item and a one-unit inventory document for an enabled bin.
        SetItemTracking(TempItemTrackingSetup, false, true, false);

        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 1);
        LibraryItemTracking.CreateItemReceiptItemTracking(ReservationEntry, InvtDocumentLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked inventory document.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify exact tracked quantity and identity in the item and warehouse ledgers.
        VerifyInventory(1, 1, 0);
        VerifyLastTracking(TempItemTrackingSetup, 1);
    end;

    [Test]
    procedure InventoryReceiptPackageTracking()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [SCENARIO 348232] Inventory Receipt Package Tracking.
        Initialize();

        // [GIVEN] A tracked item and a one-unit inventory document for an enabled bin.
        SetItemTracking(TempItemTrackingSetup, false, false, true);

        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Receipt, 1);
        LibraryItemTracking.CreateItemReceiptItemTracking(ReservationEntry, InvtDocumentLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked inventory document.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify exact tracked quantity and identity in the item and warehouse ledgers.
        VerifyInventory(1, 1, 0);
        VerifyLastTracking(TempItemTrackingSetup, 1);
    end;

    [Test]
    procedure InventoryShipmentSerialTracking()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [SCENARIO 348232] Inventory Shipment Serial Tracking.
        Initialize();

        // [GIVEN] A tracked item and a one-unit inventory document for an enabled bin containing one tracked unit.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 1);
        LibraryItemTracking.CreateItemReceiptItemTracking(ReservationEntry, InvtDocumentLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked inventory document.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify exact tracked quantity and identity in the item and warehouse ledgers.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
    end;

    [Test]
    procedure InventoryShipmentLotTracking()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [SCENARIO 348232] Inventory Shipment Lot Tracking.
        Initialize();

        // [GIVEN] A tracked item and a one-unit inventory document for an enabled bin containing one tracked unit.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 1);
        LibraryItemTracking.CreateItemReceiptItemTracking(ReservationEntry, InvtDocumentLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked inventory document.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify exact tracked quantity and identity in the item and warehouse ledgers.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
    end;

    [Test]
    procedure InventoryShipmentPackageTracking()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [SCENARIO 348232] Inventory Shipment Package Tracking.
        Initialize();

        // [GIVEN] A tracked item and a one-unit inventory document for an enabled bin containing one tracked unit.
        SetItemTracking(TempItemTrackingSetup, false, false, true);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, "Invt. Doc. Document Type"::Shipment, 1);
        LibraryItemTracking.CreateItemReceiptItemTracking(ReservationEntry, InvtDocumentLine, TempItemTrackingSetup, 1);

        // [WHEN] Post the tracked inventory document.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Verify exact tracked quantity and identity in the item and warehouse ledgers.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderSerialShortageRetainsIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Recording: Record "Phys. Invt. Record Header";
        RecordingLine: Record "Phys. Invt. Record Line";
        PostedRecording: Record "Pstd. Phys. Invt. Record Line";
    begin
        // [SCENARIO 348232] Physical Order Serial Shortage Retains Identity.
        Initialize();

        // [GIVEN] One tracked unit and a physical inventory order recording that counts that identity as zero.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 1);
        PhysInvtOrderLine.TestField("Use Item Tracking", true);
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, PhysInvtOrderHeader."No.");
        LibraryInventory.CreatePhysInvtRecordLine(RecordingLine, PhysInvtOrderLine, Recording."Recording No.", 0);
        RecordingLine.Validate("Location Code", PhysInvtOrderLine."Location Code");
        RecordingLine.Validate("Bin Code", PhysInvtOrderLine."Bin Code");
        RecordingLine.Validate("Serial No.", TempItemTrackingSetup."Serial No.");
        RecordingLine.Validate("Lot No.", TempItemTrackingSetup."Lot No.");
        RecordingLine.Validate("Package No.", TempItemTrackingSetup."Package No.");
        RecordingLine.Validate(Quantity, 0);
        RecordingLine.Modify(true);

        // [WHEN] Finish the recording and order, then post the physical inventory order.
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", Recording);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify the tracked decrease and exact Tracking identity, bin, and zone in the posted recording.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
        PostedRecording.Get(PhysInvtOrderHeader."Posting No.", Recording."Recording No.", RecordingLine."Line No.");
        PostedRecording.TestField("Item No.", Item."No.");
        PostedRecording.TestField("Zone Code", EnabledBin."Zone Code");
        PostedRecording.TestField("Bin Code", EnabledBin.Code);
        PostedRecording.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        PostedRecording.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        PostedRecording.TestField("Package No.", TempItemTrackingSetup."Package No.");
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderLotShortageRetainsIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Recording: Record "Phys. Invt. Record Header";
        RecordingLine: Record "Phys. Invt. Record Line";
        PostedRecording: Record "Pstd. Phys. Invt. Record Line";
    begin
        // [SCENARIO 348232] Physical Order Lot Shortage Retains Identity.
        Initialize();

        // [GIVEN] One tracked unit and a physical inventory order recording that counts that identity as zero.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 1);
        PhysInvtOrderLine.TestField("Use Item Tracking", true);
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, PhysInvtOrderHeader."No.");
        LibraryInventory.CreatePhysInvtRecordLine(RecordingLine, PhysInvtOrderLine, Recording."Recording No.", 0);
        RecordingLine.Validate("Location Code", PhysInvtOrderLine."Location Code");
        RecordingLine.Validate("Bin Code", PhysInvtOrderLine."Bin Code");
        RecordingLine.Validate("Serial No.", TempItemTrackingSetup."Serial No.");
        RecordingLine.Validate("Lot No.", TempItemTrackingSetup."Lot No.");
        RecordingLine.Validate("Package No.", TempItemTrackingSetup."Package No.");
        RecordingLine.Modify(true);

        // [WHEN] Finish the recording and order, then post the physical inventory order.
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", Recording);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify the tracked decrease and exact Tracking identity, bin, and zone in the posted recording.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
        PostedRecording.Get(PhysInvtOrderHeader."Posting No.", Recording."Recording No.", RecordingLine."Line No.");
        PostedRecording.TestField("Item No.", Item."No.");
        PostedRecording.TestField("Zone Code", EnabledBin."Zone Code");
        PostedRecording.TestField("Bin Code", EnabledBin.Code);
        PostedRecording.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        PostedRecording.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        PostedRecording.TestField("Package No.", TempItemTrackingSetup."Package No.");
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PhysicalOrderPackageShortageRetainsIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Recording: Record "Phys. Invt. Record Header";
        RecordingLine: Record "Phys. Invt. Record Line";
        PostedRecording: Record "Pstd. Phys. Invt. Record Line";
    begin
        // [SCENARIO 348232] Physical Order Package Shortage Retains Identity.
        Initialize();

        // [GIVEN] One tracked unit and a physical inventory order recording that counts that identity as zero.
        SetItemTracking(TempItemTrackingSetup, false, false, true);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", 1);
        PhysInvtOrderLine.TestField("Use Item Tracking", true);
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, PhysInvtOrderHeader."No.");
        LibraryInventory.CreatePhysInvtRecordLine(RecordingLine, PhysInvtOrderLine, Recording."Recording No.", 0);
        RecordingLine.Validate("Location Code", PhysInvtOrderLine."Location Code");
        RecordingLine.Validate("Bin Code", PhysInvtOrderLine."Bin Code");
        RecordingLine.Validate("Serial No.", TempItemTrackingSetup."Serial No.");
        RecordingLine.Validate("Lot No.", TempItemTrackingSetup."Lot No.");
        RecordingLine.Validate("Package No.", TempItemTrackingSetup."Package No.");
        RecordingLine.Modify(true);

        // [WHEN] Finish the recording and order, then post the physical inventory order.
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", Recording);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Post", PhysInvtOrderHeader);

        // [THEN] Verify the tracked decrease and exact Tracking identity, bin, and zone in the posted recording.
        VerifyInventory(0, 0, 0);
        VerifyLastTracking(TempItemTrackingSetup, -1);
        PostedRecording.Get(PhysInvtOrderHeader."Posting No.", Recording."Recording No.", RecordingLine."Line No.");
        PostedRecording.TestField("Item No.", Item."No.");
        PostedRecording.TestField("Zone Code", EnabledBin."Zone Code");
        PostedRecording.TestField("Bin Code", EnabledBin.Code);
        PostedRecording.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        PostedRecording.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        PostedRecording.TestField("Package No.", TempItemTrackingSetup."Package No.");
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure DeletingFinishedOrderReleasesShortage()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
    begin
        // [SCENARIO 348232] Deleting finished order releases shortage.
        Initialize();

        // [GIVEN] A finished order protecting a two-unit shortage.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);
        Assert.AreEqual(8, AvailableQuantity(), 'The finished order must protect its shortage.');

        // [WHEN] Reopen the order and its recording, then delete the unposted order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Reopen", PhysInvtOrderHeader);
        PhysInvtRecordHeader.SetRange("Order No.", PhysInvtOrderHeader."No.");
        PhysInvtRecordHeader.FindFirst();
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Reopen", PhysInvtRecordHeader);
        PhysInvtOrderHeader.Delete(true);
        Assert.IsFalse(PhysInvtOrderHeader.Get(PhysInvtOrderLine."Document No."), 'The unposted order must be deleted.');

        // [THEN] Verify all ten physical units become available again.
        Assert.AreEqual(10, AvailableQuantity(), 'Deleting an unposted order must not leave a stale shortage.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure PositiveOrderDifferenceDoesNotIncreaseAvailability()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Positive order difference does not increase availability.
        Initialize();

        // [GIVEN] Ten units and a physical order recording that counts twelve.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 12);

        // [WHEN] Finish, but do not post, the physical order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] Verify the unposted increase does not add available stock.
        Assert.AreEqual(10, AvailableQuantity(), 'A finished increase must not be available until posted.');
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure ZeroOrderDifferenceDoesNotReduceAvailability()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // [SCENARIO 348232] Zero order difference does not reduce availability.
        Initialize();

        // [GIVEN] Ten units and a physical order recording that counts ten.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 10);

        // [WHEN] Finish the zero-difference physical order.
        Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] Verify availability remains ten units.
        Assert.AreEqual(10, AvailableQuantity(), 'A finished zero difference must not reduce availability.');
    end;

    [Test]
    procedure MultiplePendingCountsAreAggregated()
    var
        FirstLine: Record "Item Journal Line";
        SecondLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Multiple pending counts are aggregated.
        Initialize();

        // [GIVEN] Ten units and physical inventory calculations in two separate batches.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalJournal(FirstLine);
        SetCount(FirstLine, 8);
        CalculatePhysicalJournal(SecondLine);

        // [WHEN] Record a second shortage alongside the first and then remove the first.
        SetCount(SecondLine, 7);

        // [THEN] Verify aggregate shortages and release of only the deleted shortage.
        Assert.AreEqual(5, AvailableQuantity(), 'Pending shortages from separate batches must be aggregated.');
        FirstLine.Delete(true);
        Assert.AreEqual(7, AvailableQuantity(), 'Removing one shortage must preserve the other.');
    end;

    [Test]
    [HandlerFunctions('SelectCountingItem,CalculateCountingPeriodRequestPageHandler')]
    procedure CountingPeriodCalculationRetainsAuthorizedBinContext()
    var
        CountingPeriod: Record "Phys. Invt. Counting Period";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
        DisabledLine: Record "Item Journal Line";
        PhysicalEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] Cycle counting uses authorized physical bin stock and preserves its counting period.
        Initialize();

        // [GIVEN] A cycle-counted item with stock in enabled and disabled zones.
        LibraryInventory.CreatePhysicalInventoryCountingPeriod(CountingPeriod);
        Item.Validate("Phys Invt Counting Period Code", CountingPeriod.Code);
        Item.Modify(true);
        SeedStock(EnabledBin, 10);
        SeedStock(DisabledBin, 3);
        CreateBatch(ItemJournalBatch, "Item Journal Template Type"::"Phys. Inventory");
        ItemJournalLine."Journal Template Name" := ItemJournalBatch."Journal Template Name";
        ItemJournalLine."Journal Batch Name" := ItemJournalBatch.Name;
        CountingDocumentNo := LibraryUtility.GenerateGUID();
        Commit();

        // [WHEN] Run the Calculate Counting Period workflow and select this item.
        LibraryInventory.CalculateCountingPeriod(ItemJournalLine);

        // [THEN] Only the enabled operational bin is counted and the period follows the posted history.
        ItemJournalLine.SetRange("Journal Template Name", ItemJournalBatch."Journal Template Name");
        ItemJournalLine.SetRange("Journal Batch Name", ItemJournalBatch.Name);
        ItemJournalLine.SetRange("Item No.", Item."No.");
        ItemJournalLine.SetRange("Bin Code", EnabledBin.Code);
        ItemJournalLine.FindFirst();
        ItemJournalLine.TestField("Qty. (Calculated)", 10);
        ItemJournalLine.TestField("Zone Code", EnabledBin."Zone Code");
        ItemJournalLine.TestField("Phys Invt Counting Period Code", CountingPeriod.Code);
        DisabledLine.SetRange("Journal Template Name", ItemJournalLine."Journal Template Name");
        DisabledLine.SetRange("Journal Batch Name", ItemJournalLine."Journal Batch Name");
        DisabledLine.SetRange("Bin Code", DisabledBin.Code);
        Assert.RecordIsEmpty(DisabledLine);
        SetCount(ItemJournalLine, 8);
        PostJournal(ItemJournalLine);
        PhysicalEntry.SetRange("Item No.", Item."No.");
        PhysicalEntry.FindLast();
        PhysicalEntry.TestField("Phys Invt Counting Period Code", CountingPeriod.Code);
    end;

    [Test]
    procedure DirectedZoneAuthorizationIsEditable()
    var
        Zone: Record Zone;
        Zones: TestPage Zones;
    begin
        // [SCENARIO 348232] A directed-location zone exposes editable authorization on the Zones page.
        Initialize();

        // [GIVEN] A zone at a directed location that does not yet allow direct journals.
        Zone.Get(Location.Code, DisabledBin."Zone Code");

        // [WHEN] Enable the zone through the standard setup page.
        Zones.OpenEdit();
        Zones.GoToRecord(Zone);
        Assert.IsTrue(Zones."Allow Item Journal".Visible(), 'The authorization must be visible.');
        Assert.IsTrue(Zones."Allow Item Journal".Editable(), 'Directed-zone authorization must be editable.');
        Zones."Allow Item Journal".SetValue(true);
        Zones.Close();

        // [THEN] The authorization is saved on this zone only.
        Zone.Get(Location.Code, DisabledBin."Zone Code");
        Zone.TestField("Allow Item Journal", true);
        Zone.Get(Location.Code, EnabledBin."Zone Code");
        Zone.TestField("Allow Item Journal", true);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure RecordingFinishRechecksAuthorization()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [SCENARIO 348232] Finishing a recording rechecks zone authorization changed after entry.
        Initialize();

        // [GIVEN] An entered recording whose bin zone is disabled before finishing.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
        LibraryInventory.CreatePhysInvtRecordLine(
            PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", 8);
        PhysInvtRecordLine.Validate("Location Code", Location.Code);
        PhysInvtRecordLine.Validate("Bin Code", EnabledBin.Code);
        PhysInvtRecordLine.Modify(true);
        SetZoneEnabled(EnabledBin, false);
        Commit();

        // [WHEN] Finish the recording.
        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", PhysInvtRecordHeader);

        // [THEN] Authorization fails without finishing the recording or changing stock.
        Assert.ExpectedError('Allow Item Journal');
        PhysInvtRecordHeader.Get(PhysInvtRecordHeader."Order No.", PhysInvtRecordHeader."Recording No.");
        PhysInvtRecordHeader.TestField(Status, PhysInvtRecordHeader.Status::Open);
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    [HandlerFunctions('CalculateOrderBinsRequestPageHandler')]
    procedure ImportedDisabledOrderBinCannotFinish()
    var
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [SCENARIO 348232] Importing a disabled bin cannot bypass physical order authorization.
        Initialize();

        // [GIVEN] Matching order and recording bins imported without field validation.
        SeedStock(EnabledBin, 10);
        CalculatePhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, '');
        RecordPhysicalOrder(PhysInvtOrderHeader, PhysInvtOrderLine, 8);
        PhysInvtOrderLine."Bin Code" := DisabledBin.Code;
        PhysInvtOrderLine."Zone Code" := DisabledBin."Zone Code";
        PhysInvtOrderLine.Modify();
        PhysInvtRecordLine.SetRange("Order No.", PhysInvtOrderHeader."No.");
        PhysInvtRecordLine.SetRange("Order Line No.", PhysInvtOrderLine."Line No.");
        PhysInvtRecordLine.FindFirst();
        PhysInvtRecordLine."Bin Code" := DisabledBin.Code;
        PhysInvtRecordLine."Zone Code" := DisabledBin."Zone Code";
        PhysInvtRecordLine.Modify();
        Commit();

        // [WHEN] Finish the imported physical order.
        asserterror Codeunit.Run(Codeunit::"Phys. Invt. Order-Finish", PhysInvtOrderHeader);

        // [THEN] The disabled zone is rejected without changing either ledger.
        Assert.ExpectedError('Allow Item Journal');
        PhysInvtOrderHeader.Get(PhysInvtOrderHeader."No.");
        PhysInvtOrderHeader.TestField(Status, PhysInvtOrderHeader.Status::Open);
        VerifyInventory(10, 10, 0);
    end;

    [Test]
    procedure AlternativeUnitReclassificationPreservesBothBins()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Reclassification preserves alternative and base quantities on both bins.
        Initialize();

        // [GIVEN] Four alternative units containing five base units each and a transfer of two of those units.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 4, ItemUnitOfMeasure.Code);
        CreateTransfer(ItemJournalLine, DestinationBin, 2);
        ItemJournalLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        ItemJournalLine.Validate(Quantity, 2);
        ItemJournalLine.Modify(true);

        // [WHEN] Post the alternative-unit reclassification.
        PostJournal(ItemJournalLine);

        // [THEN] Net inventory is unchanged, and each warehouse side records two units and ten base units.
        VerifyInventory(20, 10, 10);
        VerifyLastWarehouseEntry(EnabledBin, -2, -10, ItemUnitOfMeasure.Code, 5);
        VerifyLastWarehouseEntry(DestinationBin, 2, 10, ItemUnitOfMeasure.Code, 5);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure InventoryReceiptPreservesAlternativeUnit()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        InvtReceiptLine: Record "Invt. Receipt Line";
    begin
        // [SCENARIO 348232] An inventory receipt retains its alternative unit in the operational warehouse entry.
        Initialize();

        // [GIVEN] A receipt for two units containing five base units each.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, InvtDocumentHeader."Document Type"::Receipt, 2);
        InvtDocumentLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        InvtDocumentLine.Validate(Quantity, 2);
        InvtDocumentLine.Modify(true);

        // [WHEN] Post the receipt.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Ten base units are received and the posted document retains the alternative unit and zone.
        VerifyInventory(10, 10, 0);
        VerifyLastWarehouseEntry(EnabledBin, 2, 10, ItemUnitOfMeasure.Code, 5);
        InvtReceiptLine.Get(InvtDocumentHeader."Posting No.", InvtDocumentLine."Line No.");
        InvtReceiptLine.TestField("Item No.", Item."No.");
        InvtReceiptLine.TestField("Unit of Measure Code", ItemUnitOfMeasure.Code);
        InvtReceiptLine.TestField("Zone Code", EnabledBin."Zone Code");
    end;

    [Test]
    procedure InventoryShipmentPreservesAlternativeUnit()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        InvtDocumentHeader: Record "Invt. Document Header";
        InvtDocumentLine: Record "Invt. Document Line";
        InvtShipmentLine: Record "Invt. Shipment Line";
    begin
        // [SCENARIO 348232] An inventory shipment retains its negative alternative-unit warehouse quantity.
        Initialize();

        // [GIVEN] Four alternative units containing five base units each and a shipment for two of those units.
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 5);
        SeedStock(EnabledBin, 4, ItemUnitOfMeasure.Code);
        CreateInventoryDocument(InvtDocumentHeader, InvtDocumentLine, InvtDocumentHeader."Document Type"::Shipment, 2);
        InvtDocumentLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        InvtDocumentLine.Validate(Quantity, 2);
        InvtDocumentLine.Modify(true);

        // [WHEN] Post the shipment.
        LibraryInventory.PostInvtDocument(InvtDocumentHeader);

        // [THEN] Ten base units remain and the warehouse entry records minus two alternative units.
        VerifyInventory(10, 10, 0);
        VerifyLastWarehouseEntry(EnabledBin, -2, -10, ItemUnitOfMeasure.Code, 5);
        InvtShipmentLine.Get(InvtDocumentHeader."Posting No.", InvtDocumentLine."Line No.");
        InvtShipmentLine.TestField("Item No.", Item."No.");
        InvtShipmentLine.TestField("Unit of Measure Code", ItemUnitOfMeasure.Code);
        InvtShipmentLine.TestField("Zone Code", EnabledBin."Zone Code");
    end;

    [Test]
    procedure MissingSerialTrackingCannotPost()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO 348232] Direct posting does not bypass mandatory serial tracking.
        Initialize();

        // [GIVEN] A serial-tracked item on a journal line with no tracking assignment.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        CreateJournalLine(
            ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 1, EnabledBin.Code);
        Commit();

        // [WHEN] Attempt to post without a serial number.
        asserterror PostJournal(ItemJournalLine);

        // [THEN] Mandatory tracking fails without any ledger quantity effects.
        Assert.ExpectedError(StrSubstNo(SerialNoRequiredErr, Item."No."));
        VerifyInventory(0, 0, 0);
    end;

    [Test]
    procedure LotTrackedPhysicalIncreasePreservesIdentity()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
        PhysInventoryLedgerEntry: Record "Phys. Inventory Ledger Entry";
    begin
        // [SCENARIO 348232] A tracked physical count increase preserves lot identity and standard count history.
        Initialize();

        // [GIVEN] Ten units in one lot and a count of twelve with a tracked increase of two.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        PostTrackedStock(TempItemTrackingSetup, 10);
        CalculatePhysicalJournal(ItemJournalLine);
        SetCount(ItemJournalLine, 12);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, 2);

        // [WHEN] Post the positive tracked difference.
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers contain twelve, the increase retains its lot, and count history records the count.
        VerifyInventory(12, 12, 0);
        VerifyLastTracking(TempItemTrackingSetup, 2);
        PhysInventoryLedgerEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysInventoryLedgerEntry.Count(), 'The lot count must create exactly one history entry.');
        PhysInventoryLedgerEntry.FindFirst();
        PhysInventoryLedgerEntry.TestField("Qty. (Calculated)", 10);
        PhysInventoryLedgerEntry.TestField("Qty. (Phys. Inventory)", 12);
        VerifyNoAdjustmentRemains();
    end;

    [Test]
    procedure SerialTrackedZeroCountDoesNotCreateQuantityEntries()
    var
        TempItemTrackingSetup: Record "Item Tracking Setup";
        ItemJournalLine: Record "Item Journal Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        WarehouseEntry: Record "Warehouse Entry";
        PhysInventoryLedgerEntry: Record "Phys. Inventory Ledger Entry";
        ItemEntryCount: Integer;
        WarehouseEntryCount: Integer;
    begin
        // [SCENARIO 348232] A tracked zero-difference count records history without additional quantity entries.
        Initialize();

        // [GIVEN] One serial-tracked unit and a physical inventory count of one.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        PostTrackedStock(TempItemTrackingSetup, 1);
        CalculatePhysicalJournal(ItemJournalLine);
        SetCount(ItemJournalLine, 1);
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Item No.", Item."No.");
        ItemEntryCount := ItemLedgerEntry.Count();
        WarehouseEntryCount := WarehouseEntry.Count();

        // [WHEN] Post the zero-difference count.
        PostJournal(ItemJournalLine);

        // [THEN] The serial remains in stock, both quantity-entry counts are unchanged, and count history exists.
        VerifyInventory(1, 1, 0);
        Assert.AreEqual(ItemEntryCount, ItemLedgerEntry.Count(), 'Zero difference must not create item quantity entries.');
        Assert.AreEqual(WarehouseEntryCount, WarehouseEntry.Count(), 'Zero difference must not create warehouse quantity entries.');
        PhysInventoryLedgerEntry.SetRange("Item No.", Item."No.");
        Assert.AreEqual(1, PhysInventoryLedgerEntry.Count(), 'Zero difference must still create physical count history.');
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"SCM Zone Item Journal");
        LibrarySetupStorage.Restore();
        if not IsInitialized then begin
            LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"SCM Zone Item Journal");
            LibraryERMCountryData.CreateVATData();
            LibraryERMCountryData.UpdateGeneralPostingSetup();
            InitializeNoSeries();
            LibrarySetupStorage.Save(Database::"Inventory Setup");
            LibrarySetupStorage.Save(Database::"Warehouse Setup");
            IsInitialized := true;
            Commit();
            LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"SCM Zone Item Journal");
        end;

        CreateScenario();
    end;

    local procedure InitializeNoSeries()
    var
        InventorySetup: Record "Inventory Setup";
        WarehouseSetup: Record "Warehouse Setup";
    begin
        LibraryWarehouse.NoSeriesSetup(WarehouseSetup);
        InventorySetup.Get();
        InventorySetup."Invt. Receipt Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup."Posted Invt. Receipt Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup."Invt. Shipment Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup."Posted Invt. Shipment Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup."Phys. Invt. Order Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup."Posted Phys. Invt. Order Nos." := LibraryUtility.GetGlobalNoSeriesCode();
        InventorySetup.Modify(true);
    end;

    local procedure CreateScenario()
    var
        Employee: Record "Warehouse Employee";
        Zone: Record Zone;
        BinTypeCode: Code[10];
    begin
        Clear(Location);
        Clear(EnabledBin);
        Clear(DisabledBin);
        Clear(DestinationBin);
        Clear(Item);
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        LibraryWarehouse.CreateWarehouseEmployee(Employee, Location.Code, false);
        Location.Validate("Bin Capacity Policy", Location."Bin Capacity Policy"::"Never Check Capacity");
        Location.Modify(true);
        BinTypeCode := LibraryWarehouse.SelectBinType(false, false, true, true);
        LibraryWarehouse.CreateZone(Zone, 'ZONE-ON', Location.Code, BinTypeCode, '', '', 1000, false);
        Zone.Validate("Allow Item Journal", true);
        Zone.Modify(true);
        LibraryWarehouse.CreateBin(EnabledBin, Location.Code, 'BIN-01', Zone.Code, BinTypeCode);
        LibraryWarehouse.CreateBin(DestinationBin, Location.Code, 'BIN-03', Zone.Code, BinTypeCode);
        Clear(Zone);
        LibraryWarehouse.CreateZone(Zone, 'ZONE-OFF', Location.Code, BinTypeCode, '', '', 900, false);
        LibraryWarehouse.CreateBin(DisabledBin, Location.Code, 'BIN-02', Zone.Code, BinTypeCode);
        LibraryInventory.CreateItem(Item);
        CreateMissingGeneralPostingSetups();
    end;

    local procedure SetZoneEnabled(Bin: Record Bin; Enabled: Boolean)
    var
        Zone: Record Zone;
    begin
        Zone.Get(Bin."Location Code", Bin."Zone Code");
        Zone.Validate("Allow Item Journal", Enabled);
        Zone.Modify(true);
    end;

    // Localizations can post physical inventory differences with dedicated business posting groups.
    local procedure CreateMissingGeneralPostingSetups()
    var
        GenBusinessPostingGroup: Record "Gen. Business Posting Group";
        GeneralPostingSetup: Record "General Posting Setup";
        SourceGeneralPostingSetup: Record "General Posting Setup";
    begin
        SourceGeneralPostingSetup.SetRange("Gen. Prod. Posting Group", Item."Gen. Prod. Posting Group");
        SourceGeneralPostingSetup.SetFilter("Inventory Adjmt. Account", '<>%1', '');
        if not SourceGeneralPostingSetup.FindFirst() then
            exit;

        if GenBusinessPostingGroup.FindSet() then
            repeat
                if not GeneralPostingSetup.Get(GenBusinessPostingGroup.Code, Item."Gen. Prod. Posting Group") then begin
                    GeneralPostingSetup := SourceGeneralPostingSetup;
                    GeneralPostingSetup."Gen. Bus. Posting Group" := GenBusinessPostingGroup.Code;
                    GeneralPostingSetup.Insert();
                end;
            until GenBusinessPostingGroup.Next() = 0;
    end;

    local procedure CreateBatch(var Batch: Record "Item Journal Batch"; TemplateType: Enum "Item Journal Template Type")
    var
        ItemJournalTemplate: Record "Item Journal Template";
    begin
        LibraryInventory.CreateItemJournalTemplateByType(ItemJournalTemplate, TemplateType);
        LibraryInventory.CreateItemJournalBatch(Batch, ItemJournalTemplate.Name);
    end;

    local procedure CreateJournalLine(var Line: Record "Item Journal Line"; TemplateType: Enum "Item Journal Template Type"; EntryType: Enum "Item Ledger Entry Type"; Quantity: Decimal; BinCode: Code[20])
    var
        Batch: Record "Item Journal Batch";
    begin
        Clear(Line);
        CreateBatch(Batch, TemplateType);
        LibraryInventory.CreateItemJournalLine(Line, Batch."Journal Template Name", Batch.Name, EntryType, Item."No.", 0);
        Line.Validate("Posting Date", WorkDate());
        Line.Validate("Document No.", LibraryUtility.GenerateGUID());
        Line.Validate("Location Code", Location.Code);
        if BinCode <> '' then
            Line.Validate("Bin Code", BinCode);
        Line.Validate(Quantity, Quantity);
        Line.Modify(true);
    end;

    local procedure PostJournal(Line: Record "Item Journal Line")
    begin
        LibraryInventory.PostItemJournalLine(Line."Journal Template Name", Line."Journal Batch Name");
    end;

    local procedure SeedStock(Bin: Record Bin; Quantity: Decimal)
    begin
        SeedStock(Bin, Quantity, Item."Base Unit of Measure");
    end;

    local procedure SeedStock(Bin: Record Bin; Quantity: Decimal; UnitOfMeasureCode: Code[10])
    var
        WarehouseJournalTemplate: Record "Warehouse Journal Template";
        Batch: Record "Warehouse Journal Batch";
        Line: Record "Warehouse Journal Line";
        ItemBatch: Record "Item Journal Batch";
        AdjustmentLine: Record "Item Journal Line";
    begin
        LibraryWarehouse.SelectWhseJournalTemplateName(WarehouseJournalTemplate, WarehouseJournalTemplate.Type::Item);
        LibraryWarehouse.CreateWhseJournalBatch(Batch, WarehouseJournalTemplate.Name, Bin."Location Code");
        LibraryWarehouse.CreateWhseJournalLine(
            Line, WarehouseJournalTemplate.Name, Batch.Name, Bin."Location Code", Bin."Zone Code", Bin.Code,
            Line."Entry Type"::"Positive Adjmt.", Item."No.", Quantity);
        if Line."Unit of Measure Code" <> UnitOfMeasureCode then begin
            Line.Validate("Unit of Measure Code", UnitOfMeasureCode);
            Line.Validate(Quantity, Quantity);
            Line.Modify(true);
        end;
        LibraryWarehouse.RegisterWhseJournalLine(WarehouseJournalTemplate.Name, Batch.Name, Bin."Location Code", true);
        CreateWarehouseAdjustmentBatch(ItemBatch);
        LibraryWarehouse.CalculateWhseAdjustment(Item, ItemBatch);
        AdjustmentLine.SetRange("Journal Template Name", ItemBatch."Journal Template Name");
        AdjustmentLine.SetRange("Journal Batch Name", ItemBatch.Name);
        Assert.RecordIsNotEmpty(AdjustmentLine);
        AdjustmentLine.FindFirst();
        AdjustmentLine.TestField("Warehouse Adjustment", true);
        AdjustmentLine.TestField("Bin Code", '');
        PostJournal(AdjustmentLine);
    end;

    local procedure CreateWarehouseAdjustmentBatch(var ItemJournalBatch: Record "Item Journal Batch")
    begin
        CreateBatch(ItemJournalBatch, "Item Journal Template Type"::Item);
        ItemJournalBatch.Validate("No. Series", LibraryERM.CreateNoSeriesCode());
        ItemJournalBatch.Modify(true);
    end;

    local procedure CreateTransfer(var Line: Record "Item Journal Line"; NewBin: Record Bin; Quantity: Decimal)
    begin
        CreateJournalLine(Line, "Item Journal Template Type"::Transfer, "Item Ledger Entry Type"::Transfer, Quantity, EnabledBin.Code);
        Line.Validate("New Location Code", NewBin."Location Code");
        Line.Validate("New Bin Code", NewBin.Code);
        Line.Modify(true);
    end;

    local procedure CreateOtherDirectedLocation(var NewLocation: Record Location; var NewBin: Record Bin)
    var
        Employee: Record "Warehouse Employee";
        Zone: Record Zone;
        BinTypeCode: Code[10];
    begin
        LibraryWarehouse.CreateFullWMSLocation(NewLocation, 2);
        LibraryWarehouse.CreateWarehouseEmployee(Employee, NewLocation.Code, false);
        BinTypeCode := LibraryWarehouse.SelectBinType(false, false, true, true);
        LibraryWarehouse.CreateZone(Zone, 'ZONE-ON', NewLocation.Code, BinTypeCode, '', '', 1000, false);
        Zone.Validate("Allow Item Journal", true);
        Zone.Modify(true);
        LibraryWarehouse.CreateBin(NewBin, NewLocation.Code, 'BIN-01', Zone.Code, BinTypeCode);
    end;

    local procedure LedgerQuantity(LocationCode: Code[10]): Decimal
    var
        Entry: Record "Item Ledger Entry";
    begin
        Entry.SetRange("Item No.", Item."No.");
        Entry.SetRange("Location Code", LocationCode);
        Entry.CalcSums(Quantity);
        exit(Entry.Quantity);
    end;

    local procedure BinQuantity(Bin: Record Bin): Decimal
    var
        Entry: Record "Warehouse Entry";
    begin
        Entry.SetRange("Item No.", Item."No.");
        Entry.SetRange("Location Code", Bin."Location Code");
        Entry.SetRange("Bin Code", Bin.Code);
        Entry.CalcSums("Qty. (Base)");
        exit(Entry."Qty. (Base)");
    end;

    local procedure VerifyInventory(ExpectedInventory: Decimal; ExpectedSource: Decimal; ExpectedDestination: Decimal)
    begin
        Assert.AreEqual(ExpectedInventory, LedgerQuantity(Location.Code), 'Location item ledger quantity.');
        Assert.AreEqual(ExpectedSource, BinQuantity(EnabledBin), 'Source warehouse quantity.');
        Assert.AreEqual(ExpectedDestination, BinQuantity(DestinationBin), 'Destination warehouse quantity.');
    end;

    local procedure VerifyLastWarehouseEntry(Bin: Record Bin; Quantity: Decimal; BaseQuantity: Decimal; UnitOfMeasureCode: Code[10]; QuantityPerUnit: Decimal)
    var
        Entry: Record "Warehouse Entry";
    begin
        Entry.SetRange("Item No.", Item."No.");
        Entry.SetRange("Location Code", Bin."Location Code");
        Entry.SetRange("Bin Code", Bin.Code);
        Entry.FindLast();
        Entry.TestField("Zone Code", Bin."Zone Code");
        Entry.TestField(Quantity, Quantity);
        Entry.TestField("Qty. (Base)", BaseQuantity);
        Entry.TestField("Unit of Measure Code", UnitOfMeasureCode);
        Entry.TestField("Qty. per Unit of Measure", QuantityPerUnit);
    end;

    local procedure VerifyNoAdjustmentRemains()
    var
        Batch: Record "Item Journal Batch";
        Line: Record "Item Journal Line";
    begin
        CreateWarehouseAdjustmentBatch(Batch);
        LibraryWarehouse.CalculateWhseAdjustment(Item, Batch);
        Line.SetRange("Journal Template Name", Batch."Journal Template Name");
        Line.SetRange("Journal Batch Name", Batch.Name);
        Assert.RecordIsEmpty(Line);
    end;

    local procedure AvailableQuantity(): Decimal
    var
        BinContent: Record "Bin Content";
    begin
        BinContent.Get(Location.Code, EnabledBin.Code, Item."No.", '', Item."Base Unit of Measure");
        exit(BinContent.CalcQtyAvailToTake(0));
    end;

    local procedure CreateOutstandingPick(Quantity: Decimal)
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        CreateInternalPick(Quantity);
        ActivityLine.SetRange("Activity Type", ActivityLine."Activity Type"::Pick);
        ActivityLine.SetRange("Item No.", Item."No.");
        ActivityLine.SetRange("Location Code", Location.Code);
        ActivityLine.SetRange("Action Type", ActivityLine."Action Type"::Take);
        ActivityLine.SetRange("Bin Code", EnabledBin.Code);
        ActivityLine.CalcSums("Qty. Outstanding (Base)");
        Assert.AreEqual(Quantity, ActivityLine."Qty. Outstanding (Base)", 'The fixture must create a real outstanding take line.');
    end;

    local procedure CreateInternalPick(Quantity: Decimal)
    var
        Header: Record "Whse. Internal Pick Header";
        Line: Record "Whse. Internal Pick Line";
    begin
        LibraryWarehouse.CreateWhseInternalPickHeader(Header, Location.Code);
        Header.Validate("To Zone Code", DestinationBin."Zone Code");
        Header.Validate("To Bin Code", DestinationBin.Code);
        Header.Modify(true);
        LibraryWarehouse.CreateWhseInternalPickLine(Header, Line, Item."No.", Quantity);
        LibraryWarehouse.ReleaseWarehouseInternalPick(Header);
        Line.SetRange("No.", Header."No.");
        Line.SetHideValidationDialog(true);
        Line.CreatePickDoc(Line, Header);
    end;

    local procedure AssignPickLot(LotNo: Code[50])
    var
        ActivityLine: Record "Warehouse Activity Line";
    begin
        ActivityLine.SetRange("Activity Type", ActivityLine."Activity Type"::Pick);
        ActivityLine.SetRange("Item No.", Item."No.");
        ActivityLine.SetRange("Location Code", Location.Code);
        Assert.RecordIsNotEmpty(ActivityLine);
        ActivityLine.ModifyAll("Lot No.", LotNo);
    end;

    local procedure CalculatePhysicalJournal(var Line: Record "Item Journal Line")
    var
        Batch: Record "Item Journal Batch";
        FilterItem: Record Item;
        CalculateInventory: Report "Calculate Inventory";
    begin
        Clear(Line);
        CreateBatch(Batch, "Item Journal Template Type"::"Phys. Inventory");
        Line."Journal Template Name" := Batch."Journal Template Name";
        Line."Journal Batch Name" := Batch.Name;
        CalculateInventory.SetItemJnlLine(Line);
        CalculateInventory.InitializeRequest(WorkDate(), LibraryUtility.GenerateGUID(), false, false);
        CalculateInventory.SetHideValidationDialog(true);
        FilterItem.SetRange("No.", Item."No.");
        FilterItem.SetRange("Location Filter", Location.Code);
        CalculateInventory.SetTableView(FilterItem);
        CalculateInventory.UseRequestPage(false);
        CalculateInventory.RunModal();
        Line.Reset();
        Line.SetRange("Journal Template Name", Batch."Journal Template Name");
        Line.SetRange("Journal Batch Name", Batch.Name);
        Line.SetRange("Item No.", Item."No.");
        Line.SetRange("Bin Code", EnabledBin.Code);
        Line.FindFirst();
    end;

    local procedure SetCount(var Line: Record "Item Journal Line"; Counted: Decimal)
    begin
        Line.Validate("Qty. (Phys. Inventory)", Counted);
        Line.Modify(true);
    end;

    local procedure CreateInventoryDocument(var Header: Record "Invt. Document Header"; var Line: Record "Invt. Document Line"; DocumentType: Enum "Invt. Doc. Document Type"; Quantity: Decimal)
    var
        NoSeries: Codeunit "No. Series";
    begin
        LibraryInventory.CreateInvtDocument(Header, DocumentType, Location.Code);
        Header.TestField("Location Code", Location.Code);
        Header.Validate("Posting Date", WorkDate());
        if Header."No. Series" = Header."Posting No. Series" then
            Header."Posting No." := Header."No."
        else
            Header."Posting No." := NoSeries.GetNextNo(Header."Posting No. Series", Header."Posting Date");
        Header.Modify(true);
        LibraryInventory.CreateInvtDocumentLine(Header, Line, Item."No.", 10, Quantity);
        Line.Validate("Bin Code", EnabledBin.Code);
        Line.Modify(true);
        Line.TestField("Zone Code", EnabledBin."Zone Code");
    end;

    local procedure CalculatePhysicalOrder(var Header: Record "Phys. Invt. Order Header"; var Line: Record "Phys. Invt. Order Line"; ZoneFilter: Code[10])
    var
        Bin: Record Bin;
        CalculateBins: Report "Calc. Phys. Invt. Order (Bins)";
        NoSeries: Codeunit "No. Series";
    begin
        LibraryInventory.CreatePhysInvtOrderHeader(Header);
        Header.Validate("Posting Date", WorkDate());
        Header.Validate("Location Code", Location.Code);
        if Header."No. Series" = Header."Posting No. Series" then
            Header."Posting No." := Header."No."
        else
            Header."Posting No." := NoSeries.GetNextNo(Header."Posting No. Series", Header."Posting Date");
        Header.Modify(true);
        Commit();
        CalculateBins.SetPhysInvtOrderHeader(Header);
        CalculateBins.SetHideValidationDialog(true);
        Bin.SetRange("Location Code", Location.Code);
        if ZoneFilter <> '' then
            Bin.SetRange("Zone Code", ZoneFilter);
        CalculateBins.SetTableView(Bin);
        CalculateBins.UseRequestPage(true);
        CalculateBins.RunModal();
        Line.SetRange("Document No.", Header."No.");
        Line.SetRange("Item No.", Item."No.");
        Line.SetRange("Bin Code", EnabledBin.Code);
        Line.FindFirst();
        Line.SetRange("Bin Code");
    end;

    local procedure RecordPhysicalOrder(Header: Record "Phys. Invt. Order Header"; var Line: Record "Phys. Invt. Order Line"; Counted: Decimal)
    var
        Recording: Record "Phys. Invt. Record Header";
        RecordingLine: Record "Phys. Invt. Record Line";
    begin
        LibraryInventory.CreatePhysInvtRecordHeader(Recording, Header."No.");
        Recording.Validate("Location Code", Location.Code);
        Recording.Modify(true);
        LibraryInventory.CreatePhysInvtRecordLine(RecordingLine, Line, Recording."Recording No.", Counted);
        RecordingLine.Validate("Location Code", Line."Location Code");
        RecordingLine.Validate("Bin Code", Line."Bin Code");
        RecordingLine.Modify(true);
        RecordingLine.TestField("Zone Code", EnabledBin."Zone Code");
        Codeunit.Run(Codeunit::"Phys. Invt. Rec.-Finish", Recording);
        Line.Get(Line."Document No.", Line."Line No.");
        Line.TestField("Qty. Recorded (Base)", Counted);
    end;

    local procedure CreateLotRecordingLine(Recording: Record "Phys. Invt. Record Header"; PhysInvtOrderLine: Record "Phys. Invt. Order Line"; LotNo: Code[50]; Counted: Decimal)
    var
        RecordingLine: Record "Phys. Invt. Record Line";
    begin
        LibraryInventory.CreatePhysInvtRecordLine(RecordingLine, PhysInvtOrderLine, Recording."Recording No.", Counted);
        RecordingLine.Validate("Location Code", PhysInvtOrderLine."Location Code");
        RecordingLine.Validate("Bin Code", PhysInvtOrderLine."Bin Code");
        RecordingLine.Validate("Lot No.", LotNo);
        RecordingLine.Modify(true);
    end;

    local procedure ConfigureCapacity(Maximum: Decimal; Policy: Option "Never Check Capacity","Allow More Than Max. Capacity","Prohibit More Than Max. Cap.")
    var
        UnitOfMeasure: Record "Item Unit of Measure";
    begin
        UnitOfMeasure.Get(Item."No.", Item."Base Unit of Measure");
        UnitOfMeasure.Validate(Cubage, 1);
        UnitOfMeasure.Modify(true);
        EnabledBin.Validate("Maximum Cubage", Maximum);
        EnabledBin.Modify(true);
        Location.Validate("Bin Capacity Policy", Policy);
        Location.Modify(true);
    end;

    local procedure SetItemTracking(var TempItemTrackingSetup: Record "Item Tracking Setup"; SerialTracking: Boolean; LotTracking: Boolean; PackageTracking: Boolean)
    var
        TrackingCode: Record "Item Tracking Code";
    begin
        LibraryItemTracking.CreateItemTrackingCode(TrackingCode, SerialTracking, LotTracking, PackageTracking);
        TrackingCode."SN Warehouse Tracking" := SerialTracking;
        TrackingCode."Lot Warehouse Tracking" := LotTracking;
        TrackingCode."Package Warehouse Tracking" := PackageTracking;
        TrackingCode.Modify(true);
        Item.Validate("Item Tracking Code", TrackingCode.Code);
        Item.Modify(true);
        Clear(TempItemTrackingSetup);
        if SerialTracking then
            TempItemTrackingSetup."Serial No." := 'SERIAL-01';
        if LotTracking then
            TempItemTrackingSetup."Lot No." := 'LOT-01';
        if PackageTracking then
            TempItemTrackingSetup."Package No." := 'PACKAGE-01';
    end;

    local procedure PostTrackedStock(TempItemTrackingSetup: Record "Item Tracking Setup"; Quantity: Decimal)
    var
        Line: Record "Item Journal Line";
        Reservation: Record "Reservation Entry";
    begin
        CreateJournalLine(Line, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", Quantity, EnabledBin.Code);
        LibraryItemTracking.CreateItemJournalLineItemTracking(Reservation, Line, TempItemTrackingSetup, Quantity);
        PostJournal(Line);
    end;

    local procedure CreateReclassificationTracking(var ReservationEntry: Record "Reservation Entry"; ItemJournalLine: Record "Item Journal Line"; TempItemTrackingSetup: Record "Item Tracking Setup"; Quantity: Decimal)
    begin
        // Reclassification needs explicit new tracking; keeping it equal moves the same identity between bins.
        LibraryItemTracking.CreateItemReclassJnLineItemTracking(ReservationEntry, ItemJournalLine, TempItemTrackingSetup, Quantity);
        ReservationEntry.Validate("New Serial No.", TempItemTrackingSetup."Serial No.");
        ReservationEntry.Validate("New Lot No.", TempItemTrackingSetup."Lot No.");
        ReservationEntry.Validate("New Package No.", TempItemTrackingSetup."Package No.");
        ReservationEntry.Modify(true);
    end;

    local procedure VerifyLastTracking(TempItemTrackingSetup: Record "Item Tracking Setup"; ExpectedQuantity: Decimal)
    var
        WarehouseEntry: Record "Warehouse Entry";
        ItemEntry: Record "Item Ledger Entry";
    begin
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Bin Code", EnabledBin.Code);
        WarehouseEntry.FindLast();
        WarehouseEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        WarehouseEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        WarehouseEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
        WarehouseEntry.TestField("Qty. (Base)", ExpectedQuantity);
        ItemEntry.SetRange("Item No.", Item."No.");
        ItemEntry.SetRange("Location Code", Location.Code);
        ItemEntry.FindLast();
        ItemEntry.TestField("Serial No.", TempItemTrackingSetup."Serial No.");
        ItemEntry.TestField("Lot No.", TempItemTrackingSetup."Lot No.");
        ItemEntry.TestField("Package No.", TempItemTrackingSetup."Package No.");
        ItemEntry.TestField(Quantity, ExpectedQuantity);
    end;

    [Test]
    [HandlerFunctions('AssignAuthorizedJournalLot')]
    procedure AuthorizedPurchaseAllowsLotEntryOnTrackingPage()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
    begin
        // [SCENARIO 348232] Warehouse lot tracking can be entered through the item tracking page for an authorized bin.
        Initialize();

        // [GIVEN] A purchase journal for ten lot-tracked units in an enabled zone.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 10, EnabledBin.Code);
        Commit();

        // [WHEN] Assign the lot and quantity through the tracking page and post the journal.
        ItemJournalLine.OpenItemTrackingLines(false);
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers contain the selected lot and ten units in the authorized bin.
        VerifyInventory(10, 10, 0);
        VerifyLastTracking(TempItemTrackingSetup, 10);
    end;

    [Test]
    [HandlerFunctions('AssignAuthorizedJournalSerial')]
    procedure AuthorizedPurchaseAllowsSerialEntryOnTrackingPage()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
    begin
        // [SCENARIO 348232] Warehouse serial tracking can be entered through the item tracking page for an authorized bin.
        Initialize();

        // [GIVEN] A purchase journal for one serial-tracked unit in an enabled zone.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 1, EnabledBin.Code);
        Commit();

        // [WHEN] Assign the serial number through the tracking page and post the journal.
        ItemJournalLine.OpenItemTrackingLines(false);
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers contain the selected serial number and one unit in the authorized bin.
        VerifyInventory(1, 1, 0);
        VerifyLastTracking(TempItemTrackingSetup, 1);
    end;

    [Test]
    [HandlerFunctions('AssignAuthorizedJournalPackage')]
    procedure AuthorizedPurchaseAllowsPackageEntryOnTrackingPage()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
    begin
        // [SCENARIO 348232] Package tracking can be entered through the item tracking page for an authorized bin.
        Initialize();

        // [GIVEN] A purchase journal for ten package-tracked units in an enabled zone.
        SetItemTracking(TempItemTrackingSetup, false, false, true);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 10, EnabledBin.Code);
        Commit();

        // [WHEN] Assign the package and quantity through the tracking page and post the journal.
        ItemJournalLine.OpenItemTrackingLines(false);
        PostJournal(ItemJournalLine);

        // [THEN] Both ledgers contain the selected package and ten units in the authorized bin.
        VerifyInventory(10, 10, 0);
        VerifyLastTracking(TempItemTrackingSetup, 10);
    end;

    [Test]
    procedure AuthorizedSerialTrackingCanBeChangedAndDeleted()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TrackingSpecification: Record "Tracking Specification";
        OldTrackingSpecification: Record "Tracking Specification";
        DeletedTrackingSpecification: Record "Tracking Specification";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] A serial tracking line can be assigned and removed on a direct journal line in an authorized zone.
        Initialize();

        // [GIVEN] A serial-tracked purchase journal in an enabled zone.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 1, EnabledBin.Code);
        PrepareJournalTrackingChange(TrackingSpecification, OldTrackingSpecification, ItemJournalLine, TempItemTrackingSetup);
        PrepareTrackingDelete(DeletedTrackingSpecification, TrackingSpecification);
        Commit();

        // [WHEN] Check assigning and then deleting the serial number.
        WMSManagement.CheckItemTrackingChange(TrackingSpecification, OldTrackingSpecification);
        WMSManagement.CheckItemTrackingChange(DeletedTrackingSpecification, TrackingSpecification);

        // [THEN] No warehouse tracking error is raised.
    end;

    [Test]
    procedure DisabledZoneStillRejectsSerialTrackingChanges()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TrackingSpecification: Record "Tracking Specification";
        OldTrackingSpecification: Record "Tracking Specification";
        DeletedTrackingSpecification: Record "Tracking Specification";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] Disabling a zone prevents changes to warehouse serial tracking.
        Initialize();

        // [GIVEN] A serial-tracked purchase journal whose zone has been disabled since line entry.
        SetItemTracking(TempItemTrackingSetup, true, false, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 1, EnabledBin.Code);
        SetZoneEnabled(EnabledBin, false);
        PrepareJournalTrackingChange(TrackingSpecification, OldTrackingSpecification, ItemJournalLine, TempItemTrackingSetup);
        PrepareTrackingDelete(DeletedTrackingSpecification, TrackingSpecification);
        Commit();

        // [WHEN] Attempt to assign the serial number.
        asserterror WMSManagement.CheckItemTrackingChange(TrackingSpecification, OldTrackingSpecification);

        // [THEN] The warehouse-tracking restriction applies, including when the line is deleted.
        Assert.ExpectedError('You cannot change item tracking');
        asserterror WMSManagement.CheckItemTrackingChange(DeletedTrackingSpecification, TrackingSpecification);
        Assert.ExpectedError('You cannot change item tracking');
    end;

    [Test]
    procedure DisabledZoneStillRejectsTrackingChanges()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TrackingSpecification: Record "Tracking Specification";
        OldTrackingSpecification: Record "Tracking Specification";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] Disabling a zone prevents changes to warehouse lot tracking.
        Initialize();

        // [GIVEN] A lot-tracked journal whose zone has been disabled since line entry.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 10, EnabledBin.Code);
        SetZoneEnabled(EnabledBin, false);
        PrepareJournalTrackingChange(TrackingSpecification, OldTrackingSpecification, ItemJournalLine, TempItemTrackingSetup);
        Commit();

        // [WHEN] Attempt to assign a lot number.
        asserterror WMSManagement.CheckItemTrackingChange(TrackingSpecification, OldTrackingSpecification);

        // [THEN] The existing warehouse-tracking restriction remains in force.
        Assert.ExpectedError('You cannot change item tracking');
    end;

    [Test]
    procedure WarehouseAdjustmentStillRejectsTrackingChanges()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TrackingSpecification: Record "Tracking Specification";
        OldTrackingSpecification: Record "Tracking Specification";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] Warehouse adjustment lines cannot edit tracking even when their bin is authorized.
        Initialize();

        // [GIVEN] A lot-tracked warehouse adjustment line at an enabled bin.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::"Positive Adjmt.", 10, EnabledBin.Code);
        ItemJournalLine."Warehouse Adjustment" := true;
        ItemJournalLine.Modify();
        PrepareJournalTrackingChange(TrackingSpecification, OldTrackingSpecification, ItemJournalLine, TempItemTrackingSetup);
        Commit();

        // [WHEN] Attempt to change the tracking supplied by warehouse reconciliation.
        asserterror WMSManagement.CheckItemTrackingChange(TrackingSpecification, OldTrackingSpecification);

        // [THEN] Authorization does not bypass the warehouse adjustment tracking restriction.
        Assert.ExpectedError('You cannot change item tracking');
    end;

    [Test]
    procedure AuthorizedLotTrackingLineCanBeDeleted()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TrackingSpecification: Record "Tracking Specification";
        OldTrackingSpecification: Record "Tracking Specification";
        DeletedTrackingSpecification: Record "Tracking Specification";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] A lot tracking line can be removed from a direct journal line in an authorized zone.
        Initialize();

        // [GIVEN] A lot-tracked purchase journal in an enabled zone and the delete context passed by the tracking page.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 10, EnabledBin.Code);
        PrepareJournalTrackingChange(TrackingSpecification, OldTrackingSpecification, ItemJournalLine, TempItemTrackingSetup);
        PrepareTrackingDelete(DeletedTrackingSpecification, TrackingSpecification);
        Commit();

        // [WHEN] Check the tracking deletion.
        WMSManagement.CheckItemTrackingChange(DeletedTrackingSpecification, TrackingSpecification);

        // [THEN] No warehouse tracking error is raised.
    end;

    [Test]
    procedure DisabledZoneStillRejectsTrackingDeletion()
    var
        ItemJournalLine: Record "Item Journal Line";
        TempItemTrackingSetup: Record "Item Tracking Setup";
        TrackingSpecification: Record "Tracking Specification";
        OldTrackingSpecification: Record "Tracking Specification";
        DeletedTrackingSpecification: Record "Tracking Specification";
        WMSManagement: Codeunit "WMS Management";
    begin
        // [SCENARIO 348232] Disabling a zone prevents removal of warehouse lot tracking.
        Initialize();

        // [GIVEN] A lot-tracked purchase journal whose zone has been disabled since line entry.
        SetItemTracking(TempItemTrackingSetup, false, true, false);
        CreateJournalLine(ItemJournalLine, "Item Journal Template Type"::Item, "Item Ledger Entry Type"::Purchase, 10, EnabledBin.Code);
        SetZoneEnabled(EnabledBin, false);
        PrepareJournalTrackingChange(TrackingSpecification, OldTrackingSpecification, ItemJournalLine, TempItemTrackingSetup);
        PrepareTrackingDelete(DeletedTrackingSpecification, TrackingSpecification);
        Commit();

        // [WHEN] Check the tracking deletion.
        asserterror WMSManagement.CheckItemTrackingChange(DeletedTrackingSpecification, TrackingSpecification);

        // [THEN] The existing warehouse-tracking restriction remains in force.
        Assert.ExpectedError('You cannot change item tracking');
    end;

    local procedure PrepareTrackingDelete(var DeletedTrackingSpecification: Record "Tracking Specification"; ExistingTrackingSpecification: Record "Tracking Specification")
    begin
        DeletedTrackingSpecification."Item No." := ExistingTrackingSpecification."Item No.";
        DeletedTrackingSpecification."Location Code" := ExistingTrackingSpecification."Location Code";
        DeletedTrackingSpecification."Source Type" := ExistingTrackingSpecification."Source Type";
        DeletedTrackingSpecification."Source Subtype" := ExistingTrackingSpecification."Source Subtype";
    end;

    local procedure PrepareJournalTrackingChange(var TrackingSpecification: Record "Tracking Specification"; var OldTrackingSpecification: Record "Tracking Specification"; ItemJournalLine: Record "Item Journal Line"; ItemTrackingSetup: Record "Item Tracking Setup")
    begin
        TrackingSpecification.SetSource(
            Database::"Item Journal Line", ItemJournalLine."Entry Type".AsInteger(), ItemJournalLine."Journal Template Name",
            ItemJournalLine."Line No.", ItemJournalLine."Journal Batch Name", 0);
        TrackingSpecification."Item No." := ItemJournalLine."Item No.";
        TrackingSpecification."Location Code" := ItemJournalLine."Location Code";
        OldTrackingSpecification := TrackingSpecification;
        TrackingSpecification."Serial No." := ItemTrackingSetup."Serial No.";
        TrackingSpecification."Lot No." := ItemTrackingSetup."Lot No.";
        TrackingSpecification."Package No." := ItemTrackingSetup."Package No.";
        TrackingSpecification."Quantity (Base)" := ItemJournalLine."Quantity (Base)";
    end;

    [ModalPageHandler]
    procedure AssignAuthorizedJournalLot(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Lot No.".SetValue('LOT-01');
        ItemTrackingLines."Quantity (Base)".SetValue(10);
        ItemTrackingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure AssignAuthorizedJournalSerial(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Serial No.".SetValue('SERIAL-01');
        ItemTrackingLines."Quantity (Base)".SetValue(1);
        ItemTrackingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure AssignAuthorizedJournalPackage(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Package No.".SetValue('PACKAGE-01');
        ItemTrackingLines."Quantity (Base)".SetValue(10);
        ItemTrackingLines.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure AcceptCapacityConfirmation(Question: Text[1024]; var Reply: Boolean)
    begin
        Assert.IsTrue(StrPos(Question, EnabledBin.Code) > 0, 'Only the expected capacity confirmation may be accepted.');
        Reply := true;
    end;

    [RequestPageHandler]
    procedure CalculateOrderBinsRequestPageHandler(var CalculateBins: TestRequestPage "Calc. Phys. Invt. Order (Bins)")
    begin
        CalculateBins.CalcQtyExpected.SetValue(true);
        CalculateBins.ZeroQty.SetValue(false);
        CalculateBins.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure SelectCountingItem(var PhysInvtItemSelection: TestPage "Phys. Invt. Item Selection")
    begin
        PhysInvtItemSelection.Filter.SetFilter("Item No.", Item."No.");
        Assert.IsTrue(PhysInvtItemSelection.First(), 'The scenario item must be available for cycle counting.');
        PhysInvtItemSelection.OK().Invoke();
    end;

    [RequestPageHandler]
    procedure CalculateCountingPeriodRequestPageHandler(var CalculateCounting: TestRequestPage "Calculate Phys. Invt. Counting")
    begin
        CalculateCounting.PostingDate.SetValue(WorkDate());
        CalculateCounting.NextDocNo.SetValue(CountingDocumentNo);
        CalculateCounting.ZeroQty.SetValue(false);
        CalculateCounting.PrintDoc.SetValue(false);
        CalculateCounting.OK().Invoke();
    end;
}
