codeunit 137460 "Phys. Invt. Item Tracking"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Physical Inventory]
        isInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        isInitialized: Boolean;
        AlreadyExistsErr: Label 'already exists';
        CurrentSaveValuesId: Integer;
        RoundingTo0Err: Label 'Rounding of the field';
        RoundingErr: Label 'is of lower precision than expected';
        LinesCreatedMsg: Label '%1 new lines have been created.', Comment = '%1 = counter';
        BlockedItemMsg: Label 'There is at least one blocked item or item variant that was skipped.';//'There is at least one blocked item that was skipped.';
        OnlyInventoryTypeItemErr: Label 'Only one line can be created for inventory type items';
        ItemNotBeIncludedErr: Label '%1 item should not be included', Comment = '%1 = Item Type';
        ExpirationDatesNotUsedErr: Label 'does not use expiration dates';
        TrackingRequiredForExpirationDateErr: Label 'You must specify a serial, lot, or package number';

    [Test]
    [HandlerFunctions('CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,ConfirmHandlerTRUE,MessageHandler')]
    [Scope('OnPrem')]
    procedure PostedPhysInventoryOrderWithoutTrackingPositive()
    var
        Location: Record Location;
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
    begin
        // [SCENARIO] "Pos. Qty. (Base)" in posted order shows difference if recorded quantity is greater than expected quantity.
        Initialize();
        // [GIVEN] Phys. Inventory Order with for one Item (without item tracking), where "Qty. Expected (Base)" is 5.
        // [GIVEN] Finished Recording, where "Quantity" is 7
        CreatePhysInventoryOrderWithFinishedRecording(PhysInvtOrderHeader, Item, Location, 5, 7);

        // [WHEN] Finish Phys. Inventory Order and post it.
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] Posted Phys. Inventory Order, where "Pos. Qty. (Base)" is 2, "Neg. Qty. (Base)" is 0
        VerifyPostedPosNegQtyInOrderLine(PhysInvtOrderHeader."Posting No.", Item."No.", Location.Code, 2, 0);
    end;

    [Test]
    [HandlerFunctions('CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,ConfirmHandlerTRUE,MessageHandler')]
    [Scope('OnPrem')]
    procedure PostedPhysInventoryOrderWithoutTrackingNegative()
    var
        Location: Record Location;
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
    begin
        // [SCENARIO] "Neg. Qty. (Base)" in posted order shows difference if recorded quantity is smaller than expected quantity .
        Initialize();
        // [GIVEN] Phys. Inventory Order with for one Item (without item tracking), where "Qty. Expected (Base)" is 3.
        // [GIVEN] Finished Recording, where "Quantity" is 1.
        CreatePhysInventoryOrderWithFinishedRecording(PhysInvtOrderHeader, Item, Location, 3, 1);

        // [WHEN] Finish Phys. Inventory Order and post it.
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] Posted Phys. Inventory Order, where "Pos. Qty. (Base)" is 0, "Neg. Qty. (Base)" is 2
        VerifyPostedPosNegQtyInOrderLine(PhysInvtOrderHeader."Posting No.", Item."No.", Location.Code, 0, 2);
    end;

    [Test]
    [HandlerFunctions('PhysInventoryOrderLinesPageHandler,ConfirmHandlerTRUE')]
    [Scope('OnPrem')]
    procedure PhysInventoryOrderShowDuplicateLine()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // Setup.
        Initialize();
        LibraryInventory.CreateItem(Item);
        CreatePhysInventoryOrderHeader(PhysInvtOrderHeader, '');  // Location is blank.
        CreatePhysInventoryLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.", Item."No.");
        CreatePhysInventoryLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.", Item."No.");  // Create second Phys. Inventory Order Line.

        // Exercise & Verify: Show Duplicate Phys. Inventory Order Line. Verify the Duplicate Line in PhysInventoryOrderLinesPageHandler.
        LibraryVariableStorage.Enqueue(PhysInvtOrderLine."Item No.");
        ShowDuplicatePhysInventoryLine(PhysInvtOrderHeader."No.");
    end;

    [Test]
    [HandlerFunctions('PostedPhysInvtOrderDiffReportHandler,ConfirmHandlerTRUE')]
    [Scope('OnPrem')]
    procedure PostAndPrintPhysInventoryOrderLine()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        // Setup.
        Initialize();
        LibraryInventory.CreateItem(Item);
        CreatePhysInventoryOrderHeader(PhysInvtOrderHeader, '');  // Location is blank.
        CreatePhysInventoryLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.", Item."No.");
        CODEUNIT.Run(CODEUNIT::"Phys. Invt. Order-Finish (Y/N)", PhysInvtOrderHeader);  // Finish Phys. Inventory Order.

        // [WHEN] Post and Print Phys. Inventory Order.
        CODEUNIT.Run(CODEUNIT::"Phys. Invt. Order-Post + Print", PhysInvtOrderHeader);

        // [THEN] Verify Posted Phys. Inventory Order Line. Verify the Location Code is blank.
        VerifyPostedPhysInventoryOrderLine(PhysInvtOrderHeader."No.", Item."No.", '');
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,ConfirmHandlerTRUE,MessageHandler')]
    [Scope('OnPrem')]
    procedure PostedPhysInventoryOrderWithMaxDescriptionItem()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [FEATURE] [Item Tracking]
        // [GIVEN] Create Item with max length Description and Description2, Create Phys. Inventory Header.
        Initialize();
        CreateItemWithMaxLengthDescription(Item);
        LibraryVariableStorage.Enqueue(false); // Enqueue value for use in ItemTrackingPageHandler.
        CreateAndPostItemJournalLine('', Item."No.", false); // Set Location to blank.
        CreatePhysInventoryOrderHeader(PhysInvtOrderHeader, '');

        // Exercise and Verify: Calculate Phys. Inventory Order Line and verify no overflow errors pop up.
        CalculatePhysInventoryLine(PhysInvtOrderHeader, '', Item."No.");

        // Exercise and Verify: Verify Phys. Inventory Recording can be created successfully as no overflow errors pop up.
        CreatePhysInventoryRecordingWithTracking(
          PhysInvtRecordLine, PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", LibraryRandom.RandDec(10, 2));
        FinishPhysInventoryRecording(PhysInvtRecordLine, PhysInvtOrderHeader."No."); // Change Phys. Inventory Recording Status to Finished.

        // Exercise and Verify: Finish Phys. Inventory Order, verify it can be posted successfully and no overflow errors pop up
        // when Description and Description2 are copied to Posted phys. Invt. Order and Posted phys. Invt. Recording page.
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] The Description and Description2 fields of Item on Posted phys. Invt. Order and Posted phys. Invt. Recording page.
        VerifyDescriptionOnPostedPhysInventoryOrderLine(PhysInvtOrderHeader."No.", Item.Description, Item."Description 2");
        VerifyDescriptionOnPostedPhysInventoryRecordingLine(Item);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingSetSerialNoPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,ConfirmHandlerTRUE,MessageHandler')]
    [Scope('OnPrem')]
    procedure PostInventoryWithTwoIdenticalSerialNo()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        NewPhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BinContent: Record "Bin Content";
        BinCode: array[2] of Code[20];
        SN: array[2] of Code[20];
    begin
        // [FEATURE] [Inventory Recording] [Item Tracking]
        // [SCENARIO 257226] The same "Serial No." can be processed twice in inventory recording if an item is moving from one bin to another.
        Initialize();

        // [GIVEN] Item with "Serial No." "SN1" is stored at bin "Bin1", with "Serial No." "SN2" at bin "Bin2"
        CreatePhysInventoryOfSNTrackingItem(PhysInvtOrderHeader, Item, BinCode, SN);

        // [GIVEN] Inventory Order and Recording with 3 lines "L1" - "L3" are created
        // [GIVEN] "L1" contains "Bin1", "SN1", Quantity 1
        FindAndUpdatePhysInvtRecordingLine(PhysInvtRecordLine, Item."No.", BinCode[1], BinCode[1], SN[1], 1);

        // [GIVEN] "L2" contains "Bin2", "SN2", Quantity 0
        FindAndUpdatePhysInvtRecordingLine(PhysInvtRecordLine, Item."No.", BinCode[2], BinCode[2], SN[2], 0);

        // [GIVEN] "L3" contains "Bin1", "SN2", Quantity 1
        CopyPhysInvtRecordingLine(NewPhysInvtRecordLine, PhysInvtRecordLine);
        UpdatePhysInvtRecordingLine(NewPhysInvtRecordLine, BinCode[1], SN[2], 1);

        // [WHEN] Finish recording and "IO" and post "IO"
        FinishPhysInventoryRecording(PhysInvtRecordLine, PhysInvtOrderHeader."No.");
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] Quantities of Bin Content for "I" are 1 for "Bin1" and "SN1" and 1 for "Bin1" and "SN2"
        VerifyBinContent(Item, PhysInvtOrderHeader."Location Code", BinCode[1], SN[1], 1);
        VerifyBinContent(Item, PhysInvtOrderHeader."Location Code", BinCode[1], SN[2], 1);

        // [THEN] Bin Content for "Bin2" doesn't present
        BinContent.SetRange("Item No.", Item."No.");
        BinContent.SetRange("Location Code", PhysInvtOrderHeader."Location Code");
        BinContent.SetRange("Bin Code", BinCode[2]);
        Assert.RecordIsEmpty(BinContent);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingSetSerialNoPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure InventoryRecordingExcessingSerialNoError()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BinCode: array[2] of Code[20];
        SN: array[2] of Code[20];
    begin
        // [FEATURE] [Inventory Recording] [Item Tracking]
        // [SCENARIO 257226] When try to post excessing "Serial No." in "Phys. Invt. Record Line" error "Serial No. XXXXXX for item XXXXXX already exists." occurs.
        Initialize();

        // [GIVEN] Item with "Serial No." "SN1" is stored at bin "Bin1", with "Serial No." "SN2" at bin "Bin2"
        CreatePhysInventoryOfSNTrackingItem(PhysInvtOrderHeader, Item, BinCode, SN);

        // [GIVEN] Inventory Order and Recording with 2 lines "L1", "L2" are created
        // [GIVEN] "L1" contains "Bin1", "SN1", Quantity 1
        FindAndUpdatePhysInvtRecordingLine(PhysInvtRecordLine, Item."No.", BinCode[1], BinCode[1], SN[1], 1);

        // [WHEN] Try to set "SN1" and Quantity 1 to "L2"
        FindPhysInvtRecordingLine(PhysInvtRecordLine, Item."No.", BinCode[2]);
        asserterror UpdatePhysInvtRecordingLine(PhysInvtRecordLine, BinCode[2], SN[1], 1);

        // [THEN] Error "Serial No. XXXXXX for item XXXXXX already exists." occurs
        Assert.ExpectedError(AlreadyExistsErr);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure CalcPhysInvtOrderLinesWhenLastUsedBinDeleted()
    var
        Location: Record Location;
        Bin: Record Bin;
        ItemJournalLine: Record "Item Journal Line";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        ItemNo: Code[20];
        ExpectedQty: Integer;
    begin
        // [SCENARIO 311486] When last used Bin is deleted then report Calc. Phys. Invt. Order Lines generates lines for existing Bins, and no error
        Initialize();
        ItemNo := LibraryInventory.CreateItemNo();
        ExpectedQty := LibraryRandom.RandInt(10);

        // [GIVEN] Location with Bins "B1" and B2"
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Bin Mandatory", true);
        Location.Modify(true);
        LibraryWarehouse.CreateNumberOfBins(Location.Code, '', '', 2, false);

        // [GIVEN] Bin "B1" had 10 PCS of Item
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, Location.Code, Bin.Code, ExpectedQty);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Positive and Negative Adjustments each for 5 PCS of the Item and Bin "B2"
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 2);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, Location.Code, Bin.Code, LibraryRandom.RandInt(10));
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, Location.Code, Bin.Code, ItemJournalLine.Quantity);
        ItemJournalLine.Validate("Entry Type", ItemJournalLine."Entry Type"::"Negative Adjmt.");
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Bin "B2" was deleted
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 2); // required to prevent error when Bin is deleted
        Bin.Delete(true);
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);

        // [GIVEN] Phys. Invt. Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Phys. Invt. Order Lines for the Item with Calc. Qty. Expected enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, ItemNo, '', true, true, false);

        // [THEN] Phys. Invt. Order Line is created with 10 PCS and Bin "B1"
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, 1);
        PhysInvtOrderLine.FindFirst();
        PhysInvtOrderLine.TestField("Bin Code", Bin.Code);
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", ExpectedQty);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure CalcPhysInvtOrderBinsWhenLastUsedBinDeleted()
    var
        Location: Record Location;
        Bin: Record Bin;
        ItemJournalLine: Record "Item Journal Line";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        ItemNo: Code[20];
    begin
        // [SCENARIO 311486] When last used Bin is deleted then report Calc. Phys. Invt. Order Bins generates lines for existing Bin, and no error
        Initialize();
        ItemNo := LibraryInventory.CreateItemNo();

        // [GIVEN] Location with Bins "B1" and B2"
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Bin Mandatory", true);
        Location.Modify(true);
        LibraryWarehouse.CreateNumberOfBins(Location.Code, '', '', 2, false);

        // [GIVEN] Bin "B1" had 10 PCS of Item
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, Location.Code, Bin.Code, LibraryRandom.RandInt(10));
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Positive and Negative Adjustments each for 5 PCS of the Item and Bin "B2"
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 2);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, Location.Code, Bin.Code, LibraryRandom.RandInt(10));
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, Location.Code, Bin.Code, ItemJournalLine.Quantity);
        ItemJournalLine.Validate("Entry Type", ItemJournalLine."Entry Type"::"Negative Adjmt.");
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Bin "B2" was deleted
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 2); // required to prevent error when Bin is deleted
        Bin.Delete(true);
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);

        // [GIVEN] Phys. Invt. Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Phys. Invt. Order Bins for the Item with Calc. Qty. Expected enabled
        RunCalcPhysInvtOrderBins(PhysInvtOrderHeader, Bin);

        // [THEN] Phys. Invt. Order Line is created with Bin "B1"
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, 1);
        PhysInvtOrderLine.FindFirst();
        PhysInvtOrderLine.TestField("Bin Code", Bin.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandlerValidateText')]
    procedure CalcPhysInvtBinMultipleWhseEntriesWithoutWarning()
    var
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Bin: Record Bin;
        ItemNo: Code[20];
        I: Integer;
    begin
        // [FEATURE] [Warehouse] [Bin] [Order]
        // [SCENARIO] No warning on calc. physical inventory order on bins when the item is not blocked

        Initialize();

        // [GIVEN] Warehouse location with one bin "B"; item "I"
        CreateLocationAndBin(Location, true);
        ItemNo := LibraryInventory.CreateItemNo();
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);

        // [GIVEN] Post 3 separate positive adjustment entries for item "I" on bin "B"
        for I := 1 to 3 do
            CreateAndPostItemJournalLineWithoutTracking(Location.Code, ItemNo, Bin.Code, LibraryRandom.RandInt(100));

        // [GIVEN] Create a physical inventory order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run "Calc. Phys. Invt. Order (Bins)" for the bin "B"
        // [THEN] Message is displayed informing that one order line was created
        LibraryVariableStorage.Enqueue(StrSubstNo(LinesCreatedMsg, 1));
        RunCalcPhysInvtOrderBins(PhysInvtOrderHeader, Bin);

        // [THEN] One physical inventory order line exists for item "I"
        PhysInvtOrderLine.SetRange("Item No.", ItemNo);
        Assert.RecordCount(PhysInvtOrderLine, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandlerValidateText')]
    procedure CalcPhysInvtBinBlockedItemWarning()
    var
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Item: array[2] of Record Item;
        Bin: Record Bin;
        I: Integer;
    begin
        // [FEATURE] [Warehouse] [Bin] [Order]
        // [SCENARIO] Calc. Phys. Invt. Order (Bins) report displays a warning if an item is blocked

        Initialize();

        // [GIVEN] Warehouse location with one bin "B"; two items "I1" and "I2"
        CreateLocationAndBin(Location, true);
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);

        // [GIVEN] Post positive adjustment for items "I1" and "I2" on the bin "B"
        for I := 1 to ArrayLen(Item) do begin
            LibraryInventory.CreateItem(Item[I]);
            CreateAndPostItemJournalLineWithoutTracking(Location.Code, Item[I]."No.", Bin.Code, LibraryRandom.RandInt(100));
        end;

        // [GIVEN] Block item "I2"
        Item[2].Find();
        Item[2].Validate(Blocked, true);
        Item[2].Modify(true);

        // [GIVEN] Create a physical inventory order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run "Calc. Phys. Invt. Order (Bins)" for the bin "B"
        // [THEN] Message is displayed informing that there are blocked items that have been skipped
        // [THEN] Message is displayed informing that one order line was created
        LibraryVariableStorage.Enqueue(BlockedItemMsg);
        LibraryVariableStorage.Enqueue(StrSubstNo(LinesCreatedMsg, 1));
        RunCalcPhysInvtOrderBins(PhysInvtOrderHeader, Bin);

        // [THEN] One physical inventory order line exists for item "I1"
        PhysInvtOrderLine.SetRange("Item No.", Item[1]."No.");
        Assert.RecordCount(PhysInvtOrderLine, 1);

        // [THEN] No physical inventory order lines exist for item "I2"
        PhysInvtOrderLine.SetRange("Item No.", Item[2]."No.");
        Assert.RecordIsEmpty(PhysInvtOrderLine);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure ErrorThrownWhenBaseQtyIsRoundedTo0OnPhysInvtRecordLine()
    var
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BaseUOM: Record "Unit of Measure";
        NonBaseUOM: Record "Unit of Measure";
        NonBaseQtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal;
    begin
        // [SCENARIO] Error is thrown when base quantity is rounded to 0
        Initialize();

        // [GIVEN] Item with two unit of measures and Physical Inventory
        QtyRoundingPrecision := Round(1 / LibraryRandom.RandIntInRange(2, 10), 0.00001);
        NonBaseQtyPerUOM := Round(LibraryRandom.RandInt(5), QtyRoundingPrecision);
        CreateItemWithLotTrackingAndPhysInventory(PhysInvtRecordLine, BaseUOM, NonBaseUOM, NonBaseQtyPerUOM, QtyRoundingPrecision);
        PhysInvtRecordLine.Validate("Unit of Measure Code", NonBaseUOM.Code);

        // [WHEN] Quantity is set to a number that will round the base quantity to 0
        asserterror PhysInvtRecordLine.Validate(Quantity, 1 / LibraryRandom.RandIntInRange(100, 1000));

        // [THEN] Error is thrown
        Assert.ExpectedError(RoundingTo0Err);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure ErrorThrownWhenQtyIsRoundedTo0OnPhysInvtRecordLine()
    var
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BaseUOM: Record "Unit of Measure";
        NonBaseUOM: Record "Unit of Measure";
        NonBaseQtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal;
    begin
        // [SCENARIO] Error is thrown when quantity is rounded to 0
        Initialize();

        // [GIVEN] Item with two unit of measures and Physical Inventory
        QtyRoundingPrecision := Round(1 / LibraryRandom.RandIntInRange(2, 10), 0.00001);
        NonBaseQtyPerUOM := Round(LibraryRandom.RandInt(5), QtyRoundingPrecision);
        CreateItemWithLotTrackingAndPhysInventory(PhysInvtRecordLine, BaseUOM, NonBaseUOM, NonBaseQtyPerUOM, QtyRoundingPrecision);
        PhysInvtRecordLine.Validate("Unit of Measure Code", BaseUOM.Code);

        // [WHEN] Quantity is set to a number that will get rounded to 0
        asserterror PhysInvtRecordLine.Validate(Quantity, 1 / LibraryRandom.RandIntInRange(100, 1000));

        // [THEN] Error is thrown
        Assert.ExpectedError(RoundingErr);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure BaseQtyIsRoundedWithRoundingPrecisionSpecifiedOnPhysInvtRecordLine()
    var
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BaseUOM: Record "Unit of Measure";
        NonBaseUOM: Record "Unit of Measure";
        NonBaseQtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal;
    begin
        // [SCENARIO] Base quantity is rounded with the specified rounding precision
        Initialize();

        // [GIVEN] Item with two unit of measures and Physical Inventory
        QtyRoundingPrecision := Round(1 / LibraryRandom.RandIntInRange(2, 10), 0.00001);
        NonBaseQtyPerUOM := Round(LibraryRandom.RandInt(5), QtyRoundingPrecision);
        CreateItemWithLotTrackingAndPhysInventory(PhysInvtRecordLine, BaseUOM, NonBaseUOM, NonBaseQtyPerUOM, QtyRoundingPrecision);
        PhysInvtRecordLine.Validate("Unit of Measure Code", NonBaseUOM.Code);

        // [WHEN] Quantity is set to a number
        PhysInvtRecordLine.Validate(Quantity, LibraryRandom.RandDecInDecimalRange(5, 10, 2));

        // [THEN] Base quantity is rounded using the specified rounding precision
        Assert.AreEqual(Round(PhysInvtRecordLine.Quantity * NonBaseQtyPerUOM, QtyRoundingPrecision), PhysInvtRecordLine."Quantity (Base)", 'Base quantity is not rounded correctly.');
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure BaseQtyIsRoundedWithRoundingPrecisionUnspecifiedOnPhysInvtRecordLine()
    var
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BaseUOM: Record "Unit of Measure";
        NonBaseUOM: Record "Unit of Measure";
        NonBaseQtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal;
        QtyToSet: Decimal;
    begin
        // [SCENARIO] Base quantity is rounded with the default rounding precision
        Initialize();

        // [GIVEN] Item with two unit of measures and Physical Inventory
        QtyRoundingPrecision := 0;
        NonBaseQtyPerUOM := LibraryRandom.RandInt(5);
        CreateItemWithLotTrackingAndPhysInventory(PhysInvtRecordLine, BaseUOM, NonBaseUOM, NonBaseQtyPerUOM, QtyRoundingPrecision);
        PhysInvtRecordLine.Validate("Unit of Measure Code", NonBaseUOM.Code);

        // [WHEN] Quantity is set to a number
        QtyToSet := LibraryRandom.RandDecInDecimalRange(5, 10, 6);
        PhysInvtRecordLine.Validate(Quantity, QtyToSet);

        // [THEN] Quantity is rounded with the default rounding precision
        Assert.AreEqual(Round(QtyToSet, 0.00001), PhysInvtRecordLine.Quantity, 'Qty. is not rounded correctly.');

        // [THEN] Base quantity is rounded using the default rounding precision
        Assert.AreEqual(Round(PhysInvtRecordLine.Quantity * NonBaseQtyPerUOM, 0.00001), PhysInvtRecordLine."Quantity (Base)", 'Base quantity is not rounded correctly.');
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure BaseQtyIsRoundedWithRoundingPrecisionOnPhysInvtRecordLine()
    var
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        BaseUOM: Record "Unit of Measure";
        NonBaseUOM: Record "Unit of Measure";
        NonBaseQtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal;
    begin
        // [SCENARIO] Base quantity is rounded with the specified rounding precision
        Initialize();

        // [GIVEN] Item with two unit of measures and Physical Inventory
        QtyRoundingPrecision := Round(1 / LibraryRandom.RandIntInRange(2, 10), 0.00001);
        NonBaseQtyPerUOM := Round(LibraryRandom.RandIntInRange(5, 10), QtyRoundingPrecision);
        CreateItemWithLotTrackingAndPhysInventory(PhysInvtRecordLine, BaseUOM, NonBaseUOM, NonBaseQtyPerUOM, QtyRoundingPrecision);
        PhysInvtRecordLine.Validate("Unit of Measure Code", NonBaseUOM.Code);

        // [WHEN] Quantity is set to a number that will round the base quantity to a number closer to max
        PhysInvtRecordLine.Validate(Quantity, (NonBaseQtyPerUOM - 1) / NonBaseQtyPerUOM);

        // [THEN] Base quantity is rounded using the specified rounding precision
        Assert.AreEqual(Round(NonBaseQtyPerUOM - 1, QtyRoundingPrecision), PhysInvtRecordLine."Quantity (Base)", 'Base quantity is not rounded correctly.');
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,ConfirmHandlerTRUE,MessageHandler')]
    procedure NegativeRecordingWithItemTrackingFromLocationWithBin()
    var
        Location: Record Location;
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotNo: Code[50];
    begin
        // [FEATURE] [Item Tracking] [Warehouse]
        // [SCENARIO 402604] Stan can post physical inventory order for negative adjustment with item tracking at location with mandatory bin.
        Initialize();

        // [GIVEN] Lot-tracked item.
        LibraryItemTracking.CreateLotItem(Item);

        // [GIVEN] Post 20 pcs of the item to inventory, assign lot no. "L".
        LibraryVariableStorage.Enqueue(false);
        CreateLocation(Location, Item."No.", true);
        FindItemLedgerEntry(ItemLedgerEntry, ItemLedgerEntry."Entry Type"::"Positive Adjmt.", Item."No.");
        LotNo := ItemLedgerEntry."Lot No.";

        // [GIVEN] Create physical inventory order, calculate lines.
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, false);

        // [GIVEN] Create phys. inventory recording for 15 pcs, select lot no. "L".
        // [GIVEN] Finish the recording.
        CreatePhysInventoryRecordingWithTracking(
          PhysInvtRecordLine, PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", LibraryRandom.RandInt(10));
        FinishPhysInventoryRecording(PhysInvtRecordLine, PhysInvtOrderHeader."No.");

        // [WHEN] Finish and post the phys. inventory order (negative adjustment for 5 pcs).
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] The physical inventory order is successfully posted.
        FindItemLedgerEntry(ItemLedgerEntry, ItemLedgerEntry."Entry Type"::"Negative Adjmt.", Item."No.");
        ItemLedgerEntry.TestField("Lot No.", LotNo);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,ConfirmHandlerTRUE,MessageHandler')]
    procedure PostPhysInventoryOrderWithPositiveNegativeAdjustmentLine()
    var
        Location: Record Location;
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        ItemLedgerEntry: Record "Item Ledger Entry";
        PstdPhysInvtOrderHeader: Record "Pstd. Phys. Invt. Order Hdr";
        Bin: Record Bin;
        PhysInvtCalcQtyOne: Codeunit "Phys. Invt.-Calc. Qty. One";
        BinCode: array[2] of Code[20];
    begin
        // [SCENARIO 428294] Post Phys. Inventory Order with added positive adjustment should not show error
        Initialize();

        // [GIVEN] Lot-tracked item.
        LibraryItemTracking.CreateLotItem(Item);

        // [GIVEN] Post 20 pcs of the item to inventory, assign lot no. "L".
        LibraryVariableStorage.Enqueue(false);
        CreateLocation(Location, Item."No.", true);
        // [GIVEN] Bins: Bin1 and Bin2
        LibraryWarehouse.FindBin(Bin, Location.Code, '', 1);
        BinCode[1] := Bin.Code;
        LibraryWarehouse.CreateBin(Bin, Location.Code, 'Bin2', '', '');
        BinCode[2] := Bin.Code;
        FindItemLedgerEntry(ItemLedgerEntry, ItemLedgerEntry."Entry Type"::"Positive Adjmt.", Item."No.");

        // [GIVEN] Create physical inventory order, calculate lines.
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, false);

        // [GIVEN] Create phys. inventory recording for 15 pcs, select lot no. "L".
        // [GIVEN] Add additional Phys. Inventory recording with Serial No. and quantity 1.
        CreatePhysInventoryRecordingWithTracking(
          PhysInvtRecordLine[1], PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", LibraryRandom.RandInt(10));
        PhysInvtRecordHeader.Get(PhysInvtOrderHeader."No.", PhysInvtRecordLine[1]."Recording No.");
        PhysInvtRecordHeader.Validate("Allow Recording Without Order", true);
        PhysInvtRecordHeader.Modify();
        FindPhysInvtRecordingLine(PhysInvtRecordLine[1], Item."No.", BinCode[1]);
        PhysInvtRecordLine[1].Validate("Serial No.", 'SN1');
        PhysInvtRecordLine[1].Modify();

        CreatePhysInvtRecordLine(
          PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", 1);
        PhysInvtRecordLine[2].Validate("Location Code", PhysInvtRecordLine[1]."Location Code");
        PhysInvtRecordLine[2].Validate("Lot No.", PhysInvtRecordLine[1]."Lot No.");
        PhysInvtRecordLine[2].Validate("Bin Code", BinCode[2]);
        PhysInvtRecordLine[2].Validate("Serial No.", 'SN2');
        PhysInvtRecordLine[2].Modify();

        // [GIVEN] Finish the recording.
        FinishPhysInventoryRecording(PhysInvtRecordLine[1], PhysInvtOrderHeader."No.");

        // [GIVEN] Calculate expected quantity for added line of Phys. Inventory Order
        FindPhysInventoryOrderLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.");
        PhysInvtOrderLine.Next();
        PhysInvtCalcQtyOne.Run(PhysInvtOrderLine);

        // [WHEN] Finish and post the phys. inventory order (negative adjustment for 5 pcs and positive for 1 pcs)
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] The physical inventory order is successfully posted.
        PstdPhysInvtOrderHeader.SetRange("Pre-Assigned No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PstdPhysInvtOrderHeader, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesForItemWithoutTransactionsWithItemWithoutTransactionsLocationMandatory()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is mandatory
        SetLocationMandatory(true);

        // [GIVEN] Item exists
        LibraryInventory.CreateItem(Item);

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Items With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, true);

        // [THEN] Physical Inventory Order Line is created for every location without mandatory bin
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, GetNoOfLocationsWithoutBinMandatory());

        // [THEN] Physical Inventory Order Lines are created with 0 PCS
        PhysInvtOrderLine.FindSet();
        repeat
            PhysInvtOrderLine.TestField("Qty. Expected (Base)", 0);
        until PhysInvtOrderLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesForItemWithoutTransactionsWithItemWithoutTransactionsLocationNotMandatory()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is not mandatory
        SetLocationMandatory(false);

        // [GIVEN] Item exists
        LibraryInventory.CreateItem(Item);

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Items With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, true);

        // [THEN] Physical Inventory Order Line is created for every location without mandatory bin + for empty location
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, (GetNoOfLocationsWithoutBinMandatory() + 1));

        // [THEN] Physical Inventory Order Lines are created with 0 PCS
        PhysInvtOrderLine.FindSet();
        repeat
            PhysInvtOrderLine.TestField("Qty. Expected (Base)", 0);
        until PhysInvtOrderLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesForItemVariantsWithoutTransactionsWithItemVariantsWithoutTransactionsLocationMandatory()
    var
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is mandatory
        SetLocationMandatory(true);

        // [GIVEN] Item exists with variant not mandatory
        LibraryInventory.CreateItem(Item);
        SetVariantMandatory(Item, false);

        // [GIVEN] Two different item variants exist
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        Clear(ItemVariant);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Item Variants With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, true);

        // [THEN] Physical Inventory Order Lines are created for all combinations of locations and variants and for item without variant code
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, 3 * GetNoOfLocationsWithoutBinMandatory());

        // [THEN] Physical Inventory Order Lines are created with 0 PCS
        PhysInvtOrderLine.FindSet();
        repeat
            PhysInvtOrderLine.TestField("Qty. Expected (Base)", 0);
        until PhysInvtOrderLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesForItemVariantsWithoutTransactionsWithItemVariantsWithoutTransactionsLocationNotMandatory()
    var
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is mandatory
        SetLocationMandatory(false);

        // [GIVEN] Item exists with variant not mandatory
        LibraryInventory.CreateItem(Item);
        SetVariantMandatory(Item, false);

        // [GIVEN] Two different item variants exist
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        Clear(ItemVariant);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Item Variants With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, true);

        // [THEN] Physical Inventory Order Lines are created for all combinations of locations and variants and for item without variant code + for empty location
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, 3 * (GetNoOfLocationsWithoutBinMandatory() + 1));

        // [THEN] Physical Inventory Order Lines are created with 0 PCS
        PhysInvtOrderLine.FindSet();
        repeat
            PhysInvtOrderLine.TestField("Qty. Expected (Base)", 0);
        until PhysInvtOrderLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('ItemTrackingPageHandler,MessageHandler')]
    procedure CalcPhysInvtOrderLinesForItemWithoutTransactionsWithItemWithTransactions()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is not mandatory
        SetLocationMandatory(false);

        // [GIVEN] Item without mandatory variants with transactions exists
        CreateItemWithItemTrackingCode(Item, CreateItemTrackingCode(true, false));
        SetVariantMandatory(Item, false);
        LibraryVariableStorage.Enqueue(false);
        CreateAndPostItemJournalLine('', Item."No.", false);
        FindItemLedgerEntry(ItemLedgerEntry, Item."No.");

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Items With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '=''''', true, true, true);

        // [THEN] Physical Inventory Order Line is created with the qty. equal to created Item Ledger Entry
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordCount(PhysInvtOrderLine, 1);
        PhysInvtOrderLine.FindFirst();
        PhysInvtOrderLine.TestField("Qty. Expected (Base)", ItemLedgerEntry.Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesNotForItemWithoutTransactionsWithoutItemWithTransactionsLocationMandatory()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is mandatory
        SetLocationMandatory(true);

        // [GIVEN] Item exists
        LibraryInventory.CreateItem(Item);

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Items With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, false);

        // [THEN] Physical Inventory Order Line is not created
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordIsEmpty(PhysInvtOrderLine);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesNotForItemWithoutTransactionsWithoutItemWithTransactionsLocationNotMandatory()
    var
        Item: Record Item;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
    begin
        Initialize();

        // [GIVEN] Location is not mandatory
        SetLocationMandatory(false);

        // [GIVEN] Item exists
        LibraryInventory.CreateItem(Item);

        // [GIVEN] Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);

        // [WHEN] Run report Calc. Physical Inventory Order Lines for the Item with Include Items With No Transactions enabled
        CalculatePhysInvtOrderLines(PhysInvtOrderHeader, Item."No.", '', true, true, false);

        // [THEN] Physical Inventory Order Line is not created
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.RecordIsEmpty(PhysInvtOrderLine);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CalcPhysInvtOrderLinesFilterServiceAndNonInventoryItems()
    var
        InventoryItem, NonInventoryItem, ServiceItem : Record Item;
        Location: Record Location;
        PurchaseHeader: Record "Purchase Header";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        ItemFilter: Text;
    begin
        // [SCENARIO 619702] Physical Inventory Order should only calculate lines for Inventory type items, excluding Service and Non-Inventory items.
        Initialize();

        // [GIVEN] A location without directed put-away and pick
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);

        // [GIVEN] Create Three items: Inventory type, Service type, and Non-Inventory type.
        LibraryInventory.CreateItem(InventoryItem);
        LibraryInventory.CreateServiceTypeItem(ServiceItem);
        LibraryInventory.CreateNonInventoryTypeItem(NonInventoryItem);
        ItemFilter := InventoryItem."No." + '|' + ServiceItem."No." + '|' + NonInventoryItem."No.";

        // [GIVEN] Create a purchase order for all three items to create inventory.
        CreatePurchaseOrder(PurchaseHeader, Location.Code);
        CreatePurchaseLineWithUnitCost(PurchaseHeader, InventoryItem."No.");
        CreatePurchaseLineWithUnitCost(PurchaseHeader, NonInventoryItem."No.");
        CreatePurchaseLineWithUnitCost(PurchaseHeader, ServiceItem."No.");

        // [GIVEN] Receive the purchase order.
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        Commit();

        // [GIVEN] Create Physical Inventory Order
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        PhysInvtOrderHeader.Validate("Location Code", Location.Code);
        PhysInvtOrderHeader.Modify(true);

        // [WHEN] Run Calculate Lines to calculate physical inventory order lines.
        CalculatePhysInvtOrderLinesForAllItems(PhysInvtOrderHeader, Location.Code, ItemFilter);

        // [THEN] Only the Inventory type item should be included in the Physical Inventory Order lines
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        Assert.AreEqual(1, PhysInvtOrderLine.Count, OnlyInventoryTypeItemErr);

        // [THEN] Service and Non-Inventory items should not be included
        PhysInvtOrderLine.SetRange("Item No.", ServiceItem."No.");
        Assert.AreEqual(0, PhysInvtOrderLine.Count, StrSubstNo(ItemNotBeIncludedErr, ServiceItem.Type));

        PhysInvtOrderLine.SetRange("Item No.", NonInventoryItem."No.");
        Assert.AreEqual(0, PhysInvtOrderLine.Count, StrSubstNo(ItemNotBeIncludedErr, NonInventoryItem.Type));
    end;

    [Test]
    [HandlerFunctions('CalcPhysOrderLinesRequestPageHandler,CalculateQuantityExpectedStrMenuHandler,ConfirmHandlerTRUE,MessageHandler')]
    [Scope('OnPrem')]
    procedure CopyLinksOnPostingPhysInvtOrder()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PstdPhysInvtOrderHdr: Record "Pstd. Phys. Invt. Order Hdr";
        PstdPhysInvtRecordHdr: Record "Pstd. Phys. Invt. Record Hdr";
        OrderLink: Text[2048];
        RecordingLink: Text[2048];
    begin
        // [FEATURE] [Record Link]
        // [SCENARIO] Record Links on Phys. Invt. Order Header and Phys. Invt. Recording Header are copied to their posted counterparts when the order is posted.
        Initialize();

        // [GIVEN] Phys. Invt. Order with one finished Recording
        CreatePhysInventoryOrderWithFinishedRecording(PhysInvtOrderHeader, Item, Location, 5, 5);

        // [GIVEN] Record Link is added to the Phys. Invt. Order Header
        OrderLink := CreateRecordLink(PhysInvtOrderHeader);

        // [GIVEN] Record Link is added to the Phys. Invt. Recording Header
        PhysInvtRecordHeader.SetRange("Order No.", PhysInvtOrderHeader."No.");
        PhysInvtRecordHeader.FindFirst();
        RecordingLink := CreateRecordLink(PhysInvtRecordHeader);

        // [WHEN] Phys. Invt. Order is finished and posted
        FinishAndPostPhysInventoryOrder(PhysInvtOrderHeader);

        // [THEN] Record Link is copied to Posted Phys. Invt. Order Header
        if PhysInvtOrderHeader."Posting No." <> '' then
            PstdPhysInvtOrderHdr.Get(PhysInvtOrderHeader."Posting No.")
        else
            PstdPhysInvtOrderHdr.Get(PhysInvtOrderHeader."No.");
        PstdPhysInvtOrderHdr.TestField("Pre-Assigned No.", PhysInvtOrderHeader."No.");
        VerifyRecordLinkUrl(PstdPhysInvtOrderHdr.RecordId, OrderLink);

        // [THEN] Record Link is copied to Posted Phys. Invt. Recording Header
        PstdPhysInvtRecordHdr.SetRange("Order No.", PstdPhysInvtOrderHdr."No.");
        PstdPhysInvtRecordHdr.FindFirst();
        VerifyRecordLinkUrl(PstdPhysInvtRecordHdr.RecordId, RecordingLink);
    end;

    [Test]
    procedure NewLotWithExpirationDateRecordedAndPosted()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ReservationEntry: Record "Reservation Entry";
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A newly found lot that requires a manual expiration date can be recorded with the date and posted as a positive adjustment.
        Initialize();

        // [GIVEN] Lot-tracked item "I" with mandatory manual expiration date entry and no inventory.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);

        // [GIVEN] Physical inventory order line for "I" with calculated expected quantity 0.
        CreatePhysInvtOrderWithCalculatedLine(PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", Location.Code);

        // [GIVEN] Recording line for new lot "L" with expiration date "D".
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
        CreatePhysInvtRecordLineWithLot(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", LotNo, LibraryRandom.RandInt(10));

        // [THEN] Expiration Date is editable and shown as mandatory for the new lot.
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsTrue(ExpirationDateEditable, 'Expiration Date must be editable for a new lot.');
        Assert.IsTrue(ExpirationDateMandatory, 'Expiration Date must be mandatory for a new lot.');

        PhysInvtRecordLine.Validate("Expiration Date", ExpirationDate);
        PhysInvtRecordLine.Modify(true);

        // [WHEN] Finish the recording and the order.
        FinishPhysInvtRecordingSilently(PhysInvtRecordHeader);
        FinishPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The positive difference reservation entry carries expiration date "D".
        ReservationEntry.SetRange("Source Type", Database::"Phys. Invt. Order Line");
        ReservationEntry.SetRange("Source ID", PhysInvtOrderHeader."No.");
        ReservationEntry.SetRange("Lot No.", LotNo);
        ReservationEntry.FindFirst();
        ReservationEntry.TestField(Positive, true);
        ReservationEntry.TestField("Expiration Date", ExpirationDate);

        // [WHEN] Post the order.
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] Item ledger entry for lot "L" has expiration date "D".
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::"Positive Adjmt.");
        ItemLedgerEntry.SetRange("Lot No.", LotNo);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Expiration Date", ExpirationDate);

        // [THEN] Posted recording line keeps expiration date "D".
        VerifyPostedRecordingLineExpirationDate(PhysInvtOrderHeader, PhysInvtRecordLine, ExpirationDate);
    end;

    [Test]
    procedure ExistingLotExpirationDateIsTakenOverAndCannotBeChanged()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Selecting an existing lot fills its established expiration date, which cannot be changed on the recording line.
        Initialize();

        // [GIVEN] Lot-tracked item "I" with expiration dates. Lot "L" with expiration date "D" is in inventory.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate, LibraryRandom.RandIntInRange(10, 20));

        CreatePhysInvtOrderWithCalculatedLine(PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", Location.Code);
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");

        // [WHEN] Lot "L" is entered on a recording line.
        CreatePhysInvtRecordLineWithLot(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", LotNo, LibraryRandom.RandInt(5));

        // [THEN] Expiration Date is "D" and is neither editable nor mandatory.
        PhysInvtRecordLine.TestField("Expiration Date", ExpirationDate);
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsFalse(ExpirationDateEditable, 'Expiration Date of an existing lot must not be editable.');
        Assert.IsFalse(ExpirationDateMandatory, 'Expiration Date of an existing lot must not be mandatory.');

        // [THEN] A different expiration date cannot be entered.
        asserterror PhysInvtRecordLine.Validate("Expiration Date", ExpirationDate + 1);
        Assert.ExpectedError(Format(ExpirationDate));
    end;

    [Test]
    procedure ConflictingExpirationDatesForSameNewLotBlockFinishingRecording()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Recording lines for the same newly found lot with different expiration dates cannot be finished.
        Initialize();

        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreatePhysInvtOrderWithCalculatedLine(PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", Location.Code);

        // [GIVEN] Two recording lines for new lot "L" with expiration dates "D1" and "D2".
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
        CreatePhysInvtRecordLineWithLot(PhysInvtRecordLine[1], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", LotNo, LibraryRandom.RandInt(5));
        PhysInvtRecordLine[1].Validate("Expiration Date", ExpirationDate);
        PhysInvtRecordLine[1].Modify(true);
        CreatePhysInvtRecordLineWithLot(PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", LotNo, LibraryRandom.RandInt(5));
        PhysInvtRecordLine[2].Validate("Expiration Date", ExpirationDate + 1);
        PhysInvtRecordLine[2].Modify(true);

        // [WHEN] Finish the recording.
        asserterror FinishPhysInvtRecordingSilently(PhysInvtRecordHeader);

        // [THEN] Field-conflict error on Expiration Date.
        Assert.ExpectedTestFieldError(PhysInvtRecordLine[1].FieldCaption("Expiration Date"), Format(ExpirationDate + 1));
    end;

    [Test]
    [HandlerFunctions('CopyPhysInvtRecordingRequestPageHandler')]
    procedure CopyLineKeepsExpirationDateAndClearsSerialNo()
    var
        ItemTrackingCode: Record "Item Tracking Code";
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        CopiedPhysInvtRecordLine: Record "Phys. Invt. Record Line";
        CopyPhysInvtRecording: Report "Copy Phys. Invt. Recording";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Copy Line preserves Expiration Date and still clears Serial No.
        Initialize();

        // [GIVEN] Serial and lot tracked item with expiration dates, recording line for new serial no. and new lot "L" with expiration date "D".
        CreateExpirationItemTrackingCode(ItemTrackingCode, true, true, false, true);
        CreateItemWithItemTrackingCode(Item, ItemTrackingCode.Code);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        CreateRecordLine(
          PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", LibraryUtility.GenerateGUID(), LotNo, '', 1, ExpirationDate);

        // [WHEN] Copy the recording line.
        Commit(); // Commit required before running a report with a request page.
        CopyPhysInvtRecording.SetPhysInvtRecordLine(PhysInvtRecordLine);
        CopyPhysInvtRecording.Run();

        // [THEN] The copy has lot "L" and expiration date "D", but no serial no.
        CopiedPhysInvtRecordLine.SetRange("Order No.", PhysInvtRecordLine."Order No.");
        CopiedPhysInvtRecordLine.SetRange("Recording No.", PhysInvtRecordLine."Recording No.");
        CopiedPhysInvtRecordLine.SetFilter("Line No.", '<>%1', PhysInvtRecordLine."Line No.");
        CopiedPhysInvtRecordLine.FindFirst();
        CopiedPhysInvtRecordLine.TestField("Lot No.", LotNo);
        CopiedPhysInvtRecordLine.TestField("Expiration Date", ExpirationDate);
        CopiedPhysInvtRecordLine.TestField("Serial No.", '');
    end;

    [Test]
    procedure ExpirationDateNotAllowedForItemWithoutExpirationDates()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Expiration Date is neither editable nor mandatory and cannot be entered when the item tracking code doesn't use expiration dates.
        Initialize();

        // [GIVEN] Lot-tracked item whose item tracking code doesn't use expiration dates.
        LibraryItemTracking.CreateLotItem(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');

        // [WHEN] Record a new lot.
        CreateRecordLine(
          PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LibraryUtility.GenerateGUID(), '', LibraryRandom.RandInt(10), 0D);

        // [THEN] Expiration Date is not editable and not mandatory, and a date cannot be entered.
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsFalse(ExpirationDateEditable, 'Expiration Date must not be editable.');
        Assert.IsFalse(ExpirationDateMandatory, 'Expiration Date must not be mandatory.');
        asserterror PhysInvtRecordLine.Validate("Expiration Date", WorkDate());
        Assert.ExpectedError(ExpirationDatesNotUsedErr);
    end;

    [Test]
    procedure ExpirationDateRequiresTrackingNo()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Expiration Date cannot be entered on a recording line without serial, lot or package no.
        Initialize();

        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');

        // [GIVEN] Recording line without tracking.
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', '', '', LibraryRandom.RandInt(10), 0D);
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsFalse(ExpirationDateEditable, 'Expiration Date must not be editable without tracking.');

        // [WHEN] Enter an expiration date.
        asserterror PhysInvtRecordLine.Validate("Expiration Date", WorkDate());

        // [THEN] An error is thrown.
        Assert.ExpectedError(TrackingRequiredForExpirationDateErr);
    end;

    [Test]
    procedure ChangingFromExistingToNewLotClearsExpirationDate()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ExistingLotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] The expiration date taken over from an existing lot is cleared and becomes editable when the lot is changed to a new one.
        Initialize();

        // [GIVEN] Existing lot "L1" with expiration date "D".
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        ExistingLotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        PostTrackedInventory(Item."No.", Location.Code, '', '', ExistingLotNo, '', ExpirationDate, LibraryRandom.RandIntInRange(10, 20));
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');

        // [GIVEN] Recording line for lot "L1" gets expiration date "D".
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', ExistingLotNo, '', LibraryRandom.RandInt(5), 0D);
        PhysInvtRecordLine.TestField("Expiration Date", ExpirationDate);

        // [WHEN] Change the lot to a new lot "L2".
        PhysInvtRecordLine.Validate("Lot No.", LibraryUtility.GenerateGUID());

        // [THEN] Expiration Date is cleared and editable.
        PhysInvtRecordLine.TestField("Expiration Date", 0D);
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsTrue(ExpirationDateEditable, 'Expiration Date must be editable for a new lot.');
    end;

    [Test]
    [HandlerFunctions('InvtOrderTrackingLinesPageHandler')]
    procedure RecordLineLookupFillsExpirationDateOfExistingLot()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Selecting an existing lot in the tracking lookup brings its expiration date back to the recording line.
        Initialize();

        // [GIVEN] Existing lot "L" with expiration date "D".
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate, LibraryRandom.RandIntInRange(10, 20));
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', '', '', LibraryRandom.RandInt(5), 0D);

        // [WHEN] Select lot "L" in the tracking lookup.
        PhysInvtRecordLine.ShowUsedTrackLines();

        // [THEN] The recording line has lot "L" and expiration date "D".
        PhysInvtRecordLine.TestField("Lot No.", LotNo);
        PhysInvtRecordLine.TestField("Expiration Date", ExpirationDate);
    end;

    [Test]
    procedure RecordingSubformShowsExpirationDateAsEditableAndMandatoryOnlyForNewTracking()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        NewLotPhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ExistingLotPhysInvtRecordLine: Record "Phys. Invt. Record Line";
        PhysInvtRecordingSubform: TestPage "Phys. Invt. Recording Subform";
        ExistingLotNo: Code[50];
        ExistingExpirationDate: Date;
        NewExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date] [UI]
        // [SCENARIO 361067] The recording subform shows Expiration Date as editable and mandatory for a new lot, and as read-only for an existing lot.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Existing lot "L1" with expiration date "D1".
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        ExistingLotNo := LibraryUtility.GenerateGUID();
        ExistingExpirationDate := WorkDate() + 10;
        NewExpirationDate := ExistingExpirationDate + 7;
        PostTrackedInventory(Item."No.", Location.Code, '', '', ExistingLotNo, '', ExistingExpirationDate, LibraryRandom.RandIntInRange(10, 20));
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');

        // [GIVEN] Recording lines for a new lot and for lot "L1".
        CreateRecordLine(
          NewLotPhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LibraryUtility.GenerateGUID(), '', LibraryRandom.RandInt(5), 0D);
        CreateRecordLine(
          ExistingLotPhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', ExistingLotNo, '', LibraryRandom.RandInt(5), 0D);

        // [WHEN] Open the recording lines page on the new lot line.
        PhysInvtRecordingSubform.OpenEdit();
        PhysInvtRecordingSubform.GoToRecord(NewLotPhysInvtRecordLine);

        // [THEN] Expiration Date is editable and mandatory, and a date can be entered.
        Assert.IsTrue(PhysInvtRecordingSubform."Expiration Date".Editable(), 'Expiration Date must be editable for a new lot.');
        Assert.IsTrue(PhysInvtRecordingSubform."Expiration Date".ShowMandatory(), 'Expiration Date must be mandatory for a new lot.');
        PhysInvtRecordingSubform."Expiration Date".SetValue(NewExpirationDate);

        // [WHEN] Move to the existing lot line.
        PhysInvtRecordingSubform.GoToRecord(ExistingLotPhysInvtRecordLine);

        // [THEN] Expiration Date is neither editable nor mandatory.
        Assert.IsFalse(PhysInvtRecordingSubform."Expiration Date".Editable(), 'Expiration Date must not be editable for an existing lot.');
        Assert.IsFalse(PhysInvtRecordingSubform."Expiration Date".ShowMandatory(), 'Expiration Date must not be mandatory for an existing lot.');
        PhysInvtRecordingSubform.Close();

        // [THEN] The date entered on the page is stored on the new lot line.
        NewLotPhysInvtRecordLine.Get(NewLotPhysInvtRecordLine."Order No.", NewLotPhysInvtRecordLine."Recording No.", NewLotPhysInvtRecordLine."Line No.");
        NewLotPhysInvtRecordLine.TestField("Expiration Date", NewExpirationDate);
    end;

    [Test]
    procedure ExistingLotPositiveDifferenceKeepsEstablishedExpirationDate()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        PstdExpInvtOrderTracking: Record "Pstd.Exp.Invt.Order.Tracking";
        OrderNo: Code[20];
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A positive difference of an existing lot is posted with the established expiration date, which is not changed.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Lot "L" with expiration date "D" and quantity 10 is in inventory.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate, 10);

        // [GIVEN] The expected tracking line of the order line shows expiration date "D".
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        VerifyExpectedTrackingExpirationDate(PhysInvtOrderLine, '', LotNo, '', ExpirationDate);

        // [GIVEN] Two recording lines for lot "L" with quantities 8 and 5.
        CreateRecordLine(PhysInvtRecordLine[1], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 8, 0D);
        CreateRecordLine(PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 5, 0D);

        // [THEN] Both recording lines have the established expiration date "D".
        PhysInvtRecordLine[1].TestField("Expiration Date", ExpirationDate);
        PhysInvtRecordLine[2].TestField("Expiration Date", ExpirationDate);

        // [WHEN] Finish the recording and the order.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        OrderNo := PhysInvtOrderHeader."No.";

        // [THEN] The positive difference reservation entry has expiration date "D".
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo, '', true, ExpirationDate);

        // [WHEN] Post the order.
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The positive adjustment has expiration date "D" and no entry of lot "L" has another expiration date.
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo, '', ExpirationDate);
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Lot No.", LotNo);
        ItemLedgerEntry.SetFilter("Expiration Date", '<>%1', ExpirationDate);
        Assert.RecordIsEmpty(ItemLedgerEntry);

        // [THEN] The posted expected tracking line keeps expiration date "D".
        PstdExpInvtOrderTracking.Get(GetPostedPhysInvtOrderNo(PhysInvtOrderHeader), PhysInvtOrderLine."Line No.", '', LotNo, '');
        PstdExpInvtOrderTracking.TestField("Expiration Date", ExpirationDate);
    end;

    [Test]
    procedure ExpectedTrackingAndPostingUseReclassifiedLotExpirationDate()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        PstdExpInvtOrderTracking: Record "Pstd.Exp.Invt.Order.Tracking";
        OrderNo: Code[20];
        LotNo: Code[50];
        ExpirationDate: array[2] of Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Expected tracking, the recording line, the difference reservation and posting use the current expiration date of a lot whose date was changed by a reclassification.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Lot "L" with quantity 10 is posted with expiration date "D1".
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate[1] := WorkDate() + 10;
        ExpirationDate[2] := ExpirationDate[1] + 7;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate[1], 10);

        // [GIVEN] The expiration date of lot "L" is changed to "D2" by an item reclassification journal.
        ReclassifyLotExpirationDate(Item."No.", Location.Code, LotNo, 10, ExpirationDate[2]);

        // [WHEN] Create a physical inventory order line and calculate the expected quantity.
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');

        // [THEN] The expected tracking line has the current expiration date "D2".
        VerifyExpectedTrackingExpirationDate(PhysInvtOrderLine, '', LotNo, '', ExpirationDate[2]);

        // [GIVEN] Recording line for lot "L" with quantity 12.
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 12, 0D);
        PhysInvtRecordLine.TestField("Expiration Date", ExpirationDate[2]);

        // [WHEN] Finish the recording and the order.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        OrderNo := PhysInvtOrderHeader."No.";

        // [THEN] The positive difference reservation entry has expiration date "D2".
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo, '', true, ExpirationDate[2]);

        // [WHEN] Post the order.
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The positive adjustment has expiration date "D2".
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo, '', ExpirationDate[2]);

        // [THEN] The posted expected tracking line has expiration date "D2".
        PstdExpInvtOrderTracking.Get(GetPostedPhysInvtOrderNo(PhysInvtOrderHeader), PhysInvtOrderLine."Line No.", '', LotNo, '');
        PstdExpInvtOrderTracking.TestField("Expiration Date", ExpirationDate[2]);
    end;

    [Test]
    procedure FinishingOrderUsesLotExpirationDateReclassifiedAfterExpectedQtyCalculation()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotNo: Code[50];
        ExpirationDate: array[2] of Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] The difference reservation and posting use the current expiration date of a lot reclassified after Calculate Expected Qty.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Lot "L" with quantity 10 is posted with expiration date "D1".
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate[1] := WorkDate() + 10;
        ExpirationDate[2] := ExpirationDate[1] + 7;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate[1], 10);

        // [GIVEN] Expected quantity is calculated, so the expected tracking line has expiration date "D1".
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        VerifyExpectedTrackingExpirationDate(PhysInvtOrderLine, '', LotNo, '', ExpirationDate[1]);

        // [GIVEN] The expiration date of lot "L" is changed to "D2" by an item reclassification journal.
        ReclassifyLotExpirationDate(Item."No.", Location.Code, LotNo, 10, ExpirationDate[2]);

        // [GIVEN] Recording line for lot "L" with quantity 12 gets expiration date "D2".
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 12, 0D);
        PhysInvtRecordLine.TestField("Expiration Date", ExpirationDate[2]);

        // [WHEN] Finish the recording and the order.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);

        // [THEN] The positive difference reservation entry has expiration date "D2".
        VerifyReservationEntryExpirationDate(PhysInvtOrderHeader."No.", '', LotNo, '', true, ExpirationDate[2]);

        // [WHEN] Post the order.
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The positive adjustment has expiration date "D2".
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo, '', ExpirationDate[2]);
    end;

    [Test]
    procedure ExistingLotNegativeDifferencePostsWithoutManualExpirationDate()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        OrderNo: Code[20];
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A negative difference of an existing lot is posted without a new manual expiration date requirement.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Lot "L" with expiration date "D" and quantity 10 is in inventory.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate, 10);

        // [GIVEN] Recording line for lot "L" with quantity 4.
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 4, 0D);

        // [WHEN] Finish the recording and the order.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        OrderNo := PhysInvtOrderHeader."No.";

        // [THEN] The negative difference reservation entry has expiration date "D".
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo, '', false, ExpirationDate);

        // [WHEN] Post the order.
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] A negative adjustment of 6 pcs is posted.
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::"Negative Adjmt.");
        ItemLedgerEntry.SetRange("Lot No.", LotNo);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField(Quantity, -6);
    end;

    [Test]
    procedure FinishingRecordingReplacesWrongExpirationDateOfExistingLot()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Physical inventory doesn't change the expiration date of existing tracked stock, even if the recording line holds another date.
        Initialize();

        // [GIVEN] Lot "L" with expiration date "D" in inventory.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        PostTrackedInventory(Item."No.", Location.Code, '', '', LotNo, '', ExpirationDate, 10);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 12, 0D);

        // [GIVEN] The recording line holds another expiration date (for example set by an extension).
        PhysInvtRecordLine."Expiration Date" := ExpirationDate + 5;
        PhysInvtRecordLine.Modify();

        // [WHEN] Finish the recording.
        FinishPhysInvtRecordingSilently(PhysInvtRecordHeader);

        // [THEN] The recording line has the established expiration date "D".
        PhysInvtRecordLine.Get(PhysInvtRecordLine."Order No.", PhysInvtRecordLine."Recording No.", PhysInvtRecordLine."Line No.");
        PhysInvtRecordLine.TestField("Expiration Date", ExpirationDate);
    end;

    [Test]
    procedure NewSerialWithExpirationDateRecordedAndPosted()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A newly found serial no. with a manually entered expiration date can be finished and posted as a positive adjustment.
        Initialize();

        CreateExpirationItemTrackingCode(ItemTrackingCode, true, false, false, true);
        RecordNewTrackingAndPost(
          ItemTrackingCode, LibraryUtility.GenerateGUID(), '', '', 1, WorkDate() + 10);
    end;

    [Test]
    procedure NewPackageWithExpirationDateRecordedAndPosted()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A newly found package no. with a manually entered expiration date can be finished and posted as a positive adjustment.
        Initialize();

        CreateExpirationItemTrackingCode(ItemTrackingCode, false, false, true, true);
        RecordNewTrackingAndPost(
          ItemTrackingCode, '', '', LibraryUtility.GenerateGUID(), LibraryRandom.RandInt(10), WorkDate() + 10);
    end;

    [Test]
    procedure NewSerialAndLotWithExpirationDateRecordedAndPosted()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A newly found combination of serial no. and lot no. with a manually entered expiration date can be finished and posted.
        Initialize();

        CreateExpirationItemTrackingCode(ItemTrackingCode, true, true, false, true);
        RecordNewTrackingAndPost(
          ItemTrackingCode, LibraryUtility.GenerateGUID(), LibraryUtility.GenerateGUID(), '', 1, WorkDate() + 10);
    end;

    [Test]
    procedure NewLotWithoutAnyExpirationRuleIsPostedWithBlankExpirationDate()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] When expiration dates are used but neither manual entry nor expiration calculation requires a value, a blank date remains allowed.
        Initialize();

        CreateExpirationItemTrackingCode(ItemTrackingCode, false, true, false, false);
        RecordNewTrackingAndPost(ItemTrackingCode, '', LibraryUtility.GenerateGUID(), '', LibraryRandom.RandInt(10), 0D);
    end;

    [Test]
    procedure ItemWithoutExpirationDatesIsRecordedAndPostedAsBefore()
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Physical inventory of an item whose item tracking code doesn't use expiration dates behaves as before.
        Initialize();

        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        RecordNewTrackingAndPost(ItemTrackingCode, '', LibraryUtility.GenerateGUID(), '', LibraryRandom.RandInt(10), 0D);
    end;

    [Test]
    procedure BlankRequiredExpirationDateIsAllowedWhenFinishingButBlocksPosting()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        TrackingSpecification: Record "Tracking Specification";
        LotNo: Code[50];
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A blank mandatory expiration date adds no validation when finishing the recording and the order, but posting is blocked.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Recording line for a new lot "L" without expiration date.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        LotNo := LibraryUtility.GenerateGUID();
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', LibraryRandom.RandInt(10), 0D);

        // [THEN] Expiration Date is shown as mandatory.
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsTrue(ExpirationDateMandatory, 'Expiration Date must be mandatory for a new lot.');

        // [WHEN] Finish the recording and the order.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);

        // [THEN] No error is thrown and the reservation entry has a blank expiration date.
        VerifyReservationEntryExpirationDate(PhysInvtOrderHeader."No.", '', LotNo, '', true, 0D);

        // [WHEN] Post the order.
        asserterror PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The existing posting validation requires the expiration date.
        Assert.ExpectedErrorCode('TestField');
        Assert.ExpectedError(TrackingSpecification.FieldCaption("Expiration Date"));
    end;

    [Test]
    procedure NewLotWithExpirationCalculationPostsWithDateFromOrderPostingDate()
    var
        ExpirationDateEditable: Boolean;
        ExpirationDateMandatory: Boolean;
        ItemTrackingCode: Record "Item Tracking Code";
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ExpirationCalculation: DateFormula;
        LotNo: Code[50];
        PostingDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] When manual entry isn't required and the item has an expiration calculation, posting calculates the date from the order posting date.
        Initialize();

        // [GIVEN] Item with expiration calculation "1M" and an item tracking code that doesn't require manual expiration date entry.
        CreateExpirationItemTrackingCode(ItemTrackingCode, false, true, false, false);
        CreateItemWithItemTrackingCode(Item, ItemTrackingCode.Code);
        Evaluate(ExpirationCalculation, '<1M>');
        Item.Validate("Expiration Calculation", ExpirationCalculation);
        Item.Modify(true);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);

        // [GIVEN] Recording line for a new lot "L" without expiration date.
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        LotNo := LibraryUtility.GenerateGUID();
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', LibraryRandom.RandInt(10), 0D);

        // [THEN] Expiration Date is editable, but not mandatory.
        PhysInvtRecordLine.GetExpirationDateState(ExpirationDateEditable, ExpirationDateMandatory);
        Assert.IsTrue(ExpirationDateEditable, 'Expiration Date must be editable for a new lot.');
        Assert.IsFalse(ExpirationDateMandatory, 'Expiration Date must not be mandatory.');

        // [WHEN] Finish the recording and the order and post it.
        PostingDate := PhysInvtOrderHeader."Posting Date";
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The item ledger entry has the expiration date calculated from the order posting date.
        VerifyItemLedgerEntryExpirationDate(
          Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo, '', CalcDate(ExpirationCalculation, PostingDate));
    end;

    [Test]
    procedure DifferentNewLotsOnOneOrderLineKeepTheirOwnExpirationDates()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        OrderNo: Code[20];
        LotNo: array[2] of Code[50];
        ExpirationDate: array[2] of Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] Several new lots on one order line retain different expiration dates through finishing and posting.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry. Recording lines for new lots "L1" and "L2" with expiration dates "D1" and "D2".
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        LotNo[1] := LibraryUtility.GenerateGUID();
        LotNo[2] := LibraryUtility.GenerateGUID();
        ExpirationDate[1] := WorkDate() + 10;
        ExpirationDate[2] := ExpirationDate[1] + 7;
        CreateRecordLine(PhysInvtRecordLine[1], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo[1], '', 3, ExpirationDate[1]);
        CreateRecordLine(PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo[2], '', 4, ExpirationDate[2]);

        // [WHEN] Finish the recording and the order and post it.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        OrderNo := PhysInvtOrderHeader."No.";
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo[1], '', true, ExpirationDate[1]);
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo[2], '', true, ExpirationDate[2]);
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] Each lot has its own expiration date in the item ledger entries.
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo[1], '', ExpirationDate[1]);
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo[2], '', ExpirationDate[2]);
    end;

    [Test]
    procedure ConflictingExpirationDatesAcrossRecordingsBlockFinishingRecording()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: array[2] of Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] A recording line with another expiration date for a new lot already recorded in a finished recording cannot be finished.
        Initialize();

        // [GIVEN] The first recording with a new lot "L" and expiration date "D1" is finished.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader[1], Item."No.", Location.Code, '');
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader[2], PhysInvtOrderHeader."No.");
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        CreateRecordLine(PhysInvtRecordLine[1], PhysInvtOrderLine, PhysInvtRecordHeader[1]."Recording No.", '', LotNo, '', 3, ExpirationDate);
        FinishPhysInvtRecordingSilently(PhysInvtRecordHeader[1]);

        // [GIVEN] The second recording has lot "L" with expiration date "D2".
        CreateRecordLine(PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader[2]."Recording No.", '', LotNo, '', 2, ExpirationDate + 1);

        // [WHEN] Finish the second recording.
        asserterror FinishPhysInvtRecordingSilently(PhysInvtRecordHeader[2]);

        // [THEN] Field-conflict error on Expiration Date.
        Assert.ExpectedTestFieldError(PhysInvtRecordLine[2].FieldCaption("Expiration Date"), Format(ExpirationDate));
    end;

    [Test]
    procedure BlankAndFilledExpirationDatesForSameNewLotBlockFinishingRecording()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        LotNo: Code[50];
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] All recording lines of a newly found lot must have the same nonblank date: a blank date next to a filled date is a conflict.
        Initialize();

        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');

        // [GIVEN] Two recording lines for new lot "L", one with an expiration date and one without.
        LotNo := LibraryUtility.GenerateGUID();
        CreateRecordLine(
          PhysInvtRecordLine[1], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 3, WorkDate() + 10);
        CreateRecordLine(PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', 2, 0D);

        // [WHEN] Finish the recording.
        asserterror FinishPhysInvtRecordingSilently(PhysInvtRecordHeader);

        // [THEN] Field-conflict error on Expiration Date.
        Assert.ExpectedErrorCode('TestField');
        Assert.ExpectedError(PhysInvtRecordLine[1].FieldCaption("Expiration Date"));
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTRUE')]
    procedure NewLotRecordedWithoutOrderLineKeepsExpirationDateAfterCalculatingExpectedQty()
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        PhysInvtCalcQtyOne: Codeunit "Phys. Invt.-Calc. Qty. One";
        OrderNo: Code[20];
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date]
        // [SCENARIO 361067] An item recorded without an existing order line retains its expiration date after Calculate Expected Qty. establishes the zero expected quantity.
        Initialize();

        // [GIVEN] Item requiring manual expiration date entry, no inventory and no order line. Recording allows recording without order.
        CreateItemWithExpirationDateTracking(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
        PhysInvtRecordHeader.Validate("Allow Recording Without Order", true);
        PhysInvtRecordHeader.Modify();

        // [GIVEN] Recording line for a new lot "L" with expiration date "D".
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        CreateRecordLineWithoutOrderLine(
          PhysInvtRecordLine, PhysInvtRecordHeader, Item."No.", Location.Code, LotNo, LibraryRandom.RandInt(10), ExpirationDate);

        // [WHEN] Finish the recording, calculate the expected quantity of the generated order line, finish and post the order.
        FinishPhysInvtRecordingSilently(PhysInvtRecordHeader);
        PhysInvtOrderLine.SetRange("Document No.", PhysInvtOrderHeader."No.");
        PhysInvtOrderLine.FindFirst();
        PhysInvtOrderLine.TestField("Recorded Without Order", true);
        PhysInvtCalcQtyOne.Run(PhysInvtOrderLine);
        FinishPhysInvtOrderSilently(PhysInvtOrderHeader);
        OrderNo := PhysInvtOrderHeader."No.";

        // [THEN] The reservation entry and the item ledger entry have expiration date "D".
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo, '', true, ExpirationDate);
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo, '', ExpirationDate);
    end;

    [Test]
    procedure NewLotAtBinMandatoryLocationWithWarehouseTrackingPostsWarehouseEntryWithExpirationDate()
    var
        ItemTrackingCode: Record "Item Tracking Code";
        Item: Record Item;
        Location: Record Location;
        Bin: Record Bin;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        WarehouseEntry: Record "Warehouse Entry";
        LotNo: Code[50];
        ExpirationDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date] [Warehouse]
        // [SCENARIO 361067] At a bin mandatory location with warehouse tracking, a newly found lot is posted with its expiration date in item and warehouse ledger entries.
        Initialize();

        // [GIVEN] Lot-tracked item with warehouse tracking requiring manual expiration date entry. Bin mandatory location.
        CreateExpirationItemTrackingCode(ItemTrackingCode, false, true, false, true);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", true);
        ItemTrackingCode.Modify(true);
        CreateItemWithItemTrackingCode(Item, ItemTrackingCode.Code);
        CreateLocationWithBin(Location, Bin);

        // [GIVEN] Recording line for a new lot "L" in the bin with expiration date "D".
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, Bin.Code);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := WorkDate() + 10;
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo, '', LibraryRandom.RandInt(10), ExpirationDate);

        // [WHEN] Finish the recording and the order and post it.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        VerifyReservationEntryExpirationDate(PhysInvtOrderHeader."No.", '', LotNo, '', true, ExpirationDate);
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);

        // [THEN] The item ledger entry and the warehouse entry have expiration date "D".
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo, '', ExpirationDate);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Lot No.", LotNo);
        WarehouseEntry.SetRange("Entry Type", WarehouseEntry."Entry Type"::"Positive Adjmt.");
        WarehouseEntry.FindFirst();
        WarehouseEntry.TestField("Expiration Date", ExpirationDate);
    end;

    [Test]
    procedure ExistingAndNewLotsAtBinMandatoryLocationWithoutWarehouseTrackingKeepTheirExpirationDates()
    var
        Item: Record Item;
        Location: Record Location;
        Bin: Record Bin;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: array[2] of Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        OrderNo: Code[20];
        LotNo: array[2] of Code[50];
        ExpirationDate: array[2] of Date;
    begin
        // [FEATURE] [Item Tracking] [Expiration Date] [Warehouse]
        // [SCENARIO 361067] At a bin mandatory location without warehouse tracking, an existing lot keeps its established date and a new lot gets the recorded date.
        Initialize();

        // [GIVEN] Lot-tracked item requiring manual expiration date entry. Lot "L1" with expiration date "D1" and quantity 10 is in the bin.
        CreateItemWithExpirationDateTracking(Item);
        CreateLocationWithBin(Location, Bin);
        LotNo[1] := LibraryUtility.GenerateGUID();
        LotNo[2] := LibraryUtility.GenerateGUID();
        ExpirationDate[1] := WorkDate() + 10;
        ExpirationDate[2] := ExpirationDate[1] + 7;
        PostTrackedInventory(Item."No.", Location.Code, Bin.Code, '', LotNo[1], '', ExpirationDate[1], 10);

        // [GIVEN] Recording lines for lot "L1" with quantity 12 and for new lot "L2" with expiration date "D2" and quantity 3.
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, Bin.Code);
        CreateRecordLine(PhysInvtRecordLine[1], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo[1], '', 12, 0D);
        CreateRecordLine(PhysInvtRecordLine[2], PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", '', LotNo[2], '', 3, ExpirationDate[2]);
        PhysInvtRecordLine[1].TestField("Expiration Date", ExpirationDate[1]);

        // [WHEN] Finish the recording and the order and post it.
        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        OrderNo := PhysInvtOrderHeader."No.";

        // [THEN] The reservation entries have expiration dates "D1" and "D2".
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo[1], '', true, ExpirationDate[1]);
        VerifyReservationEntryExpirationDate(OrderNo, '', LotNo[2], '', true, ExpirationDate[2]);

        // [THEN] The posted item ledger entries have expiration dates "D1" and "D2".
        PostPhysInvtOrderSilently(PhysInvtOrderHeader);
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo[1], '', ExpirationDate[1]);
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", '', LotNo[2], '', ExpirationDate[2]);
    end;

    local procedure RecordNewTrackingAndPost(ItemTrackingCode: Record "Item Tracking Code"; SerialNo: Code[50]; LotNo: Code[50]; PackageNo: Code[50]; Qty: Decimal; ExpirationDate: Date)
    var
        Item: Record Item;
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        CreateItemWithItemTrackingCode(Item, ItemTrackingCode.Code);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateOrderWithRecording(PhysInvtOrderHeader, PhysInvtOrderLine, PhysInvtRecordHeader, Item."No.", Location.Code, '');
        CreateRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, PhysInvtRecordHeader."Recording No.", SerialNo, LotNo, PackageNo, Qty, ExpirationDate);

        FinishRecordingAndOrder(PhysInvtRecordHeader, PhysInvtOrderHeader);
        VerifyReservationEntryExpirationDate(PhysInvtOrderHeader."No.", SerialNo, LotNo, PackageNo, true, ExpirationDate);

        PostPhysInvtOrderSilently(PhysInvtOrderHeader);
        VerifyItemLedgerEntryExpirationDate(Item."No.", ItemLedgerEntry."Entry Type"::"Positive Adjmt.", SerialNo, LotNo, PackageNo, ExpirationDate);
        VerifyPostedRecordingLineExpirationDate(PhysInvtOrderHeader, PhysInvtRecordLine, ExpirationDate);
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Phys. Invt. Item Tracking");
        DeleteObjectOptionsIfNeeded();
        LibraryRandom.Init();

        if isInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Phys. Invt. Item Tracking");
        LibraryVariableStorage.Clear();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Phys. Invt. Item Tracking");
    end;

    local procedure CreateItemWithItemTrackingCode(var Item: Record Item; ItemTrackingCode: Code[10])
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Item Tracking Code", ItemTrackingCode);
        Item.Validate("Serial Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        Item.Validate("Lot Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        Item.Modify(true);
    end;

    local procedure CreateItemWithMaxLengthDescription(var Item: Record Item)
    begin
        CreateItemWithItemTrackingCode(Item, CreateItemTrackingCode(true, false)); // Item Tracking Code with Lot No is TRUE.
        Item.Validate(Description, PadStr(Item.Description, MaxStrLen(Item.Description), '0'));
        Item.Validate("Description 2", PadStr(Item."Description 2", MaxStrLen(Item."Description 2"), '0'));
        Item.Modify(true);
    end;

    local procedure CreateItemTrackingCode(LotSpecificTracking: Boolean; SNSpecificTracking: Boolean): Code[10]
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, SNSpecificTracking, LotSpecificTracking);
        ItemTrackingCode.Validate("SN Warehouse Tracking", SNSpecificTracking);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", LotSpecificTracking);
        ItemTrackingCode.Modify(true);
        exit(ItemTrackingCode.Code);
    end;

    local procedure CreatePhysInventoryOrderHeader(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; LocationCode: Code[10])
    begin
        PhysInvtOrderHeader.Init();
        PhysInvtOrderHeader.Insert(true);
        PhysInvtOrderHeader.Validate("Location Code", LocationCode);
        PhysInvtOrderHeader.Modify(true);
    end;

    local procedure CreatePhysInventoryLine(var PhysInvtOrderLine: Record "Phys. Invt. Order Line"; DocumentNo: Code[20]; ItemNo: Code[20])
    var
        RecRef: RecordRef;
    begin
        PhysInvtOrderLine.Init();
        PhysInvtOrderLine.Validate("Document No.", DocumentNo);
        RecRef.GetTable(PhysInvtOrderLine);
        PhysInvtOrderLine.Validate("Line No.", LibraryUtility.GetNewLineNo(RecRef, PhysInvtOrderLine.FieldNo("Line No.")));
        PhysInvtOrderLine.Insert(true);
        PhysInvtOrderLine.Validate("Item No.", ItemNo);
        PhysInvtOrderLine.Validate("On Recording Lines", true);
        PhysInvtOrderLine.Validate("Qty. Exp. Calculated", true);
        PhysInvtOrderLine.Modify(true);
    end;

    local procedure CreateLocationAndBin(var Location: Record Location; BinMandatory: Boolean)
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Bin Mandatory", BinMandatory);
        Location.Modify(true);
        if BinMandatory then
            LibraryWarehouse.CreateNumberOfBins(Location.Code, '', '', 1, false);  // No. of Bins.
    end;

    local procedure CreateBinMandatoryLocationWithTwoBins(var Location: Record Location; BinCode: array[2] of Code[20])
    var
        Bin: Record Bin;
    begin
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        LibraryWarehouse.CreateBin(Bin, Location.Code, BinCode[1], '', '');
        LibraryWarehouse.CreateBin(Bin, Location.Code, BinCode[2], '', '');
    end;

    local procedure CreateLocation(var Location: Record Location; ItemNo: Code[20]; BinMandatory: Boolean)
    begin
        CreateLocationAndBin(Location, BinMandatory);
        CreateAndPostItemJournalLine(Location.Code, ItemNo, BinMandatory);
    end;

    local procedure CreateAndPostItemJournalLine(LocationCode: Code[10]; ItemNo: Code[20]; BinMandatory: Boolean)
    var
        ItemJournalLine: Record "Item Journal Line";
        ItemJournalBatch: Record "Item Journal Batch";
        Bin: Record Bin;
    begin
        ItemJournalLine.DeleteAll();
        SelectItemJournalBatch(ItemJournalBatch);
        LibraryInventory.CreateItemJournalLine(
          ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
          ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, LibraryRandom.RandInt(10) + 10);  // Large value required.
        ItemJournalLine.Validate("Location Code", LocationCode);
        if BinMandatory then begin
            LibraryWarehouse.FindBin(Bin, LocationCode, '', 1);  // Bin Index.
            ItemJournalLine.Validate("Bin Code", Bin.Code);
        end;
        ItemJournalLine.Modify(true);
        ItemJournalLine.OpenItemTrackingLines(false);  // Invokes ItemTrackingPageHandler.
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure CreateAndPostItemJournalLineWithBinAndSN(LocationCode: Code[10]; ItemNo: Code[20]; BinCode: Code[20]; SerialNo: Code[50])
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        ItemJournalLine.DeleteAll();
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, BinCode, 1);
        LibraryVariableStorage.Enqueue(SerialNo); // Enqueue value for use in ItemTrackingSetSerialNoPageHandler
        ItemJournalLine.OpenItemTrackingLines(false);  // Invokes ItemTrackingPageHandler.
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreateAndPostItemJournalLineWithoutTracking(LocationCode: Code[10]; ItemNo: Code[20]; BinCode: Code[20]; Qty: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        ItemJournalLine.DeleteAll();
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, BinCode, Qty);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreatePhysInventoryRecordingWithTracking(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; var PhysInvtOrderLine: Record "Phys. Invt. Order Line"; ItemNo: Code[20]; Quantity: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        PhysInvtOrderHeader.SetRange("No.", PhysInvtOrderHeader."No.");
        REPORT.RunModal(REPORT::"Make Phys. Invt. Recording", false, false, PhysInvtOrderHeader);
        FindItemLedgerEntry(ItemLedgerEntry, ItemLedgerEntry."Entry Type"::"Positive Adjmt.", ItemNo);
        FindPhysInventoryOrderLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.");
        PhysInvtRecordLine.Get(PhysInvtOrderLine."Document No.", 1, PhysInvtOrderLine."Line No.");  // 1 used for Recording No.
        PhysInvtRecordLine.Validate(Quantity, Quantity);  // Validate Less than Inventory Quantity.

        // Update Tracking on Phys. Inventory Recording Line.
        PhysInvtRecordLine.Validate("Serial No.", ItemLedgerEntry."Serial No.");
        PhysInvtRecordLine.Validate("Lot No.", ItemLedgerEntry."Lot No.");
        PhysInvtRecordLine.Modify(true);
    end;

    local procedure CreatePhysInventoryOrderWithRecording(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; LocationCode: Code[10]; ItemNo: Code[20])
    begin
        CreatePhysInventoryOrderHeader(PhysInvtOrderHeader, LocationCode);
        CalculatePhysInventoryLine(PhysInvtOrderHeader, LocationCode, ItemNo);
        PhysInvtOrderHeader.SetRange("No.", PhysInvtOrderHeader."No.");
        REPORT.RunModal(REPORT::"Make Phys. Invt. Recording", false, false, PhysInvtOrderHeader);
    end;

    local procedure CreatePhysInventoryOrderWithFinishedRecording(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; var Item: Record Item; var Location: Record Location; ExpectedQty: Decimal; RecordedQty: Decimal)
    var
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        CreateAndPostItemJournalLineWithoutTracking(Location.Code, Item."No.", '', ExpectedQty);
        CreatePhysInventoryOrderWithRecording(PhysInvtOrderHeader, Location.Code, Item."No.");
        FindAndUpdatePhysInvtRecordingLine(PhysInvtRecordLine, Item."No.", '', '', '', RecordedQty);
        FinishPhysInventoryRecording(PhysInvtRecordLine, PhysInvtOrderHeader."No.");  // Change Phys. Inventory Recording Status to Finished.
    end;

    local procedure CreatePhysInventoryOfSNTrackingItem(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; var Item: Record Item; var BinCode: array[2] of Code[20]; var SN: array[2] of Code[20])
    var
        Location: Record Location;
        i: Integer;
    begin
        for i := 1 to 2 do begin
            BinCode[i] := LibraryUtility.GenerateGUID() + LibraryUtility.GenerateGUID();
            SN[i] := LibraryUtility.GenerateGUID() + LibraryUtility.GenerateGUID();
        end;
        CreateItemWithItemTrackingCode(Item, CreateItemTrackingCode(false, true));
        CreateBinMandatoryLocationWithTwoBins(Location, BinCode);
        for i := 1 to 2 do
            CreateAndPostItemJournalLineWithBinAndSN(Location.Code, Item."No.", BinCode[i], SN[i]);
        CreatePhysInventoryOrderWithRecording(PhysInvtOrderHeader, Location.Code, Item."No.");
    end;

    local procedure CalculatePhysInvtOrderLines(PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; ItemNo: Code[20]; LocationFilter: Text; CalcQtyExpected: Boolean; ZeroQty: Boolean; IncludeItemWithNoTransaction: Boolean)
    var
        Item: Record Item;
        CalcPhysInvtOrderLines: Report "Calc. Phys. Invt. Order Lines";
    begin
        Item.Get(ItemNo);
        Item.SetRecFilter();
        if LocationFilter <> '' then
            Item.SetFilter("Location Filter", LocationFilter);
        Clear(CalcPhysInvtOrderLines);
        CalcPhysInvtOrderLines.SetPhysInvtOrderHeader(PhysInvtOrderHeader);
        CalcPhysInvtOrderLines.InitializeRequest(ZeroQty, CalcQtyExpected, IncludeItemWithNoTransaction);
        CalcPhysInvtOrderLines.UseRequestPage(false);
        CalcPhysInvtOrderLines.SetTableView(Item);
        CalcPhysInvtOrderLines.Run();
    end;

    local procedure RunCalcPhysInvtOrderBins(PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; Bin: Record Bin)
    var
        CalcPhysInvtOrderBins: Report "Calc. Phys. Invt. Order (Bins)";
    begin
        Bin.SetRecFilter();
        Clear(CalcPhysInvtOrderBins);
        CalcPhysInvtOrderBins.SetPhysInvtOrderHeader(PhysInvtOrderHeader);
        CalcPhysInvtOrderBins.UseRequestPage(false);
        CalcPhysInvtOrderBins.SetTableView(Bin);
        CalcPhysInvtOrderBins.Run();
    end;

    local procedure CalculatePhysInventoryLine(PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; LocationCode: Code[10]; ItemNo: Code[20])
    var
        PhysInventoryOrder: TestPage "Physical Inventory Order";
    begin
        Commit();  // COMMIT required for explicit commit used in CalculateLines - OnAction, Page 5005350 Phys. Inventory Order.
        // Enqueue value for use in CalcPhysOrderLinesRequestPageHandler.
        LibraryVariableStorage.Enqueue(LocationCode);
        LibraryVariableStorage.Enqueue(ItemNo);
        PhysInventoryOrder.OpenEdit();
        PhysInventoryOrder.FILTER.SetFilter("No.", PhysInvtOrderHeader."No.");
        PhysInventoryOrder.CalculateLines.Invoke();  // Invokes CalcPhysOrderLinesRequestPageHandler.
        CODEUNIT.Run(CODEUNIT::"Phys. Invt.-Calc. Qty. All", PhysInvtOrderHeader);
    end;

    local procedure CopyPhysInvtRecordingLine(var CopyOfPhysInvtRecordLine: Record "Phys. Invt. Record Line"; PhysInvtRecordLine: Record "Phys. Invt. Record Line")
    var
        LineNo: Integer;
    begin
        CopyOfPhysInvtRecordLine.SetRange("Order No.", PhysInvtRecordLine."Order No.");
        CopyOfPhysInvtRecordLine.SetRange("Recording No.", PhysInvtRecordLine."Recording No.");
        CopyOfPhysInvtRecordLine.FindLast();
        LineNo := CopyOfPhysInvtRecordLine."Line No." + 10000;
        Clear(CopyOfPhysInvtRecordLine);
        CopyOfPhysInvtRecordLine := PhysInvtRecordLine;
        CopyOfPhysInvtRecordLine."Line No." := LineNo;
        CopyOfPhysInvtRecordLine.Insert();
    end;

    local procedure FindItemLedgerEntry(var ItemLedgerEntry: Record "Item Ledger Entry"; ItemNo: Code[20])
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.FindFirst();
    end;

    local procedure FindItemLedgerEntry(var ItemLedgerEntry: Record "Item Ledger Entry"; EntryType: Enum "Item Ledger Entry Type"; ItemNo: Code[20])
    begin
        ItemLedgerEntry.SetRange("Entry Type", EntryType);
        FindItemLedgerEntry(ItemLedgerEntry, ItemNo);
    end;

    local procedure FindPhysInventoryOrderLine(var PhysInvtOrderLine: Record "Phys. Invt. Order Line"; DocumentNo: Code[20])
    begin
        PhysInvtOrderLine.SetRange("Document No.", DocumentNo);
        PhysInvtOrderLine.FindFirst();
    end;

    local procedure FindPhysInvtRecordingLine(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; ItemNo: Code[20]; BinCode: Code[20])
    begin
        PhysInvtRecordLine.SetRange("Item No.", ItemNo);
        PhysInvtRecordLine.SetRange("Bin Code", BinCode);
        PhysInvtRecordLine.FindFirst();
    end;

    local procedure FindAndUpdatePhysInvtRecordingLine(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; ItemNo: Code[20]; OldBinCode: Code[20]; NewBinCode: Code[20]; SN: Code[20]; Quantity: Decimal)
    begin
        FindPhysInvtRecordingLine(PhysInvtRecordLine, ItemNo, OldBinCode);
        UpdatePhysInvtRecordingLine(PhysInvtRecordLine, NewBinCode, SN, Quantity);
    end;

    local procedure UpdatePhysInvtRecordingLine(PhysInvtRecordLine: Record "Phys. Invt. Record Line"; BinCode: Code[20]; SN: Code[20]; Quantity: Decimal)
    begin
        PhysInvtRecordLine.Validate("Bin Code", BinCode);
        PhysInvtRecordLine.Validate("Serial No.", SN);
        PhysInvtRecordLine.Validate(Quantity, Quantity);
        PhysInvtRecordLine.Modify(true);
    end;

    local procedure FinishAndPostPhysInventoryOrder(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header")
    begin
        CODEUNIT.Run(CODEUNIT::"Phys. Invt. Order-Finish (Y/N)", PhysInvtOrderHeader);
        CODEUNIT.Run(CODEUNIT::"Phys. Invt. Order-Post (Y/N)", PhysInvtOrderHeader);
    end;

    local procedure FinishPhysInventoryRecording(PhysInvtRecordLine: Record "Phys. Invt. Record Line"; PhysInventoryOrderHeaderNo: Code[20])
    var
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
    begin
        PhysInvtRecordHeader.Get(PhysInventoryOrderHeaderNo, PhysInvtRecordLine."Recording No.");
        CODEUNIT.Run(CODEUNIT::"Phys. Invt. Rec.-Finish (Y/N)", PhysInvtRecordHeader);
    end;

    local procedure SelectItemJournalBatch(var ItemJournalBatch: Record "Item Journal Batch")
    var
        ItemJournalTemplate: Record "Item Journal Template";
    begin
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Item, ItemJournalTemplate.Name);
        ItemJournalBatch.Validate("No. Series", '');  // Blank No Series required to avoid Document No mismatch.
        ItemJournalBatch.Modify(true);
    end;

    local procedure ShowDuplicatePhysInventoryLine(No: Code[20])
    var
        PhysInventoryOrder: TestPage "Physical Inventory Order";
    begin
        LibraryVariableStorage.Enqueue(No);
        PhysInventoryOrder.OpenEdit();
        PhysInventoryOrder.FILTER.SetFilter("No.", No);
        PhysInventoryOrder."Show &Duplicate Lines".Invoke();  // Invokes PhysInventoryOrderLinesPageHandler.
    end;

    local procedure VerifyPostedPhysInventoryOrderLine(PreAssignedNo: Code[20]; ItemNo: Code[20]; LocationCode: Code[10])
    var
        PstdPhysInvtOrderHdr: Record "Pstd. Phys. Invt. Order Hdr";
        PstdPhysInvtOrderLine: Record "Pstd. Phys. Invt. Order Line";
    begin
        PstdPhysInvtOrderHdr.SetRange("Pre-Assigned No.", PreAssignedNo);
        PstdPhysInvtOrderHdr.FindFirst();
        PstdPhysInvtOrderLine.SetRange("Document No.", PstdPhysInvtOrderHdr."No.");
        PstdPhysInvtOrderLine.FindFirst();
        PstdPhysInvtOrderLine.TestField("Item No.", ItemNo);
        PstdPhysInvtOrderLine.TestField("Location Code", LocationCode);
    end;

    local procedure VerifyPostedPosNegQtyInOrderLine(OrderNo: Code[20]; ItemNo: Code[20]; LocationCode: Code[10]; PosQty: Decimal; NegQty: Decimal)
    var
        PstdPhysInvtOrderLine: Record "Pstd. Phys. Invt. Order Line";
    begin
        PstdPhysInvtOrderLine.SetRange("Document No.", OrderNo);
        PstdPhysInvtOrderLine.SetRange("Item No.", ItemNo);
        PstdPhysInvtOrderLine.SetRange("Location Code", LocationCode);
        PstdPhysInvtOrderLine.FindFirst();
        PstdPhysInvtOrderLine.TestField("Quantity (Base)", PosQty + NegQty);
        PstdPhysInvtOrderLine.TestField("Pos. Qty. (Base)", PosQty);
        PstdPhysInvtOrderLine.TestField("Neg. Qty. (Base)", NegQty);
    end;

    local procedure VerifyDescriptionOnPostedPhysInventoryOrderLine(PreAssignedNo: Code[20]; Description: Text; Description2: Text)
    var
        PstdPhysInvtOrderHdr: Record "Pstd. Phys. Invt. Order Hdr";
        PstdPhysInvtOrderLine: Record "Pstd. Phys. Invt. Order Line";
    begin
        PstdPhysInvtOrderHdr.SetRange("Pre-Assigned No.", PreAssignedNo);
        PstdPhysInvtOrderHdr.FindFirst();

        PstdPhysInvtOrderLine.SetRange("Document No.", PstdPhysInvtOrderHdr."No.");
        PstdPhysInvtOrderLine.FindFirst();
        PstdPhysInvtOrderLine.TestField(Description, Description);
        PstdPhysInvtOrderLine.TestField("Description 2", Description2);
    end;

    local procedure VerifyDescriptionOnPostedPhysInventoryRecordingLine(Item: Record Item)
    var
        PstdPhysInvtRecordLine: Record "Pstd. Phys. Invt. Record Line";
    begin
        PstdPhysInvtRecordLine.SetRange("Item No.", Item."No.");
        PstdPhysInvtRecordLine.FindFirst();
        PstdPhysInvtRecordLine.TestField(Description, Item.Description);
        PstdPhysInvtRecordLine.TestField("Description 2", Item."Description 2");
    end;

    local procedure VerifyBinContent(Item: Record Item; LocationCode: Code[10]; BinCode: Code[20]; SerialNo: Code[50]; Quantity: Integer)
    var
        BinContent: Record "Bin Content";
    begin
        BinContent.SetRange("Location Code", LocationCode);
        BinContent.SetRange("Bin Code", BinCode);
        BinContent.SetRange("Item No.", Item."No.");
        BinContent.SetRange("Variant Code", '');
        BinContent.SetRange("Unit of Measure Code", Item."Base Unit of Measure");
        BinContent.FindFirst();
        BinContent.SetRange("Serial No. Filter", SerialNo);
        BinContent.CalcFields("Quantity (Base)");
        BinContent.TestField("Quantity (Base)", Quantity);
    end;

    local procedure CreatePhysInvtRecordLine(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; PhysInvtOrderLine: Record "Phys. Invt. Order Line"; RecordingNo: Integer; Qty: Decimal)
    begin
        PhysInvtRecordLine.Validate("Order No.", PhysInvtOrderLine."Document No.");
        PhysInvtRecordLine.Validate("Recording No.", RecordingNo);
        PhysInvtRecordLine.Validate("Line No.", LibraryUtility.GetNewRecNo(PhysInvtRecordLine, PhysInvtRecordLine.FieldNo("Line No.")));
        PhysInvtRecordLine.Validate("Item No.", PhysInvtOrderLine."Item No.");
        PhysInvtRecordLine.Validate(Quantity, Qty);
        PhysInvtRecordLine.Validate(Recorded, true);
        PhysInvtRecordLine.Insert(true);
    end;

    local procedure CreateItemWithExpirationDateTracking(var Item: Record Item)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        CreateExpirationItemTrackingCode(ItemTrackingCode, false, true, false, true);
        CreateItemWithItemTrackingCode(Item, ItemTrackingCode.Code);
    end;

    local procedure CreateExpirationItemTrackingCode(var ItemTrackingCode: Record "Item Tracking Code"; SNSpecific: Boolean; LotSpecific: Boolean; PackageSpecific: Boolean; ManualEntryReqd: Boolean)
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, SNSpecific, LotSpecific, PackageSpecific);
        ItemTrackingCode.Validate("Use Expiration Dates", true);
        ItemTrackingCode.Validate("Man. Expir. Date Entry Reqd.", ManualEntryReqd);
        ItemTrackingCode.Modify(true);
    end;

    local procedure CreateLocationWithBin(var Location: Record Location; var Bin: Record Bin)
    begin
        LibraryWarehouse.CreateLocationWMS(Location, true, false, false, false, false);
        LibraryWarehouse.CreateBin(Bin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
    end;

    local procedure CreatePhysInvtOrderWithCalculatedLine(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; var PhysInvtOrderLine: Record "Phys. Invt. Order Line"; ItemNo: Code[20]; LocationCode: Code[10])
    begin
        CreatePhysInvtOrderWithCalculatedLine(PhysInvtOrderHeader, PhysInvtOrderLine, ItemNo, LocationCode, '');
    end;

    local procedure CreatePhysInvtOrderWithCalculatedLine(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; var PhysInvtOrderLine: Record "Phys. Invt. Order Line"; ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20])
    begin
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        LibraryInventory.CreatePhysInvtOrderLine(PhysInvtOrderLine, PhysInvtOrderHeader."No.", ItemNo);
        PhysInvtOrderLine.Validate("Location Code", LocationCode);
        PhysInvtOrderLine.Validate("Bin Code", BinCode);
        PhysInvtOrderLine.CalcQtyAndTrackLinesExpected();
        PhysInvtOrderLine.Modify(true);
    end;

    local procedure CreateOrderWithRecording(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; var PhysInvtOrderLine: Record "Phys. Invt. Order Line"; var PhysInvtRecordHeader: Record "Phys. Invt. Record Header"; ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20])
    begin
        CreatePhysInvtOrderWithCalculatedLine(PhysInvtOrderHeader, PhysInvtOrderLine, ItemNo, LocationCode, BinCode);
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
    end;

    local procedure CreatePhysInvtRecordLineWithLot(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; PhysInvtOrderLine: Record "Phys. Invt. Order Line"; RecordingNo: Integer; LotNo: Code[50]; Qty: Decimal)
    begin
        Clear(PhysInvtRecordLine);
        LibraryInventory.CreatePhysInvtRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, RecordingNo, Qty);
        PhysInvtRecordLine.Validate("Location Code", PhysInvtOrderLine."Location Code");
        PhysInvtRecordLine.Validate("Lot No.", LotNo);
        PhysInvtRecordLine.Modify(true);
    end;

    local procedure CreateRecordLine(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; PhysInvtOrderLine: Record "Phys. Invt. Order Line"; RecordingNo: Integer; SerialNo: Code[50]; LotNo: Code[50]; PackageNo: Code[50]; Qty: Decimal; ExpirationDate: Date)
    begin
        Clear(PhysInvtRecordLine);
        LibraryInventory.CreatePhysInvtRecordLine(PhysInvtRecordLine, PhysInvtOrderLine, RecordingNo, Qty);
        PhysInvtRecordLine.Validate("Location Code", PhysInvtOrderLine."Location Code");
        PhysInvtRecordLine.Validate("Bin Code", PhysInvtOrderLine."Bin Code");
        if SerialNo <> '' then
            PhysInvtRecordLine.Validate("Serial No.", SerialNo);
        if LotNo <> '' then
            PhysInvtRecordLine.Validate("Lot No.", LotNo);
        if PackageNo <> '' then
            PhysInvtRecordLine.Validate("Package No.", PackageNo);
        if ExpirationDate <> 0D then
            PhysInvtRecordLine.Validate("Expiration Date", ExpirationDate);
        PhysInvtRecordLine.Modify(true);
    end;

    local procedure CreateRecordLineWithoutOrderLine(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; PhysInvtRecordHeader: Record "Phys. Invt. Record Header"; ItemNo: Code[20]; LocationCode: Code[10]; LotNo: Code[50]; Qty: Decimal; ExpirationDate: Date)
    begin
        Clear(PhysInvtRecordLine);
        PhysInvtRecordLine."Order No." := PhysInvtRecordHeader."Order No.";
        PhysInvtRecordLine."Recording No." := PhysInvtRecordHeader."Recording No.";
        PhysInvtRecordLine."Line No." := 10000;
        PhysInvtRecordLine.Validate("Item No.", ItemNo);
        PhysInvtRecordLine.Insert(true);
        PhysInvtRecordLine.Validate("Location Code", LocationCode);
        PhysInvtRecordLine.Validate("Lot No.", LotNo);
        PhysInvtRecordLine.Validate(Quantity, Qty);
        PhysInvtRecordLine.Validate("Expiration Date", ExpirationDate);
        PhysInvtRecordLine.Modify(true);
    end;

    local procedure PostTrackedInventory(ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20]; SerialNo: Code[50]; LotNo: Code[50]; PackageNo: Code[50]; ExpirationDate: Date; Qty: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        ItemJournalLine.DeleteAll();
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, BinCode, Qty);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, SerialNo, LotNo, PackageNo, Qty);
        if ExpirationDate <> 0D then begin
            ReservationEntry.Validate("Expiration Date", ExpirationDate);
            ReservationEntry.Modify(true);
        end;
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure ReclassifyLotExpirationDate(ItemNo: Code[20]; LocationCode: Code[10]; LotNo: Code[50]; Qty: Decimal; NewExpirationDate: Date)
    var
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Transfer);
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Transfer, ItemJournalTemplate.Name);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryInventory.CreateItemJournalLine(
          ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name, ItemJournalLine."Entry Type"::Transfer, ItemNo, Qty);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Validate("New Location Code", LocationCode);
        ItemJournalLine.Modify(true);
        LibraryItemTracking.CreateItemReclassJnLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNo, Qty);
        ReservationEntry.Validate("New Lot No.", LotNo);
        ReservationEntry.Validate("New Expiration Date", NewExpirationDate);
        ReservationEntry.Modify(true);
        LibraryInventory.PostItemJournalBatch(ItemJournalBatch);
    end;

    local procedure FinishRecordingAndOrder(var PhysInvtRecordHeader: Record "Phys. Invt. Record Header"; var PhysInvtOrderHeader: Record "Phys. Invt. Order Header")
    begin
        FinishPhysInvtRecordingSilently(PhysInvtRecordHeader);
        FinishPhysInvtOrderSilently(PhysInvtOrderHeader);
    end;

    local procedure VerifyExpectedTrackingExpirationDate(PhysInvtOrderLine: Record "Phys. Invt. Order Line"; SerialNo: Code[50]; LotNo: Code[50]; PackageNo: Code[50]; ExpirationDate: Date)
    var
        ExpInvtOrderTracking: Record "Exp. Invt. Order Tracking";
    begin
        ExpInvtOrderTracking.Get(PhysInvtOrderLine."Document No.", PhysInvtOrderLine."Line No.", SerialNo, LotNo, PackageNo);
        ExpInvtOrderTracking.TestField("Expiration Date", ExpirationDate);
    end;

    local procedure VerifyReservationEntryExpirationDate(OrderNo: Code[20]; SerialNo: Code[50]; LotNo: Code[50]; PackageNo: Code[50]; Positive: Boolean; ExpirationDate: Date)
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        ReservationEntry.SetRange("Source Type", Database::"Phys. Invt. Order Line");
        ReservationEntry.SetRange("Source ID", OrderNo);
        ReservationEntry.SetRange("Serial No.", SerialNo);
        ReservationEntry.SetRange("Lot No.", LotNo);
        ReservationEntry.SetRange("Package No.", PackageNo);
        ReservationEntry.SetRange(Positive, Positive);
        ReservationEntry.FindFirst();
        ReservationEntry.TestField("Expiration Date", ExpirationDate);
    end;

    local procedure VerifyItemLedgerEntryExpirationDate(ItemNo: Code[20]; EntryType: Enum "Item Ledger Entry Type"; SerialNo: Code[50]; LotNo: Code[50]; PackageNo: Code[50]; ExpirationDate: Date)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Entry Type", EntryType);
        ItemLedgerEntry.SetRange("Serial No.", SerialNo);
        ItemLedgerEntry.SetRange("Lot No.", LotNo);
        ItemLedgerEntry.SetRange("Package No.", PackageNo);
        ItemLedgerEntry.FindLast();
        ItemLedgerEntry.TestField("Expiration Date", ExpirationDate);
    end;

    local procedure GetPostedPhysInvtOrderNo(PhysInvtOrderHeader: Record "Phys. Invt. Order Header"): Code[20]
    begin
        if PhysInvtOrderHeader."Posting No." <> '' then
            exit(PhysInvtOrderHeader."Posting No.");
        exit(PhysInvtOrderHeader."No.");
    end;

    local procedure VerifyPostedRecordingLineExpirationDate(PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; PhysInvtRecordLine: Record "Phys. Invt. Record Line"; ExpirationDate: Date)
    var
        PstdPhysInvtRecordLine: Record "Pstd. Phys. Invt. Record Line";
    begin
        PstdPhysInvtRecordLine.Get(GetPostedPhysInvtOrderNo(PhysInvtOrderHeader), PhysInvtRecordLine."Recording No.", PhysInvtRecordLine."Line No.");
        PstdPhysInvtRecordLine.TestField("Item No.", PhysInvtRecordLine."Item No.");
        PstdPhysInvtRecordLine.TestField("Serial No.", PhysInvtRecordLine."Serial No.");
        PstdPhysInvtRecordLine.TestField("Lot No.", PhysInvtRecordLine."Lot No.");
        PstdPhysInvtRecordLine.TestField("Package No.", PhysInvtRecordLine."Package No.");
        PstdPhysInvtRecordLine.TestField("Expiration Date", ExpirationDate);
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure InvtOrderTrackingLinesPageHandler(var InvtOrderTrackingLines: TestPage "Invt. Order Tracking Lines")
    begin
        InvtOrderTrackingLines.First();
        InvtOrderTrackingLines.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CopyPhysInvtRecordingRequestPageHandler(var CopyPhysInvtRecording: TestRequestPage "Copy Phys. Invt. Recording")
    begin
        CopyPhysInvtRecording.NoOfCopies.SetValue(1);
        CopyPhysInvtRecording.OK().Invoke();
    end;

    local procedure FinishPhysInvtRecordingSilently(var PhysInvtRecordHeader: Record "Phys. Invt. Record Header")
    var
        PhysInvtRecFinish: Codeunit "Phys. Invt. Rec.-Finish";
    begin
        PhysInvtRecFinish.SetHideProgressWindow(true);
        PhysInvtRecFinish.Run(PhysInvtRecordHeader);
    end;

    local procedure FinishPhysInvtOrderSilently(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header")
    var
        PhysInvtOrderFinish: Codeunit "Phys. Invt. Order-Finish";
    begin
        PhysInvtOrderHeader.Get(PhysInvtOrderHeader."No.");
        PhysInvtOrderFinish.SetHideProgressWindow(true);
        PhysInvtOrderFinish.Run(PhysInvtOrderHeader);
    end;

    local procedure PostPhysInvtOrderSilently(var PhysInvtOrderHeader: Record "Phys. Invt. Order Header")
    var
        PhysInvtOrderPost: Codeunit "Phys. Invt. Order-Post";
    begin
        PhysInvtOrderHeader.Get(PhysInvtOrderHeader."No.");
        PhysInvtOrderPost.SetHideProgressWindow(true);
        PhysInvtOrderPost.Run(PhysInvtOrderHeader);
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CalcPhysOrderLinesRequestPageHandler(var CalcPhysInvtOrderLines: TestRequestPage "Calc. Phys. Invt. Order Lines")
    var
        LocationFilter: Variant;
        No: Variant;
    begin
        CurrentSaveValuesId := REPORT::"Calc. Phys. Invt. Order Lines";
        LibraryVariableStorage.Dequeue(LocationFilter);
        LibraryVariableStorage.Dequeue(No);
        CalcPhysInvtOrderLines.Item.SetFilter("Location Filter", LocationFilter);
        CalcPhysInvtOrderLines.Item.SetFilter("No.", No);
        CalcPhysInvtOrderLines.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CalcPhysOrderLinesBinsRequestPageHandler(var CalcPhysInvtOrderBins: TestRequestPage "Calc. Phys. Invt. Order (Bins)")
    var
        LocationCode: Variant;
        ItemFilter: Variant;
    begin
        CurrentSaveValuesId := REPORT::"Calc. Phys. Invt. Order (Bins)";
        LibraryVariableStorage.Dequeue(LocationCode);
        LibraryVariableStorage.Dequeue(ItemFilter);
        CalcPhysInvtOrderBins.Bin.SetFilter("Location Code", LocationCode);
        CalcPhysInvtOrderBins.Bin.SetFilter("Item Filter", ItemFilter);
        CalcPhysInvtOrderBins.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure EnterQuantityToCreatePageHandler(var EnterQuantityToCreate: TestPage "Enter Quantity to Create")
    begin
        EnterQuantityToCreate.OK().Invoke();
    end;

    [PageHandler]
    [Scope('OnPrem')]
    procedure PhysInventoryOrderLinesPageHandler(var PhysInventoryOrderLines: TestPage "Physical Inventory Order Lines")
    var
        DocumentNo: Variant;
        ItemNo: Variant;
    begin
        LibraryVariableStorage.Dequeue(ItemNo);
        LibraryVariableStorage.Dequeue(DocumentNo);
        PhysInventoryOrderLines.FILTER.SetFilter("Document No.", DocumentNo);
        PhysInventoryOrderLines.Last();
        PhysInventoryOrderLines.FILTER.SetFilter("Item No.", ItemNo);
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ItemTrackingPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    var
        Serial: Variant;
        SerialNo: Boolean;
    begin
        LibraryVariableStorage.Dequeue(Serial);
        SerialNo := Serial;
        if SerialNo then
            ItemTrackingLines."Assign Serial No.".Invoke() // Assign Serial No.
        else
            ItemTrackingLines."Assign Lot No.".Invoke();  // Assign Lot No.
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure PostedItemTrackingLinesPageHandler(var PostedItemTrackingLines: TestPage "Posted Item Tracking Lines")
    var
        LotNo: Variant;
        Quantity: Variant;
    begin
        LibraryVariableStorage.Dequeue(LotNo);
        LibraryVariableStorage.Dequeue(Quantity);
        PostedItemTrackingLines."Lot No.".AssertEquals(LotNo);
        PostedItemTrackingLines.Quantity.AssertEquals(Quantity);
    end;

    [StrMenuHandler]
    [Scope('OnPrem')]
    procedure CalculateQuantityExpectedStrMenuHandler(Options: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := 1;  // Used for All Order Lines.
    end;

    [ReportHandler]
    [Scope('OnPrem')]
    procedure PostedPhysInvtOrderDiffReportHandler(var PostedPhysInvtOrderDiff: Report "Posted Phys. Invt. Order Diff.")
    begin
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandlerValidateText(Message: Text[1024])
    begin
        Assert.ExpectedMessage(LibraryVariableStorage.DequeueText(), Message);
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerTRUE(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ItemTrackingSetSerialNoPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Serial No.".SetValue(LibraryVariableStorage.DequeueText());
        ItemTrackingLines."Quantity (Base)".SetValue(1);
    end;

    local procedure DeleteObjectOptionsIfNeeded()
    var
        LibraryReportValidation: Codeunit "Library - Report Validation";
    begin
        LibraryReportValidation.DeleteObjectOptions(CurrentSaveValuesId);
    end;

    local procedure CreateRecordLink(SourceRecord: Variant): Text[2048]
    var
        RecordLink: Record "Record Link";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(SourceRecord);
        RecRef.AddLink(LibraryUtility.GenerateGUID());
        RecordLink.SetRange("Record ID", RecRef.RecordId);
        RecordLink.FindFirst();
        exit(RecordLink.URL1);
    end;

    local procedure VerifyRecordLinkUrl(RecID: RecordId; ExpectedUrl: Text)
    var
        RecordLink: Record "Record Link";
    begin
        RecordLink.SetRange("Record ID", RecID);
        RecordLink.FindFirst();
        RecordLink.TestField(URL1, ExpectedUrl);
    end;

    local procedure CreateItemWithLotTrackingAndPhysInventory(
        var PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        var BaseUOM: Record "Unit of Measure";
        var NonBaseUOM: Record "Unit of Measure";
        NonBaseQtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal
    )
    var
        Location: Record Location;
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        Item: Record Item;
        ItemUOM: Record "Item Unit of Measure";
    begin
        CreateItemWithItemTrackingCode(Item, CreateItemTrackingCode(true, false));
        LibraryVariableStorage.Enqueue(false);
        LibraryInventory.CreateUnitOfMeasureCode(BaseUOM);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUOM, Item."No.", BaseUOM.Code, 1);

        if QtyRoundingPrecision <> 0 then begin
            ItemUOM."Qty. Rounding Precision" := QtyRoundingPrecision;
            ItemUOM.Modify();
        end;
        Item.Validate("Base Unit of Measure", ItemUOM.Code);
        Item.Modify();

        LibraryInventory.CreateUnitOfMeasureCode(NonBaseUOM);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUOM, Item."No.", NonBaseUOM.Code, NonBaseQtyPerUOM);

        CreateLocation(Location, Item."No.", false);
        CreatePhysInventoryOrderHeader(PhysInvtOrderHeader, Location.Code);
        CalculatePhysInventoryLine(PhysInvtOrderHeader, Location.Code, Item."No.");
        CreatePhysInventoryRecordingWithTracking(PhysInvtRecordLine, PhysInvtOrderHeader, PhysInvtOrderLine, Item."No.", 0);
    end;

    local procedure GetNoOfLocationsWithoutBinMandatory() NoOfLocations: Integer
    var
        Location: Record Location;
    begin
        if Location.FindSet() then
            repeat
                if not Location.BinMandatory(Location.Code) then
                    NoOfLocations += 1;
            until Location.Next() = 0;
    end;

    local procedure SetLocationMandatory(NewLocationMandatory: Boolean)
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.Get();
        InventorySetup.Validate("Location Mandatory", NewLocationMandatory);
        InventorySetup.Modify();
    end;

    local procedure SetVariantMandatory(var Item: Record Item; NewVariantMandatory: Boolean)
    begin
        if NewVariantMandatory then
            Item.Validate("Variant Mandatory if Exists", Item."Variant Mandatory if Exists"::Yes)
        else
            Item.Validate("Variant Mandatory if Exists", Item."Variant Mandatory if Exists"::No);
        Item.Modify();
    end;

    local procedure CreatePurchaseOrder(var PurchaseHeader: Record "Purchase Header"; LocationCode: Code[20])
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, LibraryPurchase.CreateVendorNo());
        PurchaseHeader.Validate("Location Code", LocationCode);
        PurchaseHeader.Modify(true);
    end;

    local procedure CreatePurchaseLineWithUnitCost(PurchaseHeader: Record "Purchase Header"; ItemNo: Code[20])
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchaseLine(
             PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, ItemNo,
             LibraryRandom.RandIntInRange(10, 20));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandIntInRange(1000, 2000));
        PurchaseLine.Modify(true);
    end;

    local procedure CalculatePhysInvtOrderLinesForAllItems(PhysInvtOrderHeader: Record "Phys. Invt. Order Header"; LocationFilter: Text; ItemFilter: Text)
    var
        Item: Record Item;
        CalcPhysInvtOrderLines: Report "Calc. Phys. Invt. Order Lines";
    begin
        if LocationFilter <> '' then
            Item.SetFilter("Location Filter", LocationFilter);
        if ItemFilter <> '' then
            Item.SetFilter("No.", ItemFilter);
        Clear(CalcPhysInvtOrderLines);
        CalcPhysInvtOrderLines.SetPhysInvtOrderHeader(PhysInvtOrderHeader);
        CalcPhysInvtOrderLines.InitializeRequest(true, false, false);
        CalcPhysInvtOrderLines.UseRequestPage(false);
        CalcPhysInvtOrderLines.SetTableView(Item);
        CalcPhysInvtOrderLines.Run();
    end;
}
