codeunit 137055 "SCM Warehouse Pick"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Warehouse] [Pick] [SCM]
        isInitialized := false;
    end;

    var
        WarehouseJournalBatch: Record "Warehouse Journal Batch";
        WarehouseJournalTemplate: Record "Warehouse Journal Template";
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalTemplatePhysInvt: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalBatchPhysInvt: Record "Item Journal Batch";
        LocationWhite: Record Location;
        LocationBlue: Record Location;
        LocationYellow: Record Location;
        LocationOrange: Record Location;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryRandom: Codeunit "Library - Random";
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        GlobalItemNo: Code[20];
        isInitialized: Boolean;
        LocationError: Label 'You cannot delete %1 because there are one or more ledger entries on this location.';
        ValidationError: Label 'Validation error for Field: %1';
        TransferMustBeShippedErr: Label 'Transfer order must be shipped.';
        QtyMismErr: Label 'Quantities mismatched for %1 and %2.', Comment = '%1, %2 - Tables Names.';
        ActionTypeMustNotBeEditableErr: Label '"Action Type" control must not be editable';
        UnitOfMeasureCodeMustNotBeEditableErr: Label '"Unit of Measure Code" control must not be editable';
        NoAllowedLocationsErr: Label 'Internal movement is not possible at any locations where you are a warehouse employee.';
        UnexpectedLocationCodeErr: Label 'Unexpected location code. Actual -  %1, Expected - %2', Comment = '%1 : Actual location code; %2 : expected location code.';
        LocationCodeMustNotOccurErr: Label 'Location code %1 must not occur.  Expected value - %2', Comment = '%1 : occured location code, %2 : expected location code.';
        ReturnQtyMismatchErr: Label 'The value in the %1 field in the %2 does not match.', Comment = '%1 :FieldCaption, %2:Table Caption';
        ReservationAction: Option AutoReserve,GetQuantities;
        PickQuantityErr: Label 'Expected picked quantity %1 %2, but got %3 %2', Comment = '%1, %3 - Quantity; %2 - Unit of Measure Code';
        ShipQtyErr: Label 'Sales line should be fully shipped with no residual quantity';
        PickNotFoundErr: Label 'Pick should be created for reserved Sales Order %1', Comment = '%1 = Document No.';
        ShippedQtyMismatchErr: Label 'Expected %1 units to be shipped for the sales order.', Comment = '%1 - Quantity';
        UnexpectedQtyOfLotInBinErr: Label 'Unexpected quantity of lot %1 in bin %2.', Comment = '%1 - Lot No.; %2 - Bin Code';
        UnexpectedPickedQtyOfLotErr: Label 'Unexpected picked quantity of lot %1 from bin %2.', Comment = '%1 - Lot No.; %2 - Bin Code';
        PickTakeQtyBaseForLotErr: Label 'Unexpected pick take quantity (base) for lot %1.', Comment = '%1 - Lot No.';

    [Test]
    [HandlerFunctions('ReservationPageHandler')]
    [Scope('OnPrem')]
    procedure PickFromWarehouseShipmentForAlwaysPickLineTrue()
    var
        Item: Record Item;
        Zone: Record Zone;
        Zone2: Record Zone;
        Bin: Record Bin;
        Bin2: Record Bin;
        SalesHeader: Record "Sales Header";
        Quantity: Decimal;
    begin
        // Setup: Create Item, Create Partial Put Away and create Partial Pick from Warehouse Shipment for Sales Order.
        Initialize();
        UpdateLocationForAlwaysCreatePickLine(LocationWhite, true);  // Make Always  Pick line True is Checked on White Location.
        Quantity := 100 + LibraryRandom.RandDec(100, 2);  // Quantity for large value.
        CreateItemAndUpdateInventoryWithZone(Item, Zone, Bin, Quantity);
        CreateItemAndUpdateInventoryWithZone(Item, Zone2, Bin2, Quantity);

        CreatePutAwayForPurchaseOrder(LocationWhite.Code, Item."No.", Quantity / 4);  // Partial Put Away.
        CreateReleaseAndReserveSalesOrder(SalesHeader, LocationWhite.Code, Item."No.", Quantity / 2, true);  // Reserve -True and Reservation on Page handler.

        // Exercise: Create Pick For Warehouse Shipment From Sales Order.
        CreateWhseShipmentAndPick(SalesHeader);

        // Verify:  Verify Pick has been created.
        VerifyPick(SalesHeader."No.", Item."No.", LocationWhite.Code, Quantity / 2);  // Partial Pick.

        // Teardown: Make Always True Pick line is Unchecked on White Location.
        UpdateLocationForAlwaysCreatePickLine(LocationWhite, false);
    end;

    [Test]
    [HandlerFunctions('ReservationPageHandler')]
    [Scope('OnPrem')]
    procedure PickForAlwaysPickLineTrueWithNewQtyOnActivityLine()
    var
        Item: Record Item;
        Zone: Record Zone;
        Zone2: Record Zone;
        Bin: Record Bin;
        Bin2: Record Bin;
        WarehouseActivityLine: Record "Warehouse Activity Line";
        SalesHeader: Record "Sales Header";
        SalesHeader2: Record "Sales Header";
        Quantity: Decimal;
    begin
        // Setup : Create Item, Create Partial Put Away, Create Partial Pick from Warehouse Shipment for Sales Order and register Pick.
        Initialize();
        UpdateLocationForAlwaysCreatePickLine(LocationWhite, true);  // Make Always True Pick line is Checked on White Location.
        Quantity := 100 + LibraryRandom.RandDec(100, 2);  // Quantity for large value.
        CreateItemAndUpdateInventoryWithZone(Item, Zone, Bin, Quantity);
        CreateItemAndUpdateInventoryWithZone(Item, Zone2, Bin2, Quantity);
        CreatePutAwayForPurchaseOrder(LocationWhite.Code, Item."No.", Quantity / 2);  // Partial Quantity.
        CreateReleaseAndReserveSalesOrder(SalesHeader, LocationWhite.Code, Item."No.", Quantity / 4, true);  // Reserve -True and Reservation on Page handler.
        CreateWhseShipmentAndPick(SalesHeader);
        UpdateBinOnActivityLine(WarehouseActivityLine, SalesHeader."No.", Bin.Code, WarehouseActivityLine."Action Type"::Take);

        UpdateQuantityToHandleOnActivityLine(WarehouseActivityLine, SalesHeader."No.", LocationWhite.Code, Quantity / 4);  // Update Quantity on Activity Line.
        RegisterWarehouseActivity(SalesHeader."No.", WarehouseActivityLine."Activity Type"::Pick);
        CreateSalesOrder(SalesHeader2, LocationWhite.Code, Item."No.", Quantity / 4);  // Partial Quantity.
        CreateSalesLine(SalesHeader2, Item."No.", LocationWhite.Code, Quantity / 2);  // Partial Quantity.
        LibrarySales.ReleaseSalesDocument(SalesHeader2);

        // Exercise: Create Pick From Warehouse Shipment For Sales Order Of two Lines.
        CreateWhseShipmentAndPick(SalesHeader2);

        // Verify: Verify Two Picks Created For two Lines.
        VerifyPick(SalesHeader2."No.", Item."No.", LocationWhite.Code, Quantity / 4);
        VerifyPick(SalesHeader2."No.", Item."No.", LocationWhite.Code, Quantity / 2);

        // Teardown: Make Always True Pick line is Unchecked on white Location.
        UpdateLocationForAlwaysCreatePickLine(LocationWhite, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure MultiplePicksFromWarehouseShipmentReducedQty()
    var
        Item: Record Item;
        Zone: Record Zone;
        Bin: Record Bin;
        PurchaseHeader: Record "Purchase Header";
        SalesHeader: Record "Sales Header";
        SalesHeader2: Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        WarehouseActivityLine2: Record "Warehouse Activity Line";
        SalesHeader3: Record "Sales Header";
        Quantity: Decimal;
        ExpectedQuantity: Decimal;
    begin
        // Setup : Create Item, Create and Release Purchase Order, Create and Post Warehouse Receipt From Purchase order, Register Warehouse receipt,
        // Create multiple Partial Picks from Warehouse Shipment for Sales Order, Register Pick and update Quantity to Handle on Activity Line.
        Initialize();
        LibraryInventory.CreateItem(Item);
        Quantity := 100 + LibraryRandom.RandDec(100, 2);  // Quantity for large value.
        FindZone(Zone, LocationWhite.Code);
        LibraryWarehouse.FindBin(Bin, LocationWhite.Code, Zone.Code, 3);  // Find Bin for Zone for Index 3.
        UpdateInventoryUsingWhseAdjustmentPerZone(Item, LocationWhite.Code, Zone.Code, Bin.Code, Quantity);  // For large Quantity.

        CreateAndReleasePurchaseOrder(PurchaseHeader, LocationWhite.Code, Item."No.", Quantity - 1);  // Partial Put Away.
        CreateAndPostWhseReceiptFromPO(PurchaseHeader);
        RegisterWarehouseActivity(PurchaseHeader."No.", WarehouseActivityLine."Activity Type"::"Put-away");

        CreateReleaseAndReserveSalesOrder(SalesHeader, LocationWhite.Code, Item."No.", Quantity / 4, false);  // Reserve -False.
        CreateWhseShipmentAndPick(SalesHeader);
        RegisterWarehouseActivity(SalesHeader."No.", WarehouseActivityLine."Activity Type"::Pick);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);

        CreateReleaseAndReserveSalesOrder(SalesHeader2, LocationWhite.Code, Item."No.", Quantity / 4, false);  // Reserve -False.
        CreateWhseShipmentAndPick(SalesHeader2);
        UpdateQuantityToHandleOnActivityLine(WarehouseActivityLine2, SalesHeader2."No.", LocationWhite.Code, Quantity / 4);  // Update Quantity on Activity Line.
        RegisterWarehouseActivity(SalesHeader2."No.", WarehouseActivityLine2."Activity Type"::Pick);

        CreateReleaseAndReserveSalesOrder(SalesHeader3, LocationWhite.Code, Item."No.", Quantity / 4, false);  // Reserve -False.

        // Exercise: Create Pick From Warehouse Shipment For Sales Order.
        CreateWhseShipmentAndPick(SalesHeader3);

        // Verify: Verify Pick has been created for Remaining Quantity Available only.
        ExpectedQuantity := Quantity - (Quantity / 4 + Quantity / 4 + Quantity / 4);  // Quantity calculated for Remaining Pick.
        VerifyRemainingQunatityOnPick(SalesHeader3."No.", Item."No.", LocationWhite.Code, ExpectedQuantity);
    end;

    [Test]
    [HandlerFunctions('PhysInvtItemSelectionPageHandler,CalculatePhysInvtCountingPageHandler')]
    [Scope('OnPrem')]
    procedure CalculateCountingPeriodForItem()
    var
        Item: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        Quantity: Decimal;
    begin
        // Setup: Create Item with Physical Inventory Counting Period, create and post Purchase order, create blank Item Journal Line.
        Initialize();
        LibraryInventory.CreateItem(Item);
        Quantity := LibraryRandom.RandDec(100, 2);  // Using Random value.
        UpdateItemForPhysicalInventoryCountingPeriod(Item);
        CreateAndPostPurchaseOrder(Item."No.", Quantity);
        GlobalItemNo := Item."No.";  // Asssign value to global variable.

        // Create Blank Item Journal Line.
        LibraryInventory.CreateItemJournalLine(
          ItemJournalLine, ItemJournalBatchPhysInvt."Journal Template Name", ItemJournalBatchPhysInvt.Name,
          ItemJournalLine."Entry Type"::"Positive Adjmt.", '', 0.0);
        Commit();

        // Exercise: Calculate Counting Period.
        LibraryInventory.CalculateCountingPeriod(ItemJournalLine);

        // Verify: Verify calculated Quantity for Item in Item Journal Line.
        VerifyItemJournalLine(GlobalItemNo, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WarehouseShipmentWithMoreThanInventory()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        Quantity: Decimal;
    begin
        // Setup: Create Item, Update inventory, Create Sales Order and release Sales Order.
        Initialize();
        Quantity := LibraryRandom.RandDec(100, 2);
        LibraryInventory.CreateItem(Item);
        UpdateItemInventory(Item."No.", LocationYellow.Code, '', Quantity);
        CreateSalesOrder(SalesHeader, LocationYellow.Code, Item."No.", Quantity + 100);  // Quantity more than available in Inventory.
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // Exercise: Create Whse Shipment from Sales Order.
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);

        // Verify: Verify the values on Whse Shipment created.
        FilterWarehouseShipmentLine(WarehouseShipmentLine, SalesHeader."No.");
        WarehouseShipmentLine.FindFirst();
        VerifyWarehouseShipmentLine(WarehouseShipmentLine, Item."No.", Quantity + 100);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeleteLocationWithOpenInventory()
    var
        Item: Record Item;
    begin
        // Setup: Create Item, update Inventory for Item.
        Initialize();
        LibraryInventory.CreateItem(Item);
        UpdateItemInventory(Item."No.", LocationBlue.Code, '', LibraryRandom.RandDec(100, 2));

        // Exercise: Delete Location.
        asserterror LocationBlue.Delete(true);

        // Verify: Verify that Location cannot be deleted if it has already open Item Ledger Entry.
        Assert.ExpectedError(StrSubstNo(LocationError, LocationBlue.Code));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure WhseInternalMovementWithMoreThanBinQuantity()
    var
        Item: Record Item;
        Bin: Record Bin;
        InternalMovementHeader: Record "Internal Movement Header";
        InternalMovementLine: Record "Internal Movement Line";
        InternalMovement: TestPage "Internal Movement";
        Quantity: Decimal;
    begin
        // Setup: Create Item, update inventory, create an Internal Movement.
        Initialize();
        LibraryInventory.CreateItem(Item);
        Quantity := LibraryRandom.RandDec(100, 2);
        LibraryWarehouse.FindBin(Bin, LocationOrange.Code, '', 2);
        UpdateItemInventory(Item."No.", LocationOrange.Code, Bin.Code, Quantity);
        CreateInternalMovement(InternalMovementHeader, LocationOrange.Code, Item."No.", Bin.Code, Quantity);
        OpenInternalMovementPage(InternalMovement, InternalMovementHeader."No.");

        // Exercise: Create Internal Movement Line for more than Quantity available in Inventory for Bin.
        asserterror InternalMovement.InternalMovementLines.Quantity.SetValue(Quantity + 100);

        // Verify: Verify the error for the available Quantity.
        Assert.ExpectedError(StrSubstNo(ValidationError, InternalMovementLine.FieldCaption(Quantity)));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ItemJournalLineAfterWhseAdjustmentForMultipleItems()
    var
        Item: Record Item;
        Item2: Record Item;
        Zone: Record Zone;
        Bin: Record Bin;
    begin
        // Setup: Create multiple Items.
        Initialize();
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItem(Item2);

        // Create Warehouse Journal Lines and Calculate Warehouse Adjustment for both Items.
        FindZone(Zone, LocationWhite.Code);
        LibraryWarehouse.FindBin(Bin, LocationWhite.Code, Zone.Code, 2);  // Value required for Bin on the selected Zone.
        CreateWhseJournal(Item, LocationWhite.Code, Zone.Code, Bin.Code);
        CreateWhseJournal(Item2, LocationWhite.Code, Zone.Code, Bin.Code);
        LibraryWarehouse.RegisterWhseJournalLine(
          WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name, LocationWhite.Code, true);
        CalculateWhseAdjustmentForMultipleItems(ItemJournalBatch, Item."No.", Item2."No.");

        // Exercise: Post Item Journal Line For first Item only.
        PostItemJournalLine(Item."No.", LocationWhite.Code);

        // Verify: Verify after posting of first Item, second Item is still present on same Item Journal Worksheet.
        VerifyItemJournalLineBatchAndTemplateForItem(
          Item2."No.", LocationWhite.Code, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    [Test]
    [HandlerFunctions('CreateWhsePutAwayPickHandler,MessageHandler')]
    [Scope('OnPrem')]
    procedure PickFromTransferOrderContainingEmptyLineCanBePosted()
    var
        Item: Record Item;
        PickLocation: Record Location;
        InTransitLocation: Record Location;
        TransferHeader: Record "Transfer Header";
        WhseActivLine: Record "Warehouse Activity Line";
        Quantity: Decimal;
    begin
        // [FEATURE] [Transfer] [Inventory Pick]
        // [SCENARIO 362740] Inventory pick created from a transfer order containing a comment line (line without item no.) can be posted

        Initialize();

        LibraryInventory.CreateItem(Item);
        // [GIVEN] Location "L" with "Require Pick" = TRUE
        LibraryWarehouse.CreateLocationWMS(PickLocation, false, false, true, false, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);
        Quantity := LibraryRandom.RandDec(100, 2);
        UpdateItemInventory(Item."No.", PickLocation.Code, '', Quantity);

        // [GIVEN] Transfer order, transfer from location "L", one line with item, another one - comment only
        CreateTransferOrderWithEmptyLine(TransferHeader, PickLocation.Code, LocationBlue.Code, InTransitLocation.Code, Item."No.", Quantity);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Create inventory pick from transfer
        Commit();
        TransferHeader.CreateInvtPutAwayPick();

        FindWhseActivityLine(
          WhseActivLine, WhseActivLine."Activity Type"::"Invt. Pick", WhseActivLine."Action Type"::" ",
          PickLocation.Code, TransferHeader."No.");
        WhseActivLine.Validate("Qty. to Handle", Quantity);
        WhseActivLine.Modify(true);

        // [WHEN] Post inventory pick
        PostInventoryActivity(WhseActivLine."Activity Type", WhseActivLine."No.");

        // [THEN] Inventory pick is successfully posted
        VerifyTransferShipmentPosted(TransferHeader."No.", Item."No.", Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler,WhseSourceCreateDocumentOKHandler')]
    [Scope('OnPrem')]
    procedure WhseActivityPickLocationNotRequirePickProductionOrder()
    var
        Location: Record Location;
        ProductionOrder: Record "Production Order";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // [FEATURE] [Production Order]
        // [SCENARIO 380898] For Production Order it's possible to create pick even if Location."Require Pick" is FALSE.
        Initialize();

        // [GIVEN] Location "L" with bins and "Require Pick" disabled.
        CreateLocationNotRequirePick(Location);

        // [GIVEN] Refreshed Production Order.
        CreateRefreshedProductionOrder(ProductionOrder, Location);

        // [WHEN] Create Pick
        ProductionOrder.CreatePick(UserId, 0, false, false, false);

        // [THEN] Corresponded Whse. Activity Line is created.
        FindWhseActivityLine(
          WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick,
          WarehouseActivityLine."Action Type"::Place, Location.Code, ProductionOrder."No.");

        Assert.AreEqual(
          ProductionOrder.Quantity, WarehouseActivityLine.Quantity,
          StrSubstNo(QtyMismErr, ProductionOrder.TableName, WarehouseActivityLine.TableName));
    end;

    [Test]
    [HandlerFunctions('WhseChangeUnitOfMeasureRequestPageHandler')]
    [Scope('OnPrem')]
    procedure ActionTypeNotEditableInChangeUoMRequestPage()
    var
        Item: Record Item;
        Zone: Record Zone;
        Bin: Record Bin;
        SalesHeader: Record "Sales Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        Qty: Decimal;
    begin
        // [FEATURE] [Change Unit Of Measure]
        // [SCENARIO 202744] Fields "Action Type" and "Unit Of Measure Code" in the request page of the report 7314 "Whse. Change Unit of Measure" should not be editable

        Initialize();

        // [GIVEN] Post some stock of item "I" on a location "L" with "Directed Put-away and Pick" enabled
        LibraryInventory.CreateItem(Item);
        FindZone(Zone, LocationWhite.Code);
        LibraryWarehouse.CreateBin(Bin, LocationWhite.Code, '', Zone.Code, LibraryWarehouse.SelectBinType(false, false, true, true));
        Qty := LibraryRandom.RandDec(100, 2);
        UpdateInventoryUsingWhseAdjustmentPerZone(Item, LocationWhite.Code, Zone.Code, Bin.Code, Qty);
        // [GIVEN] Create a sales order for item "I" on location "L". Create warehouse shipment, then pick
        CreateReleaseAndReserveSalesOrder(SalesHeader, Bin."Location Code", Item."No.", Qty, false);
        CreateWhseShipmentAndPick(SalesHeader);

        FindWhseActivityLine(WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, WarehouseActivityLine."Action Type"::Take, LocationWhite.Code, SalesHeader."No.");

        // [WHEN] Run "Change Unit Of Measure" on the pick document
        LibraryWarehouse.ChangeUnitOfMeasure(WarehouseActivityLine);

        // [THEN] "Action Type" and "Quantity to Handle" are not editable
        // Verified in WhseChangeUnitOfMeasureRequestPageHandler
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OpenWhseInternalMovementForUndefaultLocation()
    var
        Location: Record Location;
        InternalMovementHeader: Record "Internal Movement Header";
        WMSManagement: Codeunit "WMS Management";
        DefaultLocationCode: Code[10];
    begin
        // [FEATURE] [Internal Movement]
        // [SCENARIO 381770]  If user is warehouse employee to more then one locations and default location has "Directed Put-away and Pick" enabled, then not default location is used when Internal Movement Card opens.
        Initialize();

        // [GIVEN] Default Location "DL" with "Directed Put-away and Pick" enabled.
        DefaultLocationCode := WMSManagement.GetDefaultLocation();

        // [GIVEN] There are other locations with "Directed Put-away and Pick" disabled and "Bin Mandatory" enabled to which current user is warehouse employee.
        CreateLocationNotRequirePick(Location);

        // [WHEN] Internal Movement Card "IMC" opens
        InternalMovementHeader.Init();
        InternalMovementHeader.OpenInternalMovementHeader(InternalMovementHeader);

        // [THEN] "IMC"."Location Code" field value is not equal to "DL"."Code" field.
        InternalMovementHeader.FilterGroup := 2;
        Assert.AreNotEqual(DefaultLocationCode, InternalMovementHeader.GetFilter("Location Code"),
          StrSubstNo(UnexpectedLocationCodeErr, InternalMovementHeader.GetFilter("Location Code"), DefaultLocationCode));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OpenWhseInternalMovementForDefaultLocation()
    var
        InternalMovementHeader: Record "Internal Movement Header";
        WarehouseEmployee: Record "Warehouse Employee";
        WMSManagement: Codeunit "WMS Management";
        DefaultLocationCode: Code[10];
    begin
        // [FEATURE] [Internal Movement]
        // [SCENARIO 381770] If user is warehouse employee to more then one locations and default location has "Directed Put-away and Pick" disabled, "Bin Mandatory" enabled then default location is used when Internal Movement Card opens.
        Initialize();

        // [GIVEN] Default Location "DL" with "Directed Put-away and Pick" disabled, "Bin Mandatory" enabled.
        // [GIVEN] There are other locations with "Directed Put-away and Pick" disabled and "Bin Mandatory" enabled to which current user is warehouse employee.
        WarehouseEmployee.DeleteAll(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationWhite.Code, false);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationOrange.Code, true);
        DefaultLocationCode := WMSManagement.GetDefaultLocation();

        // [WHEN] Internal Movement Card "IMC" opens
        InternalMovementHeader.Init();
        InternalMovementHeader.OpenInternalMovementHeader(InternalMovementHeader);

        // [THEN] "IMC"."Location Code" field value is equal to "DL"."Code" field.
        InternalMovementHeader.FilterGroup := 2;
        Assert.AreEqual(DefaultLocationCode, InternalMovementHeader.GetFilter("Location Code"),
          StrSubstNo(LocationCodeMustNotOccurErr, InternalMovementHeader.GetFilter("Location Code"), DefaultLocationCode));

        // Tear down.
        WarehouseEmployee.Reset();
        WarehouseEmployee.DeleteAll(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationWhite.Code, true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationOrange.Code, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GetErrorWhenOpenWhseInternalMovementAndNoAllowedLocations()
    var
        InternalMovementHeader: Record "Internal Movement Header";
        WarehouseEmployee: Record "Warehouse Employee";
        WMSManagement: Codeunit "WMS Management";
        SavedBinMandatory: Boolean;
        SavedDirectedPutAwayAndPick: Boolean;
    begin
        // [FEATURE] [Internal Movement]
        // [SCENARIO 381770] If user is warehouse employee for only one location with "Directed Put-away and Pick" enabled error "No locations with allowed internal movements with permissions for you." occurs.
        Initialize();

        // [GIVEN] Default Location "DL" with "Directed Put-away and Pick" enabled.
        // [GIVEN] There are no other locations to which current user is warehouse employee.
        WarehouseEmployee.DeleteAll(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationWhite.Code, false);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationOrange.Code, true);

        // Save to tear down.
        GetSetDirectedBinMandatoryAndPutAwayAndPickOnLocation(
          SavedBinMandatory, SavedDirectedPutAwayAndPick, WMSManagement.GetDefaultLocation(), true, true);

        // [WHEN] Internal Movement Card "IMC" opens
        InternalMovementHeader.Init();
        asserterror InternalMovementHeader.OpenInternalMovementHeader(InternalMovementHeader);

        // [THEN] Error "No locations with allowed internal movements with permissions for you." occurs.
        Assert.ExpectedError(NoAllowedLocationsErr);

        // Tear down.
        WarehouseEmployee.Reset();
        WarehouseEmployee.DeleteAll(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationWhite.Code, true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationOrange.Code, false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler')]
    [Scope('OnPrem')]
    procedure CompletePartiallyRegisteredPickOfATOComponent()
    var
        Zone: Record Zone;
        Bin: Record Bin;
        AsmItem: Record Item;
        CompItem: Record Item;
        BOMComponent: Record "BOM Component";
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        RegisteredWhseActivityHdr: Record "Registered Whse. Activity Hdr.";
        AsmToOrderNo: Code[20];
        Qty: Decimal;
    begin
        // [FEATURE] [Assemble-to-Order]
        // [SCENARIO 261798] A pick of assemble-to-order component can be registered in two steps.
        Initialize();

        // [GIVEN] Assemble-to-order item "I".
        LibraryInventory.CreateItem(AsmItem);
        AsmItem.Validate("Replenishment System", AsmItem."Replenishment System"::Assembly);
        AsmItem.Validate("Assembly Policy", AsmItem."Assembly Policy"::"Assemble-to-Order");
        AsmItem.Modify(true);

        // [GIVEN] Purchased item "C" which is a component of "I".
        LibraryInventory.CreateItem(CompItem);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AsmItem."No.", BOMComponent.Type::Item, CompItem."No.", 1, CompItem."Base Unit of Measure");

        // [GIVEN] Post the positive adjustment for "Q" pcs of item "C" on location set up for directed put-away and pick.
        LibraryWarehouse.FindZone(Zone, LocationWhite.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, LocationWhite.Code, Zone.Code, 1);
        Qty := LibraryRandom.RandIntInRange(20, 40);
        UpdateInventoryUsingWhseAdjustmentPerZone(CompItem, LocationWhite.Code, Zone.Code, Bin.Code, Qty);

        // [GIVEN] Released sales order for "Q" pcs of assembled item "I".
        CreateSalesOrder(SalesHeader, LocationWhite.Code, AsmItem."No.", Qty);
        AsmToOrderNo := FindAssemblyToOrderNo(AsmItem."No.");
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Create shipment and pick for the sales order.
        // [GIVEN] Update "Qty. to Handle" to register half a quantity first ("Q" / 2).
        // [GIVEN] Register the pick.
        CreateWhseShipmentAndPick(SalesHeader);
        UpdateQuantityToHandleOnActivityLine(WarehouseActivityLine, AsmToOrderNo, LocationWhite.Code, Qty div 2);
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [GIVEN] Update "Qty. to Handle" in order to complete the pick.
        LibraryWarehouse.AutoFillQtyInventoryActivity(WarehouseActivityHeader);

        // [WHEN] Register the pick.
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] The pick is registered in full.
        Assert.RecordIsEmpty(WarehouseActivityLine);

        // [THEN] Two registered picks are in the database.
        RegisteredWhseActivityHdr.SetRange("Whse. Activity No.", WarehouseActivityHeader."No.");
        Assert.RecordCount(RegisteredWhseActivityHdr, 2);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPickCreatedFromSalesOrderWhenDiffUoMAndQtyToHandleUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
        QtyToHandle: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Sales Shipment Line when Inventory Pick is created from Sales Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;
        QtyToHandle := Round(Quantity / QtyPerBaseUoM, GetQtyRoundingPrecision());

        // [GIVEN] Location with Require Pick enabled
        LocationCode := CreateLocationWithRequirePickPutAway(true, false);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);
        Item.Get(ItemNo);
        ItemUnitOfMeasure.Get(ItemNo, Item."Base Unit of Measure");
        ItemUnitOfMeasure.Validate("Qty. Rounding Precision", 1);
        ItemUnitOfMeasure.Modify(true);

        // [GIVEN] Posted purchase Item Journal Line with 1 'PCS'
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, '', Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Released Sales Order with with 1 'PACK'
        CreateSalesDocWithItemLocationQtyAndUoM(SalesHeader, SalesHeader."Document Type"::Order, ItemNo, LocationCode, Quantity, UoM);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Created Inventory Pick with Qty. to Handle = 0.33333
        CreateInvtPutPickFromSalesDoc(WarehouseActivityHeader, SalesHeader, "Warehouse Request Source Document"::"Sales Order");
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", QtyToHandle);

        // [WHEN] Post Inventory Pick
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = -1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Sales Shipment", LocationCode, -1);

        // [THEN] Posted Sales Shipment Line has Quantity (Base) = Qty. Invoiced (Base) = 1
        VerifySalesShipmentBaseQty(SalesHeader."Sell-to Customer No.", 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPutAwayCreatedFromPurchOrderWhenDiffUoMAndQtyToHandleUpdatedInWHActivityLine()
    var
        PurchaseHeader: Record "Purchase Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
        QtyToHandle: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Purchase Receipt Line when Inventory Put-Away is created from Purchase Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;
        QtyToHandle := Round(Quantity / QtyPerBaseUoM, GetQtyRoundingPrecision());

        // [GIVEN] Location with Require Put-Away enabled
        LocationCode := CreateLocationWithRequirePickPutAway(false, true);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Released Purchase Order with with 1 'PACK'
        CreatePurchaseDocWithItemLocationQtyAndUoM(
          PurchaseHeader, PurchaseHeader."Document Type"::Order, ItemNo, LocationCode, Quantity, UoM);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [GIVEN] Created Inventory Put-Away with Qty. to Handle = 0.33333
        CreateInvtPutPickFromPurchDoc(WarehouseActivityHeader, PurchaseHeader, "Warehouse Request Source Document"::"Purchase Order");
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", QtyToHandle);

        // [WHEN] Post Inventory Put-Away
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = 0.99999
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Purchase Receipt", LocationCode, QtyPerBaseUoM * QtyToHandle);

        // [THEN] Posted Purchase Receipt Line has Quantity (Base) = Qty. Invoiced (Base) = 0.99999
        VerifyPurchRcptLineBaseQty(PurchaseHeader."Buy-from Vendor No.", QtyPerBaseUoM * QtyToHandle);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPutAwayCreatedFromSalesReturnOrderWhenDiffUoMAndQtyToHandleUpdatedInWHActivityLine()
    var
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
        QtyToHandle: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Return Receipt Line when Inventory Put-Away is created from Return Sales Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;
        QtyToHandle := Round(Quantity / QtyPerBaseUoM, GetQtyRoundingPrecision());

        // [GIVEN] Location with Require Put-Away enabled
        LocationCode := CreateLocationWithRequirePickPutAway(false, true);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Released Sales Return Order with with 1 'PACK'
        CreateSalesDocWithItemLocationQtyAndUoM(
          SalesHeader, SalesHeader."Document Type"::"Return Order", ItemNo, LocationCode, Quantity, UoM);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Created Inventory Put-Away with Qty. to Handle = 0.33333
        CreateInvtPutPickFromSalesDoc(WarehouseActivityHeader, SalesHeader, "Warehouse Request Source Document"::"Sales Return Order");
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", QtyToHandle);

        // [WHEN] Post Inventory Put-Away
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = 0.99999
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Sales Return Receipt", LocationCode, QtyPerBaseUoM * QtyToHandle);

        // [THEN] Return Receipt Line has Quantity (Base) = Qty. Invoiced (Base) = 0.99999
        VerifyReturnReceiptLineBaseQty(SalesHeader."Sell-to Customer No.", QtyPerBaseUoM * QtyToHandle);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPickCreatedFromPurchReturnOrderWhenDiffUoMAndQtyToHandleUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        PurchaseHeader: Record "Purchase Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
        QtyToHandle: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Return Shipment Line when Inventory Pick is created from Purchase Return Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;
        QtyToHandle := Round(Quantity / QtyPerBaseUoM, GetQtyRoundingPrecision());

        // [GIVEN] Location with Require Pick enabled
        LocationCode := CreateLocationWithRequirePickPutAway(true, false);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Posted Purchase Item Journal Line with 1 'PACK'
        CreateItemJournalLineWithLocationQtyAndUoM(ItemJournalLine, ItemNo, LocationCode, Quantity, UoM);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Released Purchase Return Order with with 1 'PACK'
        CreatePurchaseDocWithItemLocationQtyAndUoM(
          PurchaseHeader, PurchaseHeader."Document Type"::"Return Order", ItemNo, LocationCode, Quantity, UoM);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [GIVEN] Created Inventory Pick with Qty. to Handle = 0.33333
        CreateInvtPutPickFromPurchDoc(WarehouseActivityHeader, PurchaseHeader, "Warehouse Request Source Document"::"Purchase Return Order");
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", QtyToHandle);

        // [WHEN] Post Inventory Pick
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = -0.99999
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Purchase Return Shipment", LocationCode, -QtyPerBaseUoM * QtyToHandle);

        // [THEN] Return Shipment Line has Quantity (Base) = Qty. Invoiced (Base) = 0.99999
        VerifyReturnShipmentLineBaseQty(PurchaseHeader."Buy-from Vendor No.", QtyPerBaseUoM * QtyToHandle);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPickCreatedFromTransferOrderWhenDiffUoMAndQtyToHandleUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        TransferHeader: Record "Transfer Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        FromLocationCode: Code[10];
        ToLocationCode: Code[10];
        InTransitLocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
        QtyToHandle: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Transfer Shipment Line when Inventory Pick is created from Transfer Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;
        QtyToHandle := Round(Quantity / QtyPerBaseUoM, GetQtyRoundingPrecision());

        // [GIVEN] Location SILVER with Require Pick enabled
        CreateTransferLocationsWithRequirePickPutAway(FromLocationCode, ToLocationCode, InTransitLocationCode);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);
        Item.Get(ItemNo);
        ItemUnitOfMeasure.Get(ItemNo, Item."Base Unit of Measure");
        ItemUnitOfMeasure.Validate("Qty. Rounding Precision", 1);
        ItemUnitOfMeasure.Modify(true);

        // [GIVEN] Posted purchase Item Journal Line with 1 'PCS' in SILVER Location
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, FromLocationCode, '', Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Transfer Order from Location SILVER having In-Transit Location RED and 1 'PACK' was released
        CreateTransferOrderWithItemLocationQtyAndUoM(
          TransferHeader, ItemNo, FromLocationCode, ToLocationCode, InTransitLocationCode, Quantity, UoM);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Created Inventory Pick with Qty. to Handle = 0.33333
        CreateInvtPutPickFromTrasferOrder(WarehouseActivityHeader, TransferHeader."No.", "Warehouse Request Source Document"::"Outbound Transfer", false, true);
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", QtyToHandle);

        // [WHEN] Post Inventory Pick
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Transfer Shipment Item Ledger Entry for Location SILVER has Quantity = -1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Shipment", FromLocationCode, -1);

        // [THEN] Transfer Shipment Item Ledger Entry for Location RED has Quantity = 1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Shipment", InTransitLocationCode, 1);

        // [THEN] Posted Transfer Shipment Line has Quantity (Base) = 1
        VerifyTransferShipmentLineBaseQty(FromLocationCode, ToLocationCode, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPutAwayCreatedFromTransferOrderWhenDiffUoMAndQtyToHandleUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        TransferHeader: Record "Transfer Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        FromLocationCode: Code[10];
        ToLocationCode: Code[10];
        InTransitLocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
        QtyToHandle: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Transfer Receipt Line when Inventory Put-Away is created from Transfer Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;
        QtyToHandle := Round(Quantity / QtyPerBaseUoM, GetQtyRoundingPrecision());

        // [GIVEN] Location RED with Require Put-Away enabled
        CreateTransferLocationsWithRequirePickPutAway(FromLocationCode, ToLocationCode, InTransitLocationCode);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Posted purchase Item Journal Line with 1 'PACK' in SILVER Location
        CreateItemJournalLineWithLocationQtyAndUoM(ItemJournalLine, ItemNo, FromLocationCode, Quantity, UoM);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Posted Transfer Order from Location SILVER to Location RED with In-Transit Location XXX and 1 'PACK' was posted
        CreateTransferOrderWithItemLocationQtyAndUoM(
          TransferHeader, ItemNo, FromLocationCode, ToLocationCode, InTransitLocationCode, Quantity, UoM);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);

        // [GIVEN] Released incoming Transfer Order from Location SILVER to Location RED
        FindTransferHeaderByFromToLocation(TransferHeader, FromLocationCode, ToLocationCode);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Created Inventory Put-Away with Qty. to Handle = 0.33333
        CreateInvtPutPickFromTrasferOrder(WarehouseActivityHeader, TransferHeader."No.", "Warehouse Request Source Document"::"Inbound Transfer", true, false);
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", QtyToHandle);

        // [WHEN] Post Inventory Put-Away
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Transfer Receipt Item Ledger Entry for Location SILVER has Quantity = 0.99999
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Receipt", ToLocationCode, QtyPerBaseUoM * QtyToHandle);

        // [THEN] Transfer Receipt Item Ledger Entry for Location XXX has Quantity = -0.99999
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Receipt", InTransitLocationCode, -QtyPerBaseUoM * QtyToHandle);

        // [THEN] Posted Transfer Receipt Line has Quantity (Base) = 0.99999
        VerifyTransferReceiptLineBaseQty(FromLocationCode, ToLocationCode, QtyPerBaseUoM * QtyToHandle);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPickCreatedFromSalesOrderWhenDiffUoMAndQtyToHandleBaseUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Sales Shipment Line when Inventory Pick is created from Sales Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle (Base) is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;

        // [GIVEN] Location with Require Pick enabled
        LocationCode := CreateLocationWithRequirePickPutAway(true, false);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Posted purchase Item Journal Line with 1 'PCS'
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, '', Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Released Sales Order with with 1 'PACK'
        CreateSalesDocWithItemLocationQtyAndUoM(SalesHeader, SalesHeader."Document Type"::Order, ItemNo, LocationCode, Quantity, UoM);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Created Inventory Pick with Qty. to Handle (Base) = 1
        CreateInvtPutPickFromSalesDoc(WarehouseActivityHeader, SalesHeader, "Warehouse Request Source Document"::"Sales Order");
        UpdateQtyToHandleBaseInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", Quantity);

        // [WHEN] Post Inventory Pick
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = -1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Sales Shipment", LocationCode, -Quantity);

        // [THEN] Posted Sales Shipment Line has Quantity (Base) = Qty. Invoiced (Base) = 1
        VerifySalesShipmentBaseQty(SalesHeader."Sell-to Customer No.", Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPutAwayCreatedFromPurchOrderWhenDiffUoMAndQtyToHandleBaseUpdatedInWHActivityLine()
    var
        PurchaseHeader: Record "Purchase Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Purchase Receipt Line when Inventory Put-Away is created from Purchase Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle (Base) is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;

        // [GIVEN] Location with Require Put-Away enabled
        LocationCode := CreateLocationWithRequirePickPutAway(false, true);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Released Purchase Order with with 1 'PACK'
        CreatePurchaseDocWithItemLocationQtyAndUoM(
          PurchaseHeader, PurchaseHeader."Document Type"::Order, ItemNo, LocationCode, Quantity, UoM);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [GIVEN] Created Inventory Put-Away with Qty. to Handle (Base) = 1
        CreateInvtPutPickFromPurchDoc(WarehouseActivityHeader, PurchaseHeader, "Warehouse Request Source Document"::"Purchase Order");
        UpdateQtyToHandleBaseInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", Quantity);

        // [WHEN] Post Inventory Put-Away
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = 1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Purchase Receipt", LocationCode, Quantity);

        // [THEN] Posted Purchase Receipt Line has Quantity (Base) = Qty. Invoiced (Base) = 1
        VerifyPurchRcptLineBaseQty(PurchaseHeader."Buy-from Vendor No.", Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPutAwayCreatedFromSalesReturnOrderWhenDiffUoMAndQtyToHandleBaseUpdatedInWHActivityLine()
    var
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Return Receipt Line when Inventory Put-Away is created from Return Sales Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle (Base) is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;

        // [GIVEN] Location with Require Put-Away enabled
        LocationCode := CreateLocationWithRequirePickPutAway(false, true);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Released Sales Return Order with with 1 'PACK'
        CreateSalesDocWithItemLocationQtyAndUoM(
          SalesHeader, SalesHeader."Document Type"::"Return Order", ItemNo, LocationCode, Quantity, UoM);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Created Inventory Put-Away with Qty. to Handle (Base) = 1
        CreateInvtPutPickFromSalesDoc(WarehouseActivityHeader, SalesHeader, "Warehouse Request Source Document"::"Sales Return Order");
        UpdateQtyToHandleBaseInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", Quantity);

        // [WHEN] Post Inventory Put-Away
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = 1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Sales Return Receipt", LocationCode, Quantity);

        // [THEN] Return Receipt Line has Quantity (Base) = Qty. Invoiced (Base) = 1
        VerifyReturnReceiptLineBaseQty(SalesHeader."Sell-to Customer No.", Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPickCreatedFromPurchReturnOrderWhenDiffUoMAndQtyToHandleBaseUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        PurchaseHeader: Record "Purchase Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Return Shipment Line when Inventory Pick is created from Purchase Return Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle (Base) is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;

        // [GIVEN] Location with Require Pick enabled
        LocationCode := CreateLocationWithRequirePickPutAway(true, false);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Posted Purchase Item Journal Line with 1 'PACK'
        CreateItemJournalLineWithLocationQtyAndUoM(ItemJournalLine, ItemNo, LocationCode, Quantity, UoM);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Released Purchase Return Order with with 1 'PACK'
        CreatePurchaseDocWithItemLocationQtyAndUoM(
          PurchaseHeader, PurchaseHeader."Document Type"::"Return Order", ItemNo, LocationCode, Quantity, UoM);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        // [GIVEN] Created Inventory Pick with Qty. to Handle (Base) = 1
        CreateInvtPutPickFromPurchDoc(WarehouseActivityHeader, PurchaseHeader, "Warehouse Request Source Document"::"Purchase Return Order");
        UpdateQtyToHandleBaseInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", Quantity);

        // [WHEN] Post Inventory Pick
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry has Quantity = -1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Purchase Return Shipment", LocationCode, -Quantity);

        // [THEN] Return Shipment Line has Quantity (Base) = Qty. Invoiced (Base) = 1
        VerifyReturnShipmentLineBaseQty(PurchaseHeader."Buy-from Vendor No.", Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPickCreatedFromTransferOrderWhenDiffUoMAndQtyToHandleBaseUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        TransferHeader: Record "Transfer Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        FromLocationCode: Code[10];
        ToLocationCode: Code[10];
        InTransitLocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Transfer Shipment Line when Inventory Pick is created from Transfer Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle (Base) is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;

        // [GIVEN] Location SILVER with Require Pick enabled
        CreateTransferLocationsWithRequirePickPutAway(FromLocationCode, ToLocationCode, InTransitLocationCode);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Posted purchase Item Journal Line with 1 'PCS' in SILVER Location
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, FromLocationCode, '', Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Transfer Order from Location SILVER having In-Transit Location RED and 1 'PACK' was released
        CreateTransferOrderWithItemLocationQtyAndUoM(
          TransferHeader, ItemNo, FromLocationCode, ToLocationCode, InTransitLocationCode, Quantity, UoM);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Created Inventory Pick with Qty. to Handle (Base) = 1
        CreateInvtPutPickFromTrasferOrder(WarehouseActivityHeader, TransferHeader."No.", "Warehouse Request Source Document"::"Outbound Transfer", false, true);
        UpdateQtyToHandleBaseInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", Quantity);

        // [WHEN] Post Inventory Pick
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Item Ledger Entry for Location SILVER has Quantity = -1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Shipment", FromLocationCode, -Quantity);

        // [THEN] Item Ledger Entry for Location RED has Quantity = 1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Shipment", InTransitLocationCode, Quantity);

        // [THEN] Posted Transfer Shipment Line has Quantity (Base) = 1
        VerifyTransferShipmentLineBaseQty(FromLocationCode, ToLocationCode, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostPutAwayCreatedFromTransferOrderWhenDiffUoMAndQtyToHandleBaseUpdatedInWHActivityLine()
    var
        ItemJournalLine: Record "Item Journal Line";
        TransferHeader: Record "Transfer Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        FromLocationCode: Code[10];
        ToLocationCode: Code[10];
        InTransitLocationCode: Code[10];
        ItemNo: Code[20];
        UoM: Code[10];
        QtyPerBaseUoM: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 297875] Base Quantities in Item Ledger Entry and Transfer Receipt Line when Inventory Put-Away is created from Transfer Order and posted
        // [SCENARIO 297875] in case UoMs differ and Qty. to Handle (Base) is updated in Warehouse Activity Line
        Initialize();
        Quantity := 1;
        QtyPerBaseUoM := 3;

        // [GIVEN] Location RED with Require Put-Away enabled
        CreateTransferLocationsWithRequirePickPutAway(FromLocationCode, ToLocationCode, InTransitLocationCode);

        // [GIVEN] Item with Base UoM 'PCS' and other UoM 'PACK' = 3 'PCS'
        CreateItemWithUoM(ItemNo, UoM, QtyPerBaseUoM);

        // [GIVEN] Posted purchase Item Journal Line with 1 'PACK' in SILVER Location
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, FromLocationCode, '', Quantity);
        ItemJournalLine.Validate("Unit of Measure Code", UoM);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Posted Transfer Order from Location SILVER to Location RED with In-Transit Location XXX and 1 'PACK' was posted
        CreateTransferOrderWithItemLocationQtyAndUoM(
          TransferHeader, ItemNo, FromLocationCode, ToLocationCode, InTransitLocationCode, Quantity, UoM);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);

        // [GIVEN] Released incoming Transfer Order from Location SILVER to Location RED
        FindTransferHeaderByFromToLocation(TransferHeader, FromLocationCode, ToLocationCode);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Created Inventory Put-Away with Qty. to Handle (Base) = 1
        CreateInvtPutPickFromTrasferOrder(WarehouseActivityHeader, TransferHeader."No.", "Warehouse Request Source Document"::"Inbound Transfer", true, false);
        UpdateQtyToHandleBaseInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", Quantity);

        // [WHEN] Post Inventory Put-Away
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, true);

        // [THEN] Transfer Receipt Item Ledger Entry for Location SILVER has Quantity = 1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Receipt", ToLocationCode, Quantity);

        // [THEN] Transfer Receipt Item Ledger Entry for Location XXX has Quantity = -1
        VerifyItemLedgerEntryQty(ItemNo, "Item Ledger Document Type"::"Transfer Receipt", InTransitLocationCode, -Quantity);

        // [THEN] Posted Transfer Receipt Line has Quantity (Base) = 1
        VerifyTransferReceiptLineBaseQty(FromLocationCode, ToLocationCode, Quantity);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler,AssembleToOrderLinesPageHandler,ReservationMultipleOptionPageHandler')]
    [Scope('OnPrem')]
    procedure ReservedRegisteredPickOfATOComponent()
    var
        Zone: Record Zone;
        Bin: Record Bin;
        AsmItem: Record Item;
        CompItem: Record Item;
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        AsmToOrderNo: Code[20];
        Qty: Decimal;
        QuantityPer: Decimal;
    begin
        // [FEATURE] [Assemble-to-Order] [Reservation]
        // [SCENARIO 349922] Picked and reserved assembly component is excluded correctly from the quantity available for reservation
        Initialize();

        // [GIVEN] Assemble-to-order item "I" assembled from 3 pcs of component item "C"
        QuantityPer := LibraryRandom.RandDec(10, 2);
        CreateATOItemWithComponent(AsmItem, CompItem, QuantityPer);

        // [GIVEN] Post the positive adjustment for 5 pcs of item "C" on location set up for directed put-away and pick
        Qty := LibraryRandom.RandDecInDecimalRange(QuantityPer, 2 * QuantityPer, 2);
        LibraryWarehouse.FindZone(Zone, LocationWhite.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, LocationWhite.Code, Zone.Code, 1);
        UpdateInventoryUsingWhseAdjustmentPerZone(CompItem, LocationWhite.Code, Zone.Code, Bin.Code, Qty);

        // [GIVEN] Released Sales Order "SO1" for 1 pcs of assembled item "I" with "Q" pcs of item "C" reserved for assembly
        CreateSalesOrder(SalesHeader, LocationWhite.Code, AsmItem."No.", 1);
        LibraryVariableStorage.Enqueue(ReservationAction::AutoReserve);
        ShowAssemblyLinesSalesOrder(SalesHeader);
        AsmToOrderNo := FindAssemblyToOrderNo(AsmItem."No.");
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Create shipment and registered pick for the sales order "SO1"
        CreateWhseShipmentAndPick(SalesHeader);
        FindWhseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, WarehouseActivityLine."Action Type"::Take, LocationWhite.Code, AsmToOrderNo);
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [GIVEN] Sales Order "SO2" for 1 pcs of assembled item "I"
        CreateSalesOrder(SalesHeader, LocationWhite.Code, AsmItem."No.", 1);

        // [WHEN] Open Reservation page for component "C" in Assemble-to-Order Lines for "SO2"
        LibraryVariableStorage.Enqueue(ReservationAction::GetQuantities);
        ShowAssemblyLinesSalesOrder(SalesHeader);

        // [THEN] "Qty. Allocated in Warehouse" = 2
        // [THEN] "Total Available Quantity" = 3
        Assert.AreEqual(QuantityPer, LibraryVariableStorage.DequeueDecimal(), 'Unexpected quantity allocated in warehouse.');
        Assert.AreEqual(Qty - QuantityPer, LibraryVariableStorage.DequeueDecimal(), 'Unexpected total available quantity.');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler,AssembleToOrderLinesPageHandler,ReservationMultipleOptionPageHandler')]
    [Scope('OnPrem')]
    procedure ReservedPickOfATOComponentWithSameBinAsOpenFloor()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Zone: Record Zone;
        Bin: Record Bin;
        AsmItem: Record Item;
        CompItem: Record Item;
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        AsmToOrderNo: Code[20];
        Qty: Decimal;
        QuantityPer: Decimal;
    begin
        // [FEATURE] [Assemble-to-Order] [Reservation]
        // [SCENARIO 349923] Picked and reserved assembly component is excluded correctly from the quantity available for reservation when "Open Shop Floor Bin Code" = "To-Assembly Bin Code" on a Location
        Initialize();

        // [GIVEN] "Open Shop Floor Bin Code" = "To-Assembly Bin Code" on Location "L" set up for directed put-away and pick
        CreateFullWarehouseSetup(Location);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        Location.Validate("Open Shop Floor Bin Code", Location."To-Assembly Bin Code");
        Location.Modify(true);

        // [GIVEN] Assemble-to-order item "I" assembled from 3 pcs of component item "C"
        QuantityPer := LibraryRandom.RandDec(10, 2);
        CreateATOItemWithComponent(AsmItem, CompItem, QuantityPer);

        // [GIVEN] Post the positive adjustment for 5 pcs of item "C" on location "L"
        Qty := LibraryRandom.RandDecInDecimalRange(QuantityPer, 2 * QuantityPer, 2);
        LibraryWarehouse.FindZone(Zone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, Location.Code, Zone.Code, 1);
        UpdateInventoryUsingWhseAdjustmentPerZone(CompItem, Location.Code, Zone.Code, Bin.Code, Qty);

        // [GIVEN] Released Sales Order "SO1" for 1 pcs of assembled item "I" with "Q" pcs of item "C" reserved for assembly
        CreateSalesOrder(SalesHeader, Location.Code, AsmItem."No.", 1);
        LibraryVariableStorage.Enqueue(ReservationAction::AutoReserve);
        ShowAssemblyLinesSalesOrder(SalesHeader);
        AsmToOrderNo := FindAssemblyToOrderNo(AsmItem."No.");
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Create shipment and registered pick for the sales order "SO1"
        CreateWhseShipmentAndPick(SalesHeader);
        FindWhseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, WarehouseActivityLine."Action Type"::Take, Location.Code, AsmToOrderNo);
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [GIVEN] Sales Order "SO2" for 1 pcs of assembled item "I"
        CreateSalesOrder(SalesHeader, Location.Code, AsmItem."No.", 1);

        // [WHEN] Open Reservation page for component "C" in Assemble-to-Order Lines for "SO2"
        LibraryVariableStorage.Enqueue(ReservationAction::GetQuantities);
        ShowAssemblyLinesSalesOrder(SalesHeader);

        // [THEN] "Qty. Allocated in Warehouse" = 2
        // [THEN] "Total Available Quantity" = 3
        Assert.AreEqual(QuantityPer, LibraryVariableStorage.DequeueDecimal(), 'Unexpected quantity allocated in warehouse.');
        Assert.AreEqual(Qty - QuantityPer, LibraryVariableStorage.DequeueDecimal(), 'Unexpected total available quantity.');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,MessageHandler,AssembleToOrderLinesPageHandler,ReservationMultipleOptionPageHandler')]
    [Scope('OnPrem')]
    procedure ReservedPickOfATOComponentWithSameBinAsProduction()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Zone: Record Zone;
        Bin: Record Bin;
        AsmItem: Record Item;
        CompItem: Record Item;
        SalesHeader: Record "Sales Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        AsmToOrderNo: Code[20];
        Qty: Decimal;
        QuantityPer: Decimal;
    begin
        // [FEATURE] [Assemble-to-Order] [Reservation]
        // [SCENARIO 349923] Picked and reserved assembly component is excluded correctly from the quantity available for reservation when "Open Shop Floor Bin Code" = "To-Assembly Bin Code" on Location
        Initialize();

        // [GIVEN] "To-Production Bin Code" = "To-Assembly Bin Code" on Location "L" set up for directed put-away and pick
        CreateFullWarehouseSetup(Location);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        Location.Validate(Location."To-Production Bin Code", Location."To-Assembly Bin Code");
        Location.Modify(true);

        // [GIVEN] Assemble-to-order item "I" assembled from 3 pcs of component item "C"
        QuantityPer := LibraryRandom.RandDec(10, 2);
        CreateATOItemWithComponent(AsmItem, CompItem, QuantityPer);

        // [GIVEN] Post the positive adjustment for 5 pcs of item "C" on location "L"
        Qty := LibraryRandom.RandDecInDecimalRange(QuantityPer, 2 * QuantityPer, 2);
        LibraryWarehouse.FindZone(Zone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, Location.Code, Zone.Code, 1);
        UpdateInventoryUsingWhseAdjustmentPerZone(CompItem, Location.Code, Zone.Code, Bin.Code, Qty);

        // [GIVEN] Released Sales Order "SO1" for 1 pcs of assembled item "I" with "Q" pcs of item "C" reserved for assembly
        CreateSalesOrder(SalesHeader, Location.Code, AsmItem."No.", 1);
        LibraryVariableStorage.Enqueue(ReservationAction::AutoReserve);
        ShowAssemblyLinesSalesOrder(SalesHeader);
        AsmToOrderNo := FindAssemblyToOrderNo(AsmItem."No.");
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Create shipment and registered pick for the sales order "SO1"
        CreateWhseShipmentAndPick(SalesHeader);
        FindWhseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, WarehouseActivityLine."Action Type"::Take, Location.Code, AsmToOrderNo);
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [GIVEN] Sales Order "SO2" for 1 pcs of assembled item "I"
        CreateSalesOrder(SalesHeader, Location.Code, AsmItem."No.", 1);

        // [WHEN] Open Reservation page for component "C" in Assemble-to-Order Lines for "SO2"
        LibraryVariableStorage.Enqueue(ReservationAction::GetQuantities);
        ShowAssemblyLinesSalesOrder(SalesHeader);

        // [THEN] "Qty. Allocated in Warehouse" = 2
        // [THEN] "Total Available Quantity" = 3
        Assert.AreEqual(QuantityPer, LibraryVariableStorage.DequeueDecimal(), 'Unexpected quantity allocated in warehouse.');
        Assert.AreEqual(Qty - QuantityPer, LibraryVariableStorage.DequeueDecimal(), 'Unexpected total available quantity.');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PickingToBinHavingFilterSymbolInCode()
    var
        Location: Record Location;
        PickBin: Record Bin;
        ShipBin: Record Bin;
        ReceiveBin: Record Bin;
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        Qty: Decimal;
    begin
        // [FEATURE] [Bin]
        // [SCENARIO 371983] Picking to a bin having filter symbols ('&','|') in code.
        Initialize();
        Qty := LibraryRandom.RandInt(10);

        // [GIVEN] Location with bins and required shipment, pick and put-away.
        // [GIVEN] Create two bin codes containing filter symbols, set up them as "Shipment Bin Code" and "Receipt Bin Code" on location.
        LibraryWarehouse.CreateLocationWMS(Location, true, true, true, false, true);
        LibraryWarehouse.CreateBin(PickBin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        LibraryWarehouse.CreateBin(ShipBin, Location.Code, 'SHIP&-B|N', '', '');
        LibraryWarehouse.CreateBin(ReceiveBin, Location.Code, 'RECEIVE&-B|N', '', '');
        Location.Validate("Shipment Bin Code", ShipBin.Code);
        Location.Validate("Receipt Bin Code", ReceiveBin.Code);
        Location.Modify(true);

        // [GIVEN] Create item, post inventory to a pick bin.
        LibraryInventory.CreateItem(Item);
        UpdateItemInventory(Item."No.", Location.Code, PickBin.Code, Qty);

        // [GIVEN] Create sales order, release it and make a warehouse shipment.
        CreateSalesOrder(SalesHeader, Location.Code, Item."No.", Qty);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);

        // [WHEN] Create pick.
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] A warehouse pick to the shipment bin has been created successfully.
        WarehouseActivityLine.SetRange("Item No.", Item."No.");
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityLine.TestField("Bin Code", ShipBin.Code);
    end;

    [Test]
    [HandlerFunctions('CreateWhsePutAwayPickHandler,MessageHandler')]
    procedure SalesOrderWithNonInventoryItemsAndShippingAdviceCompleteForLocationRequiringPick()
    var
        Location: Record Location;
        ItemInventory: Record Item;
        ItemNonInventory: Record Item;
        SalesHeader: Record "Sales Header";
        Customer: Record Customer;
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // [SCENARIO]
        Initialize();

        // [GIVEN] Location with pick required.
        LibraryWarehouse.CreateLocationWMS(Location, false, false, true, false, false);

        // [GIVEN] Inventory- and non-inventory item.
        LibraryInventory.CreateItem(ItemInventory);
        UpdateItemInventory(ItemInventory."No.", Location.Code, '', 1);
        LibraryInventory.CreateNonInventoryTypeItem(ItemNonInventory);

        // [GIVEN] A released sales order with inventory- and non-inventory item.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        CreateSalesLine(SalesHeader, ItemNonInventory."No.", Location.Code, 1);
        CreateSalesLine(SalesHeader, ItemInventory."No.", Location.Code, 1);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] A customer with shipping advice set to complete.
        Customer.Get(SalesHeader."Sell-to Customer No.");
        Customer.Validate("Shipping Advice", Customer."Shipping Advice"::Complete);
        Customer.Modify(true);

        // [WHEN] Creating pick.
        Commit();
        SalesHeader.CreateInvtPutAwayPick();

        // [THEN] A warehouse pick for the inventory item has been created.
        WarehouseActivityLine.SetRange("Item No.", ItemInventory."No.");
        WarehouseActivityLine.FindFirst();

        // [THEN] No warehouse pick for the non-inventory item has been created.
        WarehouseActivityLine.SetRange("Item No.", ItemNonInventory."No.");
        Assert.IsTrue(WarehouseActivityLine.IsEmpty(), 'Expected no warehouse activity line for non-inventory item');
    end;

    [Test]
    procedure ShipmentBinIsNotIncludedInQtyInBreakbulk()
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        SalesHeader: Record "Sales Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        QtyPer: Decimal;
        Qty: Decimal;
    begin
        // [FEATURE] [Breakbulk]
        // [SCENARIO 413644] Shipment bin (and any other bin not in pick zone) is not included in calculation of quantity in breakbulk.
        Initialize();
        QtyPer := LibraryRandom.RandIntInRange(2, 10);
        Qty := LibraryRandom.RandIntInRange(10, 20);

        // [GIVEN] Item with base unit of measure "PCS" and alternate unit of measure "BOX" = 8 "PCS".
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", QtyPer);

        // [GIVEN] Post 5 "BOX" to inventory.
        // [GIVEN] Sales order for 40 "PCS", create warehouse shipment and pick, register the pick.
        UpdateInventoryUsingWhseJournalWithUoM(Item, LocationWhite.Code, ItemUnitOfMeasure.Code, Qty);
        CreateSalesOrder(SalesHeader, LocationWhite.Code, Item."No.", Qty * QtyPer);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        CreateWhseShipmentAndPick(SalesHeader);
        RegisterWarehouseActivity(SalesHeader."No.", WarehouseActivityLine."Activity Type"::Pick);

        // [GIVEN] Post 5 "BOX" to inventory.
        // [GIVEN] Sales order for 40 "PCS", create warehouse shipment and pick, do not register the pick.
        UpdateInventoryUsingWhseJournalWithUoM(Item, LocationWhite.Code, ItemUnitOfMeasure.Code, Qty);
        CreateSalesOrder(SalesHeader, LocationWhite.Code, Item."No.", Qty * QtyPer);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        CreateWhseShipmentAndPick(SalesHeader);

        // [GIVEN] Post 5 "BOX" to inventory.
        // [GIVEN] Sales order for 40 "PCS".
        UpdateInventoryUsingWhseJournalWithUoM(Item, LocationWhite.Code, ItemUnitOfMeasure.Code, Qty);
        CreateSalesOrder(SalesHeader, LocationWhite.Code, Item."No.", Qty * QtyPer);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [WHEN] Create warehouse shipment and pick for the last sales order.
        CreateWhseShipmentAndPick(SalesHeader);

        // [THEN] Warehouse pick for 40 "PCS" is created.
        FindWhseActivityLine(
          WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, WarehouseActivityLine."Action Type"::Take,
          LocationWhite.Code, SalesHeader."No.");
        WarehouseActivityLine.SetRange("Breakbulk No.", 0);
        WarehouseActivityLine.CalcSums("Qty. (Base)");
        WarehouseActivityLine.TestField("Qty. (Base)", Qty * QtyPer);

        // [THEN] The pick can be successfully registered.
        RegisterWarehouseActivity(SalesHeader."No.", WarehouseActivityLine."Activity Type"::Pick);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerYes,PickSelectionModalPageHandler')]
    [Scope('OnPrem')]
    procedure CannotChangeReleasedProductionOrderStatusWhenWhseWorksheetLinesExist()
    var
        ProductionOrder: Record "Production Order";
        ProductionBOMHeader: Record "Production BOM Header";
        ParentItem: Record Item;
        ChildItem: Record Item;
        Quantity: Decimal;
        PickWorksheetPage: TestPage "Pick Worksheet";
    begin
        isInitialized := false;
        Initialize();

        // [GIVEN] Refreshed Production Order.
        LibraryInventory.CreateItem(ParentItem);
        LibraryInventory.CreateItem(ChildItem);
        Quantity := LibraryRandom.RandInt(10);
        UpdateItemInventory(ChildItem."No.", LocationWhite.Code, '', Quantity);

        LibraryManufacturing.CreateCertifiedProductionBOM(ProductionBOMHeader, ChildItem."No.", Quantity);
        ParentItem.Validate("Production BOM No.", ProductionBOMHeader."No.");
        ParentItem.Modify(true);

        CreateProdOrder(
            ProductionOrder,
            ProductionOrder.Status::Released,
            ProductionOrder."Source Type"::Item,
            ParentItem."No.",
            LocationWhite.Code,
            Quantity
        );
        LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, true, true, true, false);
        CreateRefreshedProductionOrder(ProductionOrder, LocationWhite);

        // [WHEN] Pick Worksheet is used to get the source documents
        PickWorksheetPage.OpenEdit();
        PickWorksheetPage."Get Warehouse Documents".Invoke();
        PickWorksheetPage.Close();

        // [WHEN] Changing the status to finished.
        asserterror LibraryManufacturing.ChangeStatusReleasedToFinished(ProductionOrder."No.");

        // [THEN] An error is thrown.
        Assert.ExpectedError('Status must not be changed when a Whse. Worksheet Line');
    end;

    [Test]
    procedure ReservedQtyOnInventoryCalculatedCorrectlyForNonDPnPLocation()
    var
        Item: Record Item;
        Bin: Record Bin;
        BinType: Record "Bin Type";
        TempBinType: Record "Bin Type" temporary;
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ItemTrackingSetup: Record "Item Tracking Setup";
        CreatePick: Codeunit "Create Pick";
        ReservedQty: Decimal;
    begin
        // [FEATURE] [UT]
        // [SCENARIO 437213] "Qty. Reserved on Inventory" used for available qty. for picking calculation must not depend on bin types for non-DPnP locations.
        Initialize();
        ReservedQty := LibraryRandom.RandIntInRange(10, 20);

        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.FindBin(Bin, LocationOrange.Code, '', 1);

        LibraryInventory.CreateItemJournalLineInItemTemplate(
          ItemJournalLine, Item."No.", LocationOrange.Code, Bin.Code, LibraryRandom.RandIntInRange(50, 100));
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        LibrarySales.CreateSalesDocumentWithItem(
          SalesHeader, SalesLine, SalesHeader."Document Type"::Order, '', Item."No.", ReservedQty, LocationOrange.Code, WorkDate());
        LibrarySales.AutoReserveSalesLine(SalesLine);

        CutPasteBinTypes(TempBinType, BinType);

        Assert.AreEqual(
          ReservedQty,
          CreatePick.CalcReservedQtyOnInventory(Item."No.", LocationOrange.Code, '', ItemTrackingSetup), '');

        // Tear down
        CutPasteBinTypes(BinType, TempBinType);
    end;

    [Test]
    [HandlerFunctions('PickSelectionModalPageHandler,InsertNewProdOrderRoutingLine_ProdOrderRoutingModalPageHandler')]
    [Scope('OnPrem')]
    procedure S458884_CanChangeReleasedProductionOrderComponentWhenWhseWorksheetLinesExist()
    var
        ParentItem: Record Item;
        ChildItem: Record Item;
        ProductionOrder: Record "Production Order";
        ProductionBOMHeader: Record "Production BOM Header";
        Quantity: Decimal;
        PickWorksheetPage: TestPage "Pick Worksheet";
        ReleasedProductionOrder: TestPage "Released Production Order";
    begin
        // [FEATURE] [UT] [Released Production Order] [Pick Worksheet] [Prod. Order Routing]
        // [SCENARIO 458884] Update "Released Production Order" Routing with Setup Time which changes Production Order Component Due Date.
        isInitialized := false;
        Initialize();

        // [GIVEN] Create Parent and Child Items. Parent Item is with Production BOM and Routing
        LibraryInventory.CreateItem(ParentItem);
        LibraryInventory.CreateItem(ChildItem);
        Quantity := LibraryRandom.RandInt(10);
        UpdateItemInventory(ChildItem."No.", LocationWhite.Code, '', Quantity);

        LibraryManufacturing.CreateCertifiedProductionBOM(ProductionBOMHeader, ChildItem."No.", Quantity);
        ParentItem.Validate("Replenishment System", ParentItem."Replenishment System"::"Prod. Order");
        ParentItem.Validate("Production BOM No.", ProductionBOMHeader."No.");
        ParentItem.Validate("Routing No.", CreateRouting());
        ParentItem.Modify(true);

        // [GIVEN] Create and refresh Released Production Order
        CreateProdOrder(
            ProductionOrder,
            ProductionOrder.Status::Released,
            ProductionOrder."Source Type"::Item,
            ParentItem."No.",
            LocationWhite.Code,
            Quantity
        );
        LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, true, true, true, false);

        // [GIVEN] Pick Worksheet is used to get the source documents, without creating Warehouse Pick
        PickWorksheetPage.OpenEdit();
        PickWorksheetPage."Get Warehouse Documents".Invoke();
        PickWorksheetPage.Close();

        // [WHEN] Insert new Routing Line with Setup Time. Uses Handler InsertNewProdOrderRoutingLine_ProdOrderRoutingModalPageHandler
        ReleasedProductionOrder.OpenEdit();
        ReleasedProductionOrder.GoToRecord(ProductionOrder);
        ReleasedProductionOrder.ProdOrderLines.Routing.Invoke();

        // [THEN] No error is thrown
    end;

    [Test]
    [HandlerFunctions('CreateWhsePutAwayPickHandler,MessageHandler')]
    procedure InventoryPickDocumentShouldBeCreatedWhenSalesOrderContainInventoriableAndNonInventoriableItem()
    var
        Bin: Record Bin;
        Location: Record Location;
        Customer: Record Customer;
        ItemInventory, ItemNonInventory : Record Item;
        SalesHeader: Record "Sales Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // [SCENARIO 494571] Inventory Pick Document should be created for Inventory item when Sales Order contain inventoriable and Non-inventoriable item.
        Initialize();

        // [GIVEN] Create a warehouse location.
        LibraryWarehouse.CreateLocationWMS(Location, true, false, true, true, false);

        // [GIVEN] Create a bin.
        LibraryWarehouse.CreateBin(Bin, Location.Code, '', '', '');

        // [GIVEN] Create a customer with shipping advice.
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Shipping Advice", Customer."Shipping Advice"::Complete);
        Customer.Modify(true);

        // [GIVEN] Create an inventory item.
        LibraryInventory.CreateItem(ItemInventory);

        // [GIVEN] Post inventory for an inventoriable item.
        UpdateItemInventory(ItemInventory."No.", Location.Code, Bin.Code, LibraryRandom.RandInt(100));

        // [GIVEN] Create a non-inventory item.
        LibraryInventory.CreateNonInventoryTypeItem(ItemNonInventory);

        // [GIVEN] Create a sales order for both items and release the document.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        CreateSalesLine(SalesHeader, ItemNonInventory."No.", Location.Code, 1);
        CreateSalesLine(SalesHeader, ItemInventory."No.", Location.Code, 1);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [WHEN] Create an inventory put-away document.
        Commit();
        SalesHeader.CreateInvtPutAwayPick();

        // [VERIFY] Verify the warehouse activity line is created for inventoriable item.
        WarehouseActivityLine.SetRange("Item No.", ItemInventory."No.");
        Assert.RecordCount(WarehouseActivityLine, 1);

        // [VERIFY] Verify the warehouse activity line is not created for non-inventoriable item.
        WarehouseActivityLine.SetRange("Item No.", ItemNonInventory."No.");
        Assert.RecordCount(WarehouseActivityLine, 0);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CheckPurchReturnOrderReturnQtyShippedWhenNegativeQtyAndPartialPostingOfInventoryPutAway()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        LocationCode: Code[10];
        PartialQuantity: Decimal;
    begin
        // [SCENARIO 565208] Verify the 'Purchase Return Order Quantity to Ship' field when using a negative quantity and partial posting of the inventory put-away.
        Initialize();

        // [GIVEN] Create Location.
        LocationCode := CreateLocationWithRequirePickPutAway(true, true);

        // [GIVEN] Create a partial purchase return order with a negative quantity.
        PartialQuantity := CreatePurchaseReturnOrderAndPartialPost(PurchaseHeader, PurchaseLine, LocationCode);

        // [GIVEN] Create inventory put-away from the purchase return order.
        CreateInvtPutPickFromPurchDoc(WarehouseActivityHeader, PurchaseHeader, "Warehouse Request Source Document"::"Purchase Return Order");

        // [GIVEN] Update the 'Quantity to Handle' in the warehouse activity line.
        UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeader.Type, WarehouseActivityHeader."No.", PartialQuantity);

        // [WHEN] Received the inventory put-away document.
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);

        // [THEN] Verify the return quantity shipped in the purchase return order.
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        Assert.AreEqual(
            PurchaseLine."Return Qty. Shipped", -PartialQuantity,
            StrSubstNo(ReturnQtyMismatchErr, PurchaseLine."Return Qty. Shipped", PurchaseLine.TableCaption));
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('CreateInvtPutAwayPickRequestPageHandler,MessageHandler')]
    procedure InventoryPickRoundingCausesResidualQuantity()
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        UnitOfMeasure: Record "Unit of Measure";
        Bin: Record Bin;
        TotalPickedQty: Decimal;
        QtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal;
        OrderQuantity: Decimal;
        BinCode: Code[20];
    begin
        // [SCENARIO 579500] Inventory pick rounding causes residual quantity When picking items with non-integer UOM conversion and very small 
        // Quantity Rounding Precision, the pick process may result in rounding residuals
        Initialize();

        // [GIVEN] Setup variables for rounding test with random values within problematic ranges
        SetStaticValues579500(QtyPerUOM, OrderQuantity);
        QtyRoundingPrecision := 0.00001;

        // [GIVEN] Generate random bin code
        BinCode := LibraryUtility.GenerateRandomCode(SalesLine.FieldNo("Bin Code"), Database::"Sales Line"); // Random bin code

        // [GIVEN] Create item with specific UOM configuration for rounding test and LOT tracking with expiration dates
        LibraryInventory.CreateItem(Item);
        SetupItemTrackingWithExpirationDates(Item);

        // [GIVEN] Add secondary UOM with problematic conversion factor and very small rounding precision
        CreateItemUnitOfMeasure(ItemUnitOfMeasure, UnitOfMeasure, Item, QtyPerUOM, QtyRoundingPrecision);

        // [GIVEN] Set Sales Unit of Measure to the secondary UOM
        Item.Validate("Sales Unit of Measure", UnitOfMeasure.Code);
        Item.Modify(true);

        // [GIVEN] Setup Location with Require Pick = YES and Pick According to FEFO = Yes
        LibraryWarehouse.CreateLocationWMS(Location, false, false, true, false, false);
        Location.Validate("Bin Mandatory", true);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);

        // [GIVEN] Add Warehouse Employee for location
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, true);

        // [GIVEN] Create bin for the location
        LibraryWarehouse.CreateBin(Bin, Location.Code, BinCode, '', '');

        // [GIVEN] Add inventory for the item (sufficient for order quantity)
        CreateInventoryForLotAndExpiry579500(Item."No.", Location.Code, Bin.Code);

        // [GIVEN] Create Customer
        LibrarySales.CreateCustomer(Customer);

        // [GIVEN] Create Sales Order with random quantity 
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", OrderQuantity);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Modify(true);

        // [GIVEN] Release Sales Order
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GiVEN] Create Inventory Pick from Sales Order
        Commit();
        SalesHeader.CreateInvtPutAwayPick();

        // [WHEN] autofill Qty. to Handle, post the pick
        PostInventoryActivity(WarehouseActivityHeader."Source Document"::"Sales Order", SalesHeader."No.", WarehouseActivityLine."Activity Type"::"Invt. Pick");

        // [GIVEN] Get total picked quantity from Item Ledger Entries
        GetTotalPickedQuantity(Item."No.", Location.Code, QtyPerUOM, TotalPickedQty);

        // [THEN] Assert that picked quantity equals expected with tolerance for rounding
        Assert.AreNearlyEqual(OrderQuantity, TotalPickedQty, QtyRoundingPrecision * 10,
            StrSubstNo(PickQuantityErr, OrderQuantity, UnitOfMeasure.Code, TotalPickedQty));

        // [THEN] Validate that no residual quantity remains (no second pick is required) Check that sales line is fully shipped
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(SalesLine.Quantity, SalesLine."Quantity Shipped", ShipQtyErr);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingLinesAssignLotPageHandler,AvailabilityWarningConfirmHandler')]
    [Scope('OnPrem')]
    procedure RegisterPickWhenAnotherOrderHasExcessiveItemTrackingAssignment()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: array[2] of Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        WarehouseShipmentHeader: array[2] of Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LotNo: Code[50];
        InventoryQty: Decimal;
        SalesQty1: Decimal;
        SalesQty2: Decimal;
        ExpectedPickQty2: Decimal;
    begin
        // [SCENARIO 563605] Warehouse pick can be registered when another sales order has item tracking assigned for excessive quantity (not yet picked)
        // Bug fix: CalcQtyPickedNotShipped should not count surplus reservation entries from item tracking assignment without actual warehouse picks
        Initialize();

        // [GIVEN] Create Location with Require Shipment = Yes, Require Pick = Yes (non-directed put-away and pick)
        LibraryWarehouse.CreateLocationWMS(Location, false, false, true, false, true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);

        // [GIVEN] Create Item with Lot-specific Item Tracking
        LibraryInventory.CreateItemTrackingCode(ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Specific Tracking", true);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", true);
        ItemTrackingCode.Modify(true);

        LibraryInventory.CreateItem(Item);
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Validate("Lot Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        Item.Modify(true);

        // [GIVEN] Post positive adjustment for 15 units with a Lot No.
        InventoryQty := 15;
        LotNo := LibraryUtility.GenerateGUID();
        CreateAndPostItemJournalLineWithLotNo(ItemJournalLine, Item."No.", Location.Code, InventoryQty, LotNo);

        // [GIVEN] Create Sales Order 1 for 10 units, assign item tracking with the Lot No. for 10 units
        SalesQty1 := 10;
        CreateSalesOrderWithLotTracking(SalesHeader[1], SalesLine[1], Item."No.", Location.Code, SalesQty1, LotNo);

        // [GIVEN] Create Warehouse Shipment for Sales Order 1
        LibrarySales.ReleaseSalesDocument(SalesHeader[1]);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[1]);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader[1], SalesHeader[1]."No.");

        // [GIVEN] Create Pick from Warehouse Shipment for Sales Order 1 (do NOT register yet)
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader[1]);

        // [GIVEN] Create Sales Order 2 for 11 units, assign item tracking with the Lot No. for 11 units
        // (Availability warning will be shown because only 5 units are available, user confirms)
        SalesQty2 := 11;
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(SalesQty2);
        CreateSalesOrderWithExcessiveLotTracking(SalesHeader[2], SalesLine[2], Item."No.", Location.Code, SalesQty2);//, LotNo);

        // [GIVEN] Create Warehouse Shipment for Sales Order 2 (do NOT create pick yet)
        LibrarySales.ReleaseSalesDocument(SalesHeader[2]);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[2]);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader[2], SalesHeader[2]."No.");

        // [WHEN] Register the Warehouse Pick for Sales Order 1
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader[1]."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] Pick is registered successfully (no error "Lot No. is not available on inventory...")
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Source No.", SalesHeader[1]."No.");
        Assert.RecordIsEmpty(WarehouseActivityLine);

        // [WHEN] Create Pick from Warehouse Shipment for Sales Order 2
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader[2]);

        // [THEN] Pick is created with Quantity = 5 (15 inventory - 10 already picked = 5 remaining)
        ExpectedPickQty2 := InventoryQty - SalesQty1;
        FindWarehouseActivityLine(WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, Location.Code, SalesHeader[2]."No.", WarehouseActivityLine."Action Type"::" ");
        Assert.AreEqual(ExpectedPickQty2, WarehouseActivityLine.Quantity, 'Pick quantity for second sales order should be remaining inventory');
    end;

    [Test]
    [HandlerFunctions('ReservationPageHandler,ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure CreatePickPrioritizesReservedLinesAfterShipmentDeletion()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        Bin: Record Bin;
        ShipmentBin: Record Bin;
        SalesHeader: array[3] of Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseSourceFilter: Record "Warehouse Source Filter";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        ItemJournalLine: Record "Item Journal Line";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        Quantity: Decimal;
    begin
        // [FEATURE] [AI TEST]
        // [SCENARIO 621155] Create Pick prioritizes reserved sales lines over unreserved lines even after warehouse shipment deletion and item reclassification
        Initialize();

        // [GIVEN] Create Location with Bin Mandatory, Require Shipment, Require Pick, Require Put-away enabled
        LibraryWarehouse.CreateLocationWMS(Location, true, true, true, true, true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.CreateBin(Bin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        LibraryWarehouse.CreateBin(ShipmentBin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        Location.Validate("Shipment Bin Code", ShipmentBin.Code);
        Location.Modify(true);

        // [GIVEN] Create Item with inventory, post inventory to a bin
        LibraryInventory.CreateItem(Item);
        Quantity := LibraryRandom.RandInt(100);
        UpdateItemInventory(Item."No.", Location.Code, Bin.Code, Quantity);

        // [GIVEN] Create Sales Order for customer half of the inventory, reserved, released
        CreateReleaseAndReserveSalesOrder(SalesHeader[1], Location.Code, Item."No.", Quantity / 2, true);

        // [GIVEN] Create Sales Order for customer with some units, unreserved
        CreateSalesOrder(SalesHeader[2], Location.Code, Item."No.", LibraryRandom.RandInt(10));
        LibrarySales.ReleaseSalesDocument(SalesHeader[2]);

        // [GIVEN] Create Sales Order for customer with half of the inventory, reserved, released
        CreateReleaseAndReserveSalesOrder(SalesHeader[3], Location.Code, Item."No.", Quantity / 2, true);

        // [GIVEN] Create Warehouse Shipment with all three sales orders
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[1]);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[1]."No.");
        LibraryWarehouse.CreateWarehouseSourceFilter(WarehouseSourceFilter, WarehouseSourceFilter.Type::Outbound);
        WarehouseSourceFilter.Validate("Sales Orders", true);
        WarehouseSourceFilter.SetFilter("Source No. Filter", '%1|%2', SalesHeader[2]."No.", SalesHeader[3]."No.");
        LibraryWarehouse.GetSourceDocumentsShipment(WarehouseShipmentHeader, WarehouseSourceFilter, Location.Code);

        // [GIVEN] Create Warehouse Pick for first sales order and third sales order, but not for second sales order as all inventory is reserved
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [GIVEN] Delete lines for of third sales order from the pick
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Source No.", SalesHeader[3]."No.");
        WarehouseActivityLine.DeleteAll(true);

        // [GIVEN] Register pick for first sales order from pick bin to shipment bin
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader[1]."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [GIVEN] Delete the warehouse shipment without posting (items remain in shipment bin)
        WarehouseShipmentHeader.Find();
        WarehouseShipmentHeader.Status := WarehouseShipmentHeader.Status::Open;
        WarehouseShipmentHeader.Modify();
        WarehouseShipmentHeader.Delete(true);

        // [GIVEN] Reclassify transfer units from shipment bin back to pick bin (all units are now back in pick bin)
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryInventory.CreateItemJournalLine(
          ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
          ItemJournalLine."Entry Type"::Transfer, Item."No.", Quantity / 2);
        ItemJournalLine.Validate("Location Code", Location.Code);
        ItemJournalLine.Validate("Bin Code", ShipmentBin.Code);
        ItemJournalLine.Validate("New Location Code", Location.Code);
        ItemJournalLine.Validate("New Bin Code", Bin.Code);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);

        // [WHEN] Create new warehouse shipment for second sales order and third sales order only (excluding first sales order)
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[2]);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[2]."No.");
        LibraryWarehouse.CreateWarehouseSourceFilter(WarehouseSourceFilter, WarehouseSourceFilter.Type::Outbound);
        WarehouseSourceFilter.Validate("Sales Orders", true);
        WarehouseSourceFilter.SetFilter("Source No. Filter", SalesHeader[3]."No.");
        LibraryWarehouse.GetSourceDocumentsShipment(WarehouseShipmentHeader, WarehouseSourceFilter, Location.Code);

        // [WHEN] Create pick from the new warehouse shipment
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] Pick is created only for third sales order (for reserved units)
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Source No.", SalesHeader[3]."No.");
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.FindFirst();
        Assert.AreEqual(Quantity / 2, WarehouseActivityLine.Quantity, StrSubstNo(PickNotFoundErr, SalesHeader[3]."No."));

        // [THEN] Pick is not created for second sales order (for unreserved units) because all inventory is reserved for other sales orders
        WarehouseActivityLine.Reset();
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Source No.", SalesHeader[2]."No.");
        Assert.RecordIsEmpty(WarehouseActivityLine);

        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    [Test]
    [Scope('OnPrem')]
    [HandlerFunctions('CreateInvtPutAwayPickRequestPageHandler,MessageHandler')]
    procedure InventoryPickRoundingWithDefaultPrecision()
    var
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        UnitOfMeasure: Record "Unit of Measure";
        Bin: Record Bin;
        TotalPickedQty: Decimal;
        QtyPerUOM: Decimal;
        OrderQuantity: Decimal;
        BinCode: Code[20];
    begin
        // [SCENARIO 619995] Inventory pick rounding with default Qty. Rounding Precision does not cause residual quantity
        // When picking items with non-integer UOM conversion and default rounding precision, the pick process should complete without residuals
        Initialize();

        // [GIVEN] Setup variables for rounding test with same values as bug 603832 but using default rounding precision
        SetStaticValues579500(QtyPerUOM, OrderQuantity);

        // [GIVEN] Generate random bin code
        BinCode := LibraryUtility.GenerateRandomCode(SalesLine.FieldNo("Bin Code"), Database::"Sales Line");

        // [GIVEN] Create item with specific UOM configuration for rounding test and LOT tracking with expiration dates
        LibraryInventory.CreateItem(Item);
        SetupItemTrackingWithExpirationDates(Item);

        // [GIVEN] Add secondary UOM with conversion factor, using default rounding precision
        CreateItemUnitOfMeasureWithDefaultPrecision(ItemUnitOfMeasure, UnitOfMeasure, Item, QtyPerUOM);

        // [GIVEN] Set Sales Unit of Measure to the secondary UOM
        Item.Validate("Sales Unit of Measure", UnitOfMeasure.Code);
        Item.Modify(true);

        // [GIVEN] Setup Location with Require Pick = YES and Pick According to FEFO = Yes
        LibraryWarehouse.CreateLocationWMS(Location, false, false, true, false, false);
        Location.Validate("Bin Mandatory", true);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);

        // [GIVEN] Add Warehouse Employee for location
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, true);

        // [GIVEN] Create bin for the location
        LibraryWarehouse.CreateBin(Bin, Location.Code, BinCode, '', '');

        // [GIVEN] Add inventory for the item (sufficient for order quantity)
        CreateInventoryForLotAndExpiry579500(Item."No.", Location.Code, Bin.Code);

        // [GIVEN] Create Customer
        LibrarySales.CreateCustomer(Customer);

        // [GIVEN] Create Sales Order with quantity 248
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", OrderQuantity);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Modify(true);

        // [GIVEN] Release Sales Order
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        // [GIVEN] Create Inventory Pick from Sales Order
        Commit();
        SalesHeader.CreateInvtPutAwayPick();

        // [WHEN] Autofill Qty. to Handle and post the pick
        PostInventoryActivity(WarehouseActivityHeader."Source Document"::"Sales Order", SalesHeader."No.", WarehouseActivityLine."Activity Type"::"Invt. Pick");

        // [GIVEN] Get total picked quantity from Item Ledger Entries
        GetTotalPickedQuantity(Item."No.", Location.Code, QtyPerUOM, TotalPickedQty);

        // [THEN] Assert that picked quantity equals expected (with tolerance for default rounding)
        Assert.AreEqual(OrderQuantity, TotalPickedQty,
            StrSubstNo(PickQuantityErr, OrderQuantity, UnitOfMeasure.Code, TotalPickedQty));

        // [THEN] Validate that no residual quantity remains (no second pick is required) Check that sales line is fully shipped
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(SalesLine.Quantity, SalesLine."Quantity Shipped", ShipQtyErr);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingLinesAssignLotPageHandler')]
    [Scope('OnPrem')]
    procedure PostShipmentWithSurplusTrackingAfterReserveAndQtyIncrease()
    var
        WarehouseSetup: Record "Warehouse Setup";
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        LotNo: Code[50];
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO 630457] Warehouse shipment posts successfully when sales line qty is increased after reserve and lot tracking is assigned for full ship qty

        Initialize();

        // [GIVEN] Warehouse Setup with Shipment Posting Policy = "Stop and show the first posting error"
        WarehouseSetup.Get();
        WarehouseSetup.Validate("Shipment Posting Policy", WarehouseSetup."Shipment Posting Policy"::"Stop and show the first posting error");
        WarehouseSetup.Modify(true);

        // [GIVEN] Location "L" with Require Shipment only
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);

        // [GIVEN] Item "I" with Lot-specific tracking
        LibraryInventory.CreateItemTrackingCode(ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Specific Tracking", true);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", true);
        ItemTrackingCode.Modify(true);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Validate("Lot Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        Item.Modify(true);

        // [GIVEN] Post positive adjustment for 5 units with Lot "L1"
        LotNo := LibraryUtility.GenerateGUID();
        CreateAndPostItemJournalLineWithLotNo(ItemJournalLine, Item."No.", Location.Code, LibraryRandom.RandIntInRange(3, 6), LotNo);

        // [GIVEN] Sales Order "SO" for 2 units with auto-reservation
        LibrarySales.CreateSalesDocumentWithItem(
            SalesHeader, SalesLine, SalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), Item."No.", LibraryRandom.RandIntInRange(1, 3), Location.Code, WorkDate());
        LibrarySales.AutoReserveSalesLine(SalesLine);

        // [GIVEN] Sales Line quantity increased from 2 to 3
        SalesLine.Validate(Quantity, SalesLine.Quantity + 1);
        SalesLine.Modify(true);

        // [GIVEN] Lot tracking assigned for all 3 units via Item Tracking Lines
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(SalesLine.Quantity);
        SalesLine.OpenItemTrackingLines();

        // [GIVEN] Warehouse Shipment created for "SO"
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");

        // [WHEN] Post the Warehouse Shipment
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);

        // [THEN] Sales Line is shipped successfully for 3 units
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(SalesLine.Quantity, SalesLine."Quantity Shipped", 'Sales line should be fully shipped');

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RegisterFEFOPickWithNonspecificReservationsBlockedByOtherOrders()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        Bin: Record Bin;
        ShipmentBin: Record Bin;
        SalesHeader: array[3] of Record "Sales Header";
        SalesLine: array[3] of Record "Sales Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        SalesShipmentLine: Record "Sales Shipment Line";
        LotNo: array[3] of Code[50];
        ExpirationDate: array[3] of Date;
        LotQty: Decimal;
        SalesQty: array[3] of Decimal;
        i: Integer;
        TotalShippedQty: Decimal;
        TotalInventory: Decimal;
        RemainingQty: Decimal;
    begin
        // [SCENARIO] Register FEFO pick for a sales order with nonspecific reservations when other sales orders also have nonspecific reservations on the same lots.
        // The pick registration should not cause item tracking quantity mismatch errors.
        // [SCENARIO] Previously, when registering FEFO pick with nonspecific reservations, the system incorrectly released lot quantities needed by other orders,
        // causing "Qty. to Handle (Base) in the item tracking assigned to the document line" errors.
        Initialize();

        // [GIVEN] Create FEFO-enabled location with Bin Mandatory, Require Pick, and Require Shipment
        LibraryWarehouse.CreateLocationWMS(Location, false, false, true, false, true);
        Location.Validate("Bin Mandatory", true);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);

        // [GIVEN] Create bins - one for inventory/picking and one for shipment
        LibraryWarehouse.CreateBin(Bin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        LibraryWarehouse.CreateBin(ShipmentBin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        Location.Validate("Shipment Bin Code", ShipmentBin.Code);
        Location.Modify(true);

        // [GIVEN] Create Item with Lot tracking and expiration date tracking
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);

        // [GIVEN] Setup 3 lots with different expiration dates and 10 units each
        LotQty := 10;
        for i := 1 to 3 do begin
            LotNo[i] := LibraryUtility.GenerateGUID();
            ExpirationDate[i] := CalcDate('<+' + Format(i * 30) + 'D>', WorkDate());
        end;

        // [GIVEN] Post positive adjustment for each lot to the pick bin (earliest expiry first, latest last)
        for i := 1 to 3 do
            CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", Location.Code, Bin.Code, LotNo[i], ExpirationDate[i], LotQty);

        // [GIVEN] Create 3 sales orders with random quantities (total=30, matches total inventory)
        // SO2 must span multiple lots (> LotQty) to test FEFO picking across lots
        TotalInventory := 3 * LotQty;
        SalesQty[2] := LotQty + LibraryRandom.RandInt(LotQty - 1); // Between 11 and 19
        RemainingQty := TotalInventory - SalesQty[2];
        SalesQty[1] := LibraryRandom.RandIntInRange(1, RemainingQty - 1); // At least 1, leave at least 1 for SO3
        SalesQty[3] := RemainingQty - SalesQty[1];
        for i := 1 to 3 do begin
            CreateSalesOrderWithNonspecificReservation(SalesHeader[i], SalesLine[i], Item."No.", Location.Code, SalesQty[i]);
            LibrarySales.ReleaseSalesDocument(SalesHeader[i]);
        end;

        // [GIVEN] Create Warehouse Shipment for SO2 (spans multiple lots)
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[2]);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[2]."No.");

        // [GIVEN] Create Pick from Warehouse Shipment (FEFO pick will take from earliest lot first, then next lot)
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader[2]."No.");

        // [WHEN] Register the Warehouse Pick
        // This previously failed with "Qty. to Handle (Base) in the item tracking assigned to the document line for item X is currently Y. It must be Z."
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] Pick is registered successfully (no error) - the pick activity lines no longer exist
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Location Code", Location.Code);
        WarehouseActivityLine.SetRange("Source No.", SalesHeader[2]."No.");
        Assert.RecordIsEmpty(WarehouseActivityLine);

        // [THEN] Post the Warehouse Shipment
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[2]."No.");
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);

        // [THEN] Verify 15 units shipped for SO2
        SalesShipmentLine.SetRange("Order No.", SalesHeader[2]."No.");
        SalesShipmentLine.SetRange(Type, SalesShipmentLine.Type::Item);
        SalesShipmentLine.SetRange("No.", Item."No.");
        TotalShippedQty := 0;
        if SalesShipmentLine.FindSet() then
            repeat
                TotalShippedQty += SalesShipmentLine.Quantity;
            until SalesShipmentLine.Next() = 0;

        Assert.AreEqual(SalesQty[2], TotalShippedQty, StrSubstNo(ShippedQtyMismatchErr, SalesQty[2]));

        // [THEN] Verify sales line is fully shipped
        SalesLine[2].Get(SalesLine[2]."Document Type", SalesLine[2]."Document No.", SalesLine[2]."Line No.");
        Assert.AreEqual(SalesQty[2], SalesLine[2]."Quantity Shipped", ShipQtyErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RegisterFEFOPickWithNonspecificReservationsOnLotSplitAcrossTwoEntries()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        Bin: Record Bin;
        ShipmentBin: Record Bin;
        SalesHeader: array[3] of Record "Sales Header";
        SalesLine: array[3] of Record "Sales Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        SalesShipmentLine: Record "Sales Shipment Line";
        LotNo: array[3] of Code[50];
        ExpirationDate: array[3] of Date;
        SalesQty: array[3] of Decimal;
        i: Integer;
        TotalShippedQty: Decimal;
    begin
        // [SCENARIO] Register a FEFO pick for a sales order whose nonspecific reservation on a lot is split across two
        // reservation entries (because the lot exists as two separate item ledger entries), while the pick only takes
        // part of that lot.
        // [SCENARIO] Previously the released quantity subtracted the picked quantity for the lot from every reservation
        // entry on the lot, so a lot split across two entries kept the picked quantity twice and left too much reserved,
        // starving the other orders that needed the surplus and causing item tracking quantity mismatch errors.
        Initialize();

        // [GIVEN] Create FEFO-enabled location with Bin Mandatory, Require Pick, and Require Shipment
        LibraryWarehouse.CreateLocationWMS(Location, false, false, true, false, true);
        Location.Validate("Bin Mandatory", true);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);

        // [GIVEN] Create bins - one for inventory/picking and one for shipment
        LibraryWarehouse.CreateBin(Bin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        LibraryWarehouse.CreateBin(ShipmentBin, Location.Code, LibraryUtility.GenerateGUID(), '', '');
        Location.Validate("Shipment Bin Code", ShipmentBin.Code);
        Location.Modify(true);

        // [GIVEN] Create Item with Lot tracking and expiration date tracking
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);

        // [GIVEN] Setup 3 lots with different expiration dates (earliest expiry first, latest last)
        for i := 1 to 3 do begin
            LotNo[i] := LibraryUtility.GenerateGUID();
            ExpirationDate[i] := CalcDate('<+' + Format(i * 30) + 'D>', WorkDate());
        end;

        // [GIVEN] Lot 1 (earliest, 10) and Lot 3 (latest, 10) are posted as a single item ledger entry each
        CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", Location.Code, Bin.Code, LotNo[1], ExpirationDate[1], 10);
        // [GIVEN] Lot 2 (middle, 10) is split across two item ledger entries of 5 each
        CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", Location.Code, Bin.Code, LotNo[2], ExpirationDate[2], 5);
        CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", Location.Code, Bin.Code, LotNo[2], ExpirationDate[2], 5);
        CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", Location.Code, Bin.Code, LotNo[3], ExpirationDate[3], 10);

        // [GIVEN] Three sales orders with nonspecific reservations that consume all 30 units.
        // SO1 reserves lot 1, SO2 reserves the split lot 2 (two reservation entries) plus part of lot 3, SO3 the rest.
        SalesQty[1] := 10;
        SalesQty[2] := 15;
        SalesQty[3] := 5;
        for i := 1 to 3 do begin
            CreateSalesOrderWithNonspecificReservation(SalesHeader[i], SalesLine[i], Item."No.", Location.Code, SalesQty[i]);
            LibrarySales.ReleaseSalesDocument(SalesHeader[i]);
        end;

        // [GIVEN] Create Warehouse Shipment and Pick for SO2. FEFO directs the pick to take lot 1 fully and only 5 of
        // the split lot 2, so the pick uses only part of the lot that SO2 reserved across two entries.
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[2]);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[2]."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader[2]."No.");

        // [WHEN] Register the Warehouse Pick
        // Before the fix, keeping the picked quantity on both reservation entries of the split lot left too much
        // reserved and raised "Qty. to Handle (Base) in the item tracking assigned to the document line ... must be".
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] Pick is registered successfully (no error) - the pick activity lines no longer exist
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Location Code", Location.Code);
        WarehouseActivityLine.SetRange("Source No.", SalesHeader[2]."No.");
        Assert.RecordIsEmpty(WarehouseActivityLine);

        // [THEN] Post the Warehouse Shipment for SO2 and verify it ships its full quantity
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[2]."No.");
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);

        SalesShipmentLine.SetRange("Order No.", SalesHeader[2]."No.");
        SalesShipmentLine.SetRange(Type, SalesShipmentLine.Type::Item);
        SalesShipmentLine.SetRange("No.", Item."No.");
        TotalShippedQty := 0;
        if SalesShipmentLine.FindSet() then
            repeat
                TotalShippedQty += SalesShipmentLine.Quantity;
            until SalesShipmentLine.Next() = 0;
        Assert.AreEqual(SalesQty[2], TotalShippedQty, StrSubstNo(ShippedQtyMismatchErr, SalesQty[2]));

        // [THEN] The surplus freed from the split lot lets the remaining orders pick and ship their full quantities.
        // With the bug the over-kept reservation on lot 2 would leave SO1 and SO3 short of inventory here.
        for i := 1 to 3 do
            if i <> 2 then begin
                LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[i]);
                FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[i]."No.");
                LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
                FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader[i]."No.");
                LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

                FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[i]."No.");
                LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);

                SalesLine[i].Get(SalesLine[i]."Document Type", SalesLine[i]."Document No.", SalesLine[i]."Line No.");
                Assert.AreEqual(SalesQty[i], SalesLine[i]."Quantity Shipped", ShipQtyErr);
            end;
    end;

    [Test]
    [HandlerFunctions('ReservationPageHandler')]
    [Scope('OnPrem')]
    procedure CreatePickForRemainingQtyWhenPreviousPickPlacedInNonDefaultShipmentBin()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ShipZone: Record Zone;
        PickZone: Record Zone;
        DefaultShipmentBin: Record Bin;
        NonDefaultShipmentBin: Record Bin;
        PickBin: Record Bin;
        SalesHeaderFirst: Record "Sales Header";
        SalesHeaderSecond: Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        TotalQty: Decimal;
        FirstShipmentQty: Decimal;
        RemainingQty: Decimal;
    begin
        // [SCENARIO 642378] Create Pick for the remaining quantity succeeds when a previous registered pick placed the picked-but-not-shipped quantity into a Ship-type bin other than the location's default Shipment Bin.
        Initialize();

        // [GIVEN] Directed put-away and pick location with two Ship-type bins in the SHIP zone.
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.FindZone(ShipZone, Location.Code, LibraryWarehouse.SelectBinType(false, true, false, false), false);
        LibraryWarehouse.FindBin(DefaultShipmentBin, Location.Code, ShipZone.Code, 1);      // Location's default Shipment Bin.
        LibraryWarehouse.FindBin(NonDefaultShipmentBin, Location.Code, ShipZone.Code, 2);   // Alternative Ship-type bin.
        LibraryWarehouse.FindZone(PickZone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(PickBin, Location.Code, PickZone.Code, 1);                 // Pick bin the remaining quantity must be sourced from.

        // [GIVEN] A random quantity of an item is in a pick bin, split across two shipments.
        TotalQty := LibraryRandom.RandIntInRange(100, 200);
        FirstShipmentQty := LibraryRandom.RandIntInRange(1, TotalQty - 1);
        RemainingQty := TotalQty - FirstShipmentQty;
        LibraryInventory.CreateItem(Item);
        UpdateInventoryInPickBin(Item, Location.Code, TotalQty);

        // [GIVEN] The first sales order, reserved against inventory, is picked into the non-default Ship-type bin, but not shipped.
        CreateReleaseAndReserveSalesOrder(SalesHeaderFirst, Location.Code, Item."No.", FirstShipmentQty, true);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeaderFirst);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeaderFirst."No.");
        UpdateShipmentBinOnWhseShipment(WarehouseShipmentHeader, NonDefaultShipmentBin.Code);
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeaderFirst."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [WHEN] Create Pick for a second sales order for the remaining quantity.
        CreateReleaseAndReserveSalesOrder(SalesHeaderSecond, Location.Code, Item."No.", RemainingQty, false);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeaderSecond);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeaderSecond."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The pick for the remaining quantity is created (before the fix it failed with "Nothing to handle").
        VerifyPick(SalesHeaderSecond."No.", Item."No.", Location.Code, RemainingQty);

        // [THEN] The Take line sources the remaining quantity from the pick bin, not from a ship bin.
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, Location.Code, SalesHeaderSecond."No.",
            WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.TestField("Bin Code", PickBin.Code);
    end;

    [Test]
    [HandlerFunctions('ReservationPageHandler,WhseItemTrackingLinesAssignLotAndExpirationPageHandler')]
    [Scope('OnPrem')]
    procedure CreatePickForRemainingQtyWithFEFOWhenPreviousPickPlacedInNonDefaultShipmentBin()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ShipZone: Record Zone;
        DefaultShipmentBin: Record Bin;
        NonDefaultShipmentBin: Record Bin;
        SalesHeaderFirst: Record "Sales Header";
        SalesHeaderSecond: Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LotNo: Code[50];
        ExpirationDate: Date;
        TotalQty: Decimal;
        FirstShipmentQty: Decimal;
        RemainingQty: Decimal;
    begin
        // [FEATURE] [FEFO] [Item Tracking]
        // [SCENARIO 642378] Create Pick for the remaining quantity of a lot-tracked, FEFO-picked item succeeds when a
        // previous registered pick placed the picked-but-not-shipped quantity into a Ship-type bin other than the
        // location's default Shipment Bin.
        // [SCENARIO 642378] This exercises the FEFO branch (ReqFEFOPick): the pickable quantity in the warehouse must be
        // measured only across pick bins. Otherwise the quantity already picked into the non-default ship bin is treated
        // as still pickable, the reservation cover is wrongly removed and the second pick fails with
        // "Nothing to handle. The quantity to be picked is in bin ..., which is not set up for picking.".
        Initialize();

        // [GIVEN] Directed put-away and pick location with Pick According to FEFO and two Ship-type bins in the SHIP zone.
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.FindZone(ShipZone, Location.Code, LibraryWarehouse.SelectBinType(false, true, false, false), false);
        LibraryWarehouse.FindBin(DefaultShipmentBin, Location.Code, ShipZone.Code, 1);      // Location's default Shipment Bin.
        LibraryWarehouse.FindBin(NonDefaultShipmentBin, Location.Code, ShipZone.Code, 2);   // Alternative Ship-type bin.

        // [GIVEN] A single lot (with expiration date) of a lot-tracked item is in a pick bin, split across two shipments.
        TotalQty := LibraryRandom.RandIntInRange(100, 200);
        FirstShipmentQty := LibraryRandom.RandIntInRange(1, TotalQty - 1);
        RemainingQty := TotalQty - FirstShipmentQty;
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);
        LotNo := LibraryUtility.GenerateGUID();
        ExpirationDate := CalcDate('<CM>', WorkDate());
        UpdateInventoryInPickBinWithLotAndExpiration(Item, Location.Code, TotalQty, LotNo, ExpirationDate);

        // [GIVEN] The first sales order, reserved against inventory, is FEFO-picked into the non-default Ship-type bin, but not shipped.
        CreateReleaseAndReserveSalesOrder(SalesHeaderFirst, Location.Code, Item."No.", FirstShipmentQty, true);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeaderFirst);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeaderFirst."No.");
        UpdateShipmentBinOnWhseShipment(WarehouseShipmentHeader, NonDefaultShipmentBin.Code);
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [GIVEN] The first pick places the FEFO-assigned lot into the non-default Ship-type bin (not the default Shipment Bin).
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, Location.Code, SalesHeaderFirst."No.",
            WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.TestField("Bin Code", NonDefaultShipmentBin.Code);
        WarehouseActivityLine.TestField("Lot No.", LotNo);

        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeaderFirst."No.");
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [GIVEN] After registration the picked quantity sits in the non-default Ship-type bin, not the default Shipment Bin.
        VerifyQuantityOnBin(Location.Code, NonDefaultShipmentBin.Code, Item."No.", LotNo, FirstShipmentQty);
        VerifyQuantityOnBin(Location.Code, DefaultShipmentBin.Code, Item."No.", LotNo, 0);

        // [WHEN] Create Pick for a second sales order for the remaining quantity.
        CreateReleaseAndReserveSalesOrder(SalesHeaderSecond, Location.Code, Item."No.", RemainingQty, false);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeaderSecond);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeaderSecond."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The pick for the remaining quantity is created (before the fix it failed with "Nothing to handle").
        VerifyPick(SalesHeaderSecond."No.", Item."No.", Location.Code, RemainingQty);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('WhseItemTrackingLinesAssignLotAndExpirationPageHandler')]
    [Scope('OnPrem')]
    procedure FEFOPickWithoutBreakbulkAssignsLotOnlyQtyStoredInRequestedUnitOfMeasure()
    var
        Location: Record Location;
        Item: Record Item;
        LargeItemUnitOfMeasure: Record "Item Unit of Measure";
        SalesHeader: Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        FirstLotNo: Code[50];
        SecondLotNo: Code[50];
    begin
        // [FEATURE] [FEFO] [Item Tracking] [Unit of Measure]
        // [SCENARIO 654123] Without breakbulk, FEFO must give a lot only the quantity that is stored in the requested unit of measure.
        // [SCENARIO 654123] Otherwise the first-expiring lot reserves quantity that is stored in another unit of measure and cannot be picked,
        // the next lot gets too little and the pick is created for less than the shipment quantity.
        Initialize();

        // [GIVEN] Directed put-away and pick location with Pick According to FEFO and Allow Breakbulk = false.
        // [GIVEN] Lot-tracked item with expiration dates and units of measure "LARGE" = 10 and "SMALL" = 4.
        // [GIVEN] Lot "L1" expires first: 2 "LARGE" in bin "B1" and 1 "SMALL" in bin "B2" (24 base units in total, 20 of them in "LARGE").
        // [GIVEN] Lot "L2" expires later: 3 "LARGE" in bin "B3".
        CreateFEFOLocationWithoutBreakbulkAndFirstLotInTwoUnitsOfMeasure(Location, Item, LargeItemUnitOfMeasure, FirstLotNo, SecondLotNo);

        // [GIVEN] Released sales order for 4 "LARGE" with a warehouse shipment.
        CreateSalesDocWithItemLocationQtyAndUoM(SalesHeader, SalesHeader."Document Type"::Order, Item."No.", Location.Code, 4, LargeItemUnitOfMeasure.Code);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");

        // [WHEN] Create pick from the warehouse shipment.
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] Lot "L1" is picked only for the 20 base units stored in "LARGE", lot "L2" covers the remaining 20 base units.
        VerifyPickTakeQtyBaseForLot(SalesHeader."No.", FirstLotNo, 20);
        VerifyPickTakeQtyBaseForLot(SalesHeader."No.", SecondLotNo, 20);

        // [THEN] The pick covers the full shipment quantity of 40 base units.
        VerifyPickTakeQtyBaseForLot(SalesHeader."No.", '', 40);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('WhseItemTrackingLinesAssignLotAndExpirationPageHandler')]
    [Scope('OnPrem')]
    procedure FEFOPickWorksheetWithoutBreakbulkCoversTwoShipmentsWithLotStoredInTwoUnitsOfMeasure()
    var
        Location: Record Location;
        Item: Record Item;
        LargeItemUnitOfMeasure: Record "Item Unit of Measure";
        SalesHeader: array[2] of Record "Sales Header";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WhseWorksheetTemplate: Record "Whse. Worksheet Template";
        WhseWorksheetName: Record "Whse. Worksheet Name";
        WhseWorksheetLine: Record "Whse. Worksheet Line";
        WhsePickRequest: Record "Whse. Pick Request";
        FirstLotNo: Code[50];
        SecondLotNo: Code[50];
        i: Integer;
    begin
        // [FEATURE] [FEFO] [Item Tracking] [Unit of Measure] [Pick Worksheet]
        // [SCENARIO 654123] Without breakbulk, a single Create Pick run from the pick worksheet covers two shipments in full
        // [SCENARIO 654123] when the first-expiring lot is stored in two units of measure and its quantity in the requested unit of measure is taken by the first shipment.
        Initialize();

        // [GIVEN] Directed put-away and pick location with Pick According to FEFO and Allow Breakbulk = false.
        // [GIVEN] Lot-tracked item with expiration dates and units of measure "LARGE" = 10 and "SMALL" = 4.
        // [GIVEN] Lot "L1" expires first: 2 "LARGE" in bin "B1" and 1 "SMALL" in bin "B2" (24 base units in total, 20 of them in "LARGE").
        // [GIVEN] Lot "L2" expires later: 3 "LARGE" in bin "B3".
        CreateFEFOLocationWithoutBreakbulkAndFirstLotInTwoUnitsOfMeasure(Location, Item, LargeItemUnitOfMeasure, FirstLotNo, SecondLotNo);

        // [GIVEN] Two released sales orders "SO1" and "SO2" for 2 "LARGE" each, every one with its own released warehouse shipment.
        for i := 1 to ArrayLen(SalesHeader) do begin
            CreateSalesDocWithItemLocationQtyAndUoM(SalesHeader[i], SalesHeader[i]."Document Type"::Order, Item."No.", Location.Code, 2, LargeItemUnitOfMeasure.Code);
            LibrarySales.ReleaseSalesDocument(SalesHeader[i]);
            LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader[i]);
            FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader[i]."No.");
            LibraryWarehouse.ReleaseWarehouseShipment(WarehouseShipmentHeader);
        end;

        // [GIVEN] Both shipments are pulled into the pick worksheet.
        LibraryWarehouse.SelectWhseWorksheetTemplate(WhseWorksheetTemplate, WhseWorksheetTemplate.Type::Pick);
        LibraryWarehouse.CreateWhseWorksheetName(WhseWorksheetName, WhseWorksheetTemplate.Name, Location.Code);
        WhsePickRequest.SetRange("Document Type", WhsePickRequest."Document Type"::Shipment);
        WhsePickRequest.SetRange("Location Code", Location.Code);
        LibraryWarehouse.GetOutboundSourceDocuments(WhsePickRequest, WhseWorksheetName, Location.Code);

        // [WHEN] Create pick from the pick worksheet for both lines in one run.
        LibraryWarehouse.CreatePickFromPickWorksheet(
          WhseWorksheetLine, 0, WhseWorksheetName."Worksheet Template Name", WhseWorksheetName.Name,
          Location.Code, '', 0, 0, "Whse. Activity Sorting Method"::None, false, false, false, false, false, false, false);

        // [THEN] "SO1" takes the 20 base units of lot "L1" stored in "LARGE".
        VerifyPickTakeQtyBaseForLot(SalesHeader[1]."No.", FirstLotNo, 20);
        VerifyPickTakeQtyBaseForLot(SalesHeader[1]."No.", '', 20);

        // [THEN] "SO2" gets no quantity of lot "L1" that is left only in "SMALL" and is fully covered by lot "L2".
        VerifyPickTakeQtyBaseForLot(SalesHeader[2]."No.", FirstLotNo, 0);
        VerifyPickTakeQtyBaseForLot(SalesHeader[2]."No.", SecondLotNo, 20);
        VerifyPickTakeQtyBaseForLot(SalesHeader[2]."No.", '', 20);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ItemTrackingLinesSelectEntriesPageHandler,ItemTrackingSummaryPageHandler')]
    [Scope('OnPrem')]
    procedure LotTrackingFlowsToSecondPickAfterPartialWarehouseShipment()
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LotNo: array[2] of Code[50];
        LotQty: Decimal;
        OriginalWorkDate: Date;
    begin
        // [FEATURE] [Item Tracking] [Bin]
        // [SCENARIO 648520] The remaining lot can be selected and flows to the second pick after a partial warehouse shipment.
        Initialize();
        OriginalWorkDate := WorkDate();
        WorkDate(20250101D);

        // [GIVEN] A FEFO warehouse location contains two lots of a lot-tracked item.
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", false);
        ItemTrackingCode.Modify(true);
        LotQty := LibraryRandom.RandIntInRange(10, 20);
        LotNo[1] := LibraryUtility.GenerateGUID();
        LotNo[2] := LibraryUtility.GenerateGUID();
        UpdateInventoryInPickBinWithLotAndExpirationWithoutWarehouseTracking(Item, Location.Code, LotQty, LotNo[1], CalcDate('<+5D>', WorkDate()));
        UpdateInventoryInPickBinWithLotAndExpirationWithoutWarehouseTracking(Item, Location.Code, LotQty, LotNo[2], CalcDate('<+15D>', WorkDate()));

        // [GIVEN] The first lot is picked and posted as a partial warehouse shipment.
        CreateSalesOrder(SalesHeader, Location.Code, Item."No.", 2 * LotQty);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        SalesLine.Validate("Qty. to Ship", LotQty);
        SalesLine.Modify(true);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        FilterWarehouseShipmentLine(WarehouseShipmentLine, SalesHeader."No.");
        WarehouseShipmentLine.FindFirst();
        LibraryVariableStorage.Enqueue(LotNo[1]);
        LibraryVariableStorage.Enqueue(LotQty);
        WarehouseShipmentLine.OpenItemTrackingLines();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, Location.Code, SalesHeader."No.",
            WarehouseActivityLine."Action Type"::Take);
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader."No.");
        WarehouseActivityLine.Reset();
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeader.Type);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        WarehouseActivityLine.FindSet();
        repeat
            WarehouseActivityLine.Validate("Qty. to Handle", LotQty);
            WarehouseActivityLine.Modify(true);
        until WarehouseActivityLine.Next() = 0;
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);
        WarehouseActivityHeader.Find();
        WarehouseActivityHeader.Delete(true);
        WarehouseShipmentHeader.Get(WarehouseShipmentHeader."No.");
        LibraryWarehouse.ReopenWhseShipment(WarehouseShipmentHeader);
        WarehouseShipmentHeader.Get(WarehouseShipmentHeader."No.");
        WarehouseShipmentHeader.Delete(true);

        // [GIVEN] The first shipment bin is copied to the sales line and a second shipment is created for the remaining quantity.
        SalesLine.Find();
        SalesLine.TestField("Quantity Shipped", LotQty);
        SalesLine.TestField("Bin Code", Location."Shipment Bin Code");
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        FilterWarehouseShipmentLine(WarehouseShipmentLine, SalesHeader."No.");
        WarehouseShipmentLine.FindFirst();

        // [WHEN] Select Entries assigns the remaining lot and a second pick is created.
        LibraryVariableStorage.Enqueue(LotNo[2]);
        LibraryVariableStorage.Enqueue(LotQty);
        WarehouseShipmentLine.OpenItemTrackingLines();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The remaining lot stays assigned to the source and the quantity flows to both lines of the second pick.
        VerifySalesLineLotTracking(SalesLine, LotNo[2], LotQty);
        WarehouseActivityLine.Reset();
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, Location.Code, SalesHeader."No.",
            WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.TestField(Quantity, LotQty);
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, Location.Code, SalesHeader."No.",
            WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.TestField(Quantity, LotQty);

        WorkDate(OriginalWorkDate);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure ReservedLotCanBeRepickedAfterWarehouseReclassification()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // [SCENARIO] The same sales line can re-pick its reserved lot after deleting an unposted shipment and returning the stock.
        Initialize();

        // [GIVEN] One received and put-away unit of LOT001 is reserved, picked, but not shipped.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 0, 1, 1, 0, 1);

        // [GIVEN] The shipment is deleted, then a WAREHOUSE reclassification returns the unit without changing its reservation.
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);
        ReturnReservedLotToPickBin(SalesLine, ReservationEntry."Lot No.", PickBin);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 1, 0, 1, 0, 0);

        // [WHEN] A new shipment and pick are created for the original sales line, not a replacement order or line.
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] Both pick actions retain the original lot and quantity without cancelling the reservation.
        VerifyRepickLotLines(SalesLine, ReservationEntry."Lot No.", PickBin);
        VerifyOriginalLotReservation(SalesLine, ReservationEntry);

        // [WHEN] The lot validation is exercised on the persisted Take/Place lines, then the second pick is registered.
        WarehouseActivityLine.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", -1, true);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.FindSet();
        repeat
            WarehouseActivityLine.Validate("Lot No.", ReservationEntry."Lot No.");
            WarehouseActivityLine.Modify(true);
        until WarehouseActivityLine.Next() = 0;
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);

        // [THEN] The same reservation is still intact and the returned unit has moved back to the shipment bin.
        VerifyOriginalLotReservation(SalesLine, ReservationEntry);
        VerifyReservedLotBinQuantities(SalesLine, ReservationEntry."Lot No.", PickBin, 0, 1);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure ReturnedReservedLotRetainsOwnLinePickAllowance()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        TempItemTrackingSetup: Record "Item Tracking Setup";
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
    begin
        // [SCENARIO] Historical registered picks must not consume the original line's allowance once its reserved lot is back in pickable stock.
        Initialize();

        // [GIVEN] The original reservation survives shipment deletion and an ordinary warehouse bin-to-bin reclassification.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);
        ReturnReservedLotToPickBin(SalesLine, ReservationEntry."Lot No.", PickBin);

        // [THEN] Inventory reservation = 1, historical registered quantity = 1, outstanding pick = 0, all shipment bins = 0, global credit = 0.
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 1, 0, 1, 0, 0);

        // [WHEN] The original line's lot-specific reservation allowance is calculated for another pick.
        // [THEN] Its own allowance is 1, not 0; the returned stock must not become globally available to other orders.
        TempItemTrackingSetup."Lot No." := ReservationEntry."Lot No.";
        Assert.AreEqual(
            1, WarehouseAvailabilityMgt.CalcLineReservedQtyOnInvt(
                Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", 0,
                true, TempItemTrackingSetup, TempWarehouseActivityLine),
            'The intact reservation must remain pickable by its own sales line after the lot has left all shipment bins.');
        Assert.AreEqual(
            1, WarehouseAvailabilityMgt.CalcLineReservedQtyOnInvt(
                Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", 0,
                true, TempWarehouseActivityLine), 'The item-wide own-line allowance must agree with the lot-specific allowance.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure ReturnedReservedLotCannotBePickedByAnotherOrder()
    var
        SalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OtherSalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        // [SCENARIO] Returning picked stock must not let an unreserved order consume a different line's reserved lot.
        Initialize();

        // [GIVEN] The reserved unit has returned to the pick bin and no stock remains in any shipment bin.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);
        ReturnReservedLotToPickBin(SalesLine, ReservationEntry."Lot No.", PickBin);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 1, 0, 1, 0, 0);
        LibrarySales.CreateSalesDocumentWithItem(
            OtherSalesHeader, OtherSalesLine, OtherSalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), SalesLine."No.", 1, SalesLine."Location Code", WorkDate());
        OtherSalesLine.CalcFields("Reserved Qty. (Base)");
        OtherSalesLine.TestField("Reserved Qty. (Base)", 0);
        LibrarySales.ReleaseSalesDocument(OtherSalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(OtherSalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, OtherSalesHeader."No.");

        // [WHEN] The competing, unreserved order tries to pick the only unit.
        asserterror LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] No stock is available to that order and the original reservation is unchanged.
        Assert.ExpectedError('Nothing to handle.');
        Assert.ExpectedErrorCode('Dialog');
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Source Type", Database::"Sales Line");
        WarehouseActivityLine.SetRange("Source No.", OtherSalesHeader."No.");
        Assert.RecordIsEmpty(WarehouseActivityLine);
        VerifyOriginalLotReservation(SalesLine, ReservationEntry);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure OutstandingReservedLotCannotBePickedTwice()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
    begin
        // [SCENARIO] An outstanding pick still consumes its own line's reservation allowance even with empty shipment bins.
        Initialize();

        // [GIVEN] The reserved lot is assigned to an outstanding pick but has not yet moved to a shipment bin.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 1, 0, 0, 1, 1);
        VerifyNoOwnLinePickAllowance(SalesLine, ReservationEntry."Lot No.");
        // Preserve the outstanding pick when the expected error rolls back the attempted duplicate.
        Commit();

        // [WHEN] A second pick is requested for the same shipment.
        asserterror LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The unit is not allocated to another pick.
        Assert.ExpectedError('Nothing to handle.');
        Assert.ExpectedErrorCode('Dialog');
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 1, 0, 0, 1, 1);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure StillPickedReservedLotCannotBePickedTwice()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
    begin
        // [SCENARIO] Deleting a shipment alone does not make stock still in its shipment bin available for another pick.
        Initialize();

        // [GIVEN] The reserved lot is registered as picked; its shipment is deleted but the stock is not returned.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 0, 1, 1, 0, 1);
        VerifyNoOwnLinePickAllowance(SalesLine, ReservationEntry."Lot No.");
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");

        // [WHEN] Another pick is requested for the same sales line.
        asserterror LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The still-picked unit cannot be picked a second time.
        Assert.ExpectedError('Nothing to handle.');
        Assert.ExpectedErrorCode('Dialog');
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 0, 1, 1, 0, 1);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure ReservedLotInNonDefaultShipmentBinRetainsPickedAllowance()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        ShipmentBin: Record Bin;
        Location: Record Location;
        ShipZone: Record Zone;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
    begin
        // [SCENARIO] An empty default shipment bin must not restore the allowance for stock still in another shipment bin.
        Initialize();

        // [GIVEN] The reserved lot is picked into a nondefault Ship-type bin and its unposted shipment is deleted.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        Location.Get(SalesLine."Location Code");
        LibraryWarehouse.FindZone(ShipZone, Location.Code, LibraryWarehouse.SelectBinType(false, true, false, false), false);
        LibraryWarehouse.FindBin(ShipmentBin, Location.Code, ShipZone.Code, 2);
        Assert.AreNotEqual(Location."Shipment Bin Code", ShipmentBin.Code, 'Use a nondefault shipment bin.');
        // An existing pick prevents reopening; recreate it after changing the shipment bin.
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, Location.Code, SalesHeader."No.");
        WarehouseActivityHeader.Delete(true);
        WarehouseShipmentHeader.Find();
        LibraryWarehouse.ReopenWhseShipment(WarehouseShipmentHeader);
        UpdateShipmentBinOnWhseShipment(WarehouseShipmentHeader, ShipmentBin.Code);
        LibraryWarehouse.ReleaseWarehouseShipment(WarehouseShipmentHeader);
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);
        VerifyQuantityOnBin(Location.Code, Location."Shipment Bin Code", SalesLine."No.", ReservationEntry."Lot No.", 0);
        VerifyQuantityOnBin(Location.Code, ShipmentBin.Code, SalesLine."No.", ReservationEntry."Lot No.", 1);
        VerifyOriginalLotReservation(SalesLine, ReservationEntry);

        // [WHEN] The own-line allowance and global pick/shipment credit are calculated.
        // [THEN] Both own-line overloads still deduct the picked unit, and the raw helper and global credit remain unchanged.
        VerifyNoOwnLinePickAllowance(SalesLine, ReservationEntry."Lot No.");
        Assert.AreEqual(
            0, WarehouseAvailabilityMgt.CalcLineReservedQtyOnInvt(
                Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", 0,
                true, TempWarehouseActivityLine), 'Stock in a nondefault shipment bin must still consume the own-line allowance.');
        Assert.AreEqual(
            1, WarehouseAvailabilityMgt.CalcRegisteredAndOutstandingPickQty(ReservationEntry, TempWarehouseActivityLine),
            'The raw registered pick quantity must not change.');
        Assert.AreEqual(
            1, WarehouseAvailabilityMgt.CalcReservQtyOnPicksShips(
                Location.Code, SalesLine."No.", SalesLine."Variant Code", TempWarehouseActivityLine),
            'The global credit must include all shipment bins.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure OwnLineAllowanceDoesNotDuplicateItemWideShipmentCredit()
    var
        SalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OtherSalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        PurchaseReservationEntry: Record "Reservation Entry";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PickBin: Record Bin;
        Location: Record Location;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
    begin
        // [SCENARIO] Lot-specific own-line allowance must not duplicate the item-wide credit used by lot validation.
        Initialize();

        // [GIVEN] The original reserved lot is returned to its pick bin, retaining its registered pick history.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);
        ReturnReservedLotToPickBin(SalesLine, ReservationEntry."Lot No.", PickBin);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 1, 0, 1, 0, 0);

        // [GIVEN] Another lot of the same item is received, put away and picked for an initially unreserved sales line.
        LibraryPurchase.CreatePurchaseDocumentWithItem(
            PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, '', SalesLine."No.", 1, SalesLine."Location Code", WorkDate());
        LibraryItemTracking.CreatePurchOrderItemTracking(PurchaseReservationEntry, PurchaseLine, '', 'LOT002', 1);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        CreateAndPostWhseReceiptFromPO(PurchaseHeader);
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::"Put-away", SalesLine."Location Code", PurchaseHeader."No.",
            WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.Validate("Zone Code", PickBin."Zone Code");
        WarehouseActivityLine.Validate("Bin Code", PickBin.Code);
        WarehouseActivityLine.Modify(true);
        RegisterWarehouseActivity(PurchaseHeader."No.", "Warehouse Activity Type"::"Put-away");
        CreateSalesOrderWithLotTracking(OtherSalesHeader, OtherSalesLine, SalesLine."No.", SalesLine."Location Code", 1, 'LOT002');
        OtherSalesLine.CalcFields("Reserved Qty. (Base)");
        OtherSalesLine.TestField("Reserved Qty. (Base)", 0);
        LibrarySales.ReleaseSalesDocument(OtherSalesHeader);
        CreateWhseShipmentAndPick(OtherSalesHeader);
        RegisterWarehouseActivity(OtherSalesHeader."No.", "Warehouse Activity Type"::Pick);
        // Registering the tracked pick reserves the second sales line against inventory.
        OtherSalesLine.CalcFields("Reserved Qty. (Base)");
        OtherSalesLine.TestField("Reserved Qty. (Base)", 1);
        Location.Get(SalesLine."Location Code");
        VerifyQuantityOnBin(Location.Code, PickBin.Code, SalesLine."No.", ReservationEntry."Lot No.", 1);
        VerifyQuantityOnBin(Location.Code, Location."Shipment Bin Code", SalesLine."No.", ReservationEntry."Lot No.", 0);
        VerifyQuantityOnBin(Location.Code, Location."Shipment Bin Code", SalesLine."No.", 'LOT002', 1);

        // [WHEN] Lot-specific and item-wide credits differ because another lot remains in a shipment bin.
        TempTrackingSpecification."Lot No." := ReservationEntry."Lot No.";
        Assert.AreEqual(
            0, WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, SalesLine."No.", SalesLine."Variant Code"),
            'The returned lot has no global lot-specific pick/shipment credit.');
        Assert.AreEqual(
            2, WarehouseAvailabilityMgt.CalcReservQtyOnPicksShips(
                Location.Code, SalesLine."No.", SalesLine."Variant Code", TempWarehouseActivityLine),
            'The nonzero shipment-bin guard retains both registered picks, not just the quantity still in shipment bins.');

        // [THEN] Neither own-line overload grants an additional allowance on top of that item-wide credit.
        VerifyNoOwnLinePickAllowance(SalesLine, ReservationEntry."Lot No.");
        Assert.AreEqual(
            0, WarehouseAvailabilityMgt.CalcLineReservedQtyOnInvt(
                Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", 0,
                true, TempWarehouseActivityLine), 'Do not duplicate the item-wide credit while another lot remains in a shipment bin.');
        Assert.AreEqual(
            1, WarehouseAvailabilityMgt.CalcRegisteredAndOutstandingPickQty(ReservationEntry, TempWarehouseActivityLine),
            'The raw helper must retain the original registered pick history.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure ReservedLotCanBePartiallyRepickedAfterWarehouseReclassification()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        OriginalSupplyReservationEntry: Record "Reservation Entry";
        PickBin: Record Bin;
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        OriginalTakeLine: Record "Warehouse Activity Line";
        OriginalPlaceLine: Record "Warehouse Activity Line";
    begin
        // [SCENARIO] The original sales line can re-pick only 4 returned units of its reserved lot while 6 remain in a shipment bin.
        Initialize();

        // [GIVEN] Order "S" reserves and picks 10 units of LOT001 into bin "B2", then its unposted shipment "W1" is deleted.
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader, 10);
        OriginalSupplyReservationEntry.Get(ReservationEntry."Entry No.", true);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 0, 10, 10, 0, 10);
        DeleteUnpostedWarehouseShipment(WarehouseShipmentHeader);

        // [WHEN] A warehouse reclassification returns only 4 units of LOT001 from "B2" to "B1".
        ReturnReservedLotToPickBin(SalesLine, ReservationEntry."Lot No.", PickBin, 4);

        // [THEN] Bins "B1" and "B2" contain 4 and 6; the original line, reservation pair and supply still reserve 10.
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 4, 6, 10, 0, 10);
        VerifyOriginalLotReservation(SalesLine, ReservationEntry, OriginalSupplyReservationEntry);

        // [WHEN] Shipment "W2" is created for the original quantity 10 and a pick is requested.
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        VerifyRepickShipmentLine(SalesLine, WarehouseShipmentHeader, 0);
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] Exactly two pick lines allocate LOT001: Take 4 from "B1" and Place 4 into "B2".
        VerifyRepickLotLines(SalesLine, ReservationEntry."Lot No.", PickBin, 4);

        // [GIVEN] Both pick line identities are retained and the outstanding pick is committed before the expected error.
        FindWarehouseActivityLine(
            OriginalTakeLine, OriginalTakeLine."Activity Type"::Pick, SalesLine."Location Code", SalesHeader."No.",
            OriginalTakeLine."Action Type"::Take);
        FindWarehouseActivityLine(
            OriginalPlaceLine, OriginalPlaceLine."Activity Type"::Pick, SalesLine."Location Code", SalesHeader."No.",
            OriginalPlaceLine."Action Type"::Place);
        Commit();

        // [WHEN] Create Pick is invoked again for "W2" while 4 units are outstanding.
        asserterror LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The duplicate fails; the same two lines still allocate only 4, with unchanged reservation and supply.
        Assert.ExpectedError('Nothing to handle.');
        Assert.ExpectedErrorCode('Dialog');
        OriginalTakeLine.Get(OriginalTakeLine."Activity Type", OriginalTakeLine."No.", OriginalTakeLine."Line No.");
        OriginalPlaceLine.Get(OriginalPlaceLine."Activity Type", OriginalPlaceLine."No.", OriginalPlaceLine."Line No.");
        VerifyRepickLotLines(SalesLine, ReservationEntry."Lot No.", PickBin, 4);
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 4, 6, 10, 4, 10);
        VerifyOriginalLotReservation(SalesLine, ReservationEntry, OriginalSupplyReservationEntry);
        VerifyRepickShipmentLine(SalesLine, WarehouseShipmentHeader, 0);

        // [WHEN] LOT001 is validated and saved on both persisted lines, then the pick of 4 is registered.
        WarehouseActivityLine.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", -1, true);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.FindSet();
        repeat
            WarehouseActivityLine.Validate("Lot No.", ReservationEntry."Lot No.");
            WarehouseActivityLine.Modify(true);
        until WarehouseActivityLine.Next() = 0;
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);

        // [THEN] No active pick remains; bins contain 0 and 10, the original supply reserves 10, and nothing is shipped.
        // [THEN] Shipment "W2" has only 4 picked; the 6 from deleted shipment "W1" are not reconciled into it.
        VerifyRegisteredPartialRepick(SalesLine, ReservationEntry, OriginalSupplyReservationEntry, PickBin, WarehouseShipmentHeader, 4);

        // [GIVEN] The registered fixture is committed before another expected duplicate-pick error.
        Commit();

        // [WHEN] Create Pick is invoked once more for "W2" after registration.
        asserterror LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The duplicate fails without changing bins, reservation, supply or shipment "W2", and no active pick is created.
        Assert.ExpectedError('Nothing to handle.');
        Assert.ExpectedErrorCode('Dialog');
        VerifyRegisteredPartialRepick(SalesLine, ReservationEntry, OriginalSupplyReservationEntry, PickBin, WarehouseShipmentHeader, 4);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterPickToNonDefaultShipmentBin()
    begin
        // [SCENARIO 653921] Unshipped stock in a non-default basic warehouse shipment bin does not block picking free stock.
        VerifyBasicWarehousePickAfterRegisteredPick(false, false, false, false, false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterPickToDefaultShipmentBin()
    begin
        // [SCENARIO 653921] Picking free stock still succeeds when the earlier pick uses the default shipment bin.
        VerifyBasicWarehousePickAfterRegisteredPick(true, false, false, false, false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterShipmentDeletedStockInShipmentBin()
    begin
        // [SCENARIO 653921] Picked stock left in a non-default basic warehouse shipment bin after the shipment is deleted does not block picking free stock.
        VerifyBasicWarehousePickAfterRegisteredPick(false, true, false, false, false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterShipmentDeletedStockReturnedToStorage()
    begin
        // [SCENARIO 653921] Reserved stock returned to storage after the shipment is deleted is not picked for a competing order.
        VerifyBasicWarehousePickAfterRegisteredPick(false, true, true, false, false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterShipmentDeletedStockReturnedWithOtherLiveShipment()
    begin
        // [SCENARIO 653921] Another order's live stock in an alternate shipment bin does not credit reserved stock that was returned to storage.
        VerifyBasicWarehousePickAfterRegisteredPick(false, true, true, true, false);
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterShipmentDeletedStockReturnedAndBinReusedByOtherShipment()
    begin
        // [SCENARIO 653921] Another order's stock picked into the reused alternate shipment bin does not revive the picked credit of reserved stock returned to storage.
        VerifyBasicWarehousePickAfterRegisteredPick(false, true, true, true, true);
    end;

    local procedure VerifyBasicWarehousePickAfterRegisteredPick(UseDefaultShipmentBin: Boolean; DeleteFirstShipment: Boolean; ReturnStockToPickBin: Boolean; AddOtherLiveShipment: Boolean; OtherShipmentReusesFirstBin: Boolean)
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        PickBin: Record Bin;
        DefaultShipmentBin: Record Bin;
        FirstShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        OtherShipmentBin: Record Bin;
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        FirstSalesHeader: Record "Sales Header";
        SecondSalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        OtherSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        SecondWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        OtherWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        ReservationEntry: Record "Reservation Entry";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
        SecondQty: Decimal;
        OtherQty: Decimal;
        FreeQtyInPickBin: Decimal;
    begin
        Initialize();

        // [GIVEN] A basic FEFO warehouse with blank bin types, a default shipment bin and three alternate shipment bins.
        LibraryWarehouse.CreateLocationWMS(Location, true, false, true, true, true);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.CreateBin(PickBin, Location.Code, 'COOL1', '', '');
        LibraryWarehouse.CreateBin(DefaultShipmentBin, Location.Code, 'SHIP', '', '');
        LibraryWarehouse.CreateBin(FirstShipmentBin, Location.Code, 'SD1', '', '');
        LibraryWarehouse.CreateBin(SecondShipmentBin, Location.Code, 'SD2', '', '');
        LibraryWarehouse.CreateBin(OtherShipmentBin, Location.Code, 'SD3', '', '');
        Location.Validate("Shipment Bin Code", DefaultShipmentBin.Code);
        Location.Modify(true);
        if UseDefaultShipmentBin then
            FirstShipmentBin := DefaultShipmentBin;
        if OtherShipmentReusesFirstBin then
            OtherShipmentBin := FirstShipmentBin;

        // [GIVEN] 100 units of a lot-tracked item with Reserve = Never are in COOL1.
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);
        Item.Validate(Reserve, Item.Reserve::Never);
        Item.Modify(true);
        LotNo := LibraryUtility.GenerateGUID();
        CreateAndPostItemJnlLineWithLotAndExpiration(
            Item."No.", Location.Code, PickBin.Code, LotNo, CalcDate('<1M>', WorkDate()), 100);

        // [GIVEN] An unreserved order for 60 is picked into the first shipment bin without posting its shipment.
        LibrarySales.CreateSalesDocumentWithItem(
            FirstSalesHeader, FirstSalesLine, FirstSalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), Item."No.", 60, Location.Code, WorkDate());
        FirstSalesLine.TestField(Reserve, FirstSalesLine.Reserve::Never);
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 0);
        LibrarySales.ReleaseSalesDocument(FirstSalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(FirstSalesHeader);
        FindWarehouseShipmentHeader(FirstWarehouseShipmentHeader, FirstSalesHeader."No.");
        UpdateShipmentBinOnWhseShipment(FirstWarehouseShipmentHeader, FirstShipmentBin.Code);
        LibraryWarehouse.CreatePick(FirstWarehouseShipmentHeader);
        VerifyRepickLotLines(FirstSalesLine, LotNo, PickBin, 60, FirstShipmentBin.Code);
        RegisterWarehouseActivity(FirstSalesHeader."No.", "Warehouse Activity Type"::Pick);

        // [GIVEN] Registration automatically reserves the picked lot; 40 units remain free in COOL1.
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);
        FirstSalesLine.TestField("Quantity Shipped", 0);
        ReservationEntry.SetSourceFilter(
            Database::"Sales Line", FirstSalesLine."Document Type".AsInteger(),
            FirstSalesLine."Document No.", FirstSalesLine."Line No.", true);
        ReservationEntry.SetRange(Positive, false);
        ReservationEntry.SetRange("Reservation Status", ReservationEntry."Reservation Status"::Reservation);
        Assert.RecordCount(ReservationEntry, 1);
        ReservationEntry.FindFirst();
        ReservationEntry.TestField("Lot No.", LotNo);
        ReservationEntry.TestField("Quantity (Base)", -60);
        VerifyRepickShipmentLine(FirstSalesLine, FirstWarehouseShipmentHeader, 60);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 40);
        VerifyQuantityOnBin(Location.Code, FirstShipmentBin.Code, Item."No.", LotNo, 60);
        if not UseDefaultShipmentBin then
            VerifyQuantityOnBin(Location.Code, DefaultShipmentBin.Code, Item."No.", LotNo, 0);
        VerifyQuantityOnBin(Location.Code, SecondShipmentBin.Code, Item."No.", LotNo, 0);

        if DeleteFirstShipment then begin
            // [GIVEN] The first warehouse shipment is deleted without posting; registered pick history remains.
            FirstWarehouseShipmentHeader.Find();
            FirstWarehouseShipmentHeader.Status := FirstWarehouseShipmentHeader.Status::Open;
            FirstWarehouseShipmentHeader.Modify();
            FirstWarehouseShipmentHeader.Delete(true);
            Assert.IsFalse(FirstWarehouseShipmentHeader.Find(), 'The first warehouse shipment must be deleted.');

            if ReturnStockToPickBin then begin
                // [GIVEN] The picked lot is reclassified from the first shipment bin back to COOL1.
                ReclassifyLotBetweenBins(Item."No.", Location.Code, FirstShipmentBin.Code, PickBin.Code, LotNo, CalcDate('<1M>', WorkDate()), 60);
                VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 100);
                VerifyQuantityOnBin(Location.Code, FirstShipmentBin.Code, Item."No.", LotNo, 0);
            end;

            FirstSalesLine.Find();
            FirstSalesLine.CalcFields("Reserved Qty. (Base)");
            FirstSalesLine.TestField("Reserved Qty. (Base)", 60);
        end;

        FreeQtyInPickBin := 40;
        if AddOtherLiveShipment then begin
            // [GIVEN] Another order for 10 is picked from the free stock into SD3 (or the reused SD1) and its shipment stays open.
            OtherQty := 10;
            LibrarySales.CreateSalesDocumentWithItem(
                OtherSalesHeader, OtherSalesLine, OtherSalesHeader."Document Type"::Order,
                LibrarySales.CreateCustomerNo(), Item."No.", OtherQty, Location.Code, WorkDate());
            LibrarySales.ReleaseSalesDocument(OtherSalesHeader);
            LibraryWarehouse.CreateWhseShipmentFromSO(OtherSalesHeader);
            FindWarehouseShipmentHeader(OtherWarehouseShipmentHeader, OtherSalesHeader."No.");
            UpdateShipmentBinOnWhseShipment(OtherWarehouseShipmentHeader, OtherShipmentBin.Code);
            LibraryWarehouse.CreatePick(OtherWarehouseShipmentHeader);
            VerifyRepickLotLines(OtherSalesLine, LotNo, PickBin, OtherQty, OtherShipmentBin.Code);
            RegisterWarehouseActivity(OtherSalesHeader."No.", "Warehouse Activity Type"::Pick);
            FreeQtyInPickBin -= OtherQty;
            VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 100 - OtherQty);
            VerifyQuantityOnBin(Location.Code, OtherShipmentBin.Code, Item."No.", LotNo, OtherQty);
        end;

        // [GIVEN] A second, unreserved order requires units in SD2; it requests more than the free stock when reserved stock is back in COOL1.
        SecondQty := 30;
        if ReturnStockToPickBin then
            SecondQty := 50;
        LibrarySales.CreateSalesDocumentWithItem(
            SecondSalesHeader, SecondSalesLine, SecondSalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), Item."No.", SecondQty, Location.Code, WorkDate());
        SecondSalesLine.TestField(Reserve, SecondSalesLine.Reserve::Never);
        SecondSalesLine.CalcFields("Reserved Qty. (Base)");
        SecondSalesLine.TestField("Reserved Qty. (Base)", 0);
        LibrarySales.ReleaseSalesDocument(SecondSalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SecondSalesHeader);
        FindWarehouseShipmentHeader(SecondWarehouseShipmentHeader, SecondSalesHeader."No.");
        UpdateShipmentBinOnWhseShipment(SecondWarehouseShipmentHeader, SecondShipmentBin.Code);

        if ReturnStockToPickBin then begin
            TempTrackingSpecification."Lot No." := LotNo;
            Assert.AreEqual(
                OtherQty,
                WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                    TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
                'Returned reserved stock must not receive picked credit when another shipment reuses its bin.');
        end;

        // [WHEN] Create Pick is run for the second order.
        LibraryWarehouse.CreatePick(SecondWarehouseShipmentHeader);

        // [THEN] Only free units of the same lot are picked from COOL1 to SD2; the first order's reservation and stock are untouched.
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);
        if ReturnStockToPickBin then begin
            // [THEN] The returned reserved stock is not credited by the other order's stock in SD3 or SD1, so only free units are picked.
            VerifyRepickLotLines(SecondSalesLine, LotNo, PickBin, FreeQtyInPickBin, SecondShipmentBin.Code);
            VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 100 - OtherQty);
            if not OtherShipmentReusesFirstBin then
                VerifyQuantityOnBin(Location.Code, FirstShipmentBin.Code, Item."No.", LotNo, 0);
            VerifyQuantityOnBin(Location.Code, OtherShipmentBin.Code, Item."No.", LotNo, OtherQty);
        end else begin
            VerifyRepickLotLines(SecondSalesLine, LotNo, PickBin, SecondQty, SecondShipmentBin.Code);
            if not DeleteFirstShipment then
                VerifyRepickShipmentLine(FirstSalesLine, FirstWarehouseShipmentHeader, 60);
            VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 40);
            VerifyQuantityOnBin(Location.Code, FirstShipmentBin.Code, Item."No.", LotNo, 60);
        end;
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterStockReturnedFromBinSharedWithEarlierOpenShipment()
    var
        Location: Record Location;
        PickBin: Record Bin;
        SharedShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        Item: Record Item;
        FirstSalesHeader: Record "Sales Header";
        SecondSalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        OtherSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        SecondWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        OtherWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
    begin
        // [SCENARIO 653921] Stock of an order picked earlier into a shared alternate shipment bin does not keep the picked credit of reserved stock returned to storage.
        Initialize();

        // [GIVEN] A basic FEFO warehouse with an empty default shipment bin and alternate shipment bins SD1 and SD2; 100 units of a lot in COOL1.
        CreateBasicLocationWithAlternateShipmentBins(Location, PickBin, SharedShipmentBin, SecondShipmentBin);
        CreateLotItemWithInventoryInBin(Item, LotNo, Location.Code, PickBin.Code, 100);

        // [GIVEN] Another order for 10 is picked into SD1 first and its shipment stays open.
        CreateSalesOrderAndRegisterPickToBin(
            OtherSalesHeader, OtherSalesLine, OtherWarehouseShipmentHeader, Item."No.", Location.Code, 10, SharedShipmentBin.Code, LotNo, PickBin);

        // [GIVEN] The first order for 60 is then picked into the same SD1 and becomes reserved.
        CreateSalesOrderAndRegisterPickToBin(
            FirstSalesHeader, FirstSalesLine, FirstWarehouseShipmentHeader, Item."No.", Location.Code, 60, SharedShipmentBin.Code, LotNo, PickBin);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 30);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 70);

        // [GIVEN] The first shipment is deleted and its 60 units are reclassified back to COOL1; only the other order's 10 units remain in SD1.
        DeleteWarehouseShipment(FirstWarehouseShipmentHeader);
        ReclassifyLotBetweenBins(Item."No.", Location.Code, SharedShipmentBin.Code, PickBin.Code, LotNo, CalcDate('<1M>', WorkDate()), 60);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 90);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 10);
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);

        // [GIVEN] A second order for 50 into SD2, more than the 30 free units in COOL1.
        CreateSalesOrderWithShipmentToBin(SecondSalesHeader, SecondSalesLine, SecondWarehouseShipmentHeader, Item."No.", Location.Code, 50, SecondShipmentBin.Code);

        // [THEN] Only the other order's stock in SD1 is credited as picked; the returned reserved stock is not.
        TempTrackingSpecification."Lot No." := LotNo;
        Assert.AreEqual(
            10,
            WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
            'Earlier stock of another order in the shared bin must not keep the picked credit of returned reserved stock.');

        // [WHEN] Create Pick is run for the second order.
        LibraryWarehouse.CreatePick(SecondWarehouseShipmentHeader);

        // [THEN] Only the 30 free units are picked from COOL1 to SD2; reserved stock and the other order's stock are untouched.
        VerifyRepickLotLines(SecondSalesLine, LotNo, PickBin, 30, SecondShipmentBin.Code);
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 90);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 10);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterShipmentDeletedStockPartiallyReturnedToStorage()
    var
        Location: Record Location;
        PickBin: Record Bin;
        FirstShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        Item: Record Item;
        FirstSalesHeader: Record "Sales Header";
        SecondSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        SecondWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
    begin
        // [SCENARIO 653921] After a partial return from an alternate shipment bin, only the stock still staged keeps its picked credit.
        Initialize();

        // [GIVEN] A basic FEFO warehouse with an empty default shipment bin and alternate shipment bins SD1 and SD2; 100 units of a lot in COOL1.
        CreateBasicLocationWithAlternateShipmentBins(Location, PickBin, FirstShipmentBin, SecondShipmentBin);
        CreateLotItemWithInventoryInBin(Item, LotNo, Location.Code, PickBin.Code, 100);

        // [GIVEN] The first order for 60 is picked into SD1 and becomes reserved.
        CreateSalesOrderAndRegisterPickToBin(
            FirstSalesHeader, FirstSalesLine, FirstWarehouseShipmentHeader, Item."No.", Location.Code, 60, FirstShipmentBin.Code, LotNo, PickBin);

        // [GIVEN] The first shipment is deleted and only 50 of its 60 units are reclassified back to COOL1; 10 remain in SD1.
        DeleteWarehouseShipment(FirstWarehouseShipmentHeader);
        ReclassifyLotBetweenBins(Item."No.", Location.Code, FirstShipmentBin.Code, PickBin.Code, LotNo, CalcDate('<1M>', WorkDate()), 50);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 90);
        VerifyQuantityOnBin(Location.Code, FirstShipmentBin.Code, Item."No.", LotNo, 10);
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);

        // [GIVEN] A second order for 50 into SD2, more than the 40 free units in COOL1.
        CreateSalesOrderWithShipmentToBin(SecondSalesHeader, SecondSalesLine, SecondWarehouseShipmentHeader, Item."No.", Location.Code, 50, SecondShipmentBin.Code);

        // [THEN] Picked credit is limited to the 10 units still staged in SD1.
        TempTrackingSpecification."Lot No." := LotNo;
        Assert.AreEqual(
            10,
            WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
            'Picked credit must not exceed the quantity still staged in the alternate shipment bin.');

        // [WHEN] Create Pick is run for the second order.
        LibraryWarehouse.CreatePick(SecondWarehouseShipmentHeader);

        // [THEN] Only the 40 free units are picked from COOL1 to SD2; the 50 returned reserved units stay untouched.
        VerifyRepickLotLines(SecondSalesLine, LotNo, PickBin, 40, SecondShipmentBin.Code);
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 90);
        VerifyQuantityOnBin(Location.Code, FirstShipmentBin.Code, Item."No.", LotNo, 10);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterTwoShipmentsDeletedFromSharedBinAndStockPartiallyReturned()
    var
        Location: Record Location;
        PickBin: Record Bin;
        SharedShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        Item: Record Item;
        FirstSalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        CompetingSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        OtherSalesLine: Record "Sales Line";
        CompetingSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        OtherWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        CompetingWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
        SecondLotNo: Code[50];
    begin
        // [SCENARIO 653921] Stock left in a shared alternate shipment bin is credited only once across source lines whose shipments were deleted.
        Initialize();

        // [GIVEN] A basic FEFO warehouse with an empty default shipment bin and alternate shipment bins SD1 and SD2; 100 units of lot L1 in COOL1.
        CreateBasicLocationWithAlternateShipmentBins(Location, PickBin, SharedShipmentBin, SecondShipmentBin);
        CreateLotItemWithInventoryInBin(Item, LotNo, Location.Code, PickBin.Code, 100);

        // [GIVEN] Order A for 60 and order B for 10 are picked into SD1 and become reserved.
        CreateSalesOrderAndRegisterPickToBin(
            FirstSalesHeader, FirstSalesLine, FirstWarehouseShipmentHeader, Item."No.", Location.Code, 60, SharedShipmentBin.Code, LotNo, PickBin);
        CreateSalesOrderAndRegisterPickToBin(
            OtherSalesHeader, OtherSalesLine, OtherWarehouseShipmentHeader, Item."No.", Location.Code, 10, SharedShipmentBin.Code, LotNo, PickBin);

        // [GIVEN] Both warehouse shipments are deleted and 60 units are reclassified back to COOL1; 10 units remain in SD1.
        DeleteWarehouseShipment(FirstWarehouseShipmentHeader);
        DeleteWarehouseShipment(OtherWarehouseShipmentHeader);
        ReclassifyLotBetweenBins(Item."No.", Location.Code, SharedShipmentBin.Code, PickBin.Code, LotNo, CalcDate('<1M>', WorkDate()), 60);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 90);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 10);

        // [GIVEN] 50 free units of a later-expiring lot L2 are in COOL1.
        SecondLotNo := LibraryUtility.GenerateGUID();
        CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", Location.Code, PickBin.Code, SecondLotNo, CalcDate('<2M>', WorkDate()), 50);

        // [THEN] Total staged credit for L1 does not exceed the 10 units in SD1.
        TempTrackingSpecification."Lot No." := LotNo;
        Assert.AreEqual(
            10,
            WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
            'Stock in a shared bin must not be credited more than once across deleted shipments.');

        // [WHEN] Create Pick is run for a competing order for 50 into SD2.
        CreateSalesOrderWithShipmentToBin(
            CompetingSalesHeader, CompetingSalesLine, CompetingWarehouseShipmentHeader, Item."No.", Location.Code, 50, SecondShipmentBin.Code);
        LibraryWarehouse.CreatePick(CompetingWarehouseShipmentHeader);

        // [THEN] Only the 30 free units of L1 are picked from COOL1 and the remaining 20 come from L2; both reservations are untouched.
        VerifyPickTakeQtyForLot(CompetingSalesLine, LotNo, PickBin.Code, 30);
        VerifyPickTakeQtyForLot(CompetingSalesLine, SecondLotNo, PickBin.Code, 20);
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 60);
        OtherSalesLine.Find();
        OtherSalesLine.CalcFields("Reserved Qty. (Base)");
        OtherSalesLine.TestField("Reserved Qty. (Base)", 10);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterLaterOrderPickedAndShippedFromSharedBin()
    var
        Location: Record Location;
        PickBin: Record Bin;
        SharedShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        Item: Record Item;
        FirstSalesHeader: Record "Sales Header";
        SecondSalesHeader: Record "Sales Header";
        OtherSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        OtherSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        SecondWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        OtherWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
    begin
        // [SCENARIO 653921] Stock that a later order picked into and shipped from a shared alternate shipment bin does not clear the picked credit of stock still in the bin.
        Initialize();

        // [GIVEN] A basic FEFO warehouse with an empty default shipment bin and alternate shipment bins SD1 and SD2; 100 units of a lot in COOL1.
        CreateBasicLocationWithAlternateShipmentBins(Location, PickBin, SharedShipmentBin, SecondShipmentBin);
        CreateLotItemWithInventoryInBin(Item, LotNo, Location.Code, PickBin.Code, 100);

        // [GIVEN] The first order for 40 is picked into SD1 and becomes reserved; its shipment stays open.
        CreateSalesOrderAndRegisterPickToBin(
            FirstSalesHeader, FirstSalesLine, FirstWarehouseShipmentHeader, Item."No.", Location.Code, 40, SharedShipmentBin.Code, LotNo, PickBin);

        // [GIVEN] Another order for 40 is later picked into the same SD1 and shipped.
        CreateSalesOrderAndRegisterPickToBin(
            OtherSalesHeader, OtherSalesLine, OtherWarehouseShipmentHeader, Item."No.", Location.Code, 40, SharedShipmentBin.Code, LotNo, PickBin);
        OtherWarehouseShipmentHeader.Find();
        LibraryWarehouse.PostWhseShipment(OtherWarehouseShipmentHeader, false);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 20);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 40);

        // [GIVEN] A second order for the 20 free units into SD2.
        CreateSalesOrderWithShipmentToBin(SecondSalesHeader, SecondSalesLine, SecondWarehouseShipmentHeader, Item."No.", Location.Code, 20, SecondShipmentBin.Code);

        // [THEN] The first order's 40 units still in SD1 keep their picked credit.
        TempTrackingSpecification."Lot No." := LotNo;
        Assert.AreEqual(
            40,
            WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
            'Stock that a later order placed in and shipped from the shared bin must not clear the picked credit of stock still in the bin.');

        // [WHEN] Create Pick is run for the second order.
        LibraryWarehouse.CreatePick(SecondWarehouseShipmentHeader);

        // [THEN] All 20 free units are picked from COOL1 to SD2; the first order's reservation and stock in SD1 are untouched.
        VerifyRepickLotLines(SecondSalesLine, LotNo, PickBin, 20, SecondShipmentBin.Code);
        FirstSalesLine.Find();
        FirstSalesLine.CalcFields("Reserved Qty. (Base)");
        FirstSalesLine.TestField("Reserved Qty. (Base)", 40);
        VerifyRepickShipmentLine(FirstSalesLine, FirstWarehouseShipmentHeader, 40);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 40);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmHandlerTrue')]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterEarlierOrderCancelledAndSharedBinReused()
    var
        Location: Record Location;
        PickBin: Record Bin;
        SharedShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        Item: Record Item;
        FirstSalesHeader: Record "Sales Header";
        SecondSalesHeader: Record "Sales Header";
        CompetingSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        SecondSalesLine: Record "Sales Line";
        CompetingSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        SecondWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        CompetingWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
    begin
        // [SCENARIO 653921] A cancelled order whose stock was returned to storage does not take away the picked credit of a later order that reuses the same alternate shipment bin.
        Initialize();

        // [GIVEN] A basic FEFO warehouse with an empty default shipment bin and alternate shipment bins SD1 and SD2; 20 units of a lot in COOL1.
        CreateBasicLocationWithAlternateShipmentBins(Location, PickBin, SharedShipmentBin, SecondShipmentBin);
        CreateLotItemWithInventoryInBin(Item, LotNo, Location.Code, PickBin.Code, 20);

        // [GIVEN] Order A for 10 is picked into SD1, its shipment is deleted and the 10 units are returned to COOL1.
        CreateSalesOrderAndRegisterPickToBin(
            FirstSalesHeader, FirstSalesLine, FirstWarehouseShipmentHeader, Item."No.", Location.Code, 10, SharedShipmentBin.Code, LotNo, PickBin);
        DeleteWarehouseShipment(FirstWarehouseShipmentHeader);
        ReclassifyLotBetweenBins(Item."No.", Location.Code, SharedShipmentBin.Code, PickBin.Code, LotNo, CalcDate('<1M>', WorkDate()), 10);

        // [GIVEN] Order A is cancelled, which removes its reservation.
        FirstSalesHeader.Find();
        FirstSalesHeader.Delete(true);

        // [GIVEN] Order B for 10 is picked into the same SD1 and its shipment is deleted; 10 units stay staged in SD1 and 10 free units are in COOL1.
        CreateSalesOrderAndRegisterPickToBin(
            SecondSalesHeader, SecondSalesLine, SecondWarehouseShipmentHeader, Item."No.", Location.Code, 10, SharedShipmentBin.Code, LotNo, PickBin);
        DeleteWarehouseShipment(SecondWarehouseShipmentHeader);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 10);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 10);

        // [GIVEN] A competing order for the 10 free units into SD2.
        CreateSalesOrderWithShipmentToBin(
            CompetingSalesHeader, CompetingSalesLine, CompetingWarehouseShipmentHeader, Item."No.", Location.Code, 10, SecondShipmentBin.Code);

        // [THEN] Order B keeps the picked credit for its 10 units staged in SD1.
        TempTrackingSpecification."Lot No." := LotNo;
        Assert.AreEqual(
            10,
            WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
            'A cancelled order must not reduce the picked credit of the order that reuses the shared bin.');

        // [WHEN] Create Pick is run for the competing order.
        LibraryWarehouse.CreatePick(CompetingWarehouseShipmentHeader);

        // [THEN] All 10 free units are picked from COOL1 to SD2; order B's reservation and stock in SD1 are untouched.
        VerifyRepickLotLines(CompetingSalesLine, LotNo, PickBin, 10, SecondShipmentBin.Code);
        SecondSalesLine.Find();
        SecondSalesLine.CalcFields("Reserved Qty. (Base)");
        SecondSalesLine.TestField("Reserved Qty. (Base)", 10);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 10);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure BasicWarehousePickAfterSourceLineSplitAcrossOpenShipmentsInSharedBin()
    var
        Location: Record Location;
        PickBin: Record Bin;
        SharedShipmentBin: Record Bin;
        SecondShipmentBin: Record Bin;
        Item: Record Item;
        FirstSalesHeader: Record "Sales Header";
        SplitSalesHeader: Record "Sales Header";
        CompetingSalesHeader: Record "Sales Header";
        FirstSalesLine: Record "Sales Line";
        SplitSalesLine: Record "Sales Line";
        CompetingSalesLine: Record "Sales Line";
        FirstWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        CompetingWarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        LotNo: Code[50];
    begin
        // [SCENARIO 653921] A source line split across several open warehouse shipments is counted once when crediting the picked stock of other orders in the shared alternate shipment bin.
        Initialize();

        // [GIVEN] A basic FEFO warehouse with an empty default shipment bin and alternate shipment bins SD1 and SD2; 100 units of a lot in COOL1.
        CreateBasicLocationWithAlternateShipmentBins(Location, PickBin, SharedShipmentBin, SecondShipmentBin);
        CreateLotItemWithInventoryInBin(Item, LotNo, Location.Code, PickBin.Code, 100);

        // [GIVEN] Order A for 60 is picked into SD1 and its shipment stays open.
        CreateSalesOrderAndRegisterPickToBin(
            FirstSalesHeader, FirstSalesLine, FirstWarehouseShipmentHeader, Item."No.", Location.Code, 60, SharedShipmentBin.Code, LotNo, PickBin);

        // [GIVEN] Order B for 20 is split into two open warehouse shipments of 10 units, both picked into SD1.
        CreateSalesOrderAndRegisterSplitPicksToBin(
            SplitSalesHeader, SplitSalesLine, Item."No.", Location.Code, 10, SharedShipmentBin.Code, LotNo, PickBin);
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", LotNo, 20);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 80);

        // [GIVEN] A competing order for the 20 free units into SD2.
        CreateSalesOrderWithShipmentToBin(
            CompetingSalesHeader, CompetingSalesLine, CompetingWarehouseShipmentHeader, Item."No.", Location.Code, 20, SecondShipmentBin.Code);

        // [THEN] The 60 units of order A and the 20 units of order B in SD1 are credited as picked.
        TempTrackingSpecification."Lot No." := LotNo;
        Assert.AreEqual(
            80,
            WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, Location.Code, Item."No.", ''),
            'The staged stock of a source line split across open shipments must be counted once.');

        // [WHEN] Create Pick is run for the competing order.
        LibraryWarehouse.CreatePick(CompetingWarehouseShipmentHeader);

        // [THEN] All 20 free units are picked from COOL1 to SD2.
        VerifyRepickLotLines(CompetingSalesLine, LotNo, PickBin, 20, SecondShipmentBin.Code);
        VerifyQuantityOnBin(Location.Code, SharedShipmentBin.Code, Item."No.", LotNo, 80);
    end;

    local procedure CreateBasicLocationWithAlternateShipmentBins(var Location: Record Location; var PickBin: Record Bin; var FirstShipmentBin: Record Bin; var SecondShipmentBin: Record Bin)
    var
        WarehouseEmployee: Record "Warehouse Employee";
        DefaultShipmentBin: Record Bin;
    begin
        LibraryWarehouse.CreateLocationWMS(Location, true, false, true, true, true);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.CreateBin(PickBin, Location.Code, 'COOL1', '', '');
        LibraryWarehouse.CreateBin(DefaultShipmentBin, Location.Code, 'SHIP', '', '');
        LibraryWarehouse.CreateBin(FirstShipmentBin, Location.Code, 'SD1', '', '');
        LibraryWarehouse.CreateBin(SecondShipmentBin, Location.Code, 'SD2', '', '');
        Location.Validate("Shipment Bin Code", DefaultShipmentBin.Code);
        Location.Modify(true);
    end;

    local procedure CreateLotItemWithInventoryInBin(var Item: Record Item; var LotNo: Code[50]; LocationCode: Code[10]; BinCode: Code[20]; Quantity: Decimal)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);
        Item.Validate(Reserve, Item.Reserve::Never);
        Item.Modify(true);
        LotNo := LibraryUtility.GenerateGUID();
        CreateAndPostItemJnlLineWithLotAndExpiration(Item."No.", LocationCode, BinCode, LotNo, CalcDate('<1M>', WorkDate()), Quantity);
    end;

    local procedure CreateSalesOrderWithShipmentToBin(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var WarehouseShipmentHeader: Record "Warehouse Shipment Header"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; ShipmentBinCode: Code[20])
    begin
        LibrarySales.CreateSalesDocumentWithItem(
            SalesHeader, SalesLine, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo(), ItemNo, Quantity, LocationCode, WorkDate());
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        UpdateShipmentBinOnWhseShipment(WarehouseShipmentHeader, ShipmentBinCode);
    end;

    local procedure CreateSalesOrderAndRegisterPickToBin(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var WarehouseShipmentHeader: Record "Warehouse Shipment Header"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; ShipmentBinCode: Code[20]; LotNo: Code[50]; PickBin: Record Bin)
    begin
        CreateSalesOrderWithShipmentToBin(SalesHeader, SalesLine, WarehouseShipmentHeader, ItemNo, LocationCode, Quantity, ShipmentBinCode);
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        VerifyRepickLotLines(SalesLine, LotNo, PickBin, Quantity, ShipmentBinCode);
        RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        SalesLine.Find();
        SalesLine.CalcFields("Reserved Qty. (Base)");
        SalesLine.TestField("Reserved Qty. (Base)", Quantity);
    end;

    local procedure CreateSalesOrderAndRegisterSplitPicksToBin(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; ItemNo: Code[20]; LocationCode: Code[10]; ShipmentQty: Decimal; ShipmentBinCode: Code[20]; LotNo: Code[50]; PickBin: Record Bin)
    var
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        FirstShipmentNo: Code[20];
        Index: Integer;
    begin
        LibrarySales.CreateSalesDocumentWithItem(
            SalesHeader, SalesLine, SalesHeader."Document Type"::Order, LibrarySales.CreateCustomerNo(), ItemNo, ShipmentQty * 2, LocationCode, WorkDate());
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        for Index := 1 to 2 do begin
            LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
            WarehouseShipmentLine.Reset();
            FilterWarehouseShipmentLine(WarehouseShipmentLine, SalesHeader."No.");
            if Index = 2 then
                WarehouseShipmentLine.SetFilter("No.", '<>%1', FirstShipmentNo);
            WarehouseShipmentLine.FindFirst();
            if Index = 1 then begin
                WarehouseShipmentLine.Validate(Quantity, ShipmentQty);
                WarehouseShipmentLine.Modify(true);
                FirstShipmentNo := WarehouseShipmentLine."No.";
            end;
            Assert.AreEqual(ShipmentQty, WarehouseShipmentLine.Quantity, 'Each warehouse shipment must cover half of the sales line.');
            WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");
            UpdateShipmentBinOnWhseShipment(WarehouseShipmentHeader, ShipmentBinCode);
            LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
            VerifyRepickLotLines(SalesLine, LotNo, PickBin, ShipmentQty, ShipmentBinCode);
            RegisterWarehouseActivity(SalesHeader."No.", "Warehouse Activity Type"::Pick);
        end;

        WarehouseShipmentLine.Reset();
        FilterWarehouseShipmentLine(WarehouseShipmentLine, SalesHeader."No.");
        Assert.RecordCount(WarehouseShipmentLine, 2);
        SalesLine.Find();
        SalesLine.CalcFields("Reserved Qty. (Base)");
        SalesLine.TestField("Reserved Qty. (Base)", ShipmentQty * 2);
    end;

    local procedure DeleteWarehouseShipment(var WarehouseShipmentHeader: Record "Warehouse Shipment Header")
    begin
        WarehouseShipmentHeader.Find();
        WarehouseShipmentHeader.Status := WarehouseShipmentHeader.Status::Open;
        WarehouseShipmentHeader.Modify();
        WarehouseShipmentHeader.Delete(true);
        Assert.IsFalse(WarehouseShipmentHeader.Find(), 'The warehouse shipment must be deleted.');
    end;

    local procedure VerifyPickTakeQtyForLot(SalesLine: Record "Sales Line"; LotNo: Code[50]; BinCode: Code[20]; ExpectedQty: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", -1, true);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.SetRange("Lot No.", LotNo);
        WarehouseActivityLine.SetRange("Bin Code", BinCode);
        WarehouseActivityLine.CalcSums("Qty. (Base)");
        Assert.AreEqual(ExpectedQty, WarehouseActivityLine."Qty. (Base)", StrSubstNo(UnexpectedPickedQtyOfLotErr, LotNo, BinCode));
    end;

    local procedure ReclassifyLotBetweenBins(ItemNo: Code[20]; LocationCode: Code[10]; FromBinCode: Code[20]; ToBinCode: Code[20]; LotNo: Code[50]; ExpirationDate: Date; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryInventory.CreateItemJournalLine(
            ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
            ItemJournalLine."Entry Type"::Transfer, ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Validate("Bin Code", FromBinCode);
        ItemJournalLine.Validate("New Location Code", LocationCode);
        ItemJournalLine.Validate("New Bin Code", ToBinCode);
        ItemJournalLine.Modify(true);
        LibraryItemTracking.CreateItemReclassJnLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNo, Quantity);
        ReservationEntry.Validate("New Lot No.", LotNo);
        ReservationEntry.Validate("New Expiration Date", ExpirationDate);
        ReservationEntry.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    [Test]
    [HandlerFunctions('ItemTrackingLinesSelectEntriesPageHandler,ItemTrackingSummaryPageHandler')]
    [Scope('OnPrem')]
    procedure LotTrackingFlowsToSecondPickAfterPartialWarehouseShipmentOfPurchaseReturn()
    var
        Item: Record Item;
        Location: Record Location;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        LotNo: array[2] of Code[50];
        LotQty: Decimal;
    begin
        // [FEATURE] [Item Tracking] [Bin] [Purchase Return]
        // [SCENARIO 651793] The remaining lot can be selected on a purchase return warehouse shipment after a partial shipment wrote the shipment bin back to the purchase line.
        Initialize();

        // [GIVEN] A FEFO warehouse location contains two lots of a lot-tracked item without lot warehouse tracking.
        LotQty := LibraryRandom.RandIntInRange(10, 20);
        CreateLocationWithTwoLotsWithoutWarehouseTracking(Location, Item, LotNo, LotQty);

        // [GIVEN] Purchase return order for both lots, released, with a warehouse shipment.
        LibraryPurchase.CreatePurchaseDocumentWithItem(
            PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::"Return Order", '', Item."No.", 2 * LotQty, Location.Code, WorkDate());
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        LibraryWarehouse.CreateWhseShipmentFromPurchaseReturnOrder(PurchaseHeader);

        // [GIVEN] The first lot is picked and posted as a partial warehouse shipment, then the remaining pick and shipment are deleted.
        FindWarehouseShipmentLineForSource(
            WarehouseShipmentLine, Database::"Purchase Line", PurchaseLine."Document Type".AsInteger(), PurchaseHeader."No.");
        PickAndPostPartialWarehouseShipmentWithLot(WarehouseShipmentLine, LotNo[1], LotQty);

        // [GIVEN] The shipment bin is copied to the purchase line and a second shipment is created for the remaining quantity.
        PurchaseLine.Find();
        PurchaseLine.TestField("Return Qty. Shipped", LotQty);
        PurchaseLine.TestField("Bin Code", Location."Shipment Bin Code");
        LibraryWarehouse.CreateWhseShipmentFromPurchaseReturnOrder(PurchaseHeader);
        FindWarehouseShipmentLineForSource(
            WarehouseShipmentLine, Database::"Purchase Line", PurchaseLine."Document Type".AsInteger(), PurchaseHeader."No.");
        WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");

        // [WHEN] Select Entries assigns the remaining lot on the warehouse shipment line and a second pick is created.
        // Before the fix the stale bin limited availability to the empty shipment bin: "You cannot select more than 0 units."
        LibraryVariableStorage.Enqueue(LotNo[2]);
        LibraryVariableStorage.Enqueue(LotQty);
        WarehouseShipmentLine.OpenItemTrackingLines();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The remaining lot is assigned to the purchase line and the quantity flows to both lines of the second pick.
        VerifySourceLineLotTracking(
            Database::"Purchase Line", PurchaseLine."Document Type".AsInteger(), PurchaseLine."Document No.", PurchaseLine."Line No.",
            LotNo[2], LotQty);
        VerifyPickTakeAndPlaceQuantity(Location.Code, PurchaseHeader."No.", LotQty);

        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ItemTrackingLinesSelectEntriesPageHandler,ItemTrackingSummaryPageHandler')]
    [Scope('OnPrem')]
    procedure LotTrackingFlowsToSecondPickAfterPartialWarehouseShipmentOfTransfer()
    var
        Location: Record Location;
        InTransitLocation: Record Location;
        Item: Record Item;
        ToLocation: Record Location;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        LotNo: array[2] of Code[50];
        LotQty: Decimal;
    begin
        // [FEATURE] [Item Tracking] [Bin] [Transfer]
        // [SCENARIO 651793] The remaining lot can be selected on a transfer warehouse shipment after a partial shipment wrote the shipment bin back to the transfer line.
        Initialize();

        // [GIVEN] A FEFO warehouse location contains two lots of a lot-tracked item without lot warehouse tracking.
        LotQty := LibraryRandom.RandIntInRange(10, 20);
        CreateLocationWithTwoLotsWithoutWarehouseTracking(Location, Item, LotNo, LotQty);

        // [GIVEN] Transfer order for both lots from the warehouse location, released, with a warehouse shipment.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(ToLocation);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);
        LibraryWarehouse.CreateTransferHeader(TransferHeader, Location.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 2 * LotQty);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);

        // [GIVEN] The first lot is picked and posted as a partial warehouse shipment, then the remaining pick and shipment are deleted.
        FindWarehouseShipmentLineForSource(
            WarehouseShipmentLine, Database::"Transfer Line", "Transfer Direction"::Outbound.AsInteger(), TransferHeader."No.");
        PickAndPostPartialWarehouseShipmentWithLot(WarehouseShipmentLine, LotNo[1], LotQty);

        // [GIVEN] The shipment bin is copied to the transfer line and a second shipment is created for the remaining quantity.
        TransferLine.Find();
        TransferLine.TestField("Quantity Shipped", LotQty);
        TransferLine.TestField("Transfer-from Bin Code", Location."Shipment Bin Code");
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentLineForSource(
            WarehouseShipmentLine, Database::"Transfer Line", "Transfer Direction"::Outbound.AsInteger(), TransferHeader."No.");
        WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");

        // [WHEN] Select Entries assigns the remaining lot on the warehouse shipment line and a second pick is created.
        // Before the fix the stale bin limited availability to the empty shipment bin: "You cannot select more than 0 units."
        LibraryVariableStorage.Enqueue(LotNo[2]);
        LibraryVariableStorage.Enqueue(LotQty);
        WarehouseShipmentLine.OpenItemTrackingLines();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [THEN] The remaining lot is assigned to the outbound transfer line and the quantity flows to both lines of the second pick.
        VerifySourceLineLotTracking(
            Database::"Transfer Line", "Transfer Direction"::Outbound.AsInteger(), TransferLine."Document No.", TransferLine."Line No.",
            LotNo[2], LotQty);
        VerifyPickTakeAndPlaceQuantity(Location.Code, TransferHeader."No.", LotQty);

        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"SCM Warehouse Pick");
        WarehouseActivityLine.DeleteAll();
        Clear(GlobalItemNo);
        LibraryVariableStorage.Clear();

        // Lazy Setup.
        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"SCM Warehouse Pick");

        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.CreateVATData();
        NoSeriesSetup();
        CreateLocationSetup();
        ItemJournalSetup();
        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"SCM Warehouse Pick");
    end;

    local procedure CreateReservedLotPick(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var ReservationEntry: Record "Reservation Entry"; var PickBin: Record Bin; var WarehouseShipmentHeader: Record "Warehouse Shipment Header")
    begin
        CreateReservedLotPick(SalesHeader, SalesLine, ReservationEntry, PickBin, WarehouseShipmentHeader, 1);
    end;

    local procedure CreateReservedLotPick(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; var ReservationEntry: Record "Reservation Entry"; var PickBin: Record Bin; var WarehouseShipmentHeader: Record "Warehouse Shipment Header"; Quantity: Decimal)
    var
        Location: Record Location;
        WarehouseEmployee: Record "Warehouse Employee";
        Zone: Record Zone;
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseReservationEntry: Record "Reservation Entry";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        Location.Validate("Use Cross-Docking", false);
        Location.Validate("Always Create Pick Line", false);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.FindZone(Zone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(PickBin, Location.Code, Zone.Code, 1);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", true);
        ItemTrackingCode.Modify(true);
        LibraryItemTracking.CreateItemWithItemTrackingCode(Item, ItemTrackingCode);

        LibraryPurchase.CreatePurchaseDocumentWithItem(
            PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, '', Item."No.", Quantity, Location.Code, WorkDate());
        LibraryItemTracking.CreatePurchOrderItemTracking(PurchaseReservationEntry, PurchaseLine, '', 'LOT001', Quantity);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        CreateAndPostWhseReceiptFromPO(PurchaseHeader);
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::"Put-away", Location.Code, PurchaseHeader."No.",
            WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.Validate("Zone Code", PickBin."Zone Code");
        WarehouseActivityLine.Validate("Bin Code", PickBin.Code);
        WarehouseActivityLine.Modify(true);
        RegisterWarehouseActivity(PurchaseHeader."No.", WarehouseActivityLine."Activity Type"::"Put-away");
        VerifyQuantityOnBin(Location.Code, PickBin.Code, Item."No.", 'LOT001', Quantity);

        CreateSalesOrderWithLotTracking(SalesHeader, SalesLine, Item."No.", Location.Code, Quantity, 'LOT001');
        LibrarySales.AutoReserveSalesLine(SalesLine);
        ReservationEntry.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", true);
        ReservationEntry.SetRange(Positive, false);
        ReservationEntry.SetRange("Reservation Status", ReservationEntry."Reservation Status"::Reservation);
        ReservationEntry.FindFirst();
        VerifyOriginalLotReservation(SalesLine, ReservationEntry);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
        VerifyRepickLotLines(SalesLine, ReservationEntry."Lot No.", PickBin, Quantity);
    end;

    local procedure DeleteUnpostedWarehouseShipment(var WarehouseShipmentHeader: Record "Warehouse Shipment Header")
    begin
        WarehouseShipmentHeader.Find();
        LibraryWarehouse.ReopenWhseShipment(WarehouseShipmentHeader);
        WarehouseShipmentHeader.Find();
        WarehouseShipmentHeader.Delete(true);
    end;

    local procedure ReturnReservedLotToPickBin(SalesLine: Record "Sales Line"; LotNo: Code[50]; PickBin: Record Bin)
    begin
        ReturnReservedLotToPickBin(SalesLine, LotNo, PickBin, 1);
    end;

    local procedure ReturnReservedLotToPickBin(SalesLine: Record "Sales Line"; LotNo: Code[50]; PickBin: Record Bin; Quantity: Decimal)
    var
        Location: Record Location;
        ShipmentBin: Record Bin;
        ReclassificationBatch: Record "Warehouse Journal Batch";
        WarehouseJournalLine: Record "Warehouse Journal Line";
        WhseItemTrackingLine: Record "Whse. Item Tracking Line";
    begin
        Location.Get(SalesLine."Location Code");
        ShipmentBin.Get(Location.Code, Location."Shipment Bin Code");
        LibraryWarehouse.CreateWarehouseJournalBatch(ReclassificationBatch, "Warehouse Journal Template Type"::Reclassification, Location.Code);
        LibraryWarehouse.CreateWhseJournalLine(
            WarehouseJournalLine, ReclassificationBatch."Journal Template Name", ReclassificationBatch.Name,
            Location.Code, ShipmentBin."Zone Code", ShipmentBin.Code, WarehouseJournalLine."Entry Type"::Movement, SalesLine."No.", Quantity);
        WarehouseJournalLine.Validate("From Zone Code", ShipmentBin."Zone Code");
        WarehouseJournalLine.Validate("From Bin Code", ShipmentBin.Code);
        WarehouseJournalLine.Validate("To Zone Code", PickBin."Zone Code");
        WarehouseJournalLine.Validate("To Bin Code", PickBin.Code);
        WarehouseJournalLine.Modify(true);
        LibraryItemTracking.CreateWhseJournalLineItemTracking(WhseItemTrackingLine, WarehouseJournalLine, '', LotNo, Quantity);
        WhseItemTrackingLine.Validate("New Lot No.", LotNo);
        WhseItemTrackingLine.Modify(true);
        LibraryWarehouse.RegisterWhseJournalLine(
            ReclassificationBatch."Journal Template Name", ReclassificationBatch.Name, Location.Code, true);
    end;

    local procedure VerifyOriginalLotReservation(SalesLine: Record "Sales Line"; OriginalReservationEntry: Record "Reservation Entry")
    var
        ReservationEntry: Record "Reservation Entry";
        SupplyReservationEntry: Record "Reservation Entry";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ReservedQty: Decimal;
    begin
        ReservedQty := Abs(OriginalReservationEntry."Quantity (Base)");
        SalesLine.Find();
        SalesLine.TestField(Quantity, ReservedQty);
        SalesLine.TestField("Quantity (Base)", ReservedQty);
        SalesLine.TestField("Quantity Shipped", 0);
        SalesLine.CalcFields("Reserved Qty. (Base)");
        SalesLine.TestField("Reserved Qty. (Base)", ReservedQty);
        ReservationEntry.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", true);
        Assert.RecordCount(ReservationEntry, 1);
        ReservationEntry.FindFirst();
        ReservationEntry.TestField("Entry No.", OriginalReservationEntry."Entry No.");
        ReservationEntry.TestField(Positive, false);
        ReservationEntry.TestField("Reservation Status", ReservationEntry."Reservation Status"::Reservation);
        ReservationEntry.TestField("Item No.", SalesLine."No.");
        ReservationEntry.TestField("Location Code", SalesLine."Location Code");
        ReservationEntry.TestField("Lot No.", 'LOT001');
        ReservationEntry.TestField("Quantity (Base)", -ReservedQty);
        SupplyReservationEntry.Get(ReservationEntry."Entry No.", true);
        SupplyReservationEntry.TestField("Reservation Status", SupplyReservationEntry."Reservation Status"::Reservation);
        SupplyReservationEntry.TestField("Source Type", Database::"Item Ledger Entry");
        SupplyReservationEntry.TestField("Item No.", SalesLine."No.");
        SupplyReservationEntry.TestField("Location Code", SalesLine."Location Code");
        SupplyReservationEntry.TestField("Lot No.", ReservationEntry."Lot No.");
        SupplyReservationEntry.TestField("Quantity (Base)", ReservedQty);

        // A warehouse bin transfer must not create new item ledger entries or replace the supply of this reservation pair.
        ItemLedgerEntry.SetRange("Item No.", SalesLine."No.");
        ItemLedgerEntry.SetRange("Location Code", SalesLine."Location Code");
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntry.TestField("Entry No.", SupplyReservationEntry."Source Ref. No.");
        ItemLedgerEntry.TestField("Entry Type", ItemLedgerEntry."Entry Type"::Purchase);
        ItemLedgerEntry.TestField(Positive, true);
        ItemLedgerEntry.TestField("Lot No.", ReservationEntry."Lot No.");
        ItemLedgerEntry.TestField(Quantity, ReservedQty);
        ItemLedgerEntry.TestField("Remaining Quantity", ReservedQty);
        ItemLedgerEntry.CalcFields("Reserved Quantity");
        ItemLedgerEntry.TestField("Reserved Quantity", ReservedQty);
    end;

    local procedure VerifyOriginalLotReservation(SalesLine: Record "Sales Line"; OriginalReservationEntry: Record "Reservation Entry"; OriginalSupplyReservationEntry: Record "Reservation Entry")
    var
        SupplyReservationEntry: Record "Reservation Entry";
    begin
        VerifyOriginalLotReservation(SalesLine, OriginalReservationEntry);
        SupplyReservationEntry.Get(OriginalReservationEntry."Entry No.", true);
        SupplyReservationEntry.TestField("Entry No.", OriginalSupplyReservationEntry."Entry No.");
        SupplyReservationEntry.TestField("Source Ref. No.", OriginalSupplyReservationEntry."Source Ref. No.");
    end;

    local procedure VerifyReservedLotPickState(SalesLine: Record "Sales Line"; ReservationEntry: Record "Reservation Entry"; PickBin: Record Bin; PickBinQty: Decimal; ShipmentBinQty: Decimal; RegisteredQty: Decimal; OutstandingQty: Decimal; GlobalPickShipQty: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        TempTrackingSpecification: Record "Tracking Specification" temporary;
        TempItemTrackingSetup: Record "Item Tracking Setup";
        BinContent: Record "Bin Content";
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
        PickableQty: Decimal;
    begin
        VerifyOriginalLotReservation(SalesLine, ReservationEntry);
        VerifyReservedLotBinQuantities(SalesLine, ReservationEntry."Lot No.", PickBin, PickBinQty, ShipmentBinQty);
        BinContent.SetRange("Location Code", SalesLine."Location Code");
        BinContent.SetRange("Bin Code", PickBin.Code);
        BinContent.SetRange("Item No.", SalesLine."No.");
        BinContent.SetRange("Lot No. Filter", ReservationEntry."Lot No.");
        if BinContent.FindSet() then
            repeat
                PickableQty += BinContent.CalcQtyAvailToPick(0);
            until BinContent.Next() = 0;
        Assert.AreEqual(PickBinQty - OutstandingQty, PickableQty, 'Unexpected physically pickable quantity after outstanding picks.');
        WarehouseActivityLine.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", -1, true);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.CalcSums("Qty. Outstanding (Base)");
        Assert.AreEqual(OutstandingQty, WarehouseActivityLine."Qty. Outstanding (Base)", 'Unexpected outstanding take quantity.');
        Assert.AreEqual(RegisteredQty, WarehouseAvailabilityMgt.CalcQtyRegisteredPick(ReservationEntry), 'Unexpected registered pick history.');
        Assert.AreEqual(
            RegisteredQty + OutstandingQty,
            WarehouseAvailabilityMgt.CalcRegisteredAndOutstandingPickQty(ReservationEntry, TempWarehouseActivityLine),
            'Registered and outstanding picks must be distinguished from current bin contents.');
        TempItemTrackingSetup."Lot No." := ReservationEntry."Lot No.";
        Assert.AreEqual(
            Abs(ReservationEntry."Quantity (Base)"), WarehouseAvailabilityMgt.CalcLineReservedQtyOnInvt(
                Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", 0,
                false, TempItemTrackingSetup, TempWarehouseActivityLine), 'The raw reservation against inventory must remain intact.');
        TempTrackingSpecification."Lot No." := ReservationEntry."Lot No.";
        Assert.AreEqual(
            GlobalPickShipQty, WarehouseAvailabilityMgt.CalcReservQtyOnPicksShipsWithItemTracking(
                TempWarehouseActivityLine, TempTrackingSpecification, SalesLine."Location Code", SalesLine."No.", SalesLine."Variant Code"),
            'Unexpected lot-specific global reserved pick/shipment credit.');
        Assert.AreEqual(
            GlobalPickShipQty, WarehouseAvailabilityMgt.CalcReservQtyOnPicksShips(
                SalesLine."Location Code", SalesLine."No.", SalesLine."Variant Code", TempWarehouseActivityLine),
            'Unexpected item-wide global reserved pick/shipment credit.');
    end;

    local procedure VerifyReservedLotBinQuantities(SalesLine: Record "Sales Line"; LotNo: Code[50]; PickBin: Record Bin; PickBinQty: Decimal; ShipmentBinQty: Decimal)
    var
        Location: Record Location;
        WarehouseEntry: Record "Warehouse Entry";
        CreatePick: Codeunit "Create Pick";
    begin
        Location.Get(SalesLine."Location Code");
        VerifyQuantityOnBin(Location.Code, PickBin.Code, SalesLine."No.", LotNo, PickBinQty);
        VerifyQuantityOnBin(Location.Code, Location."Shipment Bin Code", SalesLine."No.", LotNo, ShipmentBinQty);
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Item No.", SalesLine."No.");
        WarehouseEntry.SetRange("Lot No.", LotNo);
        WarehouseEntry.SetFilter("Bin Type Code", CreatePick.GetBinTypeFilter(1));
        WarehouseEntry.CalcSums("Qty. (Base)");
        Assert.AreEqual(ShipmentBinQty, WarehouseEntry."Qty. (Base)", 'Check all shipment bins, not only the default shipment bin.');
    end;

    local procedure VerifyNoOwnLinePickAllowance(SalesLine: Record "Sales Line"; LotNo: Code[50])
    var
        TempWarehouseActivityLine: Record "Warehouse Activity Line" temporary;
        TempItemTrackingSetup: Record "Item Tracking Setup";
        WarehouseAvailabilityMgt: Codeunit "Warehouse Availability Mgt.";
    begin
        TempItemTrackingSetup."Lot No." := LotNo;
        Assert.AreEqual(
            0, WarehouseAvailabilityMgt.CalcLineReservedQtyOnInvt(
                Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", 0,
                true, TempItemTrackingSetup, TempWarehouseActivityLine), 'A still-picked or outstanding unit must not receive a second own-line allowance.');
    end;

    local procedure VerifyRepickLotLines(SalesLine: Record "Sales Line"; LotNo: Code[50]; PickBin: Record Bin)
    begin
        VerifyRepickLotLines(SalesLine, LotNo, PickBin, 1);
    end;

    local procedure VerifyRepickLotLines(SalesLine: Record "Sales Line"; LotNo: Code[50]; PickBin: Record Bin; Quantity: Decimal)
    var
        Location: Record Location;
    begin
        Location.Get(SalesLine."Location Code");
        VerifyRepickLotLines(SalesLine, LotNo, PickBin, Quantity, Location."Shipment Bin Code");
    end;

    local procedure VerifyRepickLotLines(SalesLine: Record "Sales Line"; LotNo: Code[50]; PickBin: Record Bin; Quantity: Decimal; ShipmentBinCode: Code[20])
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", -1, true);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        Assert.RecordCount(WarehouseActivityLine, 2);
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityLine.TestField("Bin Code", PickBin.Code);
        WarehouseActivityLine.TestField("Lot No.", LotNo);
        WarehouseActivityLine.TestField(Quantity, Quantity);
        WarehouseActivityLine.TestField("Qty. (Base)", Quantity);
        WarehouseActivityLine.TestField("Qty. Outstanding (Base)", Quantity);
        WarehouseActivityLine.TestField("Qty. to Handle (Base)", Quantity);
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityLine.TestField("Bin Code", ShipmentBinCode);
        WarehouseActivityLine.TestField("Lot No.", LotNo);
        WarehouseActivityLine.TestField(Quantity, Quantity);
        WarehouseActivityLine.TestField("Qty. (Base)", Quantity);
        WarehouseActivityLine.TestField("Qty. Outstanding (Base)", Quantity);
        WarehouseActivityLine.TestField("Qty. to Handle (Base)", Quantity);
    end;

    local procedure VerifyRepickShipmentLine(SalesLine: Record "Sales Line"; WarehouseShipmentHeader: Record "Warehouse Shipment Header"; PickedQty: Decimal)
    var
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
    begin
        FilterWarehouseShipmentLine(WarehouseShipmentLine, SalesLine."Document No.");
        WarehouseShipmentLine.SetRange("No.", WarehouseShipmentHeader."No.");
        WarehouseShipmentLine.SetRange("Source Line No.", SalesLine."Line No.");
        Assert.RecordCount(WarehouseShipmentLine, 1);
        WarehouseShipmentLine.FindFirst();
        WarehouseShipmentLine.TestField(Quantity, SalesLine.Quantity);
        WarehouseShipmentLine.TestField("Qty. (Base)", SalesLine."Quantity (Base)");
        WarehouseShipmentLine.TestField("Qty. Picked", PickedQty);
        WarehouseShipmentLine.TestField("Qty. Picked (Base)", PickedQty);
        WarehouseShipmentLine.TestField("Qty. Shipped", 0);
    end;

    local procedure VerifyRegisteredPartialRepick(SalesLine: Record "Sales Line"; ReservationEntry: Record "Reservation Entry"; OriginalSupplyReservationEntry: Record "Reservation Entry"; PickBin: Record Bin; WarehouseShipmentHeader: Record "Warehouse Shipment Header"; PickedQty: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        ReservedQty: Decimal;
    begin
        ReservedQty := Abs(ReservationEntry."Quantity (Base)");
        VerifyReservedLotPickState(SalesLine, ReservationEntry, PickBin, 0, ReservedQty, ReservedQty + PickedQty, 0, ReservedQty);
        VerifyOriginalLotReservation(SalesLine, ReservationEntry, OriginalSupplyReservationEntry);
        VerifyNoOwnLinePickAllowance(SalesLine, ReservationEntry."Lot No.");
        VerifyRepickShipmentLine(SalesLine, WarehouseShipmentHeader, PickedQty);
        WarehouseActivityLine.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", -1, true);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        Assert.RecordIsEmpty(WarehouseActivityLine);
    end;

    local procedure UpdateInventoryInPickBinWithLotAndExpirationWithoutWarehouseTracking(Item: Record Item; LocationCode: Code[10]; Quantity: Decimal; LotNo: Code[50]; ExpirationDate: Date)
    var
        Zone: Record Zone;
        Bin: Record Bin;
        WarehouseJournalLine: Record "Warehouse Journal Line";
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        EnsureGeneralPostingSetupForItem(Item);
        LibraryWarehouse.FindZone(Zone, LocationCode, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, LocationCode, Zone.Code, 1);
        LibraryWarehouse.WarehouseJournalSetup(LocationCode, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name,
          LocationCode, Zone.Code, Bin.Code,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", Quantity);
        LibraryWarehouse.RegisterWhseJournalLine(
          WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name, LocationCode, true);
        LibraryWarehouse.CalculateWhseAdjustment(Item, ItemJournalBatch);

        ItemJournalLine.SetRange("Journal Template Name", ItemJournalBatch."Journal Template Name");
        ItemJournalLine.SetRange("Journal Batch Name", ItemJournalBatch.Name);
        ItemJournalLine.FindFirst();
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNo, Quantity);
        ReservationEntry.Validate("Expiration Date", ExpirationDate);
        ReservationEntry.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure VerifySalesLineLotTracking(SalesLine: Record "Sales Line"; LotNo: Code[50]; Quantity: Decimal)
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        ReservationEntry.SetSourceFilter(
            Database::"Sales Line", SalesLine."Document Type".AsInteger(), SalesLine."Document No.", SalesLine."Line No.", true);
        ReservationEntry.SetRange("Lot No.", LotNo);
        ReservationEntry.FindFirst();
        ReservationEntry.TestField("Quantity (Base)", -Quantity);
    end;

    local procedure CreateItemJournalLineWithLocationQtyAndUoM(var ItemJournalLine: Record "Item Journal Line"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; UoM: Code[10])
    begin
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, LocationCode, '', Quantity);
        ItemJournalLine.Validate("Unit of Measure Code", UoM);
        ItemJournalLine.Modify(true);
    end;

    local procedure CreateInvtPutPickFromSalesDoc(var WarehouseActivityHeader: Record "Warehouse Activity Header"; SalesHeader: Record "Sales Header"; SourceDocument: Enum "Warehouse Request Source Document")
    begin
        LibraryWarehouse.CreateInvtPutPickSalesOrder(SalesHeader);
        FindWhseActivityHeaderBySourceDocAndNo(WarehouseActivityHeader, SourceDocument, SalesHeader."No.");
    end;

    local procedure CreateInvtPutPickFromPurchDoc(var WarehouseActivityHeader: Record "Warehouse Activity Header"; PurchaseHeader: Record "Purchase Header"; SourceDocument: Enum "Warehouse Request Source Document")
    begin
        LibraryWarehouse.CreateInvtPutPickPurchaseOrder(PurchaseHeader);
        FindWhseActivityHeaderBySourceDocAndNo(WarehouseActivityHeader, SourceDocument, PurchaseHeader."No.");
    end;

    local procedure CreateInvtPutPickFromTrasferOrder(var WarehouseActivityHeader: Record "Warehouse Activity Header"; SourceNo: Code[20]; SourceDocument: Enum "Warehouse Request Source Document"; PutAway: Boolean; Pick: Boolean)
    begin
        LibraryWarehouse.CreateInvtPutPickMovement(SourceDocument, SourceNo, PutAway, Pick, false);
        FindWhseActivityHeaderBySourceDocAndNo(WarehouseActivityHeader, SourceDocument, SourceNo);
    end;

    local procedure CreateTransferOrderWithItemLocationQtyAndUoM(var TransferHeader: Record "Transfer Header"; ItemNo: Code[20]; FromLocationCode: Code[10]; ToLocationCode: Code[10]; InTransitLocationCode: Code[10]; Quantity: Decimal; UoM: Code[10])
    var
        TransferLine: Record "Transfer Line";
    begin
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocationCode, ToLocationCode, InTransitLocationCode);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, ItemNo, Quantity);
        TransferLine.Validate("Unit of Measure Code", UoM);
        TransferLine.Modify(true);
        TransferLine.TestField(Quantity, 1);
        TransferLine.TestField("Quantity (Base)", 3);
    end;

    local procedure CreateTransferLocationsWithRequirePickPutAway(var FromLocationCode: Code[10]; var ToLocationCode: Code[10]; var InTransitLocation: Code[10])
    var
        Location: Record Location;
    begin
        FromLocationCode := CreateLocationWithRequirePickPutAway(true, false);
        ToLocationCode := CreateLocationWithRequirePickPutAway(false, true);
        LibraryWarehouse.CreateInTransitLocation(Location);
        InTransitLocation := Location.Code;
    end;

    local procedure CreateItemWithUoM(var ItemNo: Code[20]; var UoM: Code[10]; QtyPerBaseUoM: Integer)
    var
        Item: Record Item;
        UnitOfMeasure: Record "Unit of Measure";
        ItemUnitOfMeasure: Record "Item Unit of Measure";
    begin
        LibraryInventory.CreateItem(Item);
        ItemNo := Item."No.";

        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        UoM := UnitOfMeasure.Code;
        LibraryInventory.CreateItemUnitOfMeasure(ItemUnitOfMeasure, ItemNo, UoM, QtyPerBaseUoM);
    end;

    local procedure CreateSalesDocWithItemLocationQtyAndUoM(var SalesHeader: Record "Sales Header"; DocType: Enum "Sales Document Type"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; UoM: Code[10])
    var
        SalesLine: Record "Sales Line";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, DocType, LibrarySales.CreateCustomerNo());
        LibrarySales.CreateSimpleItemSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item);
        SalesLine.Validate("No.", ItemNo);
        SalesLine.Validate("Location Code", LocationCode);
        SalesLine.Validate(Quantity, Quantity);
        SalesLine.Validate("Unit of Measure Code", UoM);
        SalesLine.Modify(true);
    end;

    local procedure CreatePurchaseDocWithItemLocationQtyAndUoM(var PurchaseHeader: Record "Purchase Header"; DocType: Enum "Purchase Document Type"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; UoM: Code[10])
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, DocType, LibraryPurchase.CreateVendorNo());
        LibraryPurchase.CreatePurchaseLineSimple(PurchaseLine, PurchaseHeader);
        PurchaseLine.Validate(Type, PurchaseLine.Type::Item);
        PurchaseLine.Validate("No.", ItemNo);
        PurchaseLine.Validate("Location Code", LocationCode);
        PurchaseLine.Validate(Quantity, Quantity);
        PurchaseLine.Validate("Unit of Measure Code", UoM);
        PurchaseLine.Modify(true);
    end;

    local procedure CutPasteBinTypes(var ToBinType: Record "Bin Type"; var FromBinType: Record "Bin Type")
    begin
        ToBinType.DeleteAll();
        if FromBinType.FindSet() then
            repeat
                ToBinType := FromBinType;
                FromBinType.Delete();
                ToBinType.Insert();
            until FromBinType.Next() = 0;
    end;

    local procedure NoSeriesSetup()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        SalesSetup: Record "Sales & Receivables Setup";
        WarehouseSetup: Record "Warehouse Setup";
    begin
        LibraryWarehouse.NoSeriesSetup(WarehouseSetup);

        SalesSetup.Get();
        SalesSetup.Validate("Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        SalesSetup.Validate("Posted Shipment Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        SalesSetup.Modify(true);

        PurchasesPayablesSetup.Get();
        PurchasesPayablesSetup.Validate("Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        PurchasesPayablesSetup.Validate("Posted Receipt Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        PurchasesPayablesSetup.Modify(true);
    end;

    local procedure ItemJournalSetup()
    begin
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Item, ItemJournalTemplate.Name);
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplatePhysInvt, ItemJournalTemplatePhysInvt.Type::"Phys. Inventory");
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatchPhysInvt, ItemJournalTemplatePhysInvt.Type::"Phys. Inventory", ItemJournalTemplatePhysInvt.Name);
        ItemJournalBatch.Validate("No. Series", LibraryUtility.GetGlobalNoSeriesCode());
        ItemJournalBatch.Modify(true);
    end;

    local procedure CreateLocationSetup()
    var
        WarehouseEmployee: Record "Warehouse Employee";
    begin
        WarehouseEmployee.DeleteAll(true);
        CreateFullWarehouseSetup(LocationWhite);  // Location: White.
        LibraryWarehouse.CreateLocationWMS(LocationBlue, false, false, false, false, false);  // Location: Blue.
        LibraryWarehouse.CreateLocationWMS(LocationYellow, false, false, true, false, true);  // Location: Yellow. Require Shipment TRUE and Require Pick TRUE.
        LibraryWarehouse.CreateLocationWMS(LocationOrange, true, true, true, true, true);  // Location: Orange. Bin Mandatory True.
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationWhite.Code, true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, LocationOrange.Code, false);

        LibraryWarehouse.CreateNumberOfBins(LocationOrange.Code, '', '', LibraryRandom.RandInt(5) + 3, false);  // Value Required.
    end;

    local procedure CreateLocationNotRequirePick(var Location: Record Location)
    var
        WarehouseEmployee: Record "Warehouse Employee";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Bin Mandatory", true);
        Location.Validate("Require Receive", true);
        Location.Validate("Require Shipment", true);
        Location.Validate("Require Pick", false);
        Location.Validate("Prod. Output Whse. Handling", "Prod. Output Whse. Handling"::"Inventory Put-away");
        Location.Validate("Prod. Consump. Whse. Handling", "Prod. Consump. Whse. Handling"::"Warehouse Pick (mandatory)");
        Location.Modify(true);

        Location.Validate("Open Shop Floor Bin Code", CreateBinCode(Location.Code));
        Location.Validate("To-Production Bin Code", CreateBinCode(Location.Code));
        Location.Validate("From-Production Bin Code", CreateBinCode(Location.Code));
        Location.Validate("Receipt Bin Code", CreateBinCode(Location.Code));
        Location.Validate("Shipment Bin Code", CreateBinCode(Location.Code));

        Location.Modify(true);

        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
    end;

    local procedure CreateLocationWithRequirePickPutAway(RequirePick: Boolean; RequirePutAway: Boolean): Code[10]
    var
        Location: Record Location;
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Validate("Require Pick", RequirePick);
        Location.Validate("Require Put-away", RequirePutAway);
        if RequirePutAway then
            Location.Validate("Always Create Put-away Line", true);
        Location.Modify(true);
        exit(Location.Code);
    end;

    local procedure CreateBinCode(LocationCode: Code[10]): Code[20]
    var
        Bin: Record Bin;
    begin
        LibraryWarehouse.CreateBin(Bin, LocationCode, LibraryUtility.GenerateGUID(), '', '');
        exit(Bin.Code);
    end;

    [Normal]
    local procedure CreateFullWarehouseSetup(var Location: Record Location)
    begin
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);  // Value used for number of bin per zone.
    end;

    local procedure UpdateQtyToHandleBaseInWhseActivityLine(ActivityType: Enum "Warehouse Activity Type"; WarehouseActivityHeaderNo: Code[20]; Quantity: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        FindWhseActivityLineByActivityHeader(WarehouseActivityLine, ActivityType, WarehouseActivityHeaderNo);
        WarehouseActivityLine.Validate("Qty. to Handle (Base)", Quantity);
        WarehouseActivityLine.Modify(true);
    end;

    local procedure UpdateQtyToHandleInWhseActivityLine(WarehouseActivityHeaderType: Enum "Warehouse Activity Type"; WarehouseActivityHeaderNo: Code[20]; Quantity: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        FindWhseActivityLineByActivityHeader(WarehouseActivityLine, WarehouseActivityHeaderType, WarehouseActivityHeaderNo);
        WarehouseActivityLine.Validate("Qty. to Handle", Quantity);
        WarehouseActivityLine.Modify(true);
    end;

    local procedure UpdateLocationForAlwaysCreatePickLine(var Location: Record Location; AlwaysCreatePickLine: Boolean)
    begin
        Location.Validate("Always Create Pick Line", AlwaysCreatePickLine);
        Location.Modify(true);
    end;

    local procedure UpdateInventoryUsingWhseAdjustmentPerZone(Item: Record Item; LocationCode: Code[10]; ZoneCode: Code[10]; BinCode: Code[20]; Quantity: Decimal)
    var
        WarehouseJournalLine: Record "Warehouse Journal Line";
    begin
        LibraryWarehouse.WarehouseJournalSetup(LocationCode, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name, LocationCode, ZoneCode, BinCode,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", Quantity);
        CalculateAndPostWhseAdjustment(Item, LocationCode);
    end;

    local procedure CreateItemAndUpdateInventoryWithZone(var Item: Record Item; var Zone: Record Zone; var Bin: Record Bin; Quantity: Decimal)
    begin
        LibraryInventory.CreateItem(Item);
        FindZone(Zone, LocationWhite.Code);
        LibraryWarehouse.FindBin(Bin, LocationWhite.Code, Zone.Code, 2);  // Find Bin of Index 2 in the Zone.
        UpdateInventoryUsingWhseAdjustmentPerZone(Item, LocationWhite.Code, Zone.Code, Bin.Code, Quantity);  // For large Quantity.
    end;

    local procedure UpdateInventoryUsingWhseJournalWithUoM(Item: Record Item; LocationCode: Code[10]; UnitOfMeasureCode: Code[10]; Quantity: Decimal)
    var
        Zone: Record Zone;
        Bin: Record Bin;
        WarehouseJournalLine: Record "Warehouse Journal Line";
    begin
        LibraryWarehouse.FindZone(Zone, LocationCode, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, LocationCode, Zone.Code, 1);
        LibraryWarehouse.WarehouseJournalSetup(LocationCode, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name,
          LocationCode, Zone.Code, Bin.Code,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", Quantity);
        WarehouseJournalLine.Validate("Unit of Measure Code", UnitOfMeasureCode);
        WarehouseJournalLine.Modify(true);
        CalculateAndPostWhseAdjustment(Item, LocationCode);
    end;

    local procedure CreateATOItemWithComponent(var AsmItem: Record Item; var CompItem: Record Item; QuantityPer: Decimal)
    var
        BOMComponent: Record "BOM Component";
    begin
        LibraryInventory.CreateItem(AsmItem);
        AsmItem.Validate("Replenishment System", AsmItem."Replenishment System"::Assembly);
        AsmItem.Validate("Assembly Policy", AsmItem."Assembly Policy"::"Assemble-to-Order");
        AsmItem.Modify(true);
        LibraryInventory.CreateItem(CompItem);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AsmItem."No.", BOMComponent.Type::Item, CompItem."No.",
          QuantityPer, CompItem."Base Unit of Measure");
    end;

    local procedure CreateEmptyTransferLine(TransferHeader: Record "Transfer Header")
    var
        TransferLine: Record "Transfer Line";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(TransferLine);
        TransferLine.Validate("Document No.", TransferHeader."No.");
        TransferLine.Validate("Line No.", LibraryUtility.GetNewLineNo(RecRef, TransferLine.FieldNo("Line No.")));
        TransferLine.Validate(Description, LibraryUtility.GenerateGUID());
        TransferLine.Insert(true);
    end;

    local procedure CreatePurchaseOrder(var PurchaseHeader: Record "Purchase Header"; LocationCode: Code[10]; ItemNo: Code[20]; Quantity: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
    begin
        LibraryPurchase.CreatePurchaseDocumentWithItem(
          PurchaseHeader, PurchaseLine, PurchaseHeader."Document Type"::Order, '', ItemNo, Quantity, LocationCode, 0D);
    end;

    local procedure CreateAndReleasePurchaseOrder(var PurchaseHeader: Record "Purchase Header"; LocationCode: Code[10]; ItemNo: Code[20]; Quantity: Decimal)
    begin
        CreatePurchaseOrder(PurchaseHeader, LocationCode, ItemNo, Quantity);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
    end;

    local procedure CreateAndPostWhseReceiptFromPO(var PurchaseHeader: Record "Purchase Header")
    var
        WarehouseReceiptLine: Record "Warehouse Receipt Line";
    begin
        LibraryWarehouse.CreateWhseReceiptFromPO(PurchaseHeader);
        PostWarehouseReceipt(WarehouseReceiptLine."Source Document"::"Purchase Order", PurchaseHeader."No.");
    end;

    local procedure CreateAndPostPurchaseOrder(ItemNo: Code[20]; Quantity: Decimal)
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        CreatePurchaseOrder(PurchaseHeader, '', ItemNo, Quantity);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
    end;

    local procedure CreatePutAwayForPurchaseOrder(LocationCode: Code[10]; ItemNo: Code[20]; Quantity: Decimal)
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        CreateAndReleasePurchaseOrder(PurchaseHeader, LocationCode, ItemNo, Quantity);
        CreateAndPostWhseReceiptFromPO(PurchaseHeader);
    end;

    local procedure CreateSalesOrder(var SalesHeader: Record "Sales Header"; LocationCode: Code[10]; ItemNo: Code[20]; Quantity: Decimal)
    begin
        // Random values used are not important for test.
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, '');
        CreateSalesLine(SalesHeader, ItemNo, LocationCode, Quantity)
    end;

    local procedure CreateSalesLine(SalesHeader: Record "Sales Header"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    var
        SalesLine: Record "Sales Line";
    begin
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, Quantity);
        SalesLine.Validate("Location Code", LocationCode);
        SalesLine.Modify(true);
    end;

    local procedure CreateReleaseAndReserveSalesOrder(var SalesHeader: Record "Sales Header"; LocationCode: Code[10]; ItemNo: Code[20]; Quantity: Decimal; Reserve: Boolean)
    begin
        CreateSalesOrder(SalesHeader, LocationCode, ItemNo, Quantity);
        if Reserve then
            ReserveFromSalesOrder(SalesHeader."No.");
        LibrarySales.ReleaseSalesDocument(SalesHeader);
    end;

    local procedure CreateTransferOrderWithEmptyLine(var TransferHeader: Record "Transfer Header"; FromLocationCode: Code[10]; ToLocationCode: Code[10]; InTransitLocationCode: Code[10]; ItemNo: Code[20]; Quantity: Decimal)
    var
        TransferLine: Record "Transfer Line";
    begin
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocationCode, ToLocationCode, InTransitLocationCode);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, ItemNo, Quantity);
        CreateEmptyTransferLine(TransferHeader);
    end;

    local procedure CreateRefreshedProductionOrder(var ProductionOrder: Record "Production Order"; Location: Record Location)
    var
        ParentItem: Record Item;
        ChildItem: Record Item;
        ProductionBOMHeader: Record "Production BOM Header";
        Quantity: Decimal;
    begin
        LibraryInventory.CreateItem(ParentItem);
        LibraryInventory.CreateItem(ChildItem);
        Quantity := LibraryRandom.RandInt(10);
        UpdateItemInventory(ChildItem."No.", Location.Code, Location."Receipt Bin Code", Quantity);

        LibraryManufacturing.CreateCertifiedProductionBOM(ProductionBOMHeader, ChildItem."No.", Quantity);
        ParentItem.Validate("Production BOM No.", ProductionBOMHeader."No.");
        ParentItem.Modify(true);
        CreateAndRefreshProdOrder(ProductionOrder, ProductionOrder."Source Type"::Item, ParentItem."No.", Location.Code, Quantity);
    end;

    local procedure CreateAndRefreshProdOrder(var ProductionOrder: Record "Production Order"; SourceType: Enum "Prod. Order Source Type"; SourceNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    begin
        CreateProdOrder(ProductionOrder, ProductionOrder.Status::Released, SourceType, SourceNo, LocationCode, Quantity);
        LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, true, true, true, false);
    end;

    local procedure CreateProdOrder(var ProductionOrder: Record "Production Order"; Status: Enum "Production Order Status"; SourceType: Enum "Prod. Order Source Type"; SourceNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    begin
        LibraryManufacturing.CreateProductionOrder(ProductionOrder, Status, SourceType, SourceNo, Quantity);
        ProductionOrder.Validate("Location Code", LocationCode);
        ProductionOrder.Modify(true);
    end;

    local procedure GetQtyRoundingPrecision(): Decimal
    var
        UnitOfMeasureManagement: Codeunit "Unit of Measure Management";
    begin
        exit(UnitOfMeasureManagement.QtyRndPrecision());
    end;

    local procedure FindWhseActivityHeaderBySourceDocAndNo(var WarehouseActivityHeader: Record "Warehouse Activity Header"; SourceDoc: Enum "Warehouse Request Source Document"; SourceNo: Code[20])
    begin
        WarehouseActivityHeader.SetRange("Source Document", SourceDoc);
        WarehouseActivityHeader.SetRange("Source No.", SourceNo);
        WarehouseActivityHeader.FindFirst();
    end;

    local procedure FindWhseActivityLineByActivityHeader(var WarehouseActivityLine: Record "Warehouse Activity Line"; WarehouseActivityHeaderType: Enum "Warehouse Activity Type"; WarehouseActivityHeaderNo: Code[20])
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeaderType);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeaderNo);
        WarehouseActivityLine.FindFirst();
    end;

    local procedure FindTransferHeaderByFromToLocation(var TransferHeader: Record "Transfer Header"; FromLocationCode: Code[10]; ToLocationCode: Code[10])
    begin
        TransferHeader.SetRange("Transfer-from Code", FromLocationCode);
        TransferHeader.SetRange("Transfer-to Code", ToLocationCode);
        TransferHeader.FindFirst();
    end;

    local procedure FilterOnWhseActivityLine(SourceNo: Code[20]; ActionType: Enum "Warehouse Action Type")
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.SetRange("Action Type", ActionType);
        WarehouseActivityLine.FindFirst();
    end;

    local procedure FindAssemblyToOrderNo(ItemNo: Code[20]): Code[20]
    var
        AssemblyHeader: Record "Assembly Header";
    begin
        AssemblyHeader.SetRange("Item No.", ItemNo);
        AssemblyHeader.FindFirst();
        exit(AssemblyHeader."No.");
    end;

    local procedure FindWhseActivityLine(var WarehouseActivityLine: Record "Warehouse Activity Line"; ActivityType: Enum "Warehouse Activity Type"; ActionType: Enum "Warehouse Action Type"; LocationCode: Code[10]; SourceNo: Code[20])
    begin
        WarehouseActivityLine.SetRange("Activity Type", ActivityType);
        WarehouseActivityLine.SetRange("Location Code", LocationCode);
        WarehouseActivityLine.SetRange("No.", FindWarehouseActivityNo(SourceNo, ActivityType));
        WarehouseActivityLine.SetRange("Action Type", ActionType);
        WarehouseActivityLine.FindSet();
    end;

    local procedure ReserveFromSalesOrder(No: Code[20])
    var
        SalesOrder: TestPage "Sales Order";
    begin
        SalesOrder.OpenEdit();
        SalesOrder.FILTER.SetFilter("No.", No);
        SalesOrder.SalesLines.Reserve.Invoke();  // Open Page - Reservation on ReservationPageHandler.
        SalesOrder.Close();
    end;

    local procedure ShowAssemblyLinesSalesOrder(SalesHeader: Record "Sales Header")
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        SalesLine.ShowAsmToOrderLines();
    end;

    local procedure FilterWarehouseShipmentLine(var WarehouseShipmentLine: Record "Warehouse Shipment Line"; SourceNo: Code[20])
    begin
        WarehouseShipmentLine.SetRange("Source Document", WarehouseShipmentLine."Source Document"::"Sales Order");
        WarehouseShipmentLine.SetRange("Source No.", SourceNo);
        WarehouseShipmentLine.SetRange("Source Type", DATABASE::"Sales Line");
    end;

    local procedure FindWarehouseShipmentHeader(var WarehouseShipmentHeader: Record "Warehouse Shipment Header"; SourceNo: Code[20])
    var
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
    begin
        FilterWarehouseShipmentLine(WarehouseShipmentLine, SourceNo);
        WarehouseShipmentLine.FindFirst();
        WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");
    end;

    local procedure PostWarehouseReceipt(SourceDocument: Enum "Warehouse Activity Source Document"; SourceNo: Code[20])
    var
        WarehouseReceiptHeader: Record "Warehouse Receipt Header";
    begin
        WarehouseReceiptHeader.Get(FindWarehouseReceiptNo(SourceDocument, SourceNo));
        LibraryWarehouse.PostWhseReceipt(WarehouseReceiptHeader);
    end;

    local procedure FindWarehouseActivityNo(SourceNo: Code[20]; ActivityType: Enum "Warehouse Activity Type"): Code[20]
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.SetRange("Activity Type", ActivityType);
        WarehouseActivityLine.FindFirst();
        exit(WarehouseActivityLine."No.");
    end;

    local procedure FindWarehouseReceiptNo(SourceDocument: Enum "Warehouse Activity Source Document"; SourceNo: Code[20]): Code[20]
    var
        WarehouseReceiptLine: Record "Warehouse Receipt Line";
    begin
        WarehouseReceiptLine.SetRange("Source Document", SourceDocument);
        WarehouseReceiptLine.SetRange("Source No.", SourceNo);
        WarehouseReceiptLine.FindFirst();
        exit(WarehouseReceiptLine."No.");
    end;

    local procedure FindZone(var Zone: Record Zone; LocationCode: Code[10])
    begin
        Zone.SetRange("Location Code", LocationCode);
        Zone.FindFirst();
    end;

    local procedure UpdateQuantityToHandleOnActivityLine(var WarehouseActivityLine: Record "Warehouse Activity Line"; SourceNo: Code[20]; LocationCode: Code[10]; QtyToHandle: Decimal)
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Location Code", LocationCode);
        WarehouseActivityLine.SetRange("No.", FindWarehouseActivityNo(SourceNo, WarehouseActivityLine."Activity Type"::Pick));
        WarehouseActivityLine.FindSet();
        repeat
            WarehouseActivityLine.Validate("Qty. to Handle", QtyToHandle);
            WarehouseActivityLine.Modify(true);
        until WarehouseActivityLine.Next() = 0;
    end;

    local procedure UpdateItemInventory(ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryInventory.CreateItemJournalLine(
          ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
          ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Validate("Bin Code", BinCode);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure UpdateItemForPhysicalInventoryCountingPeriod(var Item: Record Item)
    var
        PhysInvtCountingPeriod: Record "Phys. Invt. Counting Period";
    begin
        LibraryInventory.CreatePhysicalInventoryCountingPeriod(PhysInvtCountingPeriod);
        Item.Validate("Phys Invt Counting Period Code", PhysInvtCountingPeriod.Code);
        Item.Modify(true);
    end;

    local procedure CalculateAndPostWhseAdjustment(Item: Record Item; LocationCode: Code[10])
    begin
        LibraryWarehouse.RegisterWhseJournalLine(
          WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name, LocationCode, true);
        LibraryWarehouse.CalculateWhseAdjustment(Item, ItemJournalBatch);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure UpdateInventoryInPickBin(Item: Record Item; LocationCode: Code[10]; Quantity: Decimal)
    var
        Zone: Record Zone;
        Bin: Record Bin;
        WarehouseJournalLine: Record "Warehouse Journal Line";
    begin
        EnsureGeneralPostingSetupForItem(Item);
        LibraryWarehouse.FindZone(Zone, LocationCode, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, LocationCode, Zone.Code, 1);
        LibraryWarehouse.WarehouseJournalSetup(LocationCode, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name,
          LocationCode, Zone.Code, Bin.Code,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", Quantity);
        CalculateAndPostWhseAdjustment(Item, LocationCode);
    end;

    local procedure UpdateInventoryInPickBinWithLotAndExpiration(Item: Record Item; LocationCode: Code[10]; Quantity: Decimal; LotNo: Code[50]; ExpirationDate: Date)
    var
        Zone: Record Zone;
        Bin: Record Bin;
        WarehouseJournalLine: Record "Warehouse Journal Line";
    begin
        EnsureGeneralPostingSetupForItem(Item);
        LibraryWarehouse.FindZone(Zone, LocationCode, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin, LocationCode, Zone.Code, 1);
        LibraryWarehouse.WarehouseJournalSetup(LocationCode, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name,
          LocationCode, Zone.Code, Bin.Code,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", Quantity);

        // Assign the lot and expiration date to the warehouse journal line so the adjustment creates lot-tracked inventory.
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(ExpirationDate);
        LibraryVariableStorage.Enqueue(Quantity);
        WarehouseJournalLine.OpenItemTrackingLines();

        CalculateAndPostWhseAdjustment(Item, LocationCode);
    end;

    local procedure CreateFEFOLocationWithoutBreakbulkAndFirstLotInTwoUnitsOfMeasure(var Location: Record Location; var Item: Record Item; var LargeItemUnitOfMeasure: Record "Item Unit of Measure"; var FirstLotNo: Code[50]; var SecondLotNo: Code[50])
    var
        WarehouseEmployee: Record "Warehouse Employee";
        ItemTrackingCode: Record "Item Tracking Code";
        SmallItemUnitOfMeasure: Record "Item Unit of Measure";
        PickZone: Record Zone;
        Bin: array[3] of Record Bin;
    begin
        LibraryWarehouse.CreateFullWMSLocation(Location, 3);
        Location.Validate("Pick According to FEFO", true);
        Location.Validate("Allow Breakbulk", false);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        LibraryWarehouse.FindZone(PickZone, Location.Code, LibraryWarehouse.SelectBinType(false, false, true, true), false);
        LibraryWarehouse.FindBin(Bin[1], Location.Code, PickZone.Code, 1);
        LibraryWarehouse.FindBin(Bin[2], Location.Code, PickZone.Code, 2);
        LibraryWarehouse.FindBin(Bin[3], Location.Code, PickZone.Code, 3);

        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);
        LibraryInventory.CreateItemUnitOfMeasureCode(LargeItemUnitOfMeasure, Item."No.", 10);
        LibraryInventory.CreateItemUnitOfMeasureCode(SmallItemUnitOfMeasure, Item."No.", 4);
        EnsureGeneralPostingSetupForItem(Item);

        FirstLotNo := LibraryUtility.GenerateGUID();
        SecondLotNo := LibraryUtility.GenerateGUID();
        LibraryWarehouse.WarehouseJournalSetup(Location.Code, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        CreateWhseJournalLineWithUoMLotAndExpiration(Bin[1], Item."No.", LargeItemUnitOfMeasure, 2, FirstLotNo, CalcDate('<1Y>', WorkDate()));
        CreateWhseJournalLineWithUoMLotAndExpiration(Bin[2], Item."No.", SmallItemUnitOfMeasure, 1, FirstLotNo, CalcDate('<1Y>', WorkDate()));
        CreateWhseJournalLineWithUoMLotAndExpiration(Bin[3], Item."No.", LargeItemUnitOfMeasure, 3, SecondLotNo, CalcDate('<2Y>', WorkDate()));
        CalculateAndPostWhseAdjustment(Item, Location.Code);
    end;

    local procedure CreateWhseJournalLineWithUoMLotAndExpiration(Bin: Record Bin; ItemNo: Code[20]; ItemUnitOfMeasure: Record "Item Unit of Measure"; Quantity: Decimal; LotNo: Code[50]; ExpirationDate: Date)
    var
        WarehouseJournalLine: Record "Warehouse Journal Line";
    begin
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name,
          Bin."Location Code", Bin."Zone Code", Bin.Code,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        WarehouseJournalLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        WarehouseJournalLine.Validate(Quantity, Quantity);
        WarehouseJournalLine.Modify(true);

        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(ExpirationDate);
        LibraryVariableStorage.Enqueue(Quantity * ItemUnitOfMeasure."Qty. per Unit of Measure");
        WarehouseJournalLine.OpenItemTrackingLines();
    end;

    local procedure CreateLocationWithTwoLotsWithoutWarehouseTracking(var Location: Record Location; var Item: Record Item; var LotNo: array[2] of Code[50]; LotQty: Decimal)
    var
        ItemTrackingCode: Record "Item Tracking Code";
        WarehouseEmployee: Record "Warehouse Employee";
    begin
        LibraryWarehouse.CreateFullWMSLocation(Location, 2);
        Location.Validate("Pick According to FEFO", true);
        Location.Modify(true);
        LibraryWarehouse.CreateWarehouseEmployee(WarehouseEmployee, Location.Code, false);
        CreateItemWithLotTrackingAndExpirationDate(Item, ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", false);
        ItemTrackingCode.Modify(true);
        LotNo[1] := LibraryUtility.GenerateGUID();
        LotNo[2] := LibraryUtility.GenerateGUID();
        UpdateInventoryInPickBinWithLotAndExpirationWithoutWarehouseTracking(Item, Location.Code, LotQty, LotNo[1], CalcDate('<+5D>', WorkDate()));
        UpdateInventoryInPickBinWithLotAndExpirationWithoutWarehouseTracking(Item, Location.Code, LotQty, LotNo[2], CalcDate('<+15D>', WorkDate()));
    end;

    local procedure PickAndPostPartialWarehouseShipmentWithLot(WarehouseShipmentLine: Record "Warehouse Shipment Line"; LotNo: Code[50]; LotQty: Decimal)
    var
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");
        LibraryVariableStorage.Enqueue(LotNo);
        LibraryVariableStorage.Enqueue(LotQty);
        WarehouseShipmentLine.OpenItemTrackingLines();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        FindWarehouseActivityHeader(
            WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, WarehouseShipmentLine."Location Code", WarehouseShipmentLine."Source No.");
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeader.Type);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        WarehouseActivityLine.FindSet();
        repeat
            WarehouseActivityLine.Validate("Qty. to Handle", LotQty);
            WarehouseActivityLine.Modify(true);
        until WarehouseActivityLine.Next() = 0;
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);

        WarehouseActivityHeader.Find();
        WarehouseActivityHeader.Delete(true);
        WarehouseShipmentHeader.Get(WarehouseShipmentHeader."No.");
        LibraryWarehouse.ReopenWhseShipment(WarehouseShipmentHeader);
        WarehouseShipmentHeader.Get(WarehouseShipmentHeader."No.");
        WarehouseShipmentHeader.Delete(true);
    end;

    local procedure FindWarehouseShipmentLineForSource(var WarehouseShipmentLine: Record "Warehouse Shipment Line"; SourceType: Integer; SourceSubtype: Integer; SourceNo: Code[20])
    begin
        WarehouseShipmentLine.Reset();
        WarehouseShipmentLine.SetRange("Source Type", SourceType);
        WarehouseShipmentLine.SetRange("Source Subtype", SourceSubtype);
        WarehouseShipmentLine.SetRange("Source No.", SourceNo);
        WarehouseShipmentLine.FindFirst();
    end;

    local procedure VerifySourceLineLotTracking(SourceType: Integer; SourceSubtype: Integer; SourceID: Code[20]; SourceRefNo: Integer; LotNo: Code[50]; Quantity: Decimal)
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        ReservationEntry.SetSourceFilter(SourceType, SourceSubtype, SourceID, SourceRefNo, true);
        ReservationEntry.SetRange("Lot No.", LotNo);
        ReservationEntry.FindFirst();
        ReservationEntry.TestField("Quantity (Base)", -Quantity);
    end;

    local procedure VerifyPickTakeAndPlaceQuantity(LocationCode: Code[10]; SourceNo: Code[20]; Quantity: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, LocationCode, SourceNo, WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.TestField(Quantity, Quantity);
        FindWarehouseActivityLine(
            WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, LocationCode, SourceNo, WarehouseActivityLine."Action Type"::Place);
        WarehouseActivityLine.TestField(Quantity, Quantity);
    end;

    local procedure EnsureGeneralPostingSetupForItem(Item: Record Item)
    var
        GeneralPostingSetup: Record "General Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
    begin
        // The whse adjustment posts with a blank Gen. Bus. Posting Group, so the ('', Item Gen. Prod. Posting Group)
        // combination must exist with inventory accounts even though the item picked a group from a "full" setup that
        // used a non-blank Gen. Bus. Posting Group.
        if not GeneralPostingSetup.Get('', Item."Gen. Prod. Posting Group") then begin
            GeneralPostingSetup.Init();
            GeneralPostingSetup.Validate("Gen. Bus. Posting Group", '');
            GeneralPostingSetup.Validate("Gen. Prod. Posting Group", Item."Gen. Prod. Posting Group");
            GeneralPostingSetup.Insert(true);
        end;
        LibraryERM.SetGeneralPostingSetupInvtAccounts(GeneralPostingSetup);
        GeneralPostingSetup.Modify(true);
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ItemTrackingLinesSelectEntriesPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    begin
        ItemTrackingLines."Select Entries".Invoke();
        ItemTrackingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ItemTrackingSummaryPageHandler(var ItemTrackingSummary: TestPage "Item Tracking Summary")
    var
        LotNo: Code[50];
        Quantity: Decimal;
    begin
        LotNo := CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(LotNo));
        Quantity := LibraryVariableStorage.DequeueDecimal();
        if ItemTrackingSummary.First() then
            repeat
                ItemTrackingSummary."Selected Quantity".SetValue(0);
            until not ItemTrackingSummary.Next();

        ItemTrackingSummary.Filter.SetFilter("Lot No.", LotNo);
        ItemTrackingSummary.First();
        ItemTrackingSummary."Selected Quantity".SetValue(Quantity);
        ItemTrackingSummary."Lot No.".AssertEquals(LotNo);
        ItemTrackingSummary."Selected Quantity".AssertEquals(Quantity);
        ItemTrackingSummary.OK().Invoke();
    end;

    local procedure UpdateShipmentBinOnWhseShipment(WarehouseShipmentHeader: Record "Warehouse Shipment Header"; BinCode: Code[20])
    var
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
    begin
        WarehouseShipmentLine.SetRange("No.", WarehouseShipmentHeader."No.");
        WarehouseShipmentLine.FindSet();
        repeat
            WarehouseShipmentLine.Validate("Bin Code", BinCode);
            WarehouseShipmentLine.Modify(true);
        until WarehouseShipmentLine.Next() = 0;
    end;

    local procedure UpdateBinOnActivityLine(var WarehouseActivityLine: Record "Warehouse Activity Line"; SourceNo: Code[20]; BinCode: Code[20]; ActionType: Enum "Warehouse Action Type")
    begin
        FindWhseActivityLine(WarehouseActivityLine, WarehouseActivityLine."Activity Type"::Pick, ActionType, LocationWhite.Code, SourceNo);
        WarehouseActivityLine.Validate("Bin Code", BinCode);
        WarehouseActivityLine.Modify(true);
    end;

    [Normal]
    local procedure RegisterWarehouseActivity(SourceNo: Code[20]; Type: Enum "Warehouse Activity Type")
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
    begin
        WarehouseActivityHeader.SetRange(Type, Type);
        WarehouseActivityHeader.SetRange("No.", FindWarehouseActivityNo(SourceNo, Type));
        WarehouseActivityHeader.FindFirst();
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);
    end;

    local procedure OpenInternalMovementPage(var InternalMovement: TestPage "Internal Movement"; No: Code[20])
    begin
        InternalMovement.OpenEdit();
        InternalMovement.FILTER.SetFilter("No.", No);
    end;

    local procedure CreateWhseShipmentAndPick(var SalesHeader: Record "Sales Header")
    var
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
    begin
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, SalesHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);
    end;

    local procedure CreateInternalMovement(var InternalMovementHeader: Record "Internal Movement Header"; LocationCode: Code[10]; ItemNo: Code[20]; BinCode: Code[20]; Quantity: Decimal)
    var
        InternalMovementLine: Record "Internal Movement Line";
    begin
        LibraryWarehouse.CreateInternalMovementHeader(InternalMovementHeader, LocationCode, '');
        LibraryWarehouse.CreateInternalMovementLine(InternalMovementHeader, InternalMovementLine, ItemNo, BinCode, '', Quantity);
    end;

    local procedure SelectItemJournalLineForLocation(var ItemJournalLine: Record "Item Journal Line"; ItemNo: Code[20]; LocationCode: Code[10])
    begin
        ItemJournalLine.SetRange("Item No.", ItemNo);
        ItemJournalLine.SetRange("Location Code", LocationCode);
        ItemJournalLine.FindFirst();
    end;

    local procedure PostInventoryActivity(ActivityType: Enum "Warehouse Activity Type"; ActivityNo: Code[20])
    var
        WhseActivHeader: Record "Warehouse Activity Header";
    begin
        WhseActivHeader.Get(ActivityType, ActivityNo);
        LibraryWarehouse.PostInventoryActivity(WhseActivHeader, false);
    end;

    local procedure PostItemJournalLine(ItemNo: Code[20]; LocationCode: Code[10])
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        SelectItemJournalLineForLocation(ItemJournalLine, ItemNo, LocationCode);
        CODEUNIT.Run(CODEUNIT::"Item Jnl.-Post Batch", ItemJournalLine);
    end;

    local procedure CreateWhseJournal(Item: Record Item; LocationCode: Code[10]; ZoneCode: Code[10]; BinCode: Code[20])
    var
        WarehouseJournalLine: Record "Warehouse Journal Line";
    begin
        LibraryWarehouse.WarehouseJournalSetup(LocationCode, WarehouseJournalTemplate, WarehouseJournalBatch);
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        LibraryWarehouse.CreateWhseJournalLine(
          WarehouseJournalLine, WarehouseJournalBatch."Journal Template Name", WarehouseJournalBatch.Name, LocationCode, ZoneCode, BinCode,
          WarehouseJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", LibraryRandom.RandDec(10, 2));
    end;

    local procedure CalculateWhseAdjustmentForMultipleItems(ItemJournalBatch: Record "Item Journal Batch"; ItemNo: Code[20]; ItemNo2: Code[20])
    var
        Item: Record Item;
    begin
        Item.SetFilter("No.", '%1|%2', ItemNo, ItemNo2);
        LibraryWarehouse.CalculateWhseAdjustment(Item, ItemJournalBatch);
    end;

    local procedure GetSetDirectedBinMandatoryAndPutAwayAndPickOnLocation(var BinMandatoryOldValue: Boolean; var DirectedPutAwayAndPickOldValue: Boolean; LocationCode: Code[10]; BinMandatoryNewValue: Boolean; DirectedPutAwayAndPickNewValue: Boolean)
    var
        Location: Record Location;
    begin
        Location.Get(LocationCode);
        BinMandatoryOldValue := Location."Bin Mandatory";
        DirectedPutAwayAndPickOldValue := Location."Directed Put-away and Pick";
        Location.Validate("Bin Mandatory", BinMandatoryNewValue);
        Location.Validate("Directed Put-away and Pick", DirectedPutAwayAndPickNewValue);
        Location.Modify(true);
    end;

    local procedure VerifyItemLedgerEntryQty(ItemNo: Code[20]; DocType: Enum "Item Ledger Document Type"; LocationCode: Code[10]; Quantity: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Document Type", DocType);
        ItemLedgerEntry.SetRange("Location Code", LocationCode);
        ItemLedgerEntry.FindLast();
        ItemLedgerEntry.TestField(Quantity, Quantity);
    end;

    local procedure VerifySalesShipmentBaseQty(CustNo: Code[20]; QtyBase: Decimal)
    var
        SalesShipmentLine: Record "Sales Shipment Line";
    begin
        SalesShipmentLine.SetRange("Sell-to Customer No.", CustNo);
        SalesShipmentLine.FindFirst();
        SalesShipmentLine.TestField("Quantity (Base)", QtyBase);
        SalesShipmentLine.TestField("Qty. Invoiced (Base)", QtyBase);
    end;

    local procedure VerifyPurchRcptLineBaseQty(VendorNo: Code[20]; QtyBase: Decimal)
    var
        PurchRcptLine: Record "Purch. Rcpt. Line";
    begin
        PurchRcptLine.SetRange("Buy-from Vendor No.", VendorNo);
        PurchRcptLine.FindFirst();
        PurchRcptLine.TestField("Quantity (Base)", QtyBase);
        PurchRcptLine.TestField("Qty. Invoiced (Base)", QtyBase);
    end;

    local procedure VerifyReturnShipmentLineBaseQty(VendorNo: Code[20]; QtyBase: Decimal)
    var
        ReturnShipmentLine: Record "Return Shipment Line";
    begin
        ReturnShipmentLine.SetRange("Buy-from Vendor No.", VendorNo);
        ReturnShipmentLine.FindFirst();
        ReturnShipmentLine.TestField("Quantity (Base)", QtyBase);
        ReturnShipmentLine.TestField("Qty. Invoiced (Base)", QtyBase);
    end;

    local procedure VerifyReturnReceiptLineBaseQty(CustNo: Code[20]; QtyBase: Decimal)
    var
        ReturnReceiptLine: Record "Return Receipt Line";
    begin
        ReturnReceiptLine.SetRange("Sell-to Customer No.", CustNo);
        ReturnReceiptLine.FindFirst();
        ReturnReceiptLine.TestField("Quantity (Base)", QtyBase);
        ReturnReceiptLine.TestField("Qty. Invoiced (Base)", QtyBase);
    end;

    local procedure VerifyTransferShipmentLineBaseQty(FromLocationCode: Code[10]; ToLocationCode: Code[10]; Quantity: Decimal)
    var
        TransferShipmentLine: Record "Transfer Shipment Line";
    begin
        TransferShipmentLine.SetRange("Transfer-from Code", FromLocationCode);
        TransferShipmentLine.SetRange("Transfer-to Code", ToLocationCode);
        TransferShipmentLine.FindFirst();
        TransferShipmentLine.TestField("Quantity (Base)", Quantity);
    end;

    local procedure VerifyTransferReceiptLineBaseQty(FromLocationCode: Code[10]; ToLocationCode: Code[10]; Quantity: Decimal)
    var
        TransferReceiptLine: Record "Transfer Receipt Line";
    begin
        TransferReceiptLine.SetRange("Transfer-from Code", FromLocationCode);
        TransferReceiptLine.SetRange("Transfer-to Code", ToLocationCode);
        TransferReceiptLine.FindFirst();
        TransferReceiptLine.TestField("Quantity (Base)", Quantity);
    end;

    local procedure VerifyPick(SourceNo: Code[20]; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        FilterOnWhseActivityLine(SourceNo, WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.SetRange(Quantity, Quantity);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityLine.TestField("Item No.", ItemNo);
        WarehouseActivityLine.TestField("Location Code", LocationCode);
    end;

    local procedure VerifyPickTakeQtyBaseForLot(SourceNo: Code[20]; LotNo: Code[50]; ExpectedQtyBase: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Take);
        if LotNo <> '' then
            WarehouseActivityLine.SetRange("Lot No.", LotNo);
        WarehouseActivityLine.CalcSums("Qty. (Base)");
        Assert.AreEqual(ExpectedQtyBase, WarehouseActivityLine."Qty. (Base)", StrSubstNo(PickTakeQtyBaseForLotErr, LotNo));
    end;

    local procedure VerifyQuantityOnBin(LocationCode: Code[10]; BinCode: Code[20]; ItemNo: Code[20]; LotNo: Code[50]; ExpectedQty: Decimal)
    var
        WarehouseEntry: Record "Warehouse Entry";
    begin
        WarehouseEntry.SetRange("Location Code", LocationCode);
        WarehouseEntry.SetRange("Bin Code", BinCode);
        WarehouseEntry.SetRange("Item No.", ItemNo);
        WarehouseEntry.SetRange("Lot No.", LotNo);
        WarehouseEntry.CalcSums("Qty. (Base)");
        Assert.AreEqual(
            ExpectedQty, WarehouseEntry."Qty. (Base)",
            StrSubstNo(UnexpectedQtyOfLotInBinErr, LotNo, BinCode));
    end;

    local procedure VerifyRemainingQunatityOnPick(SourceNo: Code[20]; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        FilterOnWhseActivityLine(SourceNo, WarehouseActivityLine."Action Type"::Take);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityLine.TestField("Item No.", ItemNo);
        WarehouseActivityLine.TestField("Location Code", LocationCode);
        WarehouseActivityLine.TestField(Quantity, Quantity);
    end;

    local procedure VerifyItemJournalLine(ItemNo: Code[20]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        ItemJournalLine.SetRange("Item No.", ItemNo);
        ItemJournalLine.FindFirst();
        ItemJournalLine.TestField("Entry Type", ItemJournalLine."Entry Type"::"Positive Adjmt.");
        ItemJournalLine.TestField("Qty. (Calculated)", Quantity);
    end;

    local procedure VerifyWarehouseShipmentLine(WarehouseShipmentLine: Record "Warehouse Shipment Line"; ItemNo: Code[20]; Quantity: Decimal)
    begin
        WarehouseShipmentLine.TestField("Item No.", ItemNo);
        WarehouseShipmentLine.TestField(Quantity, Quantity);
    end;

    local procedure VerifyItemJournalLineBatchAndTemplateForItem(ItemNo: Code[20]; LocationCode: Code[10]; JournalTemplateName: Code[10]; JournalBatchName: Code[10])
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        ItemJournalLine.SetRange("Item No.", ItemNo);
        ItemJournalLine.SetRange("Location Code", LocationCode);
        ItemJournalLine.FindFirst();
        ItemJournalLine.TestField("Journal Template Name", JournalTemplateName);
        ItemJournalLine.TestField("Journal Batch Name", JournalBatchName);
    end;

    local procedure VerifyTransferShipmentPosted(TransferOrderNo: Code[20]; ItemNo: Code[20]; ExpectedQuantity: Decimal)
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("Document No.", TransferOrderNo);
        TransferLine.SetRange("Item No.", ItemNo);
        TransferLine.FindFirst();
        Assert.AreEqual(ExpectedQuantity, TransferLine."Quantity Shipped", TransferMustBeShippedErr);
    end;

    local procedure CreateRouting(): Code[20]
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
    begin
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', Format(LibraryRandom.RandInt(100)), RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        exit(RoutingHeader."No.");
    end;

    local procedure CreatePurchaseReturnOrderAndPartialPost(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; LocationCode: Code[10]): Decimal
    begin
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::"Return Order", LibraryPurchase.CreateVendorNo());
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, LibraryInventory.CreateItemNo(), -LibraryRandom.RandIntInRange(10, 20));
        PurchaseLine.Validate("Direct Unit Cost", LibraryRandom.RandDecInRange(1, 100, 2));
        PurchaseLine.Validate("Location Code", LocationCode);
        PurchaseLine.Validate("Return Qty. to Ship", -LibraryRandom.RandIntInRange(2, 5));
        PurchaseLine.Modify(true);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        exit(-PurchaseLine."Return Qty. to Ship");
    end;

    local procedure SetupItemTrackingWithExpirationDates(var Item: Record Item)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryInventory.CreateItemTrackingCode(ItemTrackingCode);
        ItemTrackingCode.Validate("Lot Specific Tracking", true);
        ItemTrackingCode.Validate("Use Expiration Dates", true);
        ItemTrackingCode.Validate("Man. Expir. Date Entry Reqd.", true);
        ItemTrackingCode.Modify(true);

        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Modify(true);
    end;

    local procedure SetStaticValues579500(var QtyPerUOM: Decimal; var OrderQuantity: Decimal)
    begin
        QtyPerUOM := 2.888;
        OrderQuantity := 248;
    end;

    local procedure GetTotalPickedQuantity(ItemNo: Code[20]; LocationCode: Code[10]; QtyPerUOM: Decimal; var TotalPickedQty: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        TotalPickedQty := 0;
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Location Code", LocationCode);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Sale);
        if ItemLedgerEntry.FindSet() then
            repeat
                TotalPickedQty += Abs(ItemLedgerEntry.Quantity) / QtyPerUOM;
            until ItemLedgerEntry.Next() = 0;
    end;

    local procedure PostInventoryActivity(SourceDocument: Enum "Warehouse Activity Source Document"; SourceNo: Code[20]; ActivityType: Enum "Warehouse Activity Type")
    var
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityHeader.SetRange("Source Document", SourceDocument);
        WarehouseActivityHeader.SetRange("Source No.", SourceNo);
        WarehouseActivityHeader.SetRange(Type, WarehouseActivityHeader.Type::"Invt. Pick");
        WarehouseActivityHeader.FindFirst();

        // Autofill Qty. to Handle
        WarehouseActivityLine.SetRange("Activity Type", ActivityType);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        WarehouseActivityLine.SetRange("Action Type", WarehouseActivityLine."Action Type"::Take);
        if WarehouseActivityLine.FindSet() then
            repeat
                WarehouseActivityLine.Validate("Qty. to Handle", WarehouseActivityLine.Quantity);
                WarehouseActivityLine.Modify(true);
            until WarehouseActivityLine.Next() = 0;

        // Post the pick (Ship)
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);
    end;

    local procedure CreateInventoryForLotAndExpiry579500(ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20])
    var
        LotNo: array[10] of Code[50];
        ExpiryDate: array[10] of Date;
        Quantity: array[10] of Decimal;
        i: Integer;
    begin
        LotNo[1] := 'LOT01';
        LotNo[2] := 'LOT03';
        LotNo[3] := 'LOT06';
        LotNo[4] := 'LOT01';
        LotNo[5] := 'LOT02';
        LotNo[6] := 'LOT03';
        LotNo[7] := 'LOT04';
        LotNo[8] := 'LOT02';
        LotNo[9] := 'LOT03';
        LotNo[10] := 'LOT05';

        ExpiryDate[1] := 20251130D;
        ExpiryDate[2] := 20250925D;
        ExpiryDate[3] := 20250925D;
        ExpiryDate[4] := 20250925D;
        ExpiryDate[5] := 20251130D;
        ExpiryDate[6] := 20250925D;
        ExpiryDate[7] := 20250606D;
        ExpiryDate[8] := 20250616D;
        ExpiryDate[9] := 20250925D;
        ExpiryDate[10] := 20250713D;

        Quantity[1] := 434.97616;
        Quantity[2] := 17.3126;
        Quantity[3] := 17.0373;
        Quantity[4] := 4.13394;
        Quantity[5] := 4.34355;
        Quantity[6] := 151.33333;
        Quantity[7] := 40.01221;
        Quantity[8] := 1.78787;
        Quantity[9] := 42.73313;
        Quantity[10] := 4.013;
        for i := 1 to ArrayLen(LotNo) do
            UpdateItemInventoryWithLot(ItemNo, LocationCode, BinCode, Quantity[i], LotNo[i], ExpiryDate[i]);
    end;

    local procedure UpdateItemInventoryWithLot(ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20]; Quantity: Decimal; LotNo: Code[50]; ExpiryDate: Date)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);
        ItemJournalBatch.Validate("Item Tracking on Lines", true);
        ItemJournalBatch.Modify(true);

        LibraryInventory.CreateItemJournalLine(
            ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
            ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Validate("Bin Code", BinCode);
        ItemJournalLine."Lot No." := LotNo;
        ItemJournalLine."Expiration Date" := ExpiryDate;
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure CreateItemUnitOfMeasure(
        var ItemUnitOfMeasure: Record "Item Unit of Measure";
        var UnitOfMeasure: Record "Unit of Measure";
        Item: Record Item;
        QtyPerUOM: Decimal;
        QtyRoundingPrecision: Decimal)
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        ItemUnitOfMeasure.SetRange("Item No.", Item."No.");
        ItemUnitOfMeasure.SetRange(Code, Item."Base Unit of Measure");
        ItemUnitOfMeasure.FindFirst();
        ItemUnitOfMeasure.Validate("Qty. Rounding Precision", QtyRoundingPrecision);
        ItemUnitOfMeasure.Modify(true);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUnitOfMeasure, Item."No.", UnitOfMeasure.Code, QtyPerUOM);
        ItemUnitOfMeasure.Validate("Qty. Rounding Precision", QtyRoundingPrecision);
        ItemUnitOfMeasure.Modify(true);
    end;

    local procedure CreateItemUnitOfMeasureWithDefaultPrecision(
        var ItemUnitOfMeasure: Record "Item Unit of Measure";
        var UnitOfMeasure: Record "Unit of Measure";
        Item: Record Item;
        QtyPerUOM: Decimal)
    begin
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUnitOfMeasure, Item."No.", UnitOfMeasure.Code, QtyPerUOM);
    end;

    local procedure CreateAndPostItemJournalLineWithLotNo(var ItemJournalLine: Record "Item Journal Line"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; LotNo: Code[50])
    var
        ItemJournalBatch: Record "Item Journal Batch";
        ReservationEntry: Record "Reservation Entry";
    begin
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Item, ItemJournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(
            ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
            ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Modify(true);

        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNo, Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreateSalesOrderWithLotTracking(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal; LotNo: Code[50])
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        LibrarySales.CreateSalesDocumentWithItem(
            SalesHeader, SalesLine, SalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), ItemNo, Quantity, LocationCode, WorkDate());
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', LotNo, Quantity);
    end;

    local procedure CreateSalesOrderWithExcessiveLotTracking(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    begin
        LibrarySales.CreateSalesDocumentWithItem(
            SalesHeader, SalesLine, SalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), ItemNo, Quantity, LocationCode, WorkDate());

        // Open item tracking lines - handler will assign lot with excessive quantity and confirm availability warning
        SalesLine.OpenItemTrackingLines();
    end;

    local procedure FindWarehouseActivityHeader(var WarehouseActivityHeader: Record "Warehouse Activity Header"; ActivityType: Enum "Warehouse Activity Type"; LocationCode: Code[10]; SourceNo: Code[20])
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetRange("Activity Type", ActivityType);
        WarehouseActivityLine.SetRange("Location Code", LocationCode);
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityHeader.Get(WarehouseActivityLine."Activity Type", WarehouseActivityLine."No.");
    end;

    local procedure FindWarehouseActivityLine(var WarehouseActivityLine: Record "Warehouse Activity Line"; ActivityType: Enum "Warehouse Activity Type"; LocationCode: Code[10]; SourceNo: Code[20]; ActionType: Enum "Warehouse Action Type")
    begin
        WarehouseActivityLine.SetRange("Activity Type", ActivityType);
        WarehouseActivityLine.SetRange("Location Code", LocationCode);
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.SetRange("Action Type", ActionType);
        WarehouseActivityLine.FindFirst();
    end;

    local procedure CreateItemWithLotTrackingAndExpirationDate(var Item: Record Item; var ItemTrackingCode: Record "Item Tracking Code")
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        ItemTrackingCode.Validate("Lot Warehouse Tracking", true);
        ItemTrackingCode.Validate("Use Expiration Dates", true);
        ItemTrackingCode.Validate("Man. Expir. Date Entry Reqd.", true);
        ItemTrackingCode.Validate("Strict Expiration Posting", true);
        ItemTrackingCode.Modify(true);

        LibraryInventory.CreateItem(Item);
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Validate("Lot Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        Item.Modify(true);
    end;

    local procedure CreateAndPostItemJnlLineWithLotAndExpiration(ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20]; LotNo: Code[50]; ExpirationDate: Date; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        LibraryInventory.ClearItemJournal(ItemJournalTemplate, ItemJournalBatch);

        LibraryInventory.CreateItemJournalLine(
            ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
            ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Validate("Bin Code", BinCode);
        ItemJournalLine.Modify(true);

        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', LotNo, Quantity);
        ReservationEntry.Validate("Expiration Date", ExpirationDate);
        ReservationEntry.Modify(true);

        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure CreateSalesOrderWithNonspecificReservation(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    begin
        LibrarySales.CreateSalesDocumentWithItem(
            SalesHeader, SalesLine, SalesHeader."Document Type"::Order,
            LibrarySales.CreateCustomerNo(), ItemNo, Quantity, LocationCode, WorkDate());
        LibrarySales.AutoReserveSalesLine(SalesLine);
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ItemTrackingLinesAssignLotPageHandler(var ItemTrackingLines: TestPage "Item Tracking Lines")
    var
        LotNo: Code[50];
        Qty: Decimal;
    begin
        LotNo := LibraryVariableStorage.DequeueText();
        Qty := LibraryVariableStorage.DequeueDecimal();
        ItemTrackingLines."Lot No.".SetValue(LotNo);
        ItemTrackingLines."Quantity (Base)".SetValue(Qty);
        ItemTrackingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure WhseItemTrackingLinesAssignLotAndExpirationPageHandler(var WhseItemTrackingLines: TestPage "Whse. Item Tracking Lines")
    begin
        WhseItemTrackingLines."Lot No.".SetValue(LibraryVariableStorage.DequeueText());
        WhseItemTrackingLines."Expiration Date".SetValue(LibraryVariableStorage.DequeueDate());
        WhseItemTrackingLines.Quantity.SetValue(LibraryVariableStorage.DequeueDecimal());
        WhseItemTrackingLines.OK().Invoke();
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure AvailabilityWarningConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        // Confirm the availability warning when assigning excessive item tracking
        Reply := true;
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ReservationPageHandler(var Reservation: TestPage Reservation)
    begin
        Reservation."Reserve from Current Line".Invoke(); // Reserve Current line.
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure ReservationMultipleOptionPageHandler(var Reservation: TestPage Reservation)
    var
        Quantity: Decimal;
    begin
        case LibraryVariableStorage.DequeueInteger() of
            ReservationAction::AutoReserve:
                Reservation."Reserve from Current Line".Invoke();
            ReservationAction::GetQuantities:
                begin
                    Evaluate(Quantity, Reservation.QtyAllocatedInWarehouse.Value());
                    LibraryVariableStorage.Enqueue(Quantity);
                    Evaluate(Quantity, Reservation.TotalAvailableQuantity.Value());
                    LibraryVariableStorage.Enqueue(Quantity);
                end;
        end;
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure AssembleToOrderLinesPageHandler(var AssembletoOrderLines: TestPage "Assemble-to-Order Lines")
    begin
        AssembletoOrderLines."&Reserve".Invoke();
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerYes(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure PhysInvtItemSelectionPageHandler(var PhysInvtItemSelection: TestPage "Phys. Invt. Item Selection")
    begin
        PhysInvtItemSelection.FILTER.SetFilter("Item No.", GlobalItemNo);
        PhysInvtItemSelection.OK().Invoke();  // Open Report- Calculate Phys.Invt. Counting on CalculatePhysInvtCountingPageHandler.
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CalculatePhysInvtCountingPageHandler(var CalculatePhysInvtCounting: TestRequestPage "Calculate Phys. Invt. Counting")
    begin
        CalculatePhysInvtCounting.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure CreateWhsePutAwayPickHandler(var CreateWhsePutAwayPick: TestRequestPage "Create Invt Put-away/Pick/Mvmt")
    begin
        CreateWhsePutAwayPick.CInvtPick.SetValue(true);
        CreateWhsePutAwayPick.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure WhseSourceCreateDocumentOKHandler(var WhseSourceCreateDocument: TestRequestPage "Whse.-Source - Create Document")
    begin
        WhseSourceCreateDocument.OK().Invoke();
    end;

    [RequestPageHandler]
    [Scope('OnPrem')]
    procedure WhseChangeUnitOfMeasureRequestPageHandler(var WhseChangeUnitofMeasure: TestRequestPage "Whse. Change Unit of Measure")
    begin
        Assert.IsFalse(WhseChangeUnitofMeasure."Action Type".Editable(), ActionTypeMustNotBeEditableErr);
        Assert.IsFalse(WhseChangeUnitofMeasure."Unit of Measure Code".Editable(), UnitOfMeasureCodeMustNotBeEditableErr);

        WhseChangeUnitofMeasure.Cancel().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure PickSelectionModalPageHandler(var PickSelection: TestPage "Pick Selection")
    begin
        PickSelection.Last();
        PickSelection.OK().Invoke();
    end;

    [ModalPageHandler]
    [Scope('OnPrem')]
    procedure InsertNewProdOrderRoutingLine_ProdOrderRoutingModalPageHandler(var ProdOrderRouting: TestPage "Prod. Order Routing")
    var
        WorkCenter: Record "Work Center";
        MachineCenter: Record "Machine Center";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        LibraryManufacturing.CreateWorkCenterWithCalendar(WorkCenter);
        LibraryManufacturing.CreateMachineCenterWithCalendar(MachineCenter, WorkCenter."No.", 1);

        ProdOrderRouting.Last();
        ProdOrderRouting.New();
        ProdOrderRouting."Operation No.".SetValue(LibraryUtility.GenerateRandomCode(ProdOrderRoutingLine.FieldNo("Operation No."), Database::"Prod. Order Routing Line"));
        ProdOrderRouting.Type.SetValue(ProdOrderRoutingLine.Type::"Machine Center".AsInteger());
        ProdOrderRouting."No.".SetValue(MachineCenter."No.");
        ProdOrderRouting."Setup Time".SetValue(100);
    end;

    [RequestPageHandler]
    procedure CreateInvtPutAwayPickRequestPageHandler(var CreateInvtPutAwayPickMvmt: TestRequestPage "Create Invt Put-away/Pick/Mvmt")
    begin
        CreateInvtPutAwayPickMvmt.CInvtPick.SetValue(true);
        CreateInvtPutAwayPickMvmt.OK().Invoke();
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure ConfirmHandlerTrue(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
