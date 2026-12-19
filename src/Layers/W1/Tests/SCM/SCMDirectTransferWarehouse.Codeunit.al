codeunit 137108 "SCM Direct Transfer Warehouse"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Direct Transfer] [Warehouse] [SCM]
        isInitialized := false;
    end;

    var
        LibraryRandom: Codeunit "Library - Random";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryUtility: Codeunit "Library - Utility";
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        isInitialized: Boolean;
        WrongPostPreviewErr: Label 'Expected empty error from Preview. Actual error: ';
        UnexpectedTransferQtyErr: Label 'Unexpected transfer quantity at location %1 (Positive=%2).', Comment = '%1 = Location Code, %2 = Positive flag';
        InTransitCodeNotClearedErr: Label 'In-Transit Code must not be cleared when Direct Transfer Posting = "Shipment and Receipt".';
        DirectTransferRequireReceiveErr: Label 'Direct transfers cannot be posted directly to location %1 because Require Receive is enabled.', Comment = '%1 = Location Code';
        ShipmentReceiptRequirePutAwayErr: Label 'Direct transfers using Shipment and Receipt posting cannot use location %1 because Require Put-away is enabled. Use Direct Transfer posting with inventory put-away, or use a non-direct transfer.', Comment = '%1 = Location Code';

    [Test]
    procedure DirectRouteInsertRejectsRequireReceive()
    var
        TransferRoute: Record "Transfer Route";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Inserting a complete direct posting route rejects a receiving destination.
        Initialize();

        // [GIVEN] Route "R" uses Direct Transfer posting to receiving location "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, false, true, TransferRoute."Direct Transfer Posting"::"Direct Transfer");

        // [WHEN] The complete route is inserted with triggers.
        asserterror TransferRoute.Insert(true);

        // [THEN] The receiving requirement is reported for "T".
        VerifyRequireReceiveError(LocationTo.Code);
    end;

    [Test]
    procedure DirectRouteModifyRejectsRequireReceive()
    var
        TransferRoute: Record "Transfer Route";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Route modification rechecks the complete combination after location settings change.
        Initialize();

        // [GIVEN] Valid direct posting route "R" whose destination "T" subsequently requires receipt.
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, false, false, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Insert(true);
        LocationTo.Validate("Require Receive", true);
        LocationTo.Modify(true);

        // [WHEN] The route is persisted without revalidating its individual fields.
        asserterror TransferRoute.Modify(true);

        // [THEN] The current receiving requirement is reported for "T".
        VerifyRequireReceiveError(LocationTo.Code);
    end;

    [Test]
    procedure ImportedDirectRouteRejectsReceiveFromFirst()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Selecting the destination rejects an invalid imported direct posting route.
        Initialize();

        // [GIVEN] Imported route "R" requires receipt at "T" and header "H" has source "F".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, false, true, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Insert(false);
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, '', '');

        // [WHEN] Destination "T" applies the imported route.
        asserterror TransferHeader.Validate("Transfer-to Code", LocationTo.Code);

        // [THEN] The receiving requirement is reported for "T".
        VerifyRequireReceiveError(LocationTo.Code);
    end;

    [Test]
    procedure ImportedDirectRouteRejectsReceiveToFirst()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Selecting the source rejects an invalid imported direct posting route.
        Initialize();

        // [GIVEN] Imported route "R" requires receipt at "T" and header "H" has destination "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, false, true, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Insert(false);
        LibraryInventory.CreateTransferHeader(TransferHeader, '', LocationTo.Code, '');

        // [WHEN] Source "F" applies the imported route.
        asserterror TransferHeader.Validate("Transfer-from Code", LocationFrom.Code);

        // [THEN] The receiving requirement is reported for "T".
        VerifyRequireReceiveError(LocationTo.Code);
    end;

    [Test]
    procedure DirectRouteReleaseRejectsChangedReceive()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Release rechecks a direct posting destination whose receiving requirement changed.
        Initialize();

        // [GIVEN] Valid direct header "H" with an item line, then receipt is enabled at "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, false, false, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Insert(true);
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        CreateItemLineForRouteRelease(TransferHeader);
        LocationTo.Validate("Require Receive", true);
        LocationTo.Modify(true);

        // [WHEN] The existing header is released.
        asserterror LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [THEN] The receiving requirement is reported for "T".
        VerifyRequireReceiveError(LocationTo.Code);
    end;

    [Test]
    procedure DirectRoutePutAwayAppliesAndReleases()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Direct Transfer posting supports inventory put-away without warehouse receipt.
        Initialize();

        // [GIVEN] Direct posting route "R" to put-away-only destination "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, true, false, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Insert(true);

        // [GIVEN] Header "H" applies the route and has an item line.
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        VerifyDirectPostingRouteApplied(TransferHeader, LocationTo.Code);
        CreateItemLineForRouteRelease(TransferHeader);

        // [WHEN] Header "H" is released.
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [THEN] The persisted header is released with Direct Transfer posting.
        TransferHeader.Get(TransferHeader."No.");
        VerifyDirectPostingRouteApplied(TransferHeader, LocationTo.Code);
        Assert.AreEqual(TransferHeader.Status::Released, TransferHeader.Status, 'Inventory put-away must permit release.');
    end;

    [Test]
    procedure ShipmentReceiptRouteRejectsPutAway()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Shipment and Receipt route application rejects inventory put-away.
        Initialize();

        // [GIVEN] Imported Shipment and Receipt route "R" to put-away destination "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, true, false, TransferRoute."Direct Transfer Posting"::"Shipment and Receipt");
        TransferRoute.Insert(false);
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, '', '');

        // [WHEN] Destination "T" applies the imported route.
        asserterror TransferHeader.Validate("Transfer-to Code", LocationTo.Code);

        // [THEN] The error explains the supported posting alternatives.
        Assert.ExpectedError(StrSubstNo(ShipmentReceiptRequirePutAwayErr, LocationTo.Code));
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    procedure NonDirectRouteAllowsInboundRequirements()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Non-direct routes retain support for inbound warehouse requirements.
        Initialize();

        // [GIVEN] Non-direct route "R" uses transit location "I" and receiving/put-away destination "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, true, true, TransferRoute."Direct Transfer Posting"::" ");
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        TransferRoute."Direct Transfer" := false;
        TransferRoute."In-Transit Code" := LocationInTransit.Code;
        TransferRoute.Insert(true);

        // [GIVEN] Header "H" applies the route and has an item line.
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code);
        CreateItemLineForRouteRelease(TransferHeader);

        // [WHEN] Header "H" is released.
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [THEN] Non-direct settings, transit and released status are retained.
        TransferHeader.Get(TransferHeader."No.");
        VerifyNonDirectInboundRouteReleased(TransferHeader, LocationInTransit.Code);
    end;

    [Test]
    procedure DirectRouteApplicationClearsStaleTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Applying a Direct Transfer posting route does not retain stale transit on the header.
        Initialize();

        // [GIVEN] Imported direct route "R" and partial header "H" retain transit location "I".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, false, false, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        TransferRoute."In-Transit Code" := LocationInTransit.Code;
        TransferRoute.Insert(false);
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, '', LocationInTransit.Code);

        // [WHEN] Destination "T" applies the direct posting route.
        TransferHeader.Validate("Transfer-to Code", LocationTo.Code);
        TransferHeader.Modify(true);

        // [THEN] The persisted direct header has no transit location.
        TransferHeader.Get(TransferHeader."No.");
        VerifyDirectPostingRouteApplied(TransferHeader, LocationTo.Code);
    end;

    [Test]
    procedure DirectRouteSwitchValidatesCandidateMode()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        OldLocationTo: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649010] Switching routes validates the new Direct Transfer mode, not the old Shipment and Receipt mode.
        Initialize();

        // [GIVEN] Header "H" uses Shipment and Receipt to "O"; another route supports put-away at "T".
        InitializeInboundTransferRoute(
            TransferRoute, LocationFrom, LocationTo, true, false, TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Insert(true);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(OldLocationTo);
        LibraryWarehouse.CreateAndUpdateTransferRoute(TransferRoute, LocationFrom.Code, OldLocationTo.Code, '', '', '');
        TransferRoute."Direct Transfer" := true;
        TransferRoute."Direct Transfer Posting" := TransferRoute."Direct Transfer Posting"::"Shipment and Receipt";
        TransferRoute.Modify(true);
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, OldLocationTo.Code, '');
        Assert.AreEqual(
            TransferHeader."Direct Transfer Posting"::"Shipment and Receipt", TransferHeader."Direct Transfer Posting",
            'The original route must use Shipment and Receipt.');
        TransferHeader.SetHideValidationDialog(true);

        // [WHEN] Destination "T" selects the new Direct Transfer posting route.
        TransferHeader.Validate("Transfer-to Code", LocationTo.Code);
        TransferHeader.Modify(true);

        // [THEN] The supported candidate route is applied despite the old posting mode.
        TransferHeader.Get(TransferHeader."No.");
        VerifyDirectPostingRouteApplied(TransferHeader, LocationTo.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferNoWarehouseRequirements()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        TransferShipmentHeader: Record "Transfer Shipment Header";
        TransferReceiptHeader: Record "Transfer Receipt Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [No Warehouse]
        // [SCENARIO 617394] Direct Transfer with "Shipment and Receipt" mode and no warehouse requirements posts directly
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");

        // [WHEN] Post Transfer Order directly
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] Transfer Shipment Header is created
        TransferShipmentHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsNotEmpty(TransferShipmentHeader);

        // [THEN] Transfer Receipt Header is created (unified posting)
        TransferReceiptHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsNotEmpty(TransferReceiptHeader);

        // [THEN] Item Ledger Entries show inventory moved from "FROM" to "TO"
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferWithOutboundShipmentRequirement()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TransferShipmentHeader: Record "Transfer Shipment Header";
        TransferReceiptHeader: Record "Transfer Receipt Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Shipment]
        // [SCENARIO 617394] Direct Transfer with "Shipment and Receipt" mode allows warehouse shipment on Transfer-from location
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order from "FROM" to "TO"
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");

        // [WHEN] Release Transfer Order
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Warehouse Shipment from Transfer Order
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);

        // [WHEN] Post Warehouse Shipment
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Transfer Shipment Header is created
        TransferShipmentHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsNotEmpty(TransferShipmentHeader);

        // [THEN] Transfer Receipt Header is created (unified posting)
        TransferReceiptHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsNotEmpty(TransferReceiptHeader);

        // [THEN] Item Ledger Entries show inventory moved from "FROM" to "TO"
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferWithShipmentCannotCreatePick()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseRequest: Record "Warehouse Request";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Shipment]
        // [SCENARIO 617394] Direct Transfer with "Require Shipment" only cannot create picks
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE only (no pick)
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order and Release
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Creation of Inventory  Pick is attempted
        Commit();
        LibraryWarehouse.CreateInvtPutPickMovement(
          WarehouseRequest."Source Document"::"Outbound Transfer", TransferLine."Document No.", false, true, false);

        // [THEN] Pick lines are not created
        WarehouseActivityLine.SetRange("Source No.", TransferHeader."No.");
        WarehouseActivityLine.SetRange("Location Code", LocationFrom.Code);
        Assert.RecordIsEmpty(WarehouseActivityLine);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferWithOutboundPickAndShipment()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Pick] [Warehouse Shipment]
        // [SCENARIO 617394] Direct Transfer with both "Require Pick" and "Require Shipment" on Transfer-from location
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE and "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, true, false, true);
        //CreateWarehouseBinsForLocation(LocationFrom.Code);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order and Release
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Warehouse Shipment
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);

        // [WHEN] Create Warehouse Pick from Shipment
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [WHEN] Register Warehouse Pick
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, LocationFrom.Code, TransferHeader."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [WHEN] Post Warehouse Shipment
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Both Transfer Shipment and Receipt are posted
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");

        // [THEN] Inventory moved correctly
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferWithPickShipmentCannotPostWithoutPick()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Pick] [Warehouse Shipment]
        // [SCENARIO 617394] Direct Transfer with Pick + Shipment cannot post warehouse shipment without registering pick
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE and "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, true, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order and Release
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Warehouse Shipment
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);

        // [WHEN] Create Warehouse Pick from Shipment (but don't register it)
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [WHEN] Attempt to post warehouse shipment without registering pick
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);

        // [THEN] Posting fails because pick is not registered
        asserterror PostWarehouseShipment(WarehouseShipmentHeader);
        Assert.ExpectedError('There is nothing to post');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferErrorWhenInboundLocationRequiresReceive()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Receipt]
        // [SCENARIO 617394] Direct Transfer fails validation when Transfer-to location requires warehouse receipt
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);

        // [GIVEN] Location "TO" with "Require Receive" = TRUE
        CreateLocationWithWarehouseSetup(LocationTo, false, false, false, true, false);

        // [GIVEN] Item with inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order with "TO" location requiring receive
        // [THEN] Creating Direct Transfer fails with validation error
        asserterror CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        VerifyRequireReceiveError(LocationTo.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferErrorWhenInboundLocationRequiresPutaway()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Put-away]
        // [SCENARIO 617394] Direct Transfer fails validation when Transfer-to location requires put-away
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);

        // [GIVEN] Location "TO" with "Require Put-away" = TRUE
        CreateLocationWithWarehouseSetup(LocationTo, false, true, false, false, false);

        // [GIVEN] Item with inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order with "TO" location requiring put-away
        // [THEN] Creating Direct Transfer fails with validation error
        asserterror CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        Assert.ExpectedError(StrSubstNo(ShipmentReceiptRequirePutAwayErr, LocationTo.Code));
        Assert.ExpectedErrorCode('Dialog');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferRouteCreatesInboundInventoryPutaway()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        TransferRoute: Record "Transfer Route";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Transfer Route] [Inventory Put-away]
        // [SCENARIO 649163] A route-specific Direct Transfer posting mode creates an inbound inventory put-away
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup defaults direct transfer posting to "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" has no warehouse requirements and location "TO" requires put-away
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        CreateLocationWithWarehouseSetup(LocationTo, false, true, false, false, false);

        // [GIVEN] A transfer route overrides the posting mode to "Direct Transfer"
        LibraryWarehouse.CreateAndUpdateTransferRoute(TransferRoute, LocationFrom.Code, LocationTo.Code, '', '', '');
        TransferRoute.Validate("Direct Transfer", true);
        TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Modify(true);

        // [GIVEN] A direct transfer order with available inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", Quantity);
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [GIVEN] The transfer order is released
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] An inventory put-away is created
        LibraryWarehouse.CreateInvtPutPickMovement(
            "Warehouse Request Source Document"::"Inbound Transfer",
            TransferHeader."No.", true, false, false);

        // [THEN] The inventory put-away exists for the transfer order
        FindWarehouseActivityHeader(
            WarehouseActivityHeader, WarehouseActivityHeader.Type::"Invt. Put-away",
            LocationTo.Code, TransferHeader."No.");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferPostingModeDirectTransferAllowsWarehouse()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Inventory Setup]
        // [SCENARIO 617394] When "Direct Transfer Posting" = "Direct Transfer", warehouse handling is allowed on Transfer-from (legacy mode)
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer" (original mode)
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [THEN] Transfer Order created successfully - in "Direct Transfer" mode, warehouse handling is allowed
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Transfer-from Code", LocationFrom.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferModeNoWarehouseRequirements()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        DirectTransferHeader: Record "Direct Trans. Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Direct Transfer Mode]
        // [SCENARIO 617394] Direct Transfer in "Direct Transfer" mode posts from FROM to TO directly
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Location "FROM" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [WHEN] Post Transfer Order directly
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] Transfer Shipment Header is created
        //TransferShipmentHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        //Assert.RecordIsNotEmpty(TransferShipmentHeader);// DIRECT TRANSFER DOCS ARE CREATED NOT THIS
        DirectTransferHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordCount(DirectTransferHeader, 1);

        // [THEN] Direct Transfer Header is created
        DirectTransferHeader.FindFirst();
        DirectTransferHeader.TestField("Transfer-from Code", LocationFrom.Code);
        DirectTransferHeader.TestField("Transfer-to Code", LocationTo.Code);

        // [THEN] Item Ledger Entries show direct transfer from "FROM" to "TO"
        VerifyItemLedgerEntriesForDirectTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferModeWithShipmentCompleteFlow()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        DirectTransferHeader: Record "Direct Trans. Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Direct Transfer Mode] [Warehouse Shipment]
        // [SCENARIO 617394] Direct Transfer in "Direct Transfer" mode with warehouse shipment posts from FROM to TO
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [WHEN] Release Transfer Order
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Warehouse Shipment from Transfer Order
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);

        // [WHEN] Post Warehouse Shipment
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Direct Transfer Header is created
        DirectTransferHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordCount(DirectTransferHeader, 1);
        DirectTransferHeader.FindFirst();
        DirectTransferHeader.TestField("Transfer-from Code", LocationFrom.Code);
        DirectTransferHeader.TestField("Transfer-to Code", LocationTo.Code);

        // [THEN] Item Ledger Entries show direct transfer from "FROM" to "TO"
        VerifyItemLedgerEntriesForDirectTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferModeWithPickAndShipment()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        DirectTransferHeader: Record "Direct Trans. Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Direct Transfer Mode] [Warehouse Pick] [Warehouse Shipment]
        // [SCENARIO 617394] Direct Transfer in "Direct Transfer" mode with Pick + Shipment posts via pick registration
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE and "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, true, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order and Release
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Warehouse Shipment
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);

        // [WHEN] Create Warehouse Pick from Shipment
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [WHEN] Register Warehouse Pick
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::Pick, LocationFrom.Code, TransferHeader."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [WHEN] Post Warehouse Shipment
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Direct Transfer Header is created
        DirectTransferHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordCount(DirectTransferHeader, 1);

        DirectTransferHeader.FindFirst();
        DirectTransferHeader.TestField("Transfer-from Code", LocationFrom.Code);
        DirectTransferHeader.TestField("Transfer-to Code", LocationTo.Code);

        // [THEN] Inventory moved directly from FROM to TO
        VerifyItemLedgerEntriesForDirectTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferModeWithPickOnly()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        DirectTransferHeader: Record "Direct Trans. Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Direct Transfer Mode] [Inventory Pick]
        // [SCENARIO 617394] Direct Transfer in "Direct Transfer" mode with Pick only posts via inventory pick
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE only
        CreateLocationWithWarehouseSetup(LocationFrom, true, false, true, false, false);
        CreateWarehouseBinsForLocation(LocationFrom.Code);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory in bin
        CreateItemWithInventoryInBin(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Inventory Pick
        LibraryWarehouse.CreateInvtPutPickMovement(
            "Warehouse Request Source Document"::"Outbound Transfer",
            TransferHeader."No.", false, true, false);

        // [WHEN] Register Inventory Pick
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::"Invt. Pick", LocationFrom.Code, TransferHeader."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);

        // [THEN] Direct Transfer Header is created from FROM to TO
        DirectTransferHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordCount(DirectTransferHeader, 1);

        DirectTransferHeader.FindFirst();
        DirectTransferHeader.TestField("Transfer-from Code", LocationFrom.Code);
        DirectTransferHeader.TestField("Transfer-to Code", LocationTo.Code);

        // [THEN] Inventory moved directly from FROM to TO
        VerifyItemLedgerEntriesForDirectTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferUnifiedPostingWithLotTracking()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        ItemLedgerEntry: Record "Item Ledger Entry";
        LotNo: Code[50];
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Item Tracking] [Lot Number]
        // [SCENARIO 617394] Direct Transfer with warehouse shipment correctly handles lot tracking across unified posting
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);
        LotNo := LibraryUtility.GenerateGUID();

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with lot tracking and inventory with specific lot number
        CreateItemWithLotTracking(Item);
        CreateItemInventoryWithLotNo(Item."No.", LocationFrom.Code, LotNo, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        AssignLotNoToTransferLine(TransferLine, LotNo, Quantity);
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create and post warehouse shipment
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Item Ledger Entries have correct lot number on both shipment and receipt sides
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Location Code", LocationTo.Code);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        ItemLedgerEntry.FindFirst();
        Assert.AreEqual(LotNo, ItemLedgerEntry."Lot No.", 'Lot number should match on receipt');
        Assert.AreEqual(Quantity, ItemLedgerEntry.Quantity, 'Quantity should match');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferMultipleLinesWithWarehouseShipment()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: array[3] of Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        TransferShipmentLine: Record "Transfer Shipment Line";
        Quantity: Decimal;
        i: Integer;
    begin
        // [FEATURE] [Direct Transfer] [Multiple Lines]
        // [SCENARIO 617394] Direct Transfer with warehouse shipment correctly posts multiple transfer lines in unified transaction
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Three items with inventory
        for i := 1 to 3 do
            CreateItemWithPositiveInventory(Item[i], LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order with three lines
        CreateDirectTransferOrderHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        for i := 1 to 3 do
            CreateDirectTransferLine(TransferHeader, TransferLine, Item[i]."No.", '', Quantity);

        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create and post warehouse shipment
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Transfer Shipment has three lines
        TransferShipmentLine.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.AreEqual(3, TransferShipmentLine.Count, 'Transfer Shipment should have 3 lines');

        // [THEN] All items have correct inventory at destination
        for i := 1 to 3 do
            VerifyItemLedgerEntriesForTransfer(Item[i]."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferPostErrorsWhenDestnLocIsBinMandatory()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Entry]
        // [SCENARIO 617394] Direct Transfer with warehouse shipment creates correct warehouse entries
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE and "Bin Mandatory" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, true, false, false, false, true);
        CreateWarehouseBinsForLocation(LocationFrom.Code);

        // [GIVEN] Location "TO" without warehouse requirements but with bins
        CreateLocationWithWarehouseSetup(LocationTo, true, false, false, false, false);
        CreateWarehouseBinsForLocation(LocationTo.Code);

        // [GIVEN] Item with inventory in bin at "FROM" location
        CreateItemWithInventoryInBin(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order and post via warehouse shipment
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        asserterror PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Warehouse Entry created for shipment (negative)
        Assert.ExpectedError('New Bin Code must have a value in Item Journal Line');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferWarehouseEntriesCreatedCorrectly()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseEntry: Record "Warehouse Entry";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Entry]
        // [SCENARIO 617394] Direct Transfer with warehouse shipment creates correct warehouse entries
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE and "Bin Mandatory" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, true, false, false, false, true);
        CreateWarehouseBinsForLocation(LocationFrom.Code);

        // [GIVEN] Location "TO" without warehouse requirements but with bins
        CreateLocationWithWarehouseSetup(LocationTo, false, false, false, false, false);
        CreateWarehouseBinsForLocation(LocationTo.Code);

        // [GIVEN] Item with inventory in bin at "FROM" location
        CreateItemWithInventoryInBin(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order and post via warehouse shipment
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Warehouse Entry created for shipment (negative)
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", LocationFrom.Code);
        WarehouseEntry.SetFilter(Quantity, '<%1', 0);
        Assert.RecordIsNotEmpty(WarehouseEntry);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferInventoryPickFlow()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Inventory Pick]
        // [SCENARIO 617394] Direct Transfer with "Require Pick" only (no shipment) posts correctly via inventory pick
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE only
        CreateLocationWithWarehouseSetup(LocationFrom, true, false, true, false, false);
        CreateWarehouseBinsForLocation(LocationFrom.Code);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory in bin
        CreateItemWithInventoryInBin(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [WHEN] Create Inventory Pick
        LibraryWarehouse.CreateInvtPutPickMovement(
            "Warehouse Request Source Document"::"Outbound Transfer",
            TransferHeader."No.", false, true, false);

        // [WHEN] Register Inventory Pick
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::"Invt. Pick", LocationFrom.Code, TransferHeader."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);

        // [THEN] Transfer is posted (both shipment and receipt)
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");

        // [THEN] Inventory moved correctly
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferShouldPostReceiptWithShipmentTrue()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Unit Test]
        // [SCENARIO 617394] ShouldPostReceiptWithShipment() returns TRUE when conditions are met
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with warehouse requirements
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without inbound warehouse handling
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");

        // [THEN] ShouldPostReceiptWithShipment() returns TRUE
        Assert.IsTrue(TransferHeader.ShouldPostReceiptWithShipment(), 'Should post shipment and receipt together');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferShouldPostReceiptWithShipmentFalseInDirectTransferMode()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Unit Test]
        // [SCENARIO 617394] ShouldPostReceiptWithShipment() returns FALSE when "Direct Transfer Posting" = "Direct Transfer"
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Locations without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [WHEN] Create Direct Transfer Order
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [THEN] ShouldPostShipmentAndReceiptTogether() returns FALSE
        Assert.IsFalse(TransferHeader.ShouldPostReceiptWithShipment(), 'Should not post shipment and receipt together in Direct Transfer mode');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferShouldPostReceiptWithShipmentFalseWithInboundWhse()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Unit Test]
        // [SCENARIO 617394] ShouldPostReceiptWithShipment() returns FALSE when Transfer-to has inbound warehouse handling
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);

        // [GIVEN] Location "TO" with "Require Put-away" = TRUE
        CreateLocationWithWarehouseSetup(LocationTo, false, true, false, false, false);

        // [GIVEN] Item with inventory
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Create Transfer Order (not Direct Transfer, because Direct Transfer validation would block this)
        CreateTransferOrderHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, false);
        CreateDirectTransferLine(TransferHeader, TransferLine, Item."No.", '', Quantity);

        // [THEN] ShouldPostReceiptWithShipment() returns FALSE because inbound location has warehouse handling
        Assert.IsFalse(TransferHeader.ShouldPostReceiptWithShipment(), 'Should not post shipment and receipt together when inbound has warehouse handling');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PreviewPostingInvtPickDirectTransferShowsShipmentAndReceiptEntries()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        WhseActivityPost: Codeunit "Whse.-Act.-Post (Yes/No)";
        GLPostingPreview: TestPage "G/L Posting Preview";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Inventory Pick] [Preview Posting]
        // [SCENARIO 617394] Preview posting from an inventory pick for a direct transfer order shows both transfer shipment and transfer receipt entries
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt"); // "Shipment and Receipt"

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, true, false, false);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Direct Transfer Order from "FROM" to "TO"
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Inventory Pick created from the transfer order
        LibraryWarehouse.CreateInvtPutPickMovement(
            "Warehouse Request Source Document"::"Outbound Transfer",
            TransferHeader."No.", false, true, false);

        // [GIVEN] Qty to Handle is set on the inventory pick lines
        FindWarehouseActivityHeader(WarehouseActivityHeader, WarehouseActivityHeader.Type::"Invt. Pick", LocationFrom.Code, TransferHeader."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeader.Type);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        WarehouseActivityLine.FindFirst();

        Commit();

        // [WHEN] Preview posting is executed from the inventory pick
        GLPostingPreview.Trap();
        asserterror WhseActivityPost.Preview(WarehouseActivityLine);
        Assert.AreEqual('', GetLastErrorText, WrongPostPreviewErr + GetLastErrorText);

        // [THEN] Preview shows Item Ledger Entries for both transfer shipment and transfer receipt (4 entries: 2 per document)
        GLPostingPreview.First();
        VerifyGLPostingPreviewLine(GLPostingPreview, ItemLedgerEntry.TableCaption(), 4);

        // [THEN] Preview shows Value Entries for both transfer shipment and transfer receipt (4 entries: 2 per document)
        GLPostingPreview.Next();
        VerifyGLPostingPreviewLine(GLPostingPreview, ValueEntry.TableCaption(), 4);

        GLPostingPreview.OK().Invoke();
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure InvtPickDirectTransferPartialPostAfterDeletingLotLine()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        ItemNonLot: Record Item;
        ItemLot: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LotNo: Code[50];
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Inventory Pick] [Item Tracking] [Partial Posting]
        // [SCENARIO 617394] Posting an inventory pick for a non-lot-tracked line succeeds after deleting the lot-tracked pick line
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);
        LotNo := LibraryUtility.GenerateGUID();

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt"); // "Shipment and Receipt"

        // [GIVEN] Location "FROM" with "Require Pick" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, true, false, false);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Non-lot-tracked item with positive inventory at "FROM"
        CreateItemWithPositiveInventory(ItemNonLot, LocationFrom.Code, Quantity);

        // [GIVEN] Lot-tracked item with inventory (LotNo) at "FROM"
        CreateItemWithLotTracking(ItemLot);
        CreateItemInventoryWithLotNo(ItemLot."No.", LocationFrom.Code, LotNo, Quantity);

        // [GIVEN] Direct Transfer Order from "FROM" to "TO" with two lines: non-lot item (Line 1) and lot item (Line 2)
        CreateDirectTransferOrderHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        CreateDirectTransferLine(TransferHeader, TransferLine, ItemNonLot."No.", '', Quantity);
        CreateDirectTransferLine(TransferHeader, TransferLine, ItemLot."No.", '', Quantity);
        AssignLotNoToTransferLine(TransferLine, LotNo, Quantity);
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Inventory Pick created from the transfer order
        LibraryWarehouse.CreateInvtPutPickMovement(
            "Warehouse Request Source Document"::"Outbound Transfer",
            TransferHeader."No.", false, true, false);

        // [GIVEN] The inventory pick line for the lot-tracked item is deleted
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::"Invt. Pick");
        WarehouseActivityLine.SetRange("Location Code", LocationFrom.Code);
        WarehouseActivityLine.SetRange("Source No.", TransferHeader."No.");
        WarehouseActivityLine.SetRange("Item No.", ItemLot."No.");
        WarehouseActivityLine.FindFirst();
        WarehouseActivityHeader.Get(WarehouseActivityLine."Activity Type", WarehouseActivityLine."No.");
        WarehouseActivityLine.Delete(true);

        // [GIVEN] Qty to Handle set for the remaining non-lot-tracked item line
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);

        Commit();

        // [WHEN] The inventory pick is posted for the non-lot-tracked item
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);

        // [THEN] Non-lot-tracked item inventory is moved from "FROM" to "TO"
        VerifyItemLedgerEntriesForTransfer(ItemNonLot."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreviewPostingWhseShipmentDirectTransferNoFalseDeletionMessage()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        WhsePostShipmentYesNo: Codeunit "Whse.-Post Shipment (Yes/No)";
        GLPostingPreview: TestPage "G/L Posting Preview";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Shipment] [Preview Posting]
        // [SCENARIO 617394] Preview posting from a warehouse shipment for a direct transfer order does not show a false "Transfer Order has been deleted" message
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt"); // "Shipment and Receipt"

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Direct Transfer Order from "FROM" to "TO"
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Warehouse Shipment created from the transfer order (emits a "created" message consumed by handler)
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        WarehouseShipmentLine.SetRange("No.", WarehouseShipmentHeader."No.");
        WarehouseShipmentLine.FindFirst();

        // Clear messages accumulated during setup so we only observe preview messages
        LibraryVariableStorage.Clear();
        Commit();

        // [WHEN] Preview posting is executed from the warehouse shipment
        GLPostingPreview.Trap();
        asserterror WhsePostShipmentYesNo.Preview(WarehouseShipmentLine);
        Assert.AreEqual('', GetLastErrorText, WrongPostPreviewErr + GetLastErrorText);

        // [THEN] No false "Transfer Order has been deleted" message was shown during preview
        Assert.AreEqual(0, LibraryVariableStorage.Length(),
            'Preview posting should not show a "Transfer Order has been deleted" message');

        // [THEN] Preview shows Item Ledger Entries for both transfer shipment and transfer receipt (4 entries: 2 per document)
        GLPostingPreview.First();
        VerifyGLPostingPreviewLine(GLPostingPreview, ItemLedgerEntry.TableCaption(), 4);

        // [THEN] Preview shows Value Entries for both transfer shipment and transfer receipt (4 entries: 2 per document)
        GLPostingPreview.Next();
        VerifyGLPostingPreviewLine(GLPostingPreview, ValueEntry.TableCaption(), 4);

        GLPostingPreview.OK().Invoke();

        // [THEN] Transfer order was not actually deleted during preview
        Assert.IsTrue(TransferHeader.Find(), 'Transfer order should still exist after preview posting');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferWhseShipmentPartialPosting()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        Quantity: Decimal;
        PartialQty: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Shipment] [Partial Posting]
        // [SCENARIO 617394] A warehouse shipment for a direct transfer order can be partially posted, leaving the remaining quantity for a subsequent post
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 20);
        PartialQty := Round(Quantity / 2, 1);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Direct Transfer Order from "FROM" to "TO"
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Warehouse Shipment created from the transfer order
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");

        // [GIVEN] Qty. to Ship is set to a partial quantity (less than the full quantity)
        WarehouseShipmentLine.SetRange("No.", WarehouseShipmentHeader."No.");
        WarehouseShipmentLine.FindFirst();
        WarehouseShipmentLine.Validate("Qty. to Ship", PartialQty);
        WarehouseShipmentLine.Modify(true);

        // [WHEN] Post the warehouse shipment with the partial quantity
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Item Ledger Entries show only the partial quantity was moved
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -PartialQty, PartialQty);

        // [THEN] Warehouse Shipment still exists with the remaining outstanding quantity
        Assert.IsTrue(WarehouseShipmentHeader.Find(), 'Warehouse Shipment should still exist after partial posting');

        // [THEN] The remaining quantity can be shipped in a subsequent posting
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);
        PostWarehouseShipment(WarehouseShipmentHeader);
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure DirectTransferWhseShipmentPostingWithPostingErrorsNotProcessed()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseSetup: Record "Warehouse Setup";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse Shipment] [Posting Policy]
        // [SCENARIO 617394] Posting a warehouse shipment for a direct transfer order succeeds when "Shipment Posting Policy" = "Posting errors are not processed"
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Warehouse Setup has "Shipment Posting Policy" = "Posting errors are not processed"
        WarehouseSetup.Get();
        WarehouseSetup.Validate("Shipment Posting Policy", WarehouseSetup."Shipment Posting Policy"::"Posting errors are not processed");
        WarehouseSetup.Modify(true);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Direct Transfer Order from "FROM" to "TO"
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Warehouse Shipment created from the transfer order
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);

        // [WHEN] Post the warehouse shipment
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Transfer Shipment and Receipt are posted and inventory is moved
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferHeaderInheritsFromRoute()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [Transfer Route]
        // [SCENARIO 617394] Transfer Header inherits Direct Transfer settings from Transfer Route
        Initialize();

        // [GIVEN] Two locations "From" and "To"
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);

        // [GIVEN] Transfer Route with "Direct Transfer" mode
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, LocationFrom.Code, LocationTo.Code, '', '', '');
        TransferRoute.Validate("Direct Transfer", true);
        TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Modify(true);

        // [WHEN] Create Transfer Order with these locations
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        TransferHeader.Validate("Direct Transfer", true);

        // [THEN] Transfer Header should inherit the settings
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferHeaderCanOverrideRoute()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [Transfer Route]
        // [SCENARIO 617394] Transfer Header can override Direct Transfer settings from Transfer Route
        Initialize();

        // [GIVEN] Two locations "From" and "To"
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);

        // [GIVEN] Transfer Route with "Direct Transfer" mode
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, LocationFrom.Code, LocationTo.Code, '', '', '');
        TransferRoute.Validate("Direct Transfer", true);
        TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Direct Transfer");
        TransferRoute.Modify(true);

        // [GIVEN] Create Transfer Order (inherits from route)
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');

        // [WHEN] "Direct Transfer" is set to TRUE
        TransferHeader.Validate("Direct Transfer", true);

        // [THEN] "Direct Transfer Poting" is set to TRUE
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [WHEN] Override to "Shipment and Receipt" mode
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");

        // [THEN] "Direct Transfer Posting" is overridden without any errors being thrown
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferFromValidateCopiesRouteDefaultsToHeader()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        ShippingAgent: Record "Shipping Agent";
        ShippingAgentService: Record "Shipping Agent Services";
        ShippingTime: DateFormula;
    begin
        // [FEATURE] [Transfer Route]
        // [SCENARIO 631788] Transfer-from Code validation copies route defaults to the header.
        Initialize();

        // [GIVEN] Locations and a transfer route with in-transit and shipping defaults.
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        LibraryInventory.CreateShippingAgent(ShippingAgent);
        Evaluate(ShippingTime, '<1D>');
        LibraryInventory.CreateShippingAgentService(ShippingAgentService, ShippingAgent.Code, ShippingTime);
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code,
            ShippingAgent.Code, ShippingAgentService.Code);

        // [GIVEN] A transfer order with only the destination location selected.
        LibraryInventory.CreateTransferHeader(TransferHeader, '', LocationTo.Code, '');

        // [WHEN] Transfer-from Code is validated.
        TransferHeader.Validate("Transfer-from Code", LocationFrom.Code);

        // [THEN] Route defaults are copied to the header.
        TransferHeader.TestField("In-Transit Code", LocationInTransit.Code);
        TransferHeader.TestField("Shipping Agent Code", ShippingAgent.Code);
        TransferHeader.TestField("Shipping Agent Service Code", ShippingAgentService.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferToValidateCopiesRouteDefaultsToHeader()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        ShippingAgent: Record "Shipping Agent";
        ShippingAgentService: Record "Shipping Agent Services";
        ShippingTime: DateFormula;
    begin
        // [FEATURE] [Transfer Route]
        // [SCENARIO 631788] Transfer-to Code validation copies route defaults to the header.
        Initialize();

        // [GIVEN] Locations and a transfer route with in-transit and shipping defaults.
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        LibraryInventory.CreateShippingAgent(ShippingAgent);
        Evaluate(ShippingTime, '<1D>');
        LibraryInventory.CreateShippingAgentService(ShippingAgentService, ShippingAgent.Code, ShippingTime);
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code,
            ShippingAgent.Code, ShippingAgentService.Code);

        // [GIVEN] A transfer order with only the source location selected.
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, '', '');

        // [WHEN] Transfer-to Code is validated.
        TransferHeader.Validate("Transfer-to Code", LocationTo.Code);

        // [THEN] Route defaults are copied to the header.
        TransferHeader.TestField("In-Transit Code", LocationInTransit.Code);
        TransferHeader.TestField("Shipping Agent Code", ShippingAgent.Code);
        TransferHeader.TestField("Shipping Agent Service Code", ShippingAgentService.Code);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferFromNonDirectRouteChangeFlow()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] A source-first route-change flow preserves non-direct line transit through an unmatched pair.
        // [GIVEN] A non-direct order with an item line and a route for two replacement locations.
        Initialize();
        CreateRoutesWithExistingTransferLine(TransferHeader, TransferLine, TransferRoute, false);

        // [WHEN] The source changes, leaving an unmatched location pair.
        TransferHeader.Validate("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferHeader.Modify(true);

        // [THEN] Header transit clears, but the non-direct line retains its transit.
        TransferHeader.TestField("In-Transit Code", '');
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");

        // [WHEN] The destination changes to complete the replacement route.
        TransferHeader.Validate("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferHeader.Modify(true);

        // [THEN] Both locations change without defaulting any unshipped quantity for receipt.
        TransferHeader.TestField("Direct Transfer", false);
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferLine.TestField("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferLine.TestField("Direct Transfer", false);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Ship", 1);
        TransferLine.TestField("Qty. to Receive", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferToNonDirectRouteChangeFlow()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] A destination-first route-change flow preserves non-direct line transit through an unmatched pair.
        // [GIVEN] A non-direct order with an item line and a route for two replacement locations.
        Initialize();
        CreateRoutesWithExistingTransferLine(TransferHeader, TransferLine, TransferRoute, false);

        // [WHEN] The destination changes, leaving an unmatched location pair.
        TransferHeader.Validate("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferHeader.Modify(true);

        // [THEN] Header transit clears, but the non-direct line retains its transit.
        TransferHeader.TestField("In-Transit Code", '');
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");

        // [WHEN] The source changes to complete the replacement route.
        TransferHeader.Validate("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferHeader.Modify(true);

        // [THEN] Both locations change without defaulting any unshipped quantity for receipt.
        TransferHeader.TestField("Direct Transfer", false);
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferLine.TestField("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferLine.TestField("Direct Transfer", false);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Ship", 1);
        TransferLine.TestField("Qty. to Receive", 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferFromDirectRouteChangeFlow()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] A source-first route-change flow synchronizes direct mode through an unmatched pair.
        // [GIVEN] A direct shipment-and-receipt order with an item line and a route for two replacement locations.
        Initialize();
        CreateRoutesWithExistingTransferLine(TransferHeader, TransferLine, TransferRoute, true);

        // [WHEN] The source changes, leaving an unmatched location pair.
        TransferHeader.Validate("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferHeader.Modify(true);

        // [THEN] The header and line become non-direct and no unshipped quantity defaults for receipt.
        TransferHeader.TestField("Direct Transfer", false);
        TransferHeader.TestField("In-Transit Code", '');
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Direct Transfer", false);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Receive", 0);
        TransferLine.TestField("Qty. to Receive (Base)", 0);

        // [WHEN] The destination changes to complete the replacement route.
        TransferHeader.Validate("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferHeader.Modify(true);

        // [THEN] Both locations change and the direct line again defaults matching shipment and receipt quantities.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferLine.TestField("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferLine.TestField("Direct Transfer", true);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Ship", 1);
        TransferLine.TestField("Qty. to Receive", 1);
        TransferLine.TestField("Qty. to Ship (Base)", 1);
        TransferLine.TestField("Qty. to Receive (Base)", 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferToDirectRouteChangeFlow()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] A destination-first route-change flow synchronizes direct mode through an unmatched pair.
        // [GIVEN] A direct shipment-and-receipt order with an item line and a route for two replacement locations.
        Initialize();
        CreateRoutesWithExistingTransferLine(TransferHeader, TransferLine, TransferRoute, true);

        // [WHEN] The destination changes, leaving an unmatched location pair.
        TransferHeader.Validate("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferHeader.Modify(true);

        // [THEN] The header and line become non-direct and no unshipped quantity defaults for receipt.
        TransferHeader.TestField("Direct Transfer", false);
        TransferHeader.TestField("In-Transit Code", '');
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Direct Transfer", false);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Receive", 0);
        TransferLine.TestField("Qty. to Receive (Base)", 0);

        // [WHEN] The source changes to complete the replacement route.
        TransferHeader.Validate("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferHeader.Modify(true);

        // [THEN] Both locations change and the direct line again defaults matching shipment and receipt quantities.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Transfer-from Code", TransferRoute."Transfer-from Code");
        TransferLine.TestField("Transfer-to Code", TransferRoute."Transfer-to Code");
        TransferLine.TestField("Direct Transfer", true);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Ship", 1);
        TransferLine.TestField("Qty. to Receive", 1);
        TransferLine.TestField("Qty. to Ship (Base)", 1);
        TransferLine.TestField("Qty. to Receive (Base)", 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferFromRouteSetsShipmentReceiptTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
    begin
        // [SCENARIO 650215] Selecting the source last inherits the shipment-and-receipt route's in-transit code.
        // [GIVEN] A shipment-and-receipt transfer route with an in-transit location.
        Initialize();
        CreateShipmentReceiptRouteWithTransit(TransferRoute);

        // [WHEN] The source location is selected last on the transfer order.
        CreateTransferHeaderFromRoute(TransferHeader, TransferRoute, false);

        // [THEN] The header is set to direct transfer with shipment-and-receipt posting and the route's in-transit code.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferToRouteSetsShipmentReceiptTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
    begin
        // [SCENARIO 650215] Selecting the destination last inherits the shipment-and-receipt route's in-transit code.
        // [GIVEN] A shipment-and-receipt transfer route with an in-transit location.
        Initialize();
        CreateShipmentReceiptRouteWithTransit(TransferRoute);

        // [WHEN] The destination location is selected last on the transfer order.
        CreateTransferHeaderFromRoute(TransferHeader, TransferRoute, true);

        // [THEN] The header is set to direct transfer with shipment-and-receipt posting and the route's in-transit code.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RouteShipmentReceiptTransitDefaultsQuantities()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
    begin
        // [SCENARIO 650215] A new direct shipment-and-receipt line with inherited transit defaults matching quantities.
        Initialize();

        // [GIVEN] A direct shipment-and-receipt order with transit and an item.
        CreateShipmentReceiptRouteWithTransit(TransferRoute);
        LibraryInventory.CreateItem(Item);
        CreateTransferHeaderFromRoute(TransferHeader, TransferRoute, true);

        // [WHEN] An item line is created without overriding the route's transit or receipt quantity.
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 10);

        // [THEN] Both ship and receipt quantities default to ten, including base quantities.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("Qty. to Ship", 10);
        TransferLine.TestField("Qty. to Receive", 10);
        TransferLine.TestField("Qty. to Ship (Base)", 10);
        TransferLine.TestField("Qty. to Receive (Base)", 10);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RouteShipmentReceiptTransitAlignsQuantityChanges()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] Changing shipment quantity on a direct line with transit also changes receipt quantity.
        Initialize();

        // [GIVEN] A direct shipment-and-receipt order with transit and a line for ten items.
        CreateShipmentReceiptRouteWithTransit(TransferRoute);
        CreateTransferHeaderFromRoute(TransferHeader, TransferRoute, true);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, LibraryInventory.CreateItemNo(), 10);

        // [WHEN] The shipment quantity is reduced to five.
        TransferLine.Validate("Qty. to Ship", 5);
        TransferLine.Modify(true);

        // [THEN] The read-only receipt quantity follows the shipment quantity.
        TransferLine.TestField("Qty. to Ship", 5);
        TransferLine.TestField("Qty. to Receive", 5);
        TransferLine.TestField("Qty. to Ship (Base)", 5);
        TransferLine.TestField("Qty. to Receive (Base)", 5);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure RouteShipmentReceiptTransitPostsAlignedQuantities()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Item: Record Item;
        TransferOrderPostYesNo: Codeunit "TransferOrder-Post (Yes/No)";
    begin
        // [SCENARIO 650215] A direct shipment-and-receipt order with inherited transit posts normally with a reduced shipment quantity.
        Initialize();

        // [GIVEN] An order with transit, ten items in stock, and an item line whose shipment quantity is reduced to five.
        CreateShipmentReceiptRouteWithTransit(TransferRoute);
        CreateItemWithPositiveInventory(Item, TransferRoute."Transfer-from Code", 10);
        CreateTransferHeaderFromRoute(TransferHeader, TransferRoute, true);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 10);
        TransferLine.Validate("Qty. to Ship", 5);
        TransferLine.Modify(true);

        // [WHEN] The order is posted through the normal Post action.
        TransferOrderPostYesNo.Run(TransferHeader);

        // [THEN] Shipment and receipt documents are posted and five items reach the destination.
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");
        VerifyItemLedgerEntriesForTransfer(Item."No.", TransferRoute."Transfer-from Code", TransferRoute."Transfer-to Code", -5, 5);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferFromRouteUpdatesShipmentReceiptTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] Changing the source updates the header and existing line to the new route's in-transit code.
        // [GIVEN] A transfer order with an existing line and a new shipment-and-receipt route.
        Initialize();

        // [WHEN] The source location is changed to use the new route.
        ChangeTransferRouteWithExistingLine(
            TransferHeader, TransferLine, TransferRoute, true, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [THEN] The header and existing line use the new route's shipment-and-receipt settings.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferToRouteUpdatesShipmentReceiptTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] Changing the destination updates the header and existing line to the new route's in-transit code.
        // [GIVEN] A transfer order with an existing line and a new shipment-and-receipt route.
        Initialize();

        // [WHEN] The destination location is changed to use the new route.
        ChangeTransferRouteWithExistingLine(
            TransferHeader, TransferLine, TransferRoute, false, Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [THEN] The header and existing line use the new route's shipment-and-receipt settings.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", TransferRoute."In-Transit Code");
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferFromRouteClearsDirectTransferTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] A source change to Direct Transfer posting clears transit on the header and existing line.
        // [GIVEN] A transfer order with an existing line and a new direct transfer route.
        Initialize();

        // [WHEN] The source location is changed to use the direct transfer route.
        ChangeTransferRouteWithExistingLine(
            TransferHeader, TransferLine, TransferRoute, true, Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [THEN] The header and existing line use direct transfer posting with no in-transit code.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        TransferHeader.TestField("In-Transit Code", '');
        TransferLine.TestField("In-Transit Code", '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferToRouteClearsDirectTransferTransit()
    var
        TransferRoute: Record "Transfer Route";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [SCENARIO 650215] A destination change to Direct Transfer posting clears transit on the header and existing line.
        // [GIVEN] A transfer order with an existing line and a new direct transfer route.
        Initialize();

        // [WHEN] The destination location is changed to use the direct transfer route.
        ChangeTransferRouteWithExistingLine(
            TransferHeader, TransferLine, TransferRoute, false, Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [THEN] The header and existing line use direct transfer posting with no in-transit code.
        TransferHeader.TestField("Direct Transfer", true);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        TransferHeader.TestField("In-Transit Code", '');
        TransferLine.TestField("In-Transit Code", '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ReceiptAndShipmentModeRequiresMatchingQuantities()
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferOrderPostYesNo: Codeunit "TransferOrder-Post (Yes/No)";
    begin
        // [FEATURE] [Direct Transfer] [Validation]
        // [SCENARIO 617394] "Shipment and Receipt" mode requires Qty to Ship = Qty to Receive
        Initialize();

        // [GIVEN] Two locations
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory
        LibraryInventory.CreateItem(Item);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, LibraryRandom.RandIntInRange(50, 100));

        // [GIVEN] Transfer Order with "Shipment and Receipt" mode
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        TransferHeader.Validate("Direct Transfer", true);
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.Modify(true);

        // [GIVEN] Transfer Line with Quantity = 10
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 10);

        // [WHEN] Set Qty. to Ship = 10 but Qty. to Receive = 5
        TransferLine.Validate("Qty. to Receive", 5);
        TransferLine.Modify(true);

        // [THEN] Posting should fail with error
        asserterror TransferOrderPostYesNo.Run(TransferHeader);
        Assert.ExpectedError('The quantity to ship and quantity to receive must be equal');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure InTransitCodeGetsClearedWhenDirectTransferIsTrue()
    var
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
    begin
        // [FEATURE] [Direct Transfer] [In-Transit]
        // [SCENARIO 617394] "Shipment and Receipt" mode allows using In-Transit Code
        Initialize();

        // [GIVEN] Three locations
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationInTransit);

        // [GIVEN] Transfer Order with "Shipment and Receipt" mode
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');

        // [WHEN] Direct Transfer is set to true
        TransferHeader.Validate("Direct Transfer", true);

        // [WHEN] In-Transit Code is set to ''
        TransferHeader.TestField("In-Transit Code", '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferModeBlocksInTransitCode()
    var
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [Direct Transfer] [In-Transit]
        // [SCENARIO 617394] "Direct Transfer" mode should have Direct Transfer = TRUE which blocks In-Transit Code on page
        Initialize();

        // [GIVEN] Two locations
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);

        // [GIVEN] Transfer Order with "Direct Transfer" mode
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        TransferHeader.Validate("Direct Transfer", true);
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        TransferHeader.Modify(true);

        // [THEN] Direct Transfer checkbox is TRUE (which makes In-Transit Code disabled on page)
        TransferHeader.TestField("Direct Transfer", true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferPostingClearsInTransitCodeWhenSetToDirectTransferMode()
    var
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
    begin
        // [FEATURE] [Direct Transfer] [In-Transit]
        // [SCENARIO 631788] Validating Direct Transfer Posting = "Direct Transfer" clears In-Transit Code on the header.
        Initialize();

        // [GIVEN] Locations and an in-transit location.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);

        // [GIVEN] Direct Transfer order in "Shipment and Receipt" mode with In-Transit Code entered.
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        TransferHeader.Validate("Direct Transfer", true);
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.Validate("In-Transit Code", LocationInTransit.Code);
        TransferHeader.Modify(true);

        // [WHEN] Direct Transfer Posting is changed to "Direct Transfer".
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [THEN] In-Transit Code is automatically cleared.
        TransferHeader.TestField("In-Transit Code", '');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferPostingChecksInboundWhseHandlingOnTransferToLocation()
    var
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
    begin
        // [FEATURE] [Direct Transfer] [Warehouse]
        // [SCENARIO 631788] Validating Direct Transfer Posting checks inbound warehouse handling requirements on Transfer-to location.
        Initialize();

        // [GIVEN] From location without WMS and To location requiring receive.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWMS(LocationTo, false, false, false, true, false);

        // [GIVEN] Direct Transfer order in "Direct Transfer" posting mode.
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');

        // [WHEN] Direct Transfer is set to true which sets Direct Transfer Posting to "Shipment and Receipt".
        asserterror TransferHeader.Validate("Direct Transfer", true);

        // [THEN] Validation fails because Transfer-to location has inbound warehouse handling enabled.
        Assert.ExpectedError(LocationTo.FieldCaption("Require Receive"));
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferHeaderDirectTransferPostingErrorsIfDirectTransferIsFalse()
    var
        TransferHeader: Record "Transfer Header";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        Item: Record Item;
    begin
        // [FEATURE] [Direct Transfer] [Receipt and Shipment]
        // [SCENARIO 617394] Transfer Order errors if Direct Transfer Posting is set without switching "Direct Transfer" ON
        Initialize();

        // [GIVEN] Three locations: From, To, and In-Transit
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);

        // [GIVEN] Item with inventory at From location
        LibraryInventory.CreateItem(Item);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, LibraryRandom.RandIntInRange(50, 100));

        // [GIVEN] Create Transfer Order with "Shipment and Receipt" mode
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code);
        TransferHeader.Validate("Direct Transfer", false);

        // [WHEN] Try to set "Direct Transfer Posting" to "Shipment and Receipt" without switching "Direct Transfer" ON
        asserterror TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        // [THEN] Error is raised
        Assert.ExpectedError(TransferHeader.FieldCaption("Direct Transfer"));

        // [WHEN] Try to set "Direct Transfer Posting" to "Direct Transfer" without switching "Direct Transfer" ON
        asserterror TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        // [THEN] Error is raised
        Assert.ExpectedError(TransferHeader.FieldCaption("Direct Transfer"));

        // [WHEN] Set "Direct Transfer" to TRUE, then set "Direct Transfer Posting" to "Shipment and Receipt"
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::" ");
        // [THEN] No error should occur
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferHeaderDirectTransferModeVerifyDocs()
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        DirectTransHeader: Record "Direct Trans. Header";
        TransferShipmentHeader: Record "Transfer Shipment Header";
        TransferReceiptHeader: Record "Transfer Receipt Header";
    begin
        // [FEATURE] [Direct Transfer] [Direct Transfer Mode]
        // [SCENARIO 617394] Transfer Order with "Direct Transfer" mode creates single Posted Direct Transfer
        Initialize();

        // [GIVEN] Two locations: From and To
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item with inventory at From location
        LibraryInventory.CreateItem(Item);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, LibraryRandom.RandIntInRange(50, 100));

        // [GIVEN] Create Transfer Order with "Direct Transfer" mode
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
        TransferHeader.Validate("Direct Transfer", true);
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        TransferHeader.Modify(true);

        // [GIVEN] Create Transfer Line
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", LibraryRandom.RandInt(10));

        // [WHEN] Post Transfer Order
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] Posted Direct Transfer is created
        DirectTransHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsNotEmpty(DirectTransHeader);

        // [THEN] No Transfer Shipment or Receipt created
        TransferShipmentHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsEmpty(TransferShipmentHeader);

        TransferReceiptHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordIsEmpty(TransferReceiptHeader);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    [Scope('OnPrem')]
    procedure PostAndPrintWhseShipmentDirectTransferMode()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        DirectTransferHeader: Record "Direct Trans. Header";
        Quantity: Decimal;
    begin
        // [FEATURE] [AI test 0.4]
        // [SCENARIO] Post & Print warehouse shipment for direct transfer with Direct Transfer posting mode does not error
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Direct Transfer"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");

        // [GIVEN] Location "FROM" with "Require Shipment" = TRUE
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);

        // [GIVEN] Location "TO" without warehouse requirements
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);

        // [GIVEN] Item "I" with positive inventory at location "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Direct Transfer Order from "FROM" to "TO"
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Direct Transfer");

        // [GIVEN] Transfer Order is released
        LibraryInventory.ReleaseTransferOrder(TransferHeader);

        // [GIVEN] Warehouse Shipment "WS" is created from Transfer Order
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryWarehouse.AutofillQtyToShipWhseShipment(WarehouseShipmentHeader);

        // [WHEN] Post Warehouse Shipment.
        PostWarehouseShipment(WarehouseShipmentHeader);

        // [THEN] Direct Transfer Header is created (no error occurred)
        DirectTransferHeader.SetRange("Transfer Order No.", TransferHeader."No.");
        Assert.RecordCount(DirectTransferHeader, 1);

        // [THEN] Inventory moved correctly from "FROM" to "TO"
        VerifyItemLedgerEntriesForDirectTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;


    [Test]
    [Scope('OnPrem')]
    procedure DirectTransferShipmentAndReceiptWithInTransitPostsViaInTransit()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Quantity: Decimal;
    begin
        // [SCENARIO 631788] Direct Transfer with "Shipment and Receipt" posting type and an In-Transit Code entered on the order:
        // items are first moved FROM → In-Transit (shipment leg) then In-Transit → TO (receipt leg) in one transaction.
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Inventory Setup has "Direct Transfer Posting" = "Shipment and Receipt"
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");

        // [GIVEN] Locations "FROM", "TO" and an In-Transit location
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);

        // [GIVEN] Item with positive inventory at "FROM"
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] A Transfer Header created without an In-Transit Code
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');

        // [WHEN] "Direct Transfer" is set to TRUE, posting is set to "Shipment and Receipt", and In-Transit Code is entered manually
        TransferHeader.Validate("Direct Transfer", true);
        TransferHeader.Validate("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.Validate("In-Transit Code", LocationInTransit.Code);
        TransferHeader.Modify(true);

        // [THEN] "In-Transit Code" is stored on the order and used during posting
        Assert.AreEqual(
            LocationInTransit.Code,
            TransferHeader."In-Transit Code",
            InTransitCodeNotClearedErr);

        // [WHEN] Transfer line is added and the order is posted
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", Quantity);
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] An item ledger entry moves items FROM → In-Transit (shipment leg)
        VerifyItemLedgerEntryByLocationAndSign(Item."No.", LocationInTransit.Code, true, Quantity);

        // [THEN] An item ledger entry moves items In-Transit → TO (receipt leg)
        VerifyItemLedgerEntryByLocationAndSign(Item."No.", LocationInTransit.Code, false, -Quantity);

        // [THEN] Net movement: FROM loses Qty, TO gains Qty
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectManualDirectTransferWithPutaway()
    var
        TransferHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer] [Warehouse]
        // [SCENARIO] A manually selected direct transfer can be deselected for a put-away destination.
        Initialize();

        // [GIVEN] Order "T" has two unposted direct lines and a put-away destination.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");
        CreateTransferForDeselection(TransferHeader, false, true, false);

        // [WHEN] Direct Transfer is deselected.
        TransferHeader.Validate("Direct Transfer", false);
        Commit();

        // [THEN] Header and lines are non-direct and release requires an in-transit location.
        VerifyDeselectedTransferAndRelease(TransferHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectManualDirectTransferWithReceiveAndPutaway()
    var
        TransferHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer] [Warehouse]
        // [SCENARIO] A manually selected direct transfer can be deselected for a receipt and put-away destination.
        Initialize();

        // [GIVEN] Order "T" has two unposted direct lines and a receipt and put-away destination.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");
        CreateTransferForDeselection(TransferHeader, false, true, true);

        // [WHEN] Direct Transfer is deselected.
        TransferHeader.Validate("Direct Transfer", false);
        Commit();

        // [THEN] Header and lines are non-direct and release requires an in-transit location.
        VerifyDeselectedTransferAndRelease(TransferHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectRouteDirectTransferWithPutaway()
    var
        TransferHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer] [Transfer Route] [Warehouse]
        // [SCENARIO] A route-initialized direct transfer can be deselected for a put-away destination.
        Initialize();

        // [GIVEN] Order "T" inherits direct posting from its route and has two unposted lines.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");
        CreateTransferForDeselection(TransferHeader, true, true, false);

        // [WHEN] Direct Transfer is deselected.
        TransferHeader.Validate("Direct Transfer", false);
        Commit();

        // [THEN] Header and lines are non-direct and release requires an in-transit location.
        VerifyDeselectedTransferAndRelease(TransferHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectRouteDirectTransferWithReceiveAndPutaway()
    var
        TransferHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer] [Transfer Route] [Warehouse]
        // [SCENARIO] A route-initialized direct transfer can be deselected for a receipt and put-away destination.
        Initialize();

        // [GIVEN] Order "T" inherits direct posting from its route and has two unposted lines.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");
        CreateTransferForDeselection(TransferHeader, true, true, true);

        // [WHEN] Direct Transfer is deselected.
        TransferHeader.Validate("Direct Transfer", false);
        Commit();

        // [THEN] Header and lines are non-direct and release requires an in-transit location.
        VerifyDeselectedTransferAndRelease(TransferHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectDirectTransferWithoutWarehouseRequirements()
    var
        TransferHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer]
        // [SCENARIO] Deselecting a direct transfer without warehouse requirements still requires in-transit handling.
        Initialize();

        // [GIVEN] Order "T" has two unposted direct lines and no warehouse requirements.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Direct Transfer");
        CreateTransferForDeselection(TransferHeader, false, false, false);

        // [WHEN] Direct Transfer is deselected.
        TransferHeader.Validate("Direct Transfer", false);
        Commit();

        // [THEN] Header and lines are non-direct and release requires an in-transit location.
        VerifyDeselectedTransferAndRelease(TransferHeader);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectDirectTransferRejectsPartiallyShippedLines()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer]
        // [SCENARIO] Deselecting a partially posted direct transfer retains the shipped-quantity safeguard.
        Initialize();

        // [GIVEN] Order "T" has shipped five of ten items.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, 10);
        CreateDirectTransferOrder(
            TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', 10,
            TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferLine.Validate("Qty. to Ship", 5);
        TransferLine.Modify(true);
        LibraryInventory.PostTransferHeader(TransferHeader, true, false);
        LibraryInventory.ReopenTransferOrder(TransferHeader);
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        Assert.AreEqual(5, TransferLine."Quantity Shipped", 'The fixture must be partially shipped.');

        // [WHEN] Direct Transfer is deselected.
        asserterror TransferHeader.Validate("Direct Transfer", false);

        // [THEN] The line cannot be reinitialized after shipment.
        Assert.ExpectedError('Quantity Shipped must be equal to ''0''');
        Assert.ExpectedErrorCode('TestField');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DeselectDirectTransferRetainsWarehouseLineProtection()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
    begin
        // [FEATURE] [AI test 0.3] [Direct Transfer] [Warehouse Shipment]
        // [SCENARIO] Deselecting a direct transfer cannot reinitialize a warehouse-protected line.
        Initialize();

        // [GIVEN] Order "T" has a warehouse shipment for its unposted line.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, 10);
        CreateDirectTransferOrder(
            TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', 10,
            TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        LibraryInventory.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        FindWarehouseShipmentHeader(WarehouseShipmentHeader, TransferHeader."No.");
        LibraryInventory.ReopenTransferOrder(TransferHeader);

        // [WHEN] Direct Transfer is deselected.
        asserterror TransferHeader.Validate("Direct Transfer", false);

        // [THEN] Existing warehouse source-line protection rejects the change.
        Assert.ExpectedError('must not be changed when a Warehouse Shipment Line');
        Assert.ExpectedErrorCode('NCLCSRTS:TableErrorStr');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EnableDirectTransferRetainsWarehouseLineProtection()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        TransferHeader: Record "Transfer Header";
        TransferHeaderBefore: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        TransferLineBefore: Record "Transfer Line";
        OutboundReservationEntry: Record "Reservation Entry";
        InventoryReservationEntry: Record "Reservation Entry";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseShipmentHeaderBefore: Record "Warehouse Shipment Header";
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
        WarehouseShipmentLineBefore: Record "Warehouse Shipment Line";
    begin
        // [SCENARIO 652555] Enabling Direct Transfer rejects an actual warehouse shipment without losing alternate-UOM reservations.
        Initialize();

        // [GIVEN] Twenty base units of an untracked item, a shipment-required source and an ordinary destination.
        SetDirectTransferPostingMode(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt");
        CreateLocationWithWarehouseSetup(LocationFrom, false, false, false, false, true);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, 20);
        Item.TestField("Item Tracking Code", '');
        Item.TestField("Order Tracking Policy", Item."Order Tracking Policy"::None);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", 2);

        // [GIVEN] A non-direct transfer for ten boxes, with eight boxes (sixteen base units) reserved from inventory.
        CreateTransferOrderHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, false);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 10);
        TransferLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        TransferLine.Modify(true);
        ReserveTransferLineFromInventory(TransferLine, 8, OutboundReservationEntry, InventoryReservationEntry);
        LibraryInventory.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        LibraryInventory.ReopenTransferOrder(TransferHeader);

        // [GIVEN] Fresh snapshots after reopening include an actual, unshipped warehouse line and the original reservation pair.
        TransferHeader.Get(TransferHeader."No.");
        TransferHeader.TestField(Status, TransferHeader.Status::Open);
        TransferHeader.TestField("Direct Transfer", false);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::" ");
        TransferHeader.TestField("In-Transit Code");
        TransferHeaderBefore := TransferHeader;
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Unit of Measure Code", ItemUnitOfMeasure.Code);
        TransferLine.TestField("Qty. per Unit of Measure", 2);
        TransferLine.TestField(Quantity, 10);
        VerifyReservedTransferLine(TransferLine, false, 8);
        TransferLineBefore := TransferLine;
        VerifyReservationEntryUnchanged(OutboundReservationEntry);
        VerifyReservationEntryUnchanged(InventoryReservationEntry);
        OutboundReservationEntry.Get(OutboundReservationEntry."Entry No.", false);
        InventoryReservationEntry.Get(InventoryReservationEntry."Entry No.", true);
        WarehouseShipmentLine.SetSourceFilter(Database::"Transfer Line", 0, TransferHeader."No.", TransferLine."Line No.", true);
        Assert.RecordCount(WarehouseShipmentLine, 1);
        WarehouseShipmentLine.FindFirst();
        WarehouseShipmentLine.TestField("Source Document", WarehouseShipmentLine."Source Document"::"Outbound Transfer");
        WarehouseShipmentLine.TestField("Item No.", Item."No.");
        WarehouseShipmentLine.TestField("Location Code", LocationFrom.Code);
        WarehouseShipmentLine.TestField("Unit of Measure Code", ItemUnitOfMeasure.Code);
        WarehouseShipmentLine.TestField("Qty. per Unit of Measure", 2);
        WarehouseShipmentLine.TestField(Quantity, 10);
        WarehouseShipmentLine.TestField("Qty. (Base)", 20);
        WarehouseShipmentLine.TestField("Qty. Outstanding", 10);
        WarehouseShipmentLine.TestField("Qty. Outstanding (Base)", 20);
        WarehouseShipmentLine.TestField("Qty. Shipped", 0);
        WarehouseShipmentLine.TestField("Qty. Shipped (Base)", 0);
        WarehouseShipmentLineBefore := WarehouseShipmentLine;
        WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");
        WarehouseShipmentHeaderBefore := WarehouseShipmentHeader;
        // Preserve the fixture across ASSERTERROR rollback so fresh reads test the rejected operation's persisted effects.
        Commit();

        // [WHEN] Direct Transfer is enabled on the reopened order.
        asserterror TransferHeader.Validate("Direct Transfer", true);

        // [THEN] Standard warehouse source-line protection rejects the change.
        Assert.ExpectedError('must not be changed when a Warehouse Shipment Line');
        Assert.ExpectedErrorCode('NCLCSRTS:TableErrorStr');

        // [THEN] The persisted header and line remain non-direct, retaining routing, UOM, quantities and both reservations.
        TransferHeader.Get(TransferHeaderBefore."No.");
        TransferHeader.TestField(SystemId, TransferHeaderBefore.SystemId);
        TransferHeader.TestField(Status, TransferHeaderBefore.Status);
        TransferHeader.TestField("Direct Transfer", false);
        TransferHeader.TestField("Direct Transfer Posting", TransferHeaderBefore."Direct Transfer Posting");
        TransferHeader.TestField("In-Transit Code", TransferHeaderBefore."In-Transit Code");
        TransferHeader.TestField("Transfer-from Code", TransferHeaderBefore."Transfer-from Code");
        TransferHeader.TestField("Transfer-to Code", TransferHeaderBefore."Transfer-to Code");
        VerifyReservedTransferLine(TransferLineBefore, false, 8);
        TransferLine.Get(TransferLineBefore."Document No.", TransferLineBefore."Line No.");
        TransferLine.TestField(SystemId, TransferLineBefore.SystemId);
        TransferLine.TestField(Status, TransferLineBefore.Status);
        TransferLine.TestField("In-Transit Code", TransferLineBefore."In-Transit Code");
        TransferLine.TestField("Transfer-from Code", TransferLineBefore."Transfer-from Code");
        TransferLine.TestField("Transfer-to Code", TransferLineBefore."Transfer-to Code");
        TransferLine.TestField("Dimension Set ID", TransferLineBefore."Dimension Set ID");
        TransferLine.TestField("Qty. to Ship", TransferLineBefore."Qty. to Ship");
        TransferLine.TestField("Qty. to Ship (Base)", TransferLineBefore."Qty. to Ship (Base)");
        TransferLine.TestField("Qty. to Receive", TransferLineBefore."Qty. to Receive");
        TransferLine.TestField("Qty. to Receive (Base)", TransferLineBefore."Qty. to Receive (Base)");
        TransferLine.TestField("Qty. Shipped (Base)", TransferLineBefore."Qty. Shipped (Base)");
        TransferLine.TestField("Qty. Received (Base)", TransferLineBefore."Qty. Received (Base)");
        VerifyReservationEntryUnchanged(OutboundReservationEntry);
        VerifyReservationEntryUnchanged(InventoryReservationEntry);

        // [THEN] The same warehouse header and line retain their source, identity, status and unit/base quantities.
        WarehouseShipmentHeader.Get(WarehouseShipmentHeaderBefore."No.");
        WarehouseShipmentHeader.TestField(SystemId, WarehouseShipmentHeaderBefore.SystemId);
        WarehouseShipmentHeader.TestField("Location Code", WarehouseShipmentHeaderBefore."Location Code");
        WarehouseShipmentHeader.TestField(Status, WarehouseShipmentHeaderBefore.Status);
        WarehouseShipmentHeader.TestField("Document Status", WarehouseShipmentHeaderBefore."Document Status");
        Assert.RecordCount(WarehouseShipmentLine, 1);
        WarehouseShipmentLine.Get(WarehouseShipmentLineBefore."No.", WarehouseShipmentLineBefore."Line No.");
        WarehouseShipmentLine.TestField(SystemId, WarehouseShipmentLineBefore.SystemId);
        WarehouseShipmentLine.TestField("Source Type", WarehouseShipmentLineBefore."Source Type");
        WarehouseShipmentLine.TestField("Source Subtype", WarehouseShipmentLineBefore."Source Subtype");
        WarehouseShipmentLine.TestField("Source No.", WarehouseShipmentLineBefore."Source No.");
        WarehouseShipmentLine.TestField("Source Line No.", WarehouseShipmentLineBefore."Source Line No.");
        WarehouseShipmentLine.TestField("Source Document", WarehouseShipmentLineBefore."Source Document");
        WarehouseShipmentLine.TestField("Item No.", WarehouseShipmentLineBefore."Item No.");
        WarehouseShipmentLine.TestField("Variant Code", WarehouseShipmentLineBefore."Variant Code");
        WarehouseShipmentLine.TestField("Location Code", WarehouseShipmentLineBefore."Location Code");
        WarehouseShipmentLine.TestField(Status, WarehouseShipmentLineBefore.Status);
        WarehouseShipmentLine.TestField("Unit of Measure Code", WarehouseShipmentLineBefore."Unit of Measure Code");
        WarehouseShipmentLine.TestField("Qty. per Unit of Measure", WarehouseShipmentLineBefore."Qty. per Unit of Measure");
        WarehouseShipmentLine.TestField(Quantity, WarehouseShipmentLineBefore.Quantity);
        WarehouseShipmentLine.TestField("Qty. (Base)", WarehouseShipmentLineBefore."Qty. (Base)");
        WarehouseShipmentLine.TestField("Qty. Outstanding", WarehouseShipmentLineBefore."Qty. Outstanding");
        WarehouseShipmentLine.TestField("Qty. Outstanding (Base)", WarehouseShipmentLineBefore."Qty. Outstanding (Base)");
        WarehouseShipmentLine.TestField("Qty. to Ship", WarehouseShipmentLineBefore."Qty. to Ship");
        WarehouseShipmentLine.TestField("Qty. to Ship (Base)", WarehouseShipmentLineBefore."Qty. to Ship (Base)");
        WarehouseShipmentLine.TestField("Qty. Shipped", WarehouseShipmentLineBefore."Qty. Shipped");
        WarehouseShipmentLine.TestField("Qty. Shipped (Base)", WarehouseShipmentLineBefore."Qty. Shipped (Base)");
        WarehouseShipmentLine.TestField("Qty. Picked", WarehouseShipmentLineBefore."Qty. Picked");
        WarehouseShipmentLine.TestField("Qty. Picked (Base)", WarehouseShipmentLineBefore."Qty. Picked (Base)");
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ToggleDirectTransferPreservesUOMDirectPosting()
    begin
        // [SCENARIO 652555] Disabling and enabling Direct Transfer preserves alternate and base units with Direct Transfer posting.
        Initialize();
        VerifyToggleDirectTransferPreservesUOM(Enum::"Direct Transfer Posting Type"::"Direct Transfer", 10, 0, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ToggleDirectTransferPreservesUOMShipmentReceipt()
    begin
        // [SCENARIO 652555] Disabling and enabling Direct Transfer preserves alternate and base units with Shipment and Receipt posting.
        Initialize();
        VerifyToggleDirectTransferPreservesUOM(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt", 10, 0, 0);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ToggleDirectTransferPreservesUOMRoundingDirectPosting()
    begin
        // [SCENARIO 652555] Toggling Direct Transfer preserves fractional quantities and UOM rounding precisions with Direct Transfer posting.
        Initialize();
        VerifyToggleDirectTransferPreservesUOM(Enum::"Direct Transfer Posting Type"::"Direct Transfer", 10.5, 0.5, 0.1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure ToggleDirectTransferPreservesUOMRoundingShipmentReceipt()
    begin
        // [SCENARIO 652555] Toggling Direct Transfer preserves fractional quantities and UOM rounding precisions with Shipment and Receipt posting.
        Initialize();
        VerifyToggleDirectTransferPreservesUOM(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt", 10.5, 0.5, 0.1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DisableDirectTransferPreservesReservationsDirectPosting()
    begin
        // [SCENARIO 652555] Disabling Direct Transfer preserves partial reservations in the selected UOM with Direct Transfer posting.
        Initialize();
        VerifyToggleDirectTransferPreservesReservations(Enum::"Direct Transfer Posting Type"::"Direct Transfer", true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EnableDirectTransferPreservesReservationsDirectPosting()
    begin
        // [SCENARIO 652555] Enabling Direct Transfer preserves partial reservations in the selected UOM with Direct Transfer posting.
        Initialize();
        VerifyToggleDirectTransferPreservesReservations(Enum::"Direct Transfer Posting Type"::"Direct Transfer", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DisableDirectTransferPreservesReservationsShipmentReceipt()
    begin
        // [SCENARIO 652555] Disabling Direct Transfer preserves partial reservations in the selected UOM with Shipment and Receipt posting.
        Initialize();
        VerifyToggleDirectTransferPreservesReservations(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt", true);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure EnableDirectTransferPreservesReservationsShipmentReceipt()
    begin
        // [SCENARIO 652555] Enabling Direct Transfer preserves partial reservations in the selected UOM with Shipment and Receipt posting.
        Initialize();
        VerifyToggleDirectTransferPreservesReservations(Enum::"Direct Transfer Posting Type"::"Shipment and Receipt", false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectShipmentAndReceiptWithInTransitSetBeforeLinesLocationMandatory()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [In-Transit] [Location Mandatory]
        // [SCENARIO 660065] Direct transfer "Shipment and Receipt" with In-Transit Code set before lines posts through the in-transit location when Location Mandatory is on.
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Locations "FROM", "TO" and in-transit location "TRANSIT"; item with inventory at "FROM".
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Inventory Setup has "Location Mandatory" = true.
        LibraryInventory.SetLocationMandatory(true);

        // [GIVEN] Direct transfer order with "Shipment and Receipt" posting and In-Transit Code = "TRANSIT" set before adding lines.
        CreateDirectTransferOrderHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.Validate("In-Transit Code", LocationInTransit.Code);
        TransferHeader.Modify(true);
        CreateDirectTransferLine(TransferHeader, TransferLine, Item."No.", '', Quantity);
        TransferLine.TestField("Qty. to Ship", Quantity);
        TransferLine.TestField("Qty. to Receive", Quantity);

        // [WHEN] Post the transfer order.
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] Transfer shipment and receipt are posted.
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");

        // [THEN] Item ledger entries move the item "FROM" -> "TRANSIT" -> "TO".
        VerifyItemLedgerEntriesViaInTransit(Item."No.", LocationFrom.Code, LocationInTransit.Code, LocationTo.Code, Quantity);

        LibraryInventory.SetLocationMandatory(false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectShipmentAndReceiptWithInTransitSetAfterLinesLocationMandatory()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [In-Transit] [Location Mandatory]
        // [SCENARIO 660065] Direct transfer "Shipment and Receipt" with In-Transit Code set after lines posts through the in-transit location when Location Mandatory is on.
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Locations "FROM", "TO" and in-transit location "TRANSIT"; item with inventory at "FROM".
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Inventory Setup has "Location Mandatory" = true.
        LibraryInventory.SetLocationMandatory(true);

        // [GIVEN] Direct transfer order with "Shipment and Receipt" posting and a line.
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");

        // [GIVEN] In-Transit Code = "TRANSIT" set after the line was added.
        TransferHeader.Validate("In-Transit Code", LocationInTransit.Code);
        TransferHeader.Modify(true);
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("In-Transit Code", LocationInTransit.Code);
        TransferLine.TestField("Qty. to Ship", Quantity);
        TransferLine.TestField("Qty. to Receive", Quantity);

        // [WHEN] Post the transfer order.
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] Transfer shipment and receipt are posted.
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");

        // [THEN] Item ledger entries move the item "FROM" -> "TRANSIT" -> "TO".
        VerifyItemLedgerEntriesViaInTransit(Item."No.", LocationFrom.Code, LocationInTransit.Code, LocationTo.Code, Quantity);

        LibraryInventory.SetLocationMandatory(false);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DirectShipmentAndReceiptWithoutInTransitLocationMandatory()
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Quantity: Decimal;
    begin
        // [FEATURE] [Direct Transfer] [Location Mandatory]
        // [SCENARIO 660065] Direct transfer "Shipment and Receipt" without In-Transit Code still posts when Location Mandatory is on.
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(10, 100);

        // [GIVEN] Locations "FROM" and "TO"; item with inventory at "FROM".
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, Quantity);

        // [GIVEN] Inventory Setup has "Location Mandatory" = true.
        LibraryInventory.SetLocationMandatory(true);

        // [GIVEN] Direct transfer order with "Shipment and Receipt" posting and blank In-Transit Code.
        CreateDirectTransferOrder(TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', Quantity, TransferHeader."Direct Transfer Posting"::"Shipment and Receipt");
        TransferHeader.TestField("In-Transit Code", '');

        // [WHEN] Post the transfer order.
        LibraryInventory.PostDirectTransferOrder(TransferHeader);

        // [THEN] Transfer shipment and receipt are posted and the item moved from "FROM" to "TO".
        VerifyTransferShipmentAndReceiptPosted(TransferHeader."No.");
        VerifyItemLedgerEntriesForTransfer(Item."No.", LocationFrom.Code, LocationTo.Code, -Quantity, Quantity);

        LibraryInventory.SetLocationMandatory(false);
    end;

    local procedure VerifyToggleDirectTransferPreservesReservations(PostingMode: Enum "Direct Transfer Posting Type"; InitialDirectTransfer: Boolean)
    begin
        SetDirectTransferPostingMode(PostingMode);
        // Each case creates fresh inventory and a fresh order; neither direction relies on a previous toggle.
        VerifyReservedTransferUOMAfterToggle(PostingMode, InitialDirectTransfer, 2, 5);
        // Sixteen reserved base units exceed the transient quantity of ten when the factor is incorrectly reset to one.
        VerifyReservedTransferUOMAfterToggle(PostingMode, InitialDirectTransfer, 2, 8);
        VerifyReservedTransferUOMAfterToggle(PostingMode, InitialDirectTransfer, 1, 8);
    end;

    local procedure VerifyReservedTransferUOMAfterToggle(PostingMode: Enum "Direct Transfer Posting Type"; InitialDirectTransfer: Boolean; QtyPerUnitOfMeasure: Decimal; ReservedQuantity: Decimal)
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        OutboundReservationEntry: Record "Reservation Entry";
        InventoryReservationEntry: Record "Reservation Entry";
    begin
        // [GIVEN] Ordinary locations and twenty posted base units of an untracked item, with no variant or warehouse documents.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, 20);
        Item.TestField("Item Tracking Code", '');
        Item.TestField("Order Tracking Policy", Item."Order Tracking Policy"::None);
        if QtyPerUnitOfMeasure = 1 then
            ItemUnitOfMeasure.Get(Item."No.", Item."Base Unit of Measure")
        else
            LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", QtyPerUnitOfMeasure);

        // [GIVEN] Ten boxes of two base units (or twenty base units for the control), reserved outbound against actual inventory.
        CreateTransferOrderHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, InitialDirectTransfer);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 20 / QtyPerUnitOfMeasure);
        TransferLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        TransferLine.Modify(true);
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
        TransferLine.TestField("Qty. per Unit of Measure", QtyPerUnitOfMeasure);
        TransferLine.TestField(Quantity, 20 / QtyPerUnitOfMeasure);
        TransferLine.TestField("Quantity (Base)", 20);
        ReserveTransferLineFromInventory(TransferLine, ReservedQuantity, OutboundReservationEntry, InventoryReservationEntry);
        VerifyReservedTransferLine(TransferLine, InitialDirectTransfer, ReservedQuantity);

        // [WHEN] The header's normal validation toggles Direct Transfer once.
        TransferHeader.Get(TransferHeader."No.");
        TransferHeader.TestField("Direct Transfer", InitialDirectTransfer);
        TransferHeader.Validate("Direct Transfer", not InitialDirectTransfer);

        // [THEN] Fresh reads retain the selected UOM, quantity, displayed reservation and both original reservation entries.
        TransferHeader.Get(TransferHeader."No.");
        TransferHeader.TestField(Status, TransferHeader.Status::Open);
        TransferHeader.TestField("Direct Transfer", not InitialDirectTransfer);
        TransferHeader.TestField("In-Transit Code", '');
        if InitialDirectTransfer then
            TransferHeader.TestField("Direct Transfer Posting", TransferHeader."Direct Transfer Posting"::" ")
        else
            TransferHeader.TestField("Direct Transfer Posting", PostingMode);
        VerifyReservedTransferLine(TransferLine, not InitialDirectTransfer, ReservedQuantity);
        VerifyReservationEntryUnchanged(OutboundReservationEntry);
        VerifyReservationEntryUnchanged(InventoryReservationEntry);
    end;

    local procedure ReserveTransferLineFromInventory(TransferLine: Record "Transfer Line"; ReservedQuantity: Decimal; var OutboundReservationEntry: Record "Reservation Entry"; var InventoryReservationEntry: Record "Reservation Entry")
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
        ReservationManagement: Codeunit "Reservation Management";
        FullAutoReservation: Boolean;
        ReservedQuantityBase: Decimal;
    begin
        ReservedQuantityBase := ReservedQuantity * TransferLine."Qty. per Unit of Measure";
        ReservationManagement.SetReservSource(TransferLine, Enum::"Transfer Direction"::Outbound);
        ReservationManagement.AutoReserve(
            FullAutoReservation, TransferLine.Description, TransferLine."Shipment Date", ReservedQuantity, ReservedQuantityBase);
        Assert.IsTrue(FullAutoReservation, 'The requested partial quantity must be reserved from posted inventory.');

        TransferLine.SetReservationFilters(OutboundReservationEntry, Enum::"Transfer Direction"::Outbound);
        Assert.RecordCount(OutboundReservationEntry, 1);
        OutboundReservationEntry.FindFirst();
        OutboundReservationEntry.TestField(Positive, false);
        OutboundReservationEntry.TestField("Reservation Status", OutboundReservationEntry."Reservation Status"::Reservation);
        OutboundReservationEntry.TestField(Quantity, -ReservedQuantity);
        OutboundReservationEntry.TestField("Quantity (Base)", -ReservedQuantityBase);
        OutboundReservationEntry.TestField("Qty. per Unit of Measure", TransferLine."Qty. per Unit of Measure");
        OutboundReservationEntry.TestField("Qty. to Handle (Base)", -ReservedQuantityBase);
        OutboundReservationEntry.TestField("Qty. to Invoice (Base)", -ReservedQuantityBase);

        InventoryReservationEntry.Get(OutboundReservationEntry."Entry No.", true);
        InventoryReservationEntry.TestField("Reservation Status", InventoryReservationEntry."Reservation Status"::Reservation);
        InventoryReservationEntry.TestField("Source Type", Database::"Item Ledger Entry");
        InventoryReservationEntry.TestField("Item No.", TransferLine."Item No.");
        InventoryReservationEntry.TestField("Location Code", TransferLine."Transfer-from Code");
        InventoryReservationEntry.TestField("Variant Code", '');
        InventoryReservationEntry.TestField(Quantity, ReservedQuantityBase);
        InventoryReservationEntry.TestField("Quantity (Base)", ReservedQuantityBase);
        InventoryReservationEntry.TestField("Qty. per Unit of Measure", 1);
        InventoryReservationEntry.TestField("Qty. to Handle (Base)", ReservedQuantityBase);
        InventoryReservationEntry.TestField("Qty. to Invoice (Base)", ReservedQuantityBase);
        ItemLedgerEntry.Get(InventoryReservationEntry."Source Ref. No.");
        ItemLedgerEntry.TestField("Item No.", TransferLine."Item No.");
        ItemLedgerEntry.TestField("Location Code", TransferLine."Transfer-from Code");
        ItemLedgerEntry.TestField("Variant Code", '');
        ItemLedgerEntry.TestField("Entry Type", ItemLedgerEntry."Entry Type"::"Positive Adjmt.");
        ItemLedgerEntry.TestField("Remaining Quantity", 20);
        ItemLedgerEntry.CalcFields("Reserved Quantity");
        ItemLedgerEntry.TestField("Reserved Quantity", ReservedQuantityBase);
    end;

    local procedure VerifyReservedTransferLine(ExpectedTransferLine: Record "Transfer Line"; ExpectedDirectTransfer: Boolean; ExpectedReservedQuantity: Decimal)
    var
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        TransferLine.Get(ExpectedTransferLine."Document No.", ExpectedTransferLine."Line No.");
        TransferLine.TestField("Direct Transfer", ExpectedDirectTransfer);
        TransferLine.TestField("Item No.", ExpectedTransferLine."Item No.");
        TransferLine.TestField("Unit of Measure Code", ExpectedTransferLine."Unit of Measure Code");
        TransferLine.TestField("Qty. per Unit of Measure", ExpectedTransferLine."Qty. per Unit of Measure");
        TransferLine.TestField("Qty. Rounding Precision", ExpectedTransferLine."Qty. Rounding Precision");
        TransferLine.TestField("Qty. Rounding Precision (Base)", ExpectedTransferLine."Qty. Rounding Precision (Base)");
        TransferLine.TestField(Quantity, ExpectedTransferLine.Quantity);
        TransferLine.TestField("Quantity (Base)", 20);
        TransferLine.TestField("Outstanding Quantity", ExpectedTransferLine.Quantity);
        TransferLine.TestField("Outstanding Qty. (Base)", 20);
        TransferLine.TestField("Quantity Shipped", 0);
        TransferLine.TestField("Quantity Received", 0);
        TransferLine.TestField("Variant Code", '');
        TransferLine.CalcFields(
            "Reserved Quantity Outbnd.", "Reserved Qty. Outbnd. (Base)", "Reserved Quantity Inbnd.", "Reserved Qty. Inbnd. (Base)");
        TransferLine.TestField("Reserved Quantity Outbnd.", ExpectedReservedQuantity);
        TransferLine.TestField("Reserved Qty. Outbnd. (Base)", ExpectedReservedQuantity * ExpectedTransferLine."Qty. per Unit of Measure");
        TransferLine.TestField("Reserved Quantity Inbnd.", 0);
        TransferLine.TestField("Reserved Qty. Inbnd. (Base)", 0);
        ReservationEntry.SetRange("Item No.", TransferLine."Item No.");
        Assert.RecordCount(ReservationEntry, 2);
    end;

    local procedure VerifyReservationEntryUnchanged(ExpectedReservationEntry: Record "Reservation Entry")
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        ReservationEntry.Get(ExpectedReservationEntry."Entry No.", ExpectedReservationEntry.Positive);
        ReservationEntry.TestField(SystemId, ExpectedReservationEntry.SystemId);
        ReservationEntry.TestField("Reservation Status", ExpectedReservationEntry."Reservation Status");
        ReservationEntry.TestField("Source Type", ExpectedReservationEntry."Source Type");
        ReservationEntry.TestField("Source Subtype", ExpectedReservationEntry."Source Subtype");
        ReservationEntry.TestField("Source ID", ExpectedReservationEntry."Source ID");
        ReservationEntry.TestField("Source Batch Name", ExpectedReservationEntry."Source Batch Name");
        ReservationEntry.TestField("Source Prod. Order Line", ExpectedReservationEntry."Source Prod. Order Line");
        ReservationEntry.TestField("Source Ref. No.", ExpectedReservationEntry."Source Ref. No.");
        ReservationEntry.TestField("Item No.", ExpectedReservationEntry."Item No.");
        ReservationEntry.TestField("Variant Code", ExpectedReservationEntry."Variant Code");
        ReservationEntry.TestField("Location Code", ExpectedReservationEntry."Location Code");
        ReservationEntry.TestField("Qty. per Unit of Measure", ExpectedReservationEntry."Qty. per Unit of Measure");
        ReservationEntry.TestField(Quantity, ExpectedReservationEntry.Quantity);
        ReservationEntry.TestField("Quantity (Base)", ExpectedReservationEntry."Quantity (Base)");
        ReservationEntry.TestField("Qty. to Handle (Base)", ExpectedReservationEntry."Qty. to Handle (Base)");
        ReservationEntry.TestField("Qty. to Invoice (Base)", ExpectedReservationEntry."Qty. to Invoice (Base)");
    end;

    local procedure VerifyToggleDirectTransferPreservesUOM(PostingMode: Enum "Direct Transfer Posting Type"; Quantity: Decimal; BaseRoundingPrecision: Decimal; AlternateRoundingPrecision: Decimal)
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        BaseItemUnitOfMeasure: Record "Item Unit of Measure";
        AlternateItemUnitOfMeasure: Record "Item Unit of Measure";
        DimensionValue: Record "Dimension Value";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        BaseTransferLine: Record "Transfer Line";
        LibraryDimension: Codeunit "Library - Dimension";
    begin
        // [GIVEN] Ordinary locations and an item with an alternate UOM containing two base units.
        SetDirectTransferPostingMode(PostingMode);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationTo);
        LibraryInventory.CreateItem(Item);
        BaseItemUnitOfMeasure.Get(Item."No.", Item."Base Unit of Measure");
        BaseItemUnitOfMeasure.Validate("Qty. Rounding Precision", BaseRoundingPrecision);
        BaseItemUnitOfMeasure.Modify(true);
        LibraryInventory.CreateItemUnitOfMeasureCode(AlternateItemUnitOfMeasure, Item."No.", 2);
        AlternateItemUnitOfMeasure.Validate("Qty. Rounding Precision", AlternateRoundingPrecision);
        AlternateItemUnitOfMeasure.Modify(true);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        LibraryDimension.CreateDimWithDimValue(DimensionValue);

        // [GIVEN] An open, unposted, unreserved direct transfer with an alternate-UOM line and a base-UOM control line.
        CreateDirectTransferOrder(
            TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", ItemVariant.Code, Quantity, PostingMode);
        TransferLine.Validate("Unit of Measure Code", AlternateItemUnitOfMeasure.Code);
        TransferLine.Validate(
            "Dimension Set ID", LibraryDimension.CreateDimSet(0, DimensionValue."Dimension Code", DimensionValue.Code));
        TransferLine.Modify(true);
        TransferLine.TestField("Qty. per Unit of Measure", 2);
        TransferLine.TestField("Quantity (Base)", Quantity * 2);
        LibraryInventory.CreateTransferLine(TransferHeader, BaseTransferLine, Item."No.", Quantity);
        BaseTransferLine.TestField("Qty. per Unit of Measure", 1);
        BaseTransferLine.TestField("Quantity (Base)", Quantity);
        VerifyTransferUOMAfterToggle(TransferHeader, TransferLine, BaseTransferLine, true, PostingMode);

        // [WHEN] Direct Transfer is disabled using the header's normal table validation.
        TransferHeader.Validate("Direct Transfer", false);

        // [THEN] Persisted lines retain their units, quantities, variant and dimensions, and are no longer direct.
        VerifyTransferUOMAfterToggle(
            TransferHeader, TransferLine, BaseTransferLine, false, Enum::"Direct Transfer Posting Type"::" ");

        // [WHEN] Direct Transfer is enabled again.
        TransferHeader.Validate("Direct Transfer", true);

        // [THEN] The same values survive the roundtrip and both lines are direct again.
        VerifyTransferUOMAfterToggle(TransferHeader, TransferLine, BaseTransferLine, true, PostingMode);
    end;

    local procedure VerifyTransferUOMAfterToggle(var TransferHeader: Record "Transfer Header"; ExpectedTransferLine: Record "Transfer Line"; ExpectedBaseTransferLine: Record "Transfer Line"; ExpectedDirectTransfer: Boolean; ExpectedPostingMode: Enum "Direct Transfer Posting Type")
    begin
        TransferHeader.Get(TransferHeader."No.");
        TransferHeader.TestField(Status, TransferHeader.Status::Open);
        TransferHeader.TestField("Direct Transfer", ExpectedDirectTransfer);
        TransferHeader.TestField("Direct Transfer Posting", ExpectedPostingMode);
        TransferHeader.TestField("In-Transit Code", '');
        VerifyTransferLineUOMAfterToggle(ExpectedTransferLine, ExpectedDirectTransfer);
        VerifyTransferLineUOMAfterToggle(ExpectedBaseTransferLine, ExpectedDirectTransfer);
    end;

    local procedure VerifyTransferLineUOMAfterToggle(ExpectedTransferLine: Record "Transfer Line"; ExpectedDirectTransfer: Boolean)
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.Get(ExpectedTransferLine."Document No.", ExpectedTransferLine."Line No.");
        TransferLine.TestField("Direct Transfer", ExpectedDirectTransfer);
        TransferLine.TestField("Item No.", ExpectedTransferLine."Item No.");
        TransferLine.TestField("Unit of Measure Code", ExpectedTransferLine."Unit of Measure Code");
        TransferLine.TestField("Qty. per Unit of Measure", ExpectedTransferLine."Qty. per Unit of Measure");
        TransferLine.TestField(Quantity, ExpectedTransferLine.Quantity);
        TransferLine.TestField("Quantity (Base)", ExpectedTransferLine."Quantity (Base)");
        TransferLine.TestField("Qty. Rounding Precision", ExpectedTransferLine."Qty. Rounding Precision");
        TransferLine.TestField("Qty. Rounding Precision (Base)", ExpectedTransferLine."Qty. Rounding Precision (Base)");
        TransferLine.TestField("Outstanding Quantity", ExpectedTransferLine.Quantity);
        TransferLine.TestField("Outstanding Qty. (Base)", ExpectedTransferLine."Quantity (Base)");
        TransferLine.TestField("Qty. to Ship", ExpectedTransferLine.Quantity);
        TransferLine.TestField("Qty. to Ship (Base)", ExpectedTransferLine."Quantity (Base)");
        TransferLine.TestField("Qty. to Receive", ExpectedTransferLine.Quantity);
        TransferLine.TestField("Qty. to Receive (Base)", ExpectedTransferLine."Quantity (Base)");
        TransferLine.TestField("Quantity Shipped", 0);
        TransferLine.TestField("Qty. Shipped (Base)", 0);
        TransferLine.TestField("Quantity Received", 0);
        TransferLine.TestField("Qty. Received (Base)", 0);
        TransferLine.TestField("Variant Code", ExpectedTransferLine."Variant Code");
        TransferLine.TestField("Dimension Set ID", ExpectedTransferLine."Dimension Set ID");
        TransferLine.CalcFields("Reserved Qty. Inbnd. (Base)", "Reserved Qty. Outbnd. (Base)");
        TransferLine.TestField("Reserved Qty. Inbnd. (Base)", 0);
        TransferLine.TestField("Reserved Qty. Outbnd. (Base)", 0);
    end;

    local procedure CreateRoutesWithExistingTransferLine(var TransferHeader: Record "Transfer Header"; var TransferLine: Record "Transfer Line"; var TransferRoute: Record "Transfer Route"; DirectTransfer: Boolean)
    var
        LocationFrom: array[2] of Record Location;
        LocationTo: array[2] of Record Location;
        LocationInTransit: Record Location;
        Index: Integer;
    begin
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        for Index := 1 to 2 do begin
            LibraryWarehouse.CreateLocation(LocationFrom[Index]);
            LibraryWarehouse.CreateLocation(LocationTo[Index]);
            LibraryWarehouse.CreateAndUpdateTransferRoute(
                TransferRoute, LocationFrom[Index].Code, LocationTo[Index].Code, LocationInTransit.Code, '', '');
            if DirectTransfer then begin
                TransferRoute.Validate("Direct Transfer", true);
                TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Shipment and Receipt");
                TransferRoute.Modify(true);
            end;
        end;
        LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom[1].Code, LocationTo[1].Code, LocationInTransit.Code);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, LibraryInventory.CreateItemNo(), 1);
        TransferHeader.SetHideValidationDialog(true);
    end;

    local procedure CreateShipmentReceiptRouteWithTransit(var TransferRoute: Record "Transfer Route")
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
    begin
        LibraryWarehouse.CreateTransferLocations(LocationFrom, LocationTo, LocationInTransit);
        LibraryWarehouse.CreateAndUpdateTransferRoute(
            TransferRoute, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code, '', '');
        TransferRoute.Validate("Direct Transfer", true);
        TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Shipment and Receipt");
        TransferRoute.Modify(true);
    end;

    local procedure CreateTransferHeaderFromRoute(var TransferHeader: Record "Transfer Header"; TransferRoute: Record "Transfer Route"; TransferFromFirst: Boolean)
    begin
        LibraryInventory.CreateTransferHeader(TransferHeader, '', '', '');
        if TransferFromFirst then begin
            TransferHeader.Validate("Transfer-from Code", TransferRoute."Transfer-from Code");
            TransferHeader.Validate("Transfer-to Code", TransferRoute."Transfer-to Code");
        end else begin
            TransferHeader.Validate("Transfer-to Code", TransferRoute."Transfer-to Code");
            TransferHeader.Validate("Transfer-from Code", TransferRoute."Transfer-from Code");
        end;
        TransferHeader.Modify(true);
    end;

    local procedure ChangeTransferRouteWithExistingLine(var TransferHeader: Record "Transfer Header"; var TransferLine: Record "Transfer Line"; var TransferRoute: Record "Transfer Route"; ChangeTransferFrom: Boolean; DirectTransferPosting: Enum "Direct Transfer Posting Type")
    var
        Location: Record Location;
        LocationInTransit: Record Location;
        Item: Record Item;
    begin
        // [GIVEN] A shipment-and-receipt transfer with an existing line using the original in-transit location.
        CreateShipmentReceiptRouteWithTransit(TransferRoute);
        LibraryInventory.CreateTransferHeader(
            TransferHeader, TransferRoute."Transfer-from Code", TransferRoute."Transfer-to Code", TransferRoute."In-Transit Code");
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 1);
        TransferLine.TestField("In-Transit Code", TransferRoute."In-Transit Code");

        // [GIVEN] A route for a different source or destination, with a different in-transit location.
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        if ChangeTransferFrom then
            LibraryWarehouse.CreateAndUpdateTransferRoute(
                TransferRoute, Location.Code, TransferRoute."Transfer-to Code", LocationInTransit.Code, '', '')
        else
            LibraryWarehouse.CreateAndUpdateTransferRoute(
                TransferRoute, TransferRoute."Transfer-from Code", Location.Code, LocationInTransit.Code, '', '');
        TransferRoute.Validate("Direct Transfer", true);
        TransferRoute.Validate("Direct Transfer Posting", DirectTransferPosting);
        TransferRoute.Modify(true);

        // [WHEN] The corresponding location on the existing transfer order is changed.
        TransferHeader.SetHideValidationDialog(true);
        if ChangeTransferFrom then
            TransferHeader.Validate("Transfer-from Code", Location.Code)
        else
            TransferHeader.Validate("Transfer-to Code", Location.Code);
        TransferHeader.Modify(true);
        TransferLine.Get(TransferLine."Document No.", TransferLine."Line No.");
    end;

    local procedure Initialize()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        if isInitialized then
            exit;

        InventorySetup.Get();
        InventorySetup.Validate("Direct Transfer Posting Type", InventorySetup."Direct Transfer Posting Type"::"Shipment and Receipt"); // "Shipment and Receipt"
        InventorySetup.Modify();

        isInitialized := true;
        Commit();
    end;

    local procedure CreateItemLineForRouteRelease(var TransferHeader: Record "Transfer Header")
    var
        Item: Record Item;
        TransferLine: Record "Transfer Line";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 10);
    end;

    local procedure InitializeInboundTransferRoute(var TransferRoute: Record "Transfer Route"; var LocationFrom: Record Location; var LocationTo: Record Location; RequirePutAway: Boolean; RequireReceive: Boolean; PostingMode: Enum "Direct Transfer Posting Type")
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        CreateLocationWithWarehouseSetup(LocationTo, false, RequirePutAway, false, RequireReceive, false);
        TransferRoute.Init();
        TransferRoute."Transfer-from Code" := LocationFrom.Code;
        TransferRoute."Transfer-to Code" := LocationTo.Code;
        TransferRoute."Direct Transfer" := true;
        TransferRoute."Direct Transfer Posting" := PostingMode;
    end;

    local procedure VerifyDirectPostingRouteApplied(TransferHeader: Record "Transfer Header"; DestinationCode: Code[10])
    begin
        Assert.AreEqual(DestinationCode, TransferHeader."Transfer-to Code", 'The candidate destination must be retained.');
        Assert.IsTrue(TransferHeader."Direct Transfer", 'The route must enable Direct Transfer.');
        Assert.AreEqual(
            TransferHeader."Direct Transfer Posting"::"Direct Transfer", TransferHeader."Direct Transfer Posting",
            'The route must select Direct Transfer posting.');
        Assert.AreEqual('', TransferHeader."In-Transit Code", 'Direct Transfer posting must clear stale transit.');
    end;

    local procedure VerifyNonDirectInboundRouteReleased(TransferHeader: Record "Transfer Header"; InTransitCode: Code[10])
    begin
        Assert.IsFalse(TransferHeader."Direct Transfer", 'Inbound requirements must not force a direct transfer.');
        Assert.AreEqual(
            TransferHeader."Direct Transfer Posting"::" ", TransferHeader."Direct Transfer Posting",
            'A non-direct transfer must retain a blank direct posting mode.');
        Assert.AreEqual(InTransitCode, TransferHeader."In-Transit Code", 'A non-direct transfer must retain transit.');
        Assert.AreEqual(TransferHeader.Status::Released, TransferHeader.Status, 'Inbound requirements must permit non-direct release.');
    end;

    local procedure VerifyRequireReceiveError(LocationCode: Code[10])
    begin
        Assert.ExpectedError(StrSubstNo(DirectTransferRequireReceiveErr, LocationCode));
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure CreateTransferForDeselection(var TransferHeader: Record "Transfer Header"; UseTransferRoute: Boolean; RequirePutaway: Boolean; RequireReceive: Boolean)
    var
        LocationFrom: Record Location;
        LocationTo: Record Location;
        Item: Record Item;
        TransferLine: Record "Transfer Line";
        TransferRoute: Record "Transfer Route";
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationFrom);
        CreateLocationWithWarehouseSetup(LocationTo, false, RequirePutaway, false, false, false);
        CreateItemWithPositiveInventory(Item, LocationFrom.Code, 100);
        if UseTransferRoute then begin
            LibraryWarehouse.CreateAndUpdateTransferRoute(TransferRoute, LocationFrom.Code, LocationTo.Code, '', '', '');
            TransferRoute.Validate("Direct Transfer", true);
            TransferRoute.Validate("Direct Transfer Posting", TransferRoute."Direct Transfer Posting"::"Direct Transfer");
            TransferRoute.Modify(true);
            LibraryInventory.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, '');
            LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 10);
        end else
            CreateDirectTransferOrder(
                TransferHeader, TransferLine, LocationFrom.Code, LocationTo.Code, Item."No.", '', 10,
                TransferHeader."Direct Transfer Posting"::"Direct Transfer");
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 20);
        // Model a pre-existing direct order before its destination starts requiring warehouse receipt.
        LocationTo.Validate("Require Receive", RequireReceive);
        LocationTo.Modify(true);
        TransferHeader.Get(TransferHeader."No.");
        Assert.AreEqual(TransferHeader.Status::Open, TransferHeader.Status, 'The transfer must be open.');
        Assert.AreEqual(true, TransferHeader."Direct Transfer", 'The transfer must initially be direct.');
        Assert.AreEqual(
            TransferHeader."Direct Transfer Posting"::"Direct Transfer", TransferHeader."Direct Transfer Posting",
            'The initial posting mode must allow inbound warehouse handling.');
        VerifyTransferLinesDirect(TransferHeader."No.", true);
    end;

    local procedure VerifyTransferLinesDirect(TransferOrderNo: Code[20]; ExpectedDirectTransfer: Boolean)
    var
        TransferLine: Record "Transfer Line";
    begin
        TransferLine.SetRange("Document No.", TransferOrderNo);
        Assert.RecordCount(TransferLine, 2);
        TransferLine.FindSet();
        repeat
            Assert.AreEqual(ExpectedDirectTransfer, TransferLine."Direct Transfer", 'Every line must follow the header.');
            Assert.AreEqual(0, TransferLine."Quantity Shipped", 'The transfer line must remain unshipped.');
            Assert.AreEqual(0, TransferLine."Quantity Received", 'The transfer line must remain unreceived.');
            Assert.IsTrue(TransferLine.Quantity > 0, 'The transfer line must retain its positive quantity.');
        until TransferLine.Next() = 0;
        TransferLine.CalcSums(Quantity);
        Assert.AreEqual(30, TransferLine.Quantity, 'The total transfer quantity must be retained.');
    end;

    local procedure VerifyDeselectedTransferAndRelease(var TransferHeader: Record "Transfer Header")
    var
        LocationInTransit: Record Location;
    begin
        TransferHeader.Get(TransferHeader."No.");
        Assert.AreEqual(false, TransferHeader."Direct Transfer", 'The persisted header must no longer be direct.');
        Assert.AreEqual(
            TransferHeader."Direct Transfer Posting"::" ", TransferHeader."Direct Transfer Posting",
            'The persisted direct posting mode must be cleared.');
        Assert.AreEqual('', TransferHeader."In-Transit Code", 'Deselection must not invent an in-transit location.');
        VerifyTransferLinesDirect(TransferHeader."No.", false);

        asserterror LibraryInventory.ReleaseTransferOrder(TransferHeader);
        Assert.ExpectedError('In-Transit Code must have a value');
        Assert.ExpectedErrorCode('TestField');

        TransferHeader.Get(TransferHeader."No.");
        Assert.AreEqual(TransferHeader.Status::Open, TransferHeader.Status, 'Release without in-transit must fail.');
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        TransferHeader.Validate("In-Transit Code", LocationInTransit.Code);
        TransferHeader.Modify(true);
        LibraryInventory.ReleaseTransferOrder(TransferHeader);
        TransferHeader.Get(TransferHeader."No.");
        Assert.AreEqual(TransferHeader.Status::Released, TransferHeader.Status, 'A valid in-transit location must permit release.');
        VerifyTransferLinesDirect(TransferHeader."No.", false);
    end;

    local procedure SetDirectTransferPostingMode(PostingMode: Enum "Direct Transfer Posting Type")
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.Get();
        InventorySetup.Validate("Direct Transfer Posting Type", PostingMode);
        InventorySetup.Modify();
        Commit();
    end;

    local procedure CreateLocationWithWarehouseSetup(var Location: Record Location; BinMandatory: Boolean; RequirePutAway: Boolean; RequirePick: Boolean; RequireReceive: Boolean; RequireShipment: Boolean)
    begin
        LibraryWarehouse.CreateLocationWMS(Location, BinMandatory, RequirePutAway, RequirePick, RequireReceive, RequireShipment);
    end;

    local procedure CreateWarehouseBinsForLocation(LocationCode: Code[10])
    var
        Bin: Record Bin;
    begin
        LibraryWarehouse.CreateBin(Bin, LocationCode, CopyStr(LibraryUtility.GenerateGUID(), 1, 20), '', '');
        LibraryWarehouse.CreateBin(Bin, LocationCode, CopyStr(LibraryUtility.GenerateGUID(), 1, 20), '', '');
    end;

    local procedure CreateItemWithPositiveInventory(var Item: Record Item; LocationCode: Code[10]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItem(Item);
        CreateAndPostItemJournalLine(ItemJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", LocationCode, '', Quantity, 0);
    end;

    local procedure CreateItemWithInventoryInBin(var Item: Record Item; LocationCode: Code[10]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
        Bin: Record Bin;
    begin
        LibraryInventory.CreateItem(Item);
        FindFirstBinForLocation(Bin, LocationCode);
        CreateAndPostItemJournalLine(ItemJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", LocationCode, Bin.Code, Quantity, 0);
    end;

    local procedure CreateItemWithLotTracking(var Item: Record Item)
    var
        ItemTrackingCode: Record "Item Tracking Code";
    begin
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        LibraryInventory.CreateItem(Item);
        Item.Validate("Item Tracking Code", ItemTrackingCode.Code);
        Item.Modify(true);
    end;

    local procedure CreateItemInventoryWithLotNo(ItemNo: Code[20]; LocationCode: Code[10]; LotNo: Code[50]; Quantity: Decimal)
    var
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
        ReservEntry: Record "Reservation Entry";
    begin
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Item, ItemJournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name, ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Modify(true);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservEntry, ItemJournalLine, '', LotNo, Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalTemplate.Name, ItemJournalBatch.Name);
    end;

    local procedure CreateAndPostItemJournalLine(EntryType: Enum "Item Ledger Entry Type"; ItemNo: Code[20]; LocationCode: Code[10]; BinCode: Code[20]; Quantity: Decimal; UnitCost: Decimal)
    var
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type::Item, ItemJournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name, EntryType, ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        if BinCode <> '' then
            ItemJournalLine.Validate("Bin Code", BinCode);
        if UnitCost <> 0 then
            ItemJournalLine.Validate("Unit Cost", UnitCost);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalTemplate.Name, ItemJournalBatch.Name);
    end;

    local procedure CreateTransferOrderHeader(var TransferHeader: Record "Transfer Header"; FromLocationCode: Code[10]; ToLocationCode: Code[10]; DirectTransfer: Boolean)
    var
        InventorySetup: Record "Inventory Setup";
    begin
        if DirectTransfer then begin
            InventorySetup.Get();
            CreateTransferOrderHeader(TransferHeader, FromLocationCode, ToLocationCode, DirectTransfer, InventorySetup."Direct Transfer Posting Type");
        end else
            CreateTransferOrderHeader(TransferHeader, FromLocationCode, ToLocationCode, DirectTransfer, Enum::"Direct Transfer Posting Type"::" ");
    end;

    local procedure CreateTransferOrderHeader(var TransferHeader: Record "Transfer Header"; FromLocationCode: Code[10]; ToLocationCode: Code[10]; DirectTransfer: Boolean; DirectTransferPosting: Enum "Direct Transfer Posting Type")
    var
        InTransitLocation: Record Location;
    begin
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);
        LibraryInventory.CreateTransferHeader(TransferHeader, FromLocationCode, ToLocationCode, InTransitLocation.Code);
        if DirectTransfer then begin
            TransferHeader.Validate("Direct Transfer", true);
            TransferHeader.Validate("Direct Transfer Posting", DirectTransferPosting);
            TransferHeader.Modify(true);
        end;
    end;

    local procedure CreateDirectTransferOrderHeader(var TransferHeader: Record "Transfer Header"; FromLocationCode: Code[10]; ToLocationCode: Code[10]; DirectTransferPosting: Enum "Direct Transfer Posting Type")
    begin
        CreateTransferOrderHeader(TransferHeader, FromLocationCode, ToLocationCode, true, DirectTransferPosting);
    end;

    local procedure CreateDirectTransferOrder(var TransferHeader: Record "Transfer Header"; var TransferLine: Record "Transfer Line"; FromLocationCode: Code[10]; ToLocationCode: Code[10]; ItemNo: Code[20]; VariantCode: Code[10]; Quantity: Decimal; DirectTransferPosting: Enum "Direct Transfer Posting Type")
    begin
        CreateDirectTransferOrderHeader(TransferHeader, FromLocationCode, ToLocationCode, DirectTransferPosting);
        CreateDirectTransferLine(TransferHeader, TransferLine, ItemNo, VariantCode, Quantity);
    end;

    local procedure CreateDirectTransferLine(var TransferHeader: Record "Transfer Header"; var TransferLine: Record "Transfer Line"; ItemNo: Code[20]; VariantCode: Code[10]; Quantity: Decimal)
    begin
        LibraryInventory.CreateTransferLine(TransferHeader, TransferLine, ItemNo, Quantity);
        if VariantCode <> '' then begin
            TransferLine.Validate("Variant Code", VariantCode);
            TransferLine.Modify(true);
        end;
    end;

    local procedure AssignLotNoToTransferLine(var TransferLine: Record "Transfer Line"; LotNo: Code[50]; Quantity: Decimal)
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', LotNo, Quantity);
    end;

    local procedure FindWarehouseShipmentHeader(var WarehouseShipmentHeader: Record "Warehouse Shipment Header"; TransferOrderNo: Code[20])
    var
        WarehouseShipmentLine: Record "Warehouse Shipment Line";
    begin
        WarehouseShipmentLine.SetRange("Source Document", WarehouseShipmentLine."Source Document"::"Outbound Transfer");
        WarehouseShipmentLine.SetRange("Source No.", TransferOrderNo);
        WarehouseShipmentLine.FindFirst();
        WarehouseShipmentHeader.Get(WarehouseShipmentLine."No.");
    end;

    local procedure FindWarehouseActivityHeader(var WarehouseActivityHeader: Record "Warehouse Activity Header"; Type: Enum "Warehouse Activity Type"; LocationCode: Code[10]; SourceNo: Code[20])
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
    begin
        WarehouseActivityLine.SetRange("Activity Type", Type);
        WarehouseActivityLine.SetRange("Location Code", LocationCode);
        WarehouseActivityLine.SetRange("Source No.", SourceNo);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityHeader.Get(Type, WarehouseActivityLine."No.");
    end;

    local procedure FindFirstBinForLocation(var Bin: Record Bin; LocationCode: Code[10])
    begin
        Bin.SetRange("Location Code", LocationCode);
        Bin.FindFirst();
    end;

    local procedure VerifyTransferShipmentAndReceiptPosted(TransferOrderNo: Code[20])
    var
        TransferShipmentHeader: Record "Transfer Shipment Header";
        TransferReceiptHeader: Record "Transfer Receipt Header";
    begin
        TransferShipmentHeader.SetRange("Transfer Order No.", TransferOrderNo);
        Assert.RecordIsNotEmpty(TransferShipmentHeader);

        TransferReceiptHeader.SetRange("Transfer Order No.", TransferOrderNo);
        Assert.RecordIsNotEmpty(TransferReceiptHeader);
    end;

    local procedure VerifyItemLedgerEntriesForTransfer(ItemNo: Code[20]; FromLocationCode: Code[10]; ToLocationCode: Code[10]; ExpectedQtyFrom: Decimal; ExpectedQtyTo: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Location Code", FromLocationCode);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQtyFrom, ItemLedgerEntry.Quantity, 'Item ledger quantity incorrect for FROM location');

        ItemLedgerEntry.Reset();
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Location Code", ToLocationCode);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQtyTo, ItemLedgerEntry.Quantity, 'Item ledger quantity incorrect for TO location');
    end;

    local procedure VerifyItemLedgerEntriesViaInTransit(ItemNo: Code[20]; FromLocationCode: Code[10]; InTransitLocationCode: Code[10]; ToLocationCode: Code[10]; Quantity: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        Assert.RecordCount(ItemLedgerEntry, 4);

        VerifyItemLedgerEntryByLocationAndSign(ItemNo, FromLocationCode, false, -Quantity);
        VerifyItemLedgerEntryByLocationAndSign(ItemNo, InTransitLocationCode, true, Quantity);
        VerifyItemLedgerEntryByLocationAndSign(ItemNo, InTransitLocationCode, false, -Quantity);
        VerifyItemLedgerEntryByLocationAndSign(ItemNo, ToLocationCode, true, Quantity);
    end;

    local procedure VerifyItemLedgerEntriesForDirectTransfer(ItemNo: Code[20]; FromLocationCode: Code[10]; ToLocationCode: Code[10]; ExpectedQtyFrom: Decimal; ExpectedQtyTo: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Location Code", FromLocationCode);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        ItemLedgerEntry.SetRange("Document Type", ItemLedgerEntry."Document Type"::"Direct Transfer");
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQtyFrom, ItemLedgerEntry.Quantity, 'Item ledger quantity incorrect for FROM location');

        ItemLedgerEntry.Reset();
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Location Code", ToLocationCode);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        ItemLedgerEntry.SetRange("Document Type", ItemLedgerEntry."Document Type"::"Direct Transfer");
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQtyTo, ItemLedgerEntry.Quantity, 'Item ledger quantity incorrect for TO location');
    end;

    local procedure PostWarehouseShipment(var WarehouseShipmentHeader: Record "Warehouse Shipment Header")
    begin
        LibraryWarehouse.PostWhseShipment(WarehouseShipmentHeader, false);
    end;

    local procedure VerifyGLPostingPreviewLine(GLPostingPreview: TestPage "G/L Posting Preview"; TableName: Text; ExpectedEntryCount: Integer)
    begin
        Assert.AreEqual(TableName, GLPostingPreview."Table Name".Value, StrSubstNo('A record for Table Name %1 was not found.', TableName));
        Assert.AreEqual(ExpectedEntryCount, GLPostingPreview."No. of Records".AsInteger(),
            StrSubstNo('Table Name %1 Unexpected number of records.', TableName));
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerYes(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerNo(Question: Text; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
        // Acknowledge messages
    end;

    [MessageHandler]
    procedure TrackingMessageHandler(Message: Text[1024])
    begin
        LibraryVariableStorage.Enqueue(Message);
    end;

    local procedure VerifyItemLedgerEntryByLocationAndSign(ItemNo: Code[20]; LocationCode: Code[10]; IsPositive: Boolean; ExpectedQuantity: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Location Code", LocationCode);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Transfer);
        ItemLedgerEntry.SetRange(Positive, IsPositive);
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(
            ExpectedQuantity,
            ItemLedgerEntry.Quantity,
            StrSubstNo(UnexpectedTransferQtyErr, LocationCode, IsPositive));
    end;

    [StrMenuHandler]
    procedure StrMenuHandlerShip(Options: Text[1024]; var Choice: Integer; Instruction: Text[1024])
    begin
        Choice := 1;
    end;
}
