namespace Microsoft.Inventory.Tracking;

using Microsoft.Inventory.Counting.Document;
using Microsoft.Inventory.Counting.History;
using Microsoft.Inventory.Counting.Recording;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Warehouse.Ledger;
using System.Environment;

codeunit 137934 "Item Tracking Code Changes"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Item Tracking Code Change]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryCosting: Codeunit "Library - Costing";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryPostInventoryToGL: Codeunit "Library - Post Inventory To GL";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        IsInitialized: Boolean;
        ChangeLogImmutableErr: Label 'Item tracking code change log entries cannot be modified or deleted.';

    [Test]
    [Scope('OnPrem')]
    procedure CrossCompanyDescriptionChangeWithoutLocalItemDoesNotCreateAuditEntry()
    var
        Item: Record Item;
        LocalItem: Record Item;
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] An unrelated cross-company update does not require an item in the session company.
        Initialize();
        CreateCrossCompanyItem(Item);
        Assert.IsFalse(LocalItem.Get(Item."No."), 'The item must exist only in the target company.');

        Item.Description := 'Updated description';
        Item.Modify(false);

        Item.Get(Item."No.");
        Assert.AreEqual('Updated description', Item.Description, 'The target item should be updated.');
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the session company.');
        ItemTrackingCodeChangeLog.ChangeCompany(Item.CurrentCompany());
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the target company.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CrossCompanyDescriptionChangeIgnoresLocalTrackingCode()
    var
        Item: Record Item;
        LocalItem: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] A different tracking code on the session company's item is not a saved transition.
        Initialize();
        CreateCrossCompanyItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LocalItem.Init();
        LocalItem."No." := Item."No.";
        LocalItem."Item Tracking Code" := ItemTrackingCode.Code;
        LocalItem.Insert();
        CreateMockItemLedgerEntry(ItemLedgerEntry, LocalItem."No.", WorkDate(), false);

        Item.Description := 'Updated description';
        Item.Modify(false);

        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the session company.');
        ItemTrackingCodeChangeLog.ChangeCompany(Item.CurrentCompany());
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the target company.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CrossCompanyTrackingChangeUsesTargetItemLedgerEntries()
    begin
        // [SCENARIO 435436] Target-company item ledger history produces an audit entry only in that company.
        VerifyCrossCompanyTrackingChange(false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CrossCompanyTrackingChangeUsesTargetWarehouseEntries()
    begin
        // [SCENARIO 435436] Target-company warehouse history produces an audit entry only in that company.
        VerifyCrossCompanyTrackingChange(true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CrossCompanyTrackingChangeIgnoresLocalHistory()
    var
        Item: Record Item;
        LocalItem: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemLedgerEntry: Record "Item Ledger Entry";
        WarehouseEntry: Record "Warehouse Entry";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] Session-company history does not make a target-company change advanced.
        Initialize();
        CreateCrossCompanyItem(Item);
        LocalItem.Init();
        LocalItem."No." := Item."No.";
        LocalItem.Insert();
        CreateMockItemLedgerEntry(ItemLedgerEntry, LocalItem."No.", WorkDate(), false);
        WarehouseEntry."Entry No." := LibraryUtility.GetNewRecNo(WarehouseEntry, WarehouseEntry.FieldNo("Entry No."));
        WarehouseEntry."Item No." := LocalItem."No.";
        WarehouseEntry.Insert();
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        ItemTrackingCode.ChangeCompany(Item.CurrentCompany());
        ItemTrackingCode.Insert();

        Item."Item Tracking Code" := ItemTrackingCode.Code;
        Item.Modify(false);

        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the session company.');
        ItemTrackingCodeChangeLog.ChangeCompany(Item.CurrentCompany());
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the target company.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ChangeFromBlankToLotTrackingCreatesAuditEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Changing an eligible historical item from blank to lot tracking creates an audit entry.
        Initialize();

        // [GIVEN] Item "I" with closed historical entries and no current tracking.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ChangeFromLotToBlankTrackingCreatesAuditEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Removing lot tracking from an eligible historical item creates an audit entry.
        Initialize();

        // [GIVEN] Item "I" with closed historical entries and lot tracking.
        CreateLotTrackedItemWithClosedHistory(Item, ItemTrackingCode);

        // [WHEN] Tracking is removed from item "I".
        ChangeItemTrackingCode(Item, '');

        // [THEN] Item "I" has blank tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", '');
        VerifyChangeLog(Item."No.", ItemTrackingCode.Code, '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TemporaryItemValidationDoesNotCreateAuditEntry()
    var
        Item: Record Item;
        TempItem: Record Item temporary;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] Saving a temporary copy must not create an audit entry for the real item.
        Initialize();

        // [GIVEN] Eligible historical item "I" and a lot-tracking code.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] The tracking code is saved on a temporary copy of the item.
        TempItem := Item;
        TempItem.Insert();
        TempItem.Validate("Item Tracking Code", ItemTrackingCode.Code);
        TempItem.Modify();

        // [THEN] No audit entry is created.
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemTrackingCodeChangeLog);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ValidationWithoutModifyDoesNotCreateAuditEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] Validating a real item without saving it leaves no audit entry.
        Initialize();

        // [GIVEN] An eligible item with closed history and no tracking.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is validated without saving the item.
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);

        // [THEN] Neither the stored item nor its history changes.
        VerifyItemTrackingCode(Item."No.", '');
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemTrackingCodeChangeLog);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure RepeatedValidationLogsOnlyTheSavedTrackingCode()
    var
        Item: Record Item;
        LotTrackingCode: Record "Item Tracking Code";
        SerialTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] A single save without table triggers logs only the persisted transition.
        Initialize();

        // [GIVEN] An eligible item with no tracking and two possible tracking codes.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(LotTrackingCode, false, true);
        LibraryItemTracking.CreateItemTrackingCode(SerialTrackingCode, true, false);

        // [WHEN] The user switches from lot to serial tracking before the first save.
        Item.Validate("Item Tracking Code", LotTrackingCode.Code);
        Item.Validate("Item Tracking Code", SerialTrackingCode.Code);
        Item.Modify(false);

        // [THEN] Only the transition from blank to serial tracking is logged.
        VerifyItemTrackingCode(Item."No.", SerialTrackingCode.Code);
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordCount(ItemTrackingCodeChangeLog, 1);
        VerifyChangeLog(Item."No.", '', SerialTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure RevertingTrackingBeforeSaveDoesNotCreateAuditEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] A save with no net change must not create an audit entry.
        Initialize();

        // [GIVEN] Lot tracking is selected but not yet saved.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);

        // [WHEN] The original blank code is restored and saved.
        Item.Validate("Item Tracking Code", '');
        Item.Modify(true);

        // [THEN] Neither selection is logged.
        VerifyItemTrackingCode(Item."No.", '');
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemTrackingCodeChangeLog);
    end;

    [Test]
    procedure SerialToLotWithoutHistoryDoesNotCreateAuditEntry()
    var
        Item: Record Item;
        SerialTrackingCode: Record "Item Tracking Code";
        LotTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] Changing specific tracking without posting history is a basic change.
        Initialize();

        // [GIVEN] A serial-tracked item without transactions.
        LibraryItemTracking.CreateItemTrackingCode(SerialTrackingCode, true, false);
        LibraryItemTracking.CreateItemTrackingCode(LotTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', SerialTrackingCode.Code);

        // [WHEN] The item is switched to lot tracking.
        ChangeItemTrackingCode(Item, LotTrackingCode.Code);

        // [THEN] The new code is saved without an audit entry.
        VerifyItemTrackingCode(Item."No.", LotTrackingCode.Code);
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemTrackingCodeChangeLog);
    end;

    [Test]
    procedure ExpirationTrackedItemWithoutHistoryCanRemoveTracking()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Without posting history the expiration-enabled code can be removed as before.
        Initialize();

        // [GIVEN] Item "I" without posting history and with an expiration-enabled lot tracking code.
        CreateExpirationTrackedItem(Item, ItemTrackingCode);

        // [WHEN] Tracking is removed from item "I".
        ChangeItemTrackingCode(Item, '');

        // [THEN] Item "I" has blank tracking.
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    procedure ExpirationTrackedItemWithoutHistoryCanSelectAnotherTrackingCode()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        NewItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Without posting history the expiration-enabled code can be replaced as before.
        Initialize();

        // [GIVEN] Lot tracking code "N" and item "I" without posting history and with an expiration-enabled tracking code.
        LibraryItemTracking.CreateItemTrackingCode(NewItemTrackingCode, false, true);
        CreateExpirationTrackedItem(Item, ItemTrackingCode);

        // [WHEN] Tracking code "N" is assigned to item "I".
        ChangeItemTrackingCode(Item, NewItemTrackingCode.Code);

        // [THEN] Item "I" uses tracking code "N".
        VerifyItemTrackingCode(Item."No.", NewItemTrackingCode.Code);
    end;

    [Test]
    procedure ExpirationTrackedItemCanValidateUnchangedTrackingCode()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Validating the already assigned expiration-enabled code remains a no-op.
        Initialize();

        // [GIVEN] Item "I" with an expiration-enabled lot tracking code.
        CreateExpirationTrackedItem(Item, ItemTrackingCode);

        // [WHEN] The already assigned tracking code is validated again.
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The tracking code of item "I" is unchanged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
    end;

    [Test]
    procedure TrackingChangeToExpirationEnabledCodeRemainsAllowed()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        NewItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] The current-code restriction does not prohibit selecting an expiration-enabled destination.
        Initialize();

        // [GIVEN] Item "I" without posting history and with lot tracking, and an expiration-enabled tracking code "N".
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryItemTracking.CreateItemTrackingCodeWithExpirationDate(NewItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);

        // [WHEN] Tracking code "N" is assigned to item "I".
        ChangeItemTrackingCode(Item, NewItemTrackingCode.Code);

        // [THEN] Item "I" uses tracking code "N".
        VerifyItemTrackingCode(Item."No.", NewItemTrackingCode.Code);
    end;

    [Test]
    procedure HistoricalTrackingCodeIsReconstructedAcrossMultipleChangeDateTimes()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        FirstItemTrackingCode: Record "Item Tracking Code";
        SecondItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
        HistoricalItemTrackingCode: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] The tracking code active at creation is reconstructed through later audit entries.
        Initialize();

        // [GIVEN] Item "I" posted without tracking and changed first to lot and later to serial tracking.
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(FirstItemTrackingCode, false, true);
        LibraryItemTracking.CreateItemTrackingCode(SecondItemTrackingCode, true, false);
        Item."Item Tracking Code" := SecondItemTrackingCode.Code;
        Item.Modify();
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate() - 2, false);
        CreateChangeLog(Item."No.", ItemLedgerEntry.SystemCreatedAt + 1000, '', FirstItemTrackingCode.Code);
        CreateChangeLog(Item."No.", ItemLedgerEntry.SystemCreatedAt + 2000, FirstItemTrackingCode.Code, SecondItemTrackingCode.Code);

        // [WHEN] The tracking code for the historical entry is requested.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.GetTrackingCodeForLinkedApplication(
                Item."No.", ItemLedgerEntry."Entry No.", HistoricalItemTrackingCode),
            'A cross-period tracking application should be detected.');

        // [THEN] The code active when the entry was posted was blank.
        Assert.AreEqual('', HistoricalItemTrackingCode, 'The historical tracking code is incorrect.');
    end;

    [Test]
    procedure NonSpecificSerialNumberRemainsCompatibleWithCurrentTracking()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] A recorded serial number does not require serial-specific tracking.
        Initialize();

        // [GIVEN] Item ledger entry "E" for an item with non-specific tracking and a serial number.
        CreateTrackingCompatibilitySetup(ItemLedgerEntry, false, false, false);
        ItemLedgerEntry."Serial No." := LibraryUtility.GenerateGUID();

        // [WHEN] Compatibility of the current tracking code with entry "E" is checked.
        // [THEN] The entry is compatible, so the serial number does not block undo.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'A non-specific serial number must not block undo.');
    end;

    [Test]
    procedure NonSpecificLotNumberRemainsCompatibleWithCurrentTracking()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] A recorded lot number does not require lot-specific tracking.
        Initialize();

        // [GIVEN] Item ledger entry "E" for an item with non-specific tracking and a lot number.
        CreateTrackingCompatibilitySetup(ItemLedgerEntry, false, false, false);
        ItemLedgerEntry."Lot No." := LibraryUtility.GenerateGUID();

        // [WHEN] Compatibility of the current tracking code with entry "E" is checked.
        // [THEN] The entry is compatible, so the lot number does not block undo.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'A non-specific lot number must not block undo.');
    end;

    [Test]
    procedure NonSpecificPackageNumberRemainsCompatibleWithCurrentTracking()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] A recorded package number does not require package-specific tracking.
        Initialize();

        // [GIVEN] Item ledger entry "E" for an item with non-specific tracking and a package number.
        CreateTrackingCompatibilitySetup(ItemLedgerEntry, false, false, false);
        ItemLedgerEntry."Package No." := LibraryUtility.GenerateGUID();

        // [WHEN] Compatibility of the current tracking code with entry "E" is checked.
        // [THEN] The entry is compatible, so the package number does not block undo.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'A non-specific package number must not block undo.');
    end;

    [Test]
    procedure SpecificTrackingStillRequiresEachTrackingNumber()
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
        SerialNo: Code[50];
        LotNo: Code[50];
    begin
        // [SCENARIO 435436] Specific tracking still rejects missing numbers and accepts all required numbers.
        Initialize();

        // [GIVEN] Item ledger entry "E" for an item with serial, lot and package specific tracking and all three numbers filled.
        CreateTrackingCompatibilitySetup(ItemLedgerEntry, true, true, true);
        SerialNo := LibraryUtility.GenerateGUID();
        LotNo := LibraryUtility.GenerateGUID();
        ItemLedgerEntry."Serial No." := SerialNo;
        ItemLedgerEntry."Lot No." := LotNo;
        ItemLedgerEntry."Package No." := LibraryUtility.GenerateGUID();

        // [WHEN] Compatibility of the current tracking code with entry "E" is checked.
        // [THEN] The entry is compatible.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'An entry with all required tracking numbers should be compatible.');

        // [WHEN] The serial number is cleared and compatibility is checked.
        // [THEN] The entry is not compatible.
        Clear(ItemLedgerEntry."Serial No.");
        Assert.IsFalse(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'Missing specific serial tracking must still block undo.');
        ItemLedgerEntry."Serial No." := SerialNo;

        // [WHEN] The lot number is cleared and compatibility is checked.
        // [THEN] The entry is not compatible.
        Clear(ItemLedgerEntry."Lot No.");
        Assert.IsFalse(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'Missing specific lot tracking must still block undo.');
        ItemLedgerEntry."Lot No." := LotNo;

        // [WHEN] The package number is cleared and compatibility is checked.
        // [THEN] The entry is not compatible.
        Clear(ItemLedgerEntry."Package No.");
        Assert.IsFalse(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'Missing specific package tracking must still block undo.');
    end;

    [Test]
    procedure CompatibleTrackingDoesNotHideCrossPeriodApplication()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        PreviousItemTrackingCode: Record "Item Tracking Code";
        CurrentItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
        HistoricalItemTrackingCode: Code[10];
    begin
        // [SCENARIO 435436] Compatible tracking numbers do not bypass the separate cross-period check.
        Initialize();

        // [GIVEN] Item "I" with lot-specific tracking, item ledger entry "E" with a lot number, and a tracking code change after "E" was created.
        LibraryItemTracking.CreateItemTrackingCode(PreviousItemTrackingCode, false, false);
        LibraryItemTracking.CreateItemTrackingCode(CurrentItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', CurrentItemTrackingCode.Code);
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate() - 1, false);
        ItemLedgerEntry."Lot No." := LibraryUtility.GenerateGUID();
        ItemLedgerEntry.Modify();
        CreateChangeLog(Item."No.", ItemLedgerEntry.SystemCreatedAt + 1000, PreviousItemTrackingCode.Code, CurrentItemTrackingCode.Code);

        // [WHEN] Compatibility with the current tracking code and the historical tracking code of entry "E" are requested.
        // [THEN] Entry "E" is compatible with the current tracking code.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.IsCurrentTrackingCodeCompatibleWithEntry(ItemLedgerEntry),
            'The entry should satisfy the current specific-tracking requirements.');

        // [THEN] The historical tracking-code change is still detected and returns the previous tracking code.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.GetTrackingCodeForLinkedApplication(
                Item."No.", ItemLedgerEntry."Entry No.", HistoricalItemTrackingCode),
            'The historical tracking-code change must still be detected.');
        Assert.AreEqual(
            PreviousItemTrackingCode.Code, HistoricalItemTrackingCode,
            'The cross-period check should retain the historical tracking code.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedWithoutDedicatedPermission()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] An ordinary item editor cannot save a change requiring an audit entry.
        Initialize();

        // [GIVEN] An eligible item and an editor without ITEM TRACKING CHANGE.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        Commit();
        LibraryLowerPermissions.SetExactPermissionSet('D365 ITEM, EDIT');
        LibraryLowerPermissions.AddO365Basic();
        LibraryLowerPermissions.AddeRead();

        // [WHEN] The editor attempts to enable lot tracking.
        asserterror ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The audit insert is denied and neither record changes.
        Assert.ExpectedError(ItemTrackingCodeChangeLog.TableCaption());
        VerifyItemTrackingCode(Item."No.", '');
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemTrackingCodeChangeLog);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeSucceedsWithDedicatedPermission()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] A user with item edit and ITEM TRACKING CHANGE can change an eligible item.
        Initialize();

        // [GIVEN] Eligible item "I" and a user with item edit and ITEM TRACKING CHANGE permissions.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryLowerPermissions.SetExactPermissionSet('D365 ITEM, EDIT');
        LibraryLowerPermissions.AddO365Basic();
        LibraryLowerPermissions.AddeRead();
        LibraryLowerPermissions.AddPermissionSet('ITEM TRACKING CHANGE');

        // [WHEN] The user enables lot tracking for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The change is logged.
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    procedure ChangeLogCannotBeModified()
    var
        Item: Record Item;
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] An item tracking code change-log entry cannot be modified.
        Initialize();

        // [GIVEN] Audit entry "L" for item "I".
        LibraryInventory.CreateItem(Item);
        CreateChangeLog(Item."No.", CreateDateTime(WorkDate(), 0T), '', 'NEW');
        ItemTrackingCodeChangeLog.Get(Item."No.", CreateDateTime(WorkDate(), 0T));

        // [WHEN] Audit entry "L" is modified.
        ItemTrackingCodeChangeLog."New Item Tracking Code" := LibraryUtility.GenerateRandomCode(
            ItemTrackingCodeChangeLog.FieldNo("New Item Tracking Code"), Database::"Item Tracking Code Change Log");
        asserterror ItemTrackingCodeChangeLog.Modify(true);

        // [THEN] The immutable-log error is raised.
        Assert.ExpectedError(ChangeLogImmutableErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure ChangeLogCannotBeDeleted()
    var
        Item: Record Item;
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] An item tracking code change-log entry cannot be deleted.
        Initialize();

        // [GIVEN] Audit entry "L" for item "I".
        LibraryInventory.CreateItem(Item);
        CreateChangeLog(Item."No.", CreateDateTime(WorkDate(), 0T), '', 'NEW');
        ItemTrackingCodeChangeLog.Get(Item."No.", CreateDateTime(WorkDate(), 0T));

        // [WHEN] Audit entry "L" is deleted.
        asserterror ItemTrackingCodeChangeLog.Delete(true);

        // [THEN] The immutable-log error is raised.
        Assert.ExpectedError(ChangeLogImmutableErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure ChangeLogCannotBeRenamed()
    var
        Item: Record Item;
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] An item tracking code change-log entry cannot be renamed.
        Initialize();

        // [GIVEN] Audit entry "L" for item "I".
        LibraryInventory.CreateItem(Item);
        CreateChangeLog(Item."No.", CreateDateTime(WorkDate(), 0T), '', 'NEW');
        ItemTrackingCodeChangeLog.Get(Item."No.", CreateDateTime(WorkDate(), 0T));

        // [WHEN] Audit entry "L" is renamed.
        asserterror ItemTrackingCodeChangeLog.Rename(Item."No.", CreateDateTime(WorkDate() - 1, 0T));

        // [THEN] The immutable-log error is raised.
        Assert.ExpectedError(ChangeLogImmutableErr);
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure HistoricalTrackingCodeCannotBeDeleted()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] A tracking code referenced as a previous code cannot be deleted.
        Initialize();

        // [GIVEN] Tracking code "T" referenced by an audit entry.
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateChangeLog(Item."No.", CurrentDateTime(), ItemTrackingCode.Code, '');

        // [WHEN] Tracking code "T" is deleted.
        asserterror ItemTrackingCode.Delete(true);

        // [THEN] Deletion is blocked because historical audit information must remain valid.
        Assert.ExpectedError('Item Tracking Code Change Log');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure HistoricalSerialSpecificTrackingCannotBeDisabled()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Historical serial-specific tracking remains protected after the last item switches away.
        Initialize();

        // [GIVEN] Serial-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, true, false, false);

        // [WHEN] Serial-specific tracking is disabled on tracking code "T".
        asserterror ItemTrackingCode.Validate("SN Specific Tracking", false);

        // [THEN] The change is blocked by the change-log check and the setting remains enabled.
        Assert.ExpectedError('Item Tracking Code Change Log');
        Assert.ExpectedErrorCode('Dialog');
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("SN Specific Tracking", true);
    end;

    [Test]
    procedure HistoricalLotSpecificTrackingCannotBeDisabled()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Historical lot-specific tracking remains protected after the last item switches away.
        Initialize();

        // [GIVEN] Lot-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, false, true, false);

        // [WHEN] Lot-specific tracking is disabled on tracking code "T".
        asserterror ItemTrackingCode.Validate("Lot Specific Tracking", false);

        // [THEN] The change is blocked by the change-log check and the setting remains enabled.
        Assert.ExpectedError('Item Tracking Code Change Log');
        Assert.ExpectedErrorCode('Dialog');
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Specific Tracking", true);
    end;

    [Test]
    procedure HistoricalPackageSpecificTrackingCannotBeDisabled()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Historical package-specific tracking remains protected after the last item switches away.
        Initialize();

        // [GIVEN] Package-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, false, false, true);

        // [WHEN] Package-specific tracking is disabled on tracking code "T".
        asserterror ItemTrackingCode.Validate("Package Specific Tracking", false);

        // [THEN] The change is blocked by the change-log check and the setting remains enabled.
        Assert.ExpectedError('Item Tracking Code Change Log');
        Assert.ExpectedErrorCode('Dialog');
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Package Specific Tracking", true);
    end;

    [Test]
    procedure HistoricalSpecificTrackingCannotBeEnabled()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] A historical non-specific tracking definition cannot acquire lot-specific tracking.
        Initialize();

        // [GIVEN] Non-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, false, false, false);

        // [WHEN] Lot-specific tracking is enabled on tracking code "T".
        asserterror ItemTrackingCode.Validate("Lot Specific Tracking", true);

        // [THEN] The change is blocked by the change-log check and the setting remains disabled.
        Assert.ExpectedError('Item Tracking Code Change Log');
        Assert.ExpectedErrorCode('Dialog');
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Specific Tracking", false);
    end;

    [Test]
    procedure HistoricalWarehouseTrackingCannotBeDisabled()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Historical warehouse tracking is protected by the existing field validation paths.
        Initialize();

        // [GIVEN] Lot-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, false, true, false);

        // [WHEN] Lot warehouse tracking is disabled on tracking code "T".
        asserterror ItemTrackingCode.Validate("Lot Warehouse Tracking", false);

        // [THEN] The change is blocked by the change-log check and the setting remains enabled.
        Assert.ExpectedError('Item Tracking Code Change Log');
        Assert.ExpectedErrorCode('Dialog');
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Warehouse Tracking", true);
    end;

    [Test]
    procedure HistoricalTrackingCodeDescriptionCanBeChanged()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Historical use does not prevent editing a tracking code description.
        Initialize();

        // [GIVEN] Lot-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, false, true, false);

        // [WHEN] The description of tracking code "T" is changed.
        ItemTrackingCode.Validate(Description, 'Updated description');
        ItemTrackingCode.Modify(true);

        // [THEN] The new description is saved.
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField(Description, 'Updated description');
    end;

    [Test]
    procedure HistoricalTrackingCodeOtherSettingsKeepExistingBehavior()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Historical use does not introduce a blanket lock on settings without the existing restrictions.
        Initialize();

        // [GIVEN] Lot-specific tracking code "T" referenced as the previous code by an audit entry.
        CreateHistoricalTrackingCode(ItemTrackingCode, false, true, false);

        // [WHEN] "Lot Info. Inbound Must Exist" is enabled on tracking code "T".
        ItemTrackingCode.Validate("Lot Info. Inbound Must Exist", true);
        ItemTrackingCode.Modify(true);

        // [THEN] The setting is saved.
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Info. Inbound Must Exist", true);
    end;

    [Test]
    procedure UnusedTrackingCodeSpecificTrackingCanBeChanged()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] An unused tracking definition can still be configured.
        Initialize();

        // [GIVEN] Tracking code "T" without lot-specific tracking that is not used by any item or audit entry.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, false);

        // [WHEN] Lot-specific tracking is enabled on tracking code "T".
        ItemTrackingCode.Validate("Lot Specific Tracking", true);
        ItemTrackingCode.Modify(true);

        // [THEN] The setting is saved as enabled.
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Specific Tracking", true);

        // [WHEN] Lot-specific tracking is disabled again.
        ItemTrackingCode.Validate("Lot Specific Tracking", false);
        ItemTrackingCode.Modify(true);

        // [THEN] The setting is saved as disabled.
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Specific Tracking", false);
    end;

    [Test]
    procedure AssignedTrackingCodeWithoutEntriesCanStillBeConfigured()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Assignment alone does not introduce a new restriction before the first posting.
        Initialize();

        // [GIVEN] Lot-specific tracking code "T" assigned to item "I" that has no ledger entries.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);

        // [WHEN] Lot-specific tracking is disabled on tracking code "T".
        ItemTrackingCode.Validate("Lot Specific Tracking", false);
        ItemTrackingCode.Modify(true);

        // [THEN] The setting is saved as disabled.
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Specific Tracking", false);
    end;

    [Test]
    procedure AssignedTrackingCodeWithEntriesRemainsProtected()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Existing protection for currently assigned items with ledger entries remains unchanged.
        Initialize();

        // [GIVEN] Lot-specific tracking code "T" assigned to item "I" that has an item ledger entry.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate() - 1, false);
        Commit();

        // [WHEN] Lot-specific tracking is disabled on tracking code "T".
        asserterror ItemTrackingCode.Validate("Lot Specific Tracking", false);

        // [THEN] The existing "Entries exist for item" error is raised and the setting remains enabled.
        Assert.ExpectedError('Entries exist for item');
        Assert.ExpectedErrorCode('Dialog');
        ItemTrackingCode.Get(ItemTrackingCode.Code);
        ItemTrackingCode.TestField("Lot Specific Tracking", true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsAllowedWithClosedItemLedgerEntriesOnSameDate()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Closed, fully costed entries on the same date do not prevent a tracking change.
        Initialize();

        // [GIVEN] Item "I" with closed entries posted on the working date.
        CreateClosedItemHistory(Item, WorkDate(), true, true);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The current tracking code and actual change date and time are logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure BackdatedPostingUsesCurrentLotTracking()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
        LotNo: Code[50];
    begin
        // [SCENARIO 435436] A backdated new receipt uses current lot tracking, not historical accounting dates.
        Initialize();

        // [GIVEN] Item "I" whose tracking was changed to lot tracking after closed history was posted.
        CreateItemWithTrackingChange(Item);
        LotNo := LibraryUtility.GenerateGUID();

        // [WHEN] A lot-tracked receipt of one unit with lot "L" is posted two days before the working date.
        PostLotTrackedItemJournalLine(Item."No.", WorkDate() - 2, LotNo);

        // [THEN] One item ledger entry with lot "L" and the backdated posting date exists and is not classified as belonging to the earlier tracking setup.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Lot No.", LotNo);
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Posting Date", WorkDate() - 2);
        ItemLedgerEntry.TestField(Quantity, 1);
        Assert.IsFalse(
            ItemTrackingCodeChangeMgt.IsLinkedApplicationAcrossTrackingPeriods(Item."No.", ItemLedgerEntry."Entry No."),
            'A new backdated receipt must not be classified as belonging to the earlier tracking setup.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PostingOnTrackingChangeDateIsAllowed()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotNo: Code[50];
    begin
        // [SCENARIO 435436] New lot-tracked posting remains allowed on the same accounting date as the closed history.
        Initialize();

        // [GIVEN] Item "I" whose tracking was changed to lot tracking after closed history was posted.
        CreateItemWithTrackingChange(Item);
        LotNo := LibraryUtility.GenerateGUID();

        // [WHEN] A lot-tracked receipt of one unit with lot "L" is posted on the working date.
        PostLotTrackedItemJournalLine(Item."No.", WorkDate(), LotNo);

        // [THEN] The receipt is posted with lot "L" and quantity 1.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Posting Date", WorkDate());
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Lot No.", LotNo);
        ItemLedgerEntry.TestField(Quantity, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PostingAfterTrackingChangeDateIsAllowed()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotNo: Code[50];
    begin
        // [SCENARIO 435436] New lot-tracked posting remains allowed with a later accounting date.
        Initialize();

        // [GIVEN] Item "I" whose tracking was changed to lot tracking after closed history was posted.
        CreateItemWithTrackingChange(Item);
        LotNo := LibraryUtility.GenerateGUID();

        // [WHEN] A lot-tracked receipt of one unit with lot "L" is posted one day after the working date.
        PostLotTrackedItemJournalLine(Item."No.", WorkDate() + 1, LotNo);

        // [THEN] The receipt is posted with lot "L" and quantity 1.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Posting Date", WorkDate() + 1);
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Lot No.", LotNo);
        ItemLedgerEntry.TestField(Quantity, 1);
    end;

    [Test]
    procedure PostingAfterTrackingIsDisabledCanBeBackdated()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        // [SCENARIO 435436] A backdated posting uses the currently untracked setup after tracking is disabled.
        Initialize();

        // [GIVEN] Item "I" whose lot tracking was enabled and then disabled again, as recorded in two audit entries.
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateChangeLog(Item."No.", CurrentDateTime() - 2000, '', ItemTrackingCode.Code);
        CreateChangeLog(Item."No.", CurrentDateTime() - 1000, ItemTrackingCode.Code, '');

        // [WHEN] A receipt of one unit is posted one day before the working date.
        PostItemJournalLine(Item."No.", WorkDate() - 1, 1);

        // [THEN] The receipt is posted with the backdated posting date and without a lot number.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Posting Date", WorkDate() - 1);
        ItemLedgerEntry.TestField("Lot No.", '');
    end;

    [Test]
    procedure PostingWithoutTrackingChangesCanStillBeBackdated()
    var
        Item: Record Item;
        OtherItemTrackingCode: Record "Item Tracking Code";
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        // [SCENARIO 435436] Another item's tracking changes do not restrict ordinary backdated posting.
        Initialize();

        // [GIVEN] A tracking code "T" referenced by an audit entry of another item, and item "I" without tracking changes.
        CreateHistoricalTrackingCode(OtherItemTrackingCode, false, true, false);
        LibraryInventory.CreateItem(Item);

        // [WHEN] A receipt of one unit is posted for item "I" one day before the working date.
        PostItemJournalLine(Item."No.", WorkDate() - 1, 1);

        // [THEN] The receipt is posted with the backdated posting date.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Posting Date", WorkDate() - 1);
        ItemLedgerEntry.TestField(Quantity, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsAllowedWithClosedFutureDatedHistory()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [SCENARIO 435436] Closed, fully costed history can have accounting dates later than the tracking change.
        Initialize();

        // [GIVEN] Item "I" with closed, adjusted and G/L-posted history dated one day after the working date.
        CreateClosedItemHistory(Item, WorkDate() + 1, true, true);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeUsesActualDateTimeNotWorkDate()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
        OriginalWorkDate: Date;
        BeforeChange: DateTime;
        AfterChange: DateTime;
    begin
        // [SCENARIO 435436] Changing WorkDate does not backdate the tracking-code audit event.
        Initialize();

        // [GIVEN] Eligible historical item "I" and a lot-tracking code, with the working date moved seven days back.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        OriginalWorkDate := WorkDate();
        WorkDate(Today() - 7);
        BeforeChange := CurrentDateTime();

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The audit entry's change date and time lies between the actual times before and after the change.
        AfterChange := CurrentDateTime();
        WorkDate(OriginalWorkDate);
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        ItemTrackingCodeChangeLog.FindFirst();
        // Allow 10 ms on either side because SQL Server rounds persisted DateTime values.
        Assert.IsTrue(
            (ItemTrackingCodeChangeLog."Change DateTime" >= BeforeChange - 10) and
            (ItemTrackingCodeChangeLog."Change DateTime" <= AfterChange + 10),
            'The audit event must use the actual date and time, not WorkDate.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeCanRepeatOnSameDate()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        // [SCENARIO 435436] An eligible item can change tracking again on the same date at a different time.
        Initialize();

        // [GIVEN] Eligible historical item "I" with lot tracking and an audit entry for enabling it earlier today.
        CreateLotTrackedItemWithClosedHistory(Item, ItemTrackingCode);
        CreateChangeLog(Item."No.", CreateDateTime(Today(), 0T), '', ItemTrackingCode.Code);

        // [WHEN] Tracking is removed from item "I".
        ChangeItemTrackingCode(Item, '');

        // [THEN] Two audit entries exist for today, item "I" has blank tracking, and the latest change is logged.
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordCount(ItemTrackingCodeChangeLog, 2);
        ItemTrackingCodeChangeLog.FindLast();
        Assert.AreEqual(Today(), DT2Date(ItemTrackingCodeChangeLog."Change DateTime"), 'Both changes must be on the same date.');
        VerifyItemTrackingCode(Item."No.", '');
        VerifyChangeLog(Item."No.", ItemTrackingCode.Code, '');
    end;

    [Test]
    procedure SameDayTrackingPeriodsAreReconstructedByCreationTime()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotTrackingCode: Record "Item Tracking Code";
        SerialTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] Same-day entries before, between and after changes resolve their actual tracking setup.
        Initialize();

        // [GIVEN] Item "I" with serial tracking, changed today at 10:30 from blank to lot and at 11:30 from lot to serial tracking.
        LibraryItemTracking.CreateItemTrackingCode(LotTrackingCode, false, true);
        LibraryItemTracking.CreateItemTrackingCode(SerialTrackingCode, true, false);
        LibraryInventory.CreateTrackedItem(Item, '', '', SerialTrackingCode.Code);
        CreateChangeLog(Item."No.", CreateDateTime(Today(), 103000T), '', LotTrackingCode.Code);
        CreateChangeLog(Item."No.", CreateDateTime(Today(), 113000T), LotTrackingCode.Code, SerialTrackingCode.Code);
        ItemLedgerEntry."Item No." := Item."No.";
        ItemLedgerEntry."Posting Date" := WorkDate() + 10;

        // [WHEN] The tracking code at posting is requested for an entry created today at 10:15.
        ItemLedgerEntry.SystemCreatedAt := CreateDateTime(Today(), 101500T);

        // [THEN] The untracked setup is returned.
        Assert.AreEqual(
            '', ItemTrackingCodeChangeMgt.GetTrackingCodeAtPosting(ItemLedgerEntry),
            'An entry created at 10:15 must retain the untracked setup.');

        // [WHEN] The tracking code at posting is requested for an entry created today at 11:00.
        ItemLedgerEntry.SystemCreatedAt := CreateDateTime(Today(), 110000T);

        // [THEN] The lot-tracked setup is returned.
        Assert.AreEqual(
            LotTrackingCode.Code, ItemTrackingCodeChangeMgt.GetTrackingCodeAtPosting(ItemLedgerEntry),
            'An entry created at 11:00 must retain the lot-tracked setup.');

        // [WHEN] The tracking code at posting is requested for a backdated entry created today at 12:00.
        ItemLedgerEntry."Posting Date" := WorkDate() - 10;
        ItemLedgerEntry.SystemCreatedAt := CreateDateTime(Today(), 120000T);

        // [THEN] The current serial-tracked setup is returned.
        Assert.AreEqual(
            SerialTrackingCode.Code, ItemTrackingCodeChangeMgt.GetTrackingCodeAtPosting(ItemLedgerEntry),
            'An entry created at 12:00 must use the current serial-tracked setup, even when backdated.');
    end;

    [Test]
    procedure FutureDatedOriginalEntryRetainsHistoricalTracking()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
        HistoricalItemTrackingCode: Code[10];
    begin
        // [SCENARIO 435436] A future Posting Date does not conceal that an original entry predates a tracking change.
        Initialize();

        // [GIVEN] Item "I" with an untracked item ledger entry "E" posted ten days in the future and a later change to lot tracking.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate() + 10, false);
        CreateChangeLog(Item."No.", ItemLedgerEntry.SystemCreatedAt + 1000, '', ItemTrackingCode.Code);

        // [WHEN] The tracking code for the linked application of entry "E" is requested.
        // [THEN] Entry "E" is recognized as belonging to the previous tracking setup, which was untracked.
        Assert.IsTrue(
            ItemTrackingCodeChangeMgt.GetTrackingCodeForLinkedApplication(
                Item."No.", ItemLedgerEntry."Entry No.", HistoricalItemTrackingCode),
            'The original entry must be recognized as belonging to the previous tracking setup.');
        Assert.AreEqual('', HistoricalItemTrackingCode, 'The original entry was untracked.');
    end;

    [Test]
    procedure BackdatedEntryCreatedAfterChangeIsNotHistorical()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] Historical application checks use creation time rather than a backdated Posting Date.
        Initialize();

        // [GIVEN] Item "I" changed to lot tracking a second ago and item ledger entry "E" created afterwards with a posting date ten days back.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        CreateChangeLog(Item."No.", CurrentDateTime() - 1000, '', ItemTrackingCode.Code);
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate() - 10, false);

        // [WHEN] Entry "E" is checked for a linked application across tracking periods.
        // [THEN] Entry "E" is not treated as historical.
        Assert.IsFalse(
            ItemTrackingCodeChangeMgt.IsLinkedApplicationAcrossTrackingPeriods(Item."No.", ItemLedgerEntry."Entry No."),
            'The entry was created after the tracking change and must not be treated as historical.');
    end;

    [Test]
    procedure EmptyCreationDateTimeUsesCurrentDateTime()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] An empty creation timestamp resolves at the current actual time without changing the audit field.
        Initialize();

        // [GIVEN] Item "I" changed to lot tracking a second ago and a not yet inserted item ledger entry with a backdated posting date and empty creation timestamp.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        CreateChangeLog(Item."No.", CurrentDateTime() - 1000, '', ItemTrackingCode.Code);
        ItemLedgerEntry."Item No." := Item."No.";
        ItemLedgerEntry."Posting Date" := WorkDate() - 10;

        // [WHEN] The tracking code at posting is requested for the entry.
        // [THEN] The current lot tracking code is returned and the creation timestamp remains empty.
        Assert.AreEqual(
            ItemTrackingCode.Code, ItemTrackingCodeChangeMgt.GetTrackingCodeAtPosting(ItemLedgerEntry),
            'An empty creation timestamp must use the current time, not the backdated Posting Date.');
        ItemLedgerEntry.TestField(SystemCreatedAt, 0DT);
    end;

    [Test]
    procedure PersistedLegacyEntryWithEmptyCreationDateTimeUsesEarliestTrackingPeriod()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] A persisted legacy entry without a creation timestamp belongs to the earliest known tracking period.
        Initialize();

        // [GIVEN] Item "I" changed to lot tracking a second ago and a legacy item ledger entry with a backdated posting date, a system ID and an empty creation timestamp.
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        CreateChangeLog(Item."No.", CurrentDateTime() - 1000, '', ItemTrackingCode.Code);
        ItemLedgerEntry."Item No." := Item."No.";
        ItemLedgerEntry."Posting Date" := WorkDate() - 10;
        ItemLedgerEntry.SystemId := CreateGuid();

        // [WHEN] The tracking code at posting is requested for the entry.
        // [THEN] The tracking code before the earliest recorded change (blank) is returned and the creation timestamp remains empty.
        Assert.AreEqual(
            '', ItemTrackingCodeChangeMgt.GetTrackingCodeAtPosting(ItemLedgerEntry),
            'A persisted legacy entry must use the tracking code before the earliest recorded change.');
        ItemLedgerEntry.TestField(SystemCreatedAt, 0DT);
    end;

    [Test]
    procedure ChangeLogDefaultsToCurrentDateTime()
    var
        Item: Record Item;
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
        OriginalWorkDate: Date;
        BeforeChange: DateTime;
        AfterChange: DateTime;
    begin
        // [SCENARIO 435436] Inserting an audit event without a timestamp defaults to actual time rather than WorkDate.
        Initialize();

        // [GIVEN] Item "I" and the working date moved seven days back.
        LibraryInventory.CreateItem(Item);
        OriginalWorkDate := WorkDate();
        WorkDate(Today() - 7);
        // Round the bounds outward to allow for persisted DateTime precision.
        BeforeChange := RoundDateTime(CurrentDateTime(), 1000, '<');

        // [WHEN] An audit entry for item "I" is inserted with an empty change date and time.
        CreateChangeLog(Item."No.", 0DT, '', 'NEW');

        // [THEN] The audit entry's change date and time lies between the actual times before and after the insert.
        AfterChange := RoundDateTime(CurrentDateTime(), 1000, '>');
        WorkDate(OriginalWorkDate);
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        ItemTrackingCodeChangeLog.FindFirst();
        Assert.IsTrue(
            (ItemTrackingCodeChangeLog."Change DateTime" >= BeforeChange) and
            (ItemTrackingCodeChangeLog."Change DateTime" <= AfterChange),
            'The default audit timestamp must be the current date and time.');
    end;

    [Test]
    procedure MatchingCreationAndChangeDateTimesRaiseExplicitError()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] Identical timestamps must not silently guess which tracking setup governed an entry.
        Initialize();

        // [GIVEN] Item "I" with an item ledger entry "E" and an audit entry whose change date and time equals the creation date and time of "E".
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate(), false);
        CreateChangeLog(Item."No.", ItemLedgerEntry.SystemCreatedAt, '', ItemTrackingCode.Code);

        // [WHEN] Entry "E" is checked for a linked application across tracking periods.
        asserterror ItemTrackingCodeChangeMgt.IsLinkedApplicationAcrossTrackingPeriods(Item."No.", ItemLedgerEntry."Entry No.");

        // [THEN] An explicit error about the matching timestamps is raised.
        Assert.ExpectedError('matches an item tracking code change');
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure TrackingHistoryForAnotherItemDoesNotAffectLookup()
    var
        Item: Record Item;
        OtherItem: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeMgt: Codeunit "Item Tracking Code Change Mgt.";
    begin
        // [SCENARIO 435436] Another item's later change cannot make an untracked entry cross-period.
        Initialize();

        // [GIVEN] Items "I" and "O", item ledger entry "E" for item "I", and a later tracking change logged only for item "O".
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItem(OtherItem);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateMockItemLedgerEntry(ItemLedgerEntry, Item."No.", WorkDate(), false);
        CreateChangeLog(OtherItem."No.", ItemLedgerEntry.SystemCreatedAt + 1000, '', ItemTrackingCode.Code);

        // [WHEN] Entry "E" is checked for a linked application across tracking periods.
        // [THEN] Entry "E" is not cross-period, because tracking history is isolated by item.
        Assert.IsFalse(
            ItemTrackingCodeChangeMgt.IsLinkedApplicationAcrossTrackingPeriods(Item."No.", ItemLedgerEntry."Entry No."),
            'Tracking history must be isolated by item.');
    end;

    [Test]
    procedure TemporaryHistoricalEntryCanRetainOriginalPostingDate()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        TempItemLedgerEntry: Record "Item Ledger Entry" temporary;
    begin
        // [SCENARIO 435436] Temporary copies of historical entries are not new inventory postings.
        Initialize();

        // [GIVEN] Item "I" and tracking code "T" referenced as the previous code by an audit entry of item "I".
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateChangeLog(Item."No.", CurrentDateTime(), ItemTrackingCode.Code, '');
        TempItemLedgerEntry."Entry No." := 1;
        TempItemLedgerEntry."Item No." := Item."No.";
        TempItemLedgerEntry."Posting Date" := WorkDate() - 1;

        // [WHEN] A temporary item ledger entry for item "I" with a backdated posting date is inserted.
        TempItemLedgerEntry.Insert(true);

        // [THEN] The temporary entry is inserted and keeps its original posting date.
        Assert.RecordCount(TempItemLedgerEntry, 1);
        TempItemLedgerEntry.TestField("Posting Date", WorkDate() - 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure HistoricalCostAdjustmentRemainsAllowedAfterTrackingChange()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        // [SCENARIO 435436] Adjusting existing historical entries preserves their original accounting dates.
        Initialize();

        // [GIVEN] Item "I" whose tracking was changed after closed history was posted, with its entries flagged for cost adjustment and its cost not adjusted.
        CreateItemWithTrackingChange(Item);
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.ModifyAll("Applied Entry to Adjust", true, true);
        Item.Validate("Cost is Adjusted", false);
        Item.Modify(true);

        // [WHEN] Item costs are adjusted for item "I".
        LibraryCosting.AdjustCostItemEntries(Item."No.", '');

        // [THEN] The historical entries keep their original posting date and the cost of item "I" is adjusted.
        Assert.RecordCount(ItemLedgerEntry, 2);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Posting Date", WorkDate() - 1);
        Item.Get(Item."No.");
        Item.TestField("Cost is Adjusted", true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsAllowedWithUntrackedReservationEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ReservationEntry: Record "Reservation Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] An untracked reservation entry does not prevent changing the item tracking code.
        Initialize();

        // [GIVEN] Eligible item "I" with untracked reservation entry "R".
        CreateEligibleItemWithHistory(Item);
        CreateReservationEntry(ReservationEntry, Item."No.", "Item Tracking Entry Type"::None);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    procedure UntouchedPurchaseOrderWithoutHistoryBlocksTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] An untouched purchase order blocks tracking changes for an item without ledger history.
        Initialize();

        // [GIVEN] Item "I" without ledger history is used on untouched purchase order "PO".
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUntouchedPurchaseLine(Item."No.", "Purchase Document Type"::Order);
        Commit();

        // [WHEN] Lot tracking is enabled for item "I".
        asserterror ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The tracking code remains unchanged.
        Assert.ExpectedErrorCode('Dialog');
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    procedure UntouchedPurchaseReturnWithoutHistoryBlocksTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] An untouched purchase return blocks tracking changes for an item without ledger history.
        Initialize();

        // [GIVEN] Item "I" without ledger history is used on untouched purchase return "PR".
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUntouchedPurchaseLine(Item."No.", "Purchase Document Type"::"Return Order");
        Commit();

        // [WHEN] Lot tracking is enabled for item "I".
        asserterror ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] The tracking code remains unchanged.
        Assert.ExpectedErrorCode('Dialog');
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsAllowedWithRequisitionLine()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        RequisitionLine: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] A requisition or planning worksheet line does not prevent changing item tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" is used on requisition line "R".
        CreateEligibleItemWithHistory(Item);
        CreateRequisitionLine(RequisitionLine, Item."No.");
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking, the change is logged, and requisition line "R" remains.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
        Assert.IsTrue(RequisitionLine.Get(
            RequisitionLine."Worksheet Template Name", RequisitionLine."Journal Batch Name", RequisitionLine."Line No."),
            'The requisition line must remain after changing item tracking.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AnotherItemsPhysicalInventoryRecordingAllowsTrackingChange()
    var
        Item: Record Item;
        OtherItem: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [SCENARIO 435436] An unmatched recording for another item does not prevent changing this item's tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" and an unmatched physical inventory recording line for another item "O".
        CreateEligibleItemWithHistory(Item);
        LibraryInventory.CreateItem(OtherItem);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUnmatchedPhysicalInventoryRecording(PhysInvtRecordLine, OtherItem."No.");

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PostedPhysicalInventoryRecordingAllowsTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PstdPhysInvtRecordLine: Record "Pstd. Phys. Invt. Record Line";
    begin
        // [SCENARIO 435436] Posted recording history alone does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" and a posted physical inventory recording line for item "I".
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        PstdPhysInvtRecordLine."Order No." := LibraryUtility.GenerateGUID();
        PstdPhysInvtRecordLine."Recording No." := 1;
        PstdPhysInvtRecordLine."Line No." := 10000;
        PstdPhysInvtRecordLine."Item No." := Item."No.";
        PstdPhysInvtRecordLine.Insert();

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure DeletingPhysicalInventoryRecordingAllowsTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [SCENARIO 435436] Removing an unmatched recording leaves no counting-line blocker for the item.
        Initialize();

        // [GIVEN] Eligible historical item "I" whose unmatched physical inventory recording has been deleted.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUnmatchedPhysicalInventoryRecording(PhysInvtRecordLine, Item."No.");
        PhysInvtRecordHeader.Get(PhysInvtRecordLine."Order No.", PhysInvtRecordLine."Recording No.");
        PhysInvtRecordHeader.Delete(true);
        PhysInvtRecordLine.SetRange("Item No.", Item."No.");
        Assert.RecordCount(PhysInvtRecordLine, 0);

        // [WHEN] Lot tracking is enabled for item "I".
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);

        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
    end;

    local procedure CreateCrossCompanyItem(var Item: Record Item)
    var
        Company: Record Company;
    begin
        Company.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Company.Name));
        Company.Insert();
        Item.ChangeCompany(Company.Name);
        Item.Init();
        Item."No." := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(Item."No."));
        Item.Insert();
    end;

    local procedure VerifyCrossCompanyTrackingChange(WarehouseHistory: Boolean)
    var
        Item: Record Item;
        LocalItemTrackingCode: Record "Item Tracking Code";
        TargetItemTrackingCode: Record "Item Tracking Code";
        ItemLedgerEntry: Record "Item Ledger Entry";
        WarehouseEntry: Record "Warehouse Entry";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        Initialize();
        CreateCrossCompanyItem(Item);
        LocalItemTrackingCode.Code := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(LocalItemTrackingCode.Code));
        LocalItemTrackingCode.Insert();
        TargetItemTrackingCode.ChangeCompany(Item.CurrentCompany());
        TargetItemTrackingCode.Code := LocalItemTrackingCode.Code;
        TargetItemTrackingCode."Lot Specific Tracking" := true;
        TargetItemTrackingCode."Lot Warehouse Tracking" := true;
        TargetItemTrackingCode.Insert();
        if WarehouseHistory then begin
            WarehouseEntry.ChangeCompany(Item.CurrentCompany());
            WarehouseEntry."Entry No." := 1;
            WarehouseEntry."Item No." := Item."No.";
            WarehouseEntry.Insert();
        end else begin
            ItemLedgerEntry.ChangeCompany(Item.CurrentCompany());
            ItemLedgerEntry."Entry No." := 1;
            ItemLedgerEntry."Item No." := Item."No.";
            ItemLedgerEntry.Insert();
        end;

        Item."Item Tracking Code" := TargetItemTrackingCode.Code;
        Item.Modify(false);

        Item.Get(Item."No.");
        Assert.AreEqual(TargetItemTrackingCode.Code, Item."Item Tracking Code", 'The target item should retain the new tracking code.');
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.IsTrue(ItemTrackingCodeChangeLog.IsEmpty(), 'No audit entry should exist in the session company.');
        ItemTrackingCodeChangeLog.ChangeCompany(Item.CurrentCompany());
        Assert.AreEqual(1, ItemTrackingCodeChangeLog.Count(), 'Exactly one audit entry should exist in the target company.');
        ItemTrackingCodeChangeLog.FindFirst();
        ItemTrackingCodeChangeLog.TestField("Previous Item Tracking Code", '');
        ItemTrackingCodeChangeLog.TestField("New Item Tracking Code", TargetItemTrackingCode.Code);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Item Tracking Code Changes");
        LibraryLowerPermissions.SetOutsideO365Scope();
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Item Tracking Code Changes");

        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Item Tracking Code Changes");
    end;

    local procedure ChangeItemTrackingCode(var Item: Record Item; ItemTrackingCode: Code[10])
    begin
        Item.Get(Item."No.");
        Item.Validate("Item Tracking Code", ItemTrackingCode);
        Item.Modify(true);
    end;

    local procedure CreateItemWithTrackingChange(var Item: Record Item)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        ChangeItemTrackingCode(Item, ItemTrackingCode.Code);
    end;

    local procedure PostLotTrackedItemJournalLine(ItemNo: Code[20]; PostingDate: Date; LotNo: Code[50])
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, '', '', 1);
        ItemJournalLine.Validate("Posting Date", PostingDate);
        ItemJournalLine.Modify(true);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNo, 1);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreateTrackingCompatibilitySetup(var ItemLedgerEntry: Record "Item Ledger Entry"; SNSpecific: Boolean; LotSpecific: Boolean; PackageSpecific: Boolean)
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, SNSpecific, LotSpecific, PackageSpecific);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        ItemLedgerEntry.Init();
        ItemLedgerEntry."Item No." := Item."No.";
    end;

    local procedure CreateExpirationTrackedItem(var Item: Record Item; var ItemTrackingCode: Record "Item Tracking Code")
    var
        EmptyDateFormula: DateFormula;
    begin
        LibraryItemTracking.CreateItemTrackingCodeWithExpirationDate(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        Item.TestField("Expiration Calculation", EmptyDateFormula);
        Commit();
    end;

    local procedure CreateLotTrackedItemWithClosedHistory(var Item: Record Item; var ItemTrackingCode: Record "Item Tracking Code")
    var
        LotNo: Code[50];
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateTrackedItem(Item, '', '', ItemTrackingCode.Code);
        LotNo := LibraryUtility.GenerateGUID();
        LibraryItemTracking.PostPositiveAdjustmentWithItemTracking(Item, '', '', 1, WorkDate() - 1, '', LotNo);
        LibraryItemTracking.PostPositiveAdjustmentWithItemTracking(Item, '', '', -1, WorkDate() - 1, '', LotNo);
        LibraryCosting.AdjustCostItemEntries(Item."No.", '');
        LibraryPostInventoryToGL.PostInvtCostToGL(Item."No.", WorkDate() - 1);
        Item.Get(Item."No.");
    end;

    local procedure CreateEligibleItemWithHistory(var Item: Record Item)
    begin
        CreateClosedItemHistory(Item, WorkDate() - 1, true, true);
    end;

    local procedure CreateClosedItemHistory(var Item: Record Item; PostingDate: Date; AdjustCost: Boolean; PostCostToGL: Boolean)
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Unit Cost", 1);
        Item.Modify(true);
        PostItemJournalLine(Item."No.", PostingDate, 1);
        PostItemJournalLine(Item."No.", PostingDate, -1);
        if AdjustCost then
            LibraryCosting.AdjustCostItemEntries(Item."No.", '');
        if PostCostToGL then
            LibraryPostInventoryToGL.PostInvtCostToGL(Item."No.", PostingDate);
        Item.Get(Item."No.");
    end;

    local procedure PostItemJournalLine(ItemNo: Code[20]; PostingDate: Date; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, '', '', Quantity);
        ItemJournalLine.Validate("Posting Date", PostingDate);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreateChangeLog(ItemNo: Code[20]; ChangeDateTime: DateTime; PreviousItemTrackingCode: Code[10]; NewItemTrackingCode: Code[10])
    var
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        ItemTrackingCodeChangeLog.Init();
        ItemTrackingCodeChangeLog."Item No." := ItemNo;
        ItemTrackingCodeChangeLog."Change DateTime" := ChangeDateTime;
        ItemTrackingCodeChangeLog."Previous Item Tracking Code" := PreviousItemTrackingCode;
        ItemTrackingCodeChangeLog."New Item Tracking Code" := NewItemTrackingCode;
        ItemTrackingCodeChangeLog.Insert(true);
    end;

    local procedure CreateHistoricalTrackingCode(var ItemTrackingCode: Record "Item Tracking Code"; SNSpecific: Boolean; LotSpecific: Boolean; PackageSpecific: Boolean)
    var
        Item: Record Item;
    begin
        LibraryInventory.CreateItem(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, SNSpecific, LotSpecific, PackageSpecific);
        CreateChangeLog(Item."No.", CurrentDateTime(), ItemTrackingCode.Code, '');
        Commit();
    end;

    local procedure CreateMockItemLedgerEntry(var ItemLedgerEntry: Record "Item Ledger Entry"; ItemNo: Code[20]; PostingDate: Date; Open: Boolean)
    begin
        ItemLedgerEntry.Init();
        ItemLedgerEntry."Entry No." := LibraryUtility.GetNewRecNo(ItemLedgerEntry, ItemLedgerEntry.FieldNo("Entry No."));
        ItemLedgerEntry."Item No." := ItemNo;
        ItemLedgerEntry."Posting Date" := PostingDate;
        ItemLedgerEntry.Open := Open;
        ItemLedgerEntry.Insert();
    end;

    local procedure CreateReservationEntry(var ReservationEntry: Record "Reservation Entry"; ItemNo: Code[20]; ItemTracking: Enum "Item Tracking Entry Type")
    begin
        ReservationEntry.Init();
        ReservationEntry."Entry No." := ReservationEntry.GetLastEntryNo() + 1;
        ReservationEntry.Positive := true;
        ReservationEntry."Item No." := ItemNo;
        ReservationEntry.Quantity := 1;
        ReservationEntry."Quantity (Base)" := 1;
        ReservationEntry."Item Tracking" := ItemTracking;
        ReservationEntry.Insert();
    end;

    local procedure CreateRequisitionLine(var RequisitionLine: Record "Requisition Line"; ItemNo: Code[20])
    begin
        RequisitionLine.Init();
        RequisitionLine."Worksheet Template Name" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RequisitionLine."Worksheet Template Name"));
        RequisitionLine."Journal Batch Name" := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(RequisitionLine."Journal Batch Name"));
        RequisitionLine."Line No." := 10000;
        RequisitionLine.Type := RequisitionLine.Type::Item;
        RequisitionLine."No." := ItemNo;
        RequisitionLine.Quantity := 1;
        RequisitionLine."Quantity (Base)" := 1;
        RequisitionLine.Insert();
    end;

    local procedure CreateUntouchedPurchaseLine(ItemNo: Code[20]; DocumentType: Enum "Purchase Document Type")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Init();
        PurchaseLine."Document Type" := DocumentType;
        PurchaseLine."Document No." := LibraryUtility.GenerateGUID();
        PurchaseLine."Line No." := 10000;
        PurchaseLine.Type := PurchaseLine.Type::Item;
        PurchaseLine."No." := ItemNo;
        PurchaseLine.Quantity := 1;
        PurchaseLine."Quantity (Base)" := PurchaseLine.Quantity;
        PurchaseLine."Outstanding Quantity" := PurchaseLine.Quantity;
        PurchaseLine."Outstanding Qty. (Base)" := PurchaseLine."Quantity (Base)";
        PurchaseLine.Insert();
    end;

    local procedure CreateUnmatchedPhysicalInventoryRecording(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; ItemNo: Code[20])
    var
        InventorySetup: Record "Inventory Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
    begin
        InventorySetup.Get();
        InventorySetup.Validate("Phys. Invt. Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        InventorySetup.Validate("Posted Phys. Invt. Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        InventorySetup.Modify(true);
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
        PhysInvtRecordHeader.Validate("Allow Recording Without Order", true);
        PhysInvtRecordHeader.Modify(true);

        PhysInvtRecordLine.Init();
        PhysInvtRecordLine.Validate("Order No.", PhysInvtOrderHeader."No.");
        PhysInvtRecordLine.Validate("Recording No.", PhysInvtRecordHeader."Recording No.");
        PhysInvtRecordLine.Validate("Line No.", 10000);
        PhysInvtRecordLine.Validate("Item No.", ItemNo);
        PhysInvtRecordLine.Validate(Recorded, false);
        PhysInvtRecordLine.Insert(true);
        PhysInvtRecordLine.TestField("Order Line No.", 0);
        PhysInvtOrderLine.SetRange("Item No.", ItemNo);
        Assert.RecordCount(PhysInvtOrderLine, 0);
    end;

    local procedure VerifyItemTrackingCode(ItemNo: Code[20]; ExpectedItemTrackingCode: Code[10])
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Assert.AreEqual(ExpectedItemTrackingCode, Item."Item Tracking Code", 'The item tracking code is incorrect.');
    end;

    local procedure VerifyChangeLog(ItemNo: Code[20]; PreviousItemTrackingCode: Code[10]; NewItemTrackingCode: Code[10])
    var
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        ItemTrackingCodeChangeLog.SetRange("Item No.", ItemNo);
        ItemTrackingCodeChangeLog.FindLast();
        Assert.AreEqual(
            Today(), DT2Date(ItemTrackingCodeChangeLog."Change DateTime"),
            'The tracking change must be logged on the actual date.');
        Assert.AreEqual(
            PreviousItemTrackingCode, ItemTrackingCodeChangeLog."Previous Item Tracking Code",
            'The previous item tracking code is incorrect.');
        Assert.AreEqual(
            NewItemTrackingCode, ItemTrackingCodeChangeLog."New Item Tracking Code",
            'The new item tracking code is incorrect.');
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;
}
