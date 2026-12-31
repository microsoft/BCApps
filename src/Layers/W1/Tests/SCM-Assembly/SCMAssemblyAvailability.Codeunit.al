// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Assembly.Test;

using Microsoft.Assembly.Document;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.NoSeries;
using Microsoft.Foundation.UOM;
using Microsoft.Inventory.Availability;
using Microsoft.Inventory.BOM;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Tracking;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using System.Environment.Configuration;

codeunit 137906 "SCM Assembly Availability"
{
    Permissions = TableData "Item Ledger Entry" = rimd;
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Assembly] [SCM]
        WorkDate2 := LibraryPlanning.SetSafetyWorkDate();
    end;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryAssembly: Codeunit "Library - Assembly";
        LibraryKitting: Codeunit "Library - Kitting";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        DummyAssemblyOrderTestPage: TestPage "Assembly Order";
        LastEntryNo: Integer;
        WorkDate2: Date;
        MSG_IS_BEFORE_WORKDATE: Label 'is before work date';
        Initialized: Boolean;
        TempComponentChecks: Integer;
        AvailabilityWarningErr: Label 'Availability warning should be false after adding sufficient stock.';

    [Normal]
    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"SCM Assembly Availability");
        if Initialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"SCM Assembly Availability");

        Initialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"SCM Assembly Availability");
    end;

    local procedure CreateAssemblyWithComponent(var AssemblyHeader: Record "Assembly Header"; var Component: Record Item)
    var
        AssemblyItem: Record Item;
        BOMComponent: Record "BOM Component";
    begin
        LibraryInventory.CreateItem(AssemblyItem);
        AssemblyItem.Validate("Replenishment System", AssemblyItem."Replenishment System"::Assembly);
        AssemblyItem.Modify(true);
        LibraryInventory.CreateItem(Component);
        Component.Validate("Stockout Warning", Component."Stockout Warning"::Yes);
        Component.Modify(true);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AssemblyItem."No.", BOMComponent.Type::Item, Component."No.", 2, Component."Base Unit of Measure");
        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate() + 7, AssemblyItem."No.", '', 3, '');
    end;

    [Test]
    procedure SilentBOMRebuildChecksEachCompletedComponentOnce()
    var
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        BOMComponent: Record "BOM Component";
        ShortComponent: Record Item;
        StockedComponent: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        AssemblyLineManagement: Codeunit "Assembly Line Management";
    begin
        // [SCENARIO] A silent BOM rebuild calculates each component warning once using its final quantity.
        Initialize();

        // [GIVEN] One component is short and the second has enough inventory for all three assemblies.
        CreateAssemblyWithComponent(AssemblyHeader, ShortComponent);
        LibraryInventory.CreateItem(StockedComponent);
        StockedComponent.Validate("Stockout Warning", StockedComponent."Stockout Warning"::Yes);
        StockedComponent.Modify(true);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AssemblyHeader."Item No.", BOMComponent.Type::Item, StockedComponent."No.", 1, StockedComponent."Base Unit of Measure");
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, StockedComponent."No.", '', '', AssemblyHeader.Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        AssemblyLineManagement.SetWarningsOff();
        TempComponentChecks := 0;
        BindSubscription(this);

        // [WHEN] Rebuilding the lines in the same silent mode used by assemble-to-order synchronization.
        AssemblyLineManagement.UpdateAssemblyLines(
          AssemblyHeader, AssemblyHeader, AssemblyHeader.FieldNo(Quantity), true, 0, AssemblyHeader.FieldNo(Quantity));
        UnbindSubscription(this);

        // [THEN] Each line was checked once and the persisted warnings distinguish the two stock levels.
        Assert.AreEqual(2, TempComponentChecks, 'Expected one availability check per temporary component.');
        FindAssemblyLine(AssemblyLine, AssemblyHeader, ShortComponent."No.");
        AssemblyLine.TestField(Quantity, 2 * AssemblyHeader.Quantity);
        AssemblyLine.TestField("Avail. Warning", true);
        FindAssemblyLine(AssemblyLine, AssemblyHeader, StockedComponent."No.");
        AssemblyLine.TestField(Quantity, AssemblyHeader.Quantity);
        AssemblyLine.TestField("Avail. Warning", false);
    end;

    [Test]
    procedure SilentQuantityIncreaseRefreshesExistingComponentWarning()
    var
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        Component: Record Item;
        ItemJournalLine: Record "Item Journal Line";
    begin
        // [SCENARIO] Updating an existing line still checks availability when dialogs are disabled.
        Initialize();

        // [GIVEN] Inventory covers exactly the current component requirement.
        CreateAssemblyWithComponent(AssemblyHeader, Component);
        FindAssemblyLine(AssemblyLine, AssemblyHeader, Component."No.");
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Component."No.", '', '', AssemblyLine.Quantity);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        AssemblyLine.UpdateAvailWarning();
        AssemblyLine.Modify();
        AssemblyLine.TestField("Avail. Warning", false);
        AssemblyHeader.SetWarningsOff();

        // [WHEN] Increasing the assembly quantity beyond available inventory.
        AssemblyHeader.Validate(Quantity, AssemblyHeader.Quantity + 1);

        // [THEN] The existing component reflects both the larger quantity and the shortage.
        FindAssemblyLine(AssemblyLine, AssemblyHeader, Component."No.");
        AssemblyLine.TestField(Quantity, 2 * AssemblyHeader.Quantity);
        AssemblyLine.TestField("Avail. Warning", true);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Assembly Line", 'OnBeforeUpdateAvailWarning', '', false, false)]
    local procedure CountTemporaryComponentChecks(var AssemblyLine: Record "Assembly Line")
    begin
        if AssemblyLine.IsTemporary() and (AssemblyLine.Type = AssemblyLine.Type::Item) then
            TempComponentChecks += 1;
    end;

    local procedure CreateCustomerForItem(Item: Record Item): Code[20]
    var
        Customer: Record Customer;
        VATPostingSetup: Record "VAT Posting Setup";
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibrarySales.CreateCustomer(Customer);
        if not VATPostingSetup.Get(Customer."VAT Bus. Posting Group", Item."VAT Prod. Posting Group") then
            LibraryERM.CreateVATPostingSetup(VATPostingSetup, Customer."VAT Bus. Posting Group", Item."VAT Prod. Posting Group");
        exit(Customer."No.");
    end;

    [Test]
    procedure SalesQuantityIncreaseSynchronizesAssemblyAndReservation()
    var
        ParentItem: Record Item;
        Component: Record Item;
        BOMComponent: Record "BOM Component";
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        AssemblyNo: Code[20];
    begin
        // [SCENARIO] Increasing sales demand updates the linked assembly, shortage warning and order-to-order reservation.
        Initialize();

        // [GIVEN] Stock covers exactly two assemblies requiring two units of the component each.
        LibraryInventory.CreateItem(ParentItem);
        ParentItem.Validate("Replenishment System", ParentItem."Replenishment System"::Assembly);
        ParentItem.Validate("Assembly Policy", ParentItem."Assembly Policy"::"Assemble-to-Order");
        ParentItem.Modify(true);
        LibraryInventory.CreateItem(Component);
        Component.Validate("Stockout Warning", Component."Stockout Warning"::Yes);
        Component.Modify(true);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, ParentItem."No.", BOMComponent.Type::Item, Component."No.", 2, Component."Base Unit of Measure");
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Component."No.", '', '', 4);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        LibrarySales.CreateSalesDocumentWithItem(
          SalesHeader, SalesLine, SalesHeader."Document Type"::Order, CreateCustomerForItem(ParentItem), ParentItem."No.", 2, '', WorkDate() + 14);
        Assert.IsTrue(SalesLine.AsmToOrderExists(AssemblyHeader), 'Expected a linked assembly order.');
        AssemblyNo := AssemblyHeader."No.";
        FindAssemblyLine(AssemblyLine, AssemblyHeader, Component."No.");
        AssemblyLine.TestField(Quantity, 4);
        AssemblyLine.TestField("Avail. Warning", false);
        SalesLine.CalcFields("Reserved Qty. (Base)");
        SalesLine.TestField("Reserved Qty. (Base)", 2);

        // [WHEN] The sales line is increased beyond component stock without showing dialogs.
        SalesLine.SetHideValidationDialog(true);
        SalesLine.Validate(Quantity, 3);
        SalesLine.Modify(true);

        // [THEN] The same assembly requires six units, shows a shortage and reserves all three assemblies for this sale.
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        SalesLine.TestField("Qty. to Assemble to Order", 3);
        Assert.IsTrue(SalesLine.AsmToOrderExists(AssemblyHeader), 'The assembly link was lost.');
        AssemblyHeader.TestField("No.", AssemblyNo);
        AssemblyHeader.TestField(Quantity, 3);
        FindAssemblyLine(AssemblyLine, AssemblyHeader, Component."No.");
        AssemblyLine.TestField(Quantity, 6);
        AssemblyLine.TestField("Avail. Warning", true);
        SalesLine.CalcFields("Reserved Qty. (Base)");
        SalesLine.TestField("Reserved Qty. (Base)", 3);
        Assert.AreEqual(
          LibraryAssembly.VerifySaleReservationEntryATO(SalesLine), LibraryAssembly.VerifytAsmReservationEntryATO(AssemblyHeader),
          'Sales and assembly lines must share the order-to-order reservation.');
    end;

    [Test]
    procedure AvailabilityNetsReservationsAndExcludesChangedLines()
    var
        Item: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        TempAvailabilityAtDate: Record "Availability at Date" temporary;
        AvailableToPromise: Codeunit "Available to Promise";
        ReservationManagement: Codeunit "Reservation Management";
        CustomerNo: Code[20];
        FullAutoReservation: Boolean;
        DemandDate: Date;
    begin
        // [SCENARIO] Availability nets reservations by source and excludes the lines being edited.
        Initialize();

        // [GIVEN] A sales order and an assembly component with different partial reservations.
        CreateAssemblyWithComponent(AssemblyHeader, Item);
        FindAssemblyLine(AssemblyLine, AssemblyHeader, Item."No.");
        DemandDate := AssemblyLine."Due Date";
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", '', '', 20);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        CustomerNo := CreateCustomerForItem(Item);
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, CustomerNo, Item."No.", 10, '', DemandDate);
        ReservationManagement.SetReservSource(SalesLine);
        ReservationManagement.AutoReserve(FullAutoReservation, '', DemandDate, 3, 3);
        SalesLine.CalcFields("Reserved Qty. (Base)");
        SalesLine.TestField("Reserved Qty. (Base)", 3);
        Clear(ReservationManagement);
        ReservationManagement.SetReservSource(AssemblyLine);
        ReservationManagement.AutoReserve(FullAutoReservation, '', DemandDate, 2, 2);
        AssemblyLine.CalcFields("Reserved Qty. (Base)");
        AssemblyLine.TestField("Reserved Qty. (Base)", 2);

        // [GIVEN] Two more demand lines on the same date are being edited.
        LibrarySales.CreateSalesDocumentWithItem(SalesHeader, SalesLine, SalesHeader."Document Type"::Order, CustomerNo, Item."No.", 1, '', DemandDate);
        AvailableToPromise.SetChangedSalesLine(SalesLine);
        AssemblyLine.Reset();
        LibraryAssembly.CreateAssemblyLine(AssemblyHeader, AssemblyLine, AssemblyLine.Type::Item, Item."No.", Item."Base Unit of Measure", 3, 1, '');
        AvailableToPromise.SetChangedAsmLine(AssemblyLine);

        // [WHEN] Calculating availability for the component.
        AvailableToPromise.CalculateAvailability(Item, TempAvailabilityAtDate);

        // [THEN] Only the seven unreserved sales units and four unreserved component units remain.
        TempAvailabilityAtDate.Get(DemandDate);
        TempAvailabilityAtDate.TestField("Gross Requirement", 11);
    end;

    [Test]
    procedure AvailabilityIncludesSignedReservationOnSalesReturn()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReturnLine: Record "Sales Line";
        TempAvailabilityAtDate: Record "Availability at Date" temporary;
        AvailableToPromise: Codeunit "Available to Promise";
        CustomerNo: Code[20];
    begin
        // [SCENARIO] Switching from orders to returns retains the signed reservation in the scheduled receipt.
        Initialize();

        // [GIVEN] A sales order reserves two of five incoming units from the only available supply.
        LibraryInventory.CreateItem(Item);
        CustomerNo := CreateCustomerForItem(Item);
        LibrarySales.CreateSalesDocumentWithItem(
          SalesHeader, ReturnLine, SalesHeader."Document Type"::"Return Order", CustomerNo, Item."No.", 5, '', WorkDate() + 1);
        LibrarySales.CreateSalesDocumentWithItem(
          SalesHeader, SalesLine, SalesHeader."Document Type"::Order, CustomerNo, Item."No.", 2, '', WorkDate() + 7);
        LibrarySales.AutoReserveSalesLine(SalesLine);
        ReturnLine.CalcFields("Reserved Qty. (Base)");
        ReturnLine.TestField("Reserved Qty. (Base)", -2);

        // [WHEN] Calculating availability after the sales order scan.
        AvailableToPromise.CalculateAvailability(Item, TempAvailabilityAtDate);

        // [THEN] The receipt matches the original per-line FlowField calculation, not the full outstanding quantity.
        TempAvailabilityAtDate.Get(ReturnLine."Shipment Date");
        TempAvailabilityAtDate.TestField("Scheduled Receipt", ReturnLine."Outstanding Qty. (Base)" - ReturnLine."Reserved Qty. (Base)");
    end;

    [Test]
    [HandlerFunctions('IsBeforeWorkDateMsgHandler')]
    [Scope('OnPrem')]
    procedure BUG231289Availabilitydateblank()
    var
        AssemblyHeader: Record "Assembly Header";
        BOMComp: Record "BOM Component";
        parentItem: Record Item;
        childItem: Record Item;
        childItem2: Record Item;
        QTYParent: Decimal;
        QTYChild: Decimal;
        ExpectedDate: Date;
    begin
        Initialize();
        LibraryKitting.SetLookahead('<1Y>');
        QTYParent := 2;
        QTYChild := 1;
        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child1', 500, 700));
        childItem2.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child2', 500, 700));

        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");
        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem2."No.", QTYChild, childItem2."Base Unit of Measure");

        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order,
          LibraryKitting.CreateOrderNo(DMY2Date(1, 2, 2010), 'testAvailField', parentItem."No.", QTYParent));
        AssemblyHeader.Validate("Due Date", DMY2Date(1, 2, 2010));

        MockItemLedgerEntry(childItem."No.", 2, AssemblyHeader."Location Code", DMY2Date(1, 1, 2008));
        MockItemLedgerEntry(childItem2."No.", 1, AssemblyHeader."Location Code", DMY2Date(1, 1, 2008));

        ExpectedDate := 0D; // Anydate with a year of due date of line=due date of header
        MockPurchaseOrder(childItem."No.", 1, AssemblyHeader."Location Code", DMY2Date(1, 1, 2010)); // any date before due date

        ValidateQtyAvailableToMake(AssemblyHeader, 1);
        ValidateEarliestDate(AssemblyHeader, ExpectedDate);
        ValidateOrderRatio(AssemblyHeader, 1);
        NotificationLifecycleMgt.RecallAllNotifications();
        asserterror Error('') // roll back
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestMockfunctions()
    var
        ChildItem: Record Item;
        Location: Record Location;
    begin
        Initialize();
        ChildItem.Get(LibraryKitting.CreateItemWithNewUOM(500, 700));
        MockItemLedgerEntry(ChildItem."No.", 10, LibraryWarehouse.CreateLocation(Location), DMY2Date(1, 1, 2010));
        ChildItem.CalcFields(Inventory);
        Assert.AreEqual(10, ChildItem.Inventory, 'Wrong Inventory');

        asserterror Error('') // roll back
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestLocation()
    var
        AssemblyHeader: Record "Assembly Header";
        ParentItemNo: Code[20];
    begin
        Initialize();
        ParentItemNo := LibraryKitting.CreateItemWithLotAndNewUOM(500, 700, 1);

        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate2, ParentItemNo, '', 1, '');
        AssemblyHeader.Validate("Location Code", '');
        AssemblyHeader.Validate("Due Date", WorkDate2);
        AssemblyHeader.Validate("Item No.");

        asserterror Error('') // roll back
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestRemainingOnLineforOne()
    var
        AssemblyHeader: Record "Assembly Header";
        BOMComp: Record "BOM Component";
        AssemblyLine: Record "Assembly Line";
        parentItem: Record Item;
        childItem: Record Item;
    begin
        Initialize();
        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOM(500, 700, 1));
        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrder(WorkDate2, parentItem."No.", 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOM(500, 700));
        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", 1, childItem."Base Unit of Measure");

        AssemblyHeader.RefreshBOM();
        AssemblyLine.SetRange("Document Type", AssemblyLine."Document Type"::Order);
        AssemblyLine.SetRange("Document No.", AssemblyHeader."No.");
        AssemblyLine.FindFirst();
        ValidateremainingQty(AssemblyLine, 1);
        ValidateremainingQtyBase(AssemblyLine, 1);
        NotificationLifecycleMgt.RecallAllNotifications();
        asserterror Error('') // roll back
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestCalcFieldsForOrderAndLine()
    var
        AssemblyHeader: Record "Assembly Header";
        BOMComp: Record "BOM Component";
        parentItem: Record Item;
        childItem: Record Item;
        QTYParent: Decimal;
        QTYChild: Decimal;
    begin
        Initialize();
        QTYParent := 2;
        QTYChild := 4;

        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOM(500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOM(500, 700));
        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");
        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrder(WorkDate2, parentItem."No.", QTYParent));

        ValidateInItemOnOrder(parentItem."No.", QTYParent);
        ValidateInItemOnComponents(childItem."No.", QTYParent * QTYChild);
        NotificationLifecycleMgt.RecallAllNotifications();
        asserterror Error('') // roll back
    end;

    [Test]
    [HandlerFunctions('UpdateLocationHandler')]
    [Scope('OnPrem')]
    procedure TestCalcFieldsForOrderLocation()
    var
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        BOMComponent: Record "BOM Component";
        Location: Record Location;
        otherLocation: Record Location;
        parentItem: Record Item;
        childItem: Record Item;
        QTYParent: Decimal;
        QTYChild: Decimal;
    begin
        Initialize();
        QTYParent := 2;
        QTYChild := 4;

        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child', 500, 700));
        LibraryInventory.CreateBOMComponent(
          BOMComponent, parentItem."No.", BOMComponent.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");
        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrder(WorkDate2, parentItem."No.", QTYParent));
        LibraryWarehouse.CreateLocation(Location);
        LibraryWarehouse.CreateLocation(otherLocation);

        AssemblyHeader.Validate("Location Code", Location.Code);
        AssemblyHeader.Modify();
        ValidateInItemOnOrderLocation(parentItem."No.", QTYParent, Location.Code);
        ValidateInItemOnCompLocation(childItem."No.", QTYParent * QTYChild, Location.Code);
        ValidateInItemOnCompLocation(childItem."No.", 0, otherLocation.Code);

        AssemblyLine.SetRange("Document Type", AssemblyLine."Document Type"::Order);
        AssemblyLine.SetRange("Document No.", AssemblyHeader."No.");
        AssemblyLine.FindFirst();
        AssemblyLine.Validate("Location Code", Location.Code);
        ValidateInItemOnCompLocation(childItem."No.", QTYParent * QTYChild, Location.Code);
        ValidateInItemOnCompLocation(childItem."No.", 0, otherLocation.Code);
        NotificationLifecycleMgt.RecallAllNotifications();
        asserterror Error('') // roll back
    end;

    [Test]
    [HandlerFunctions('IsBeforeWorkDateMsgHandler')]
    [Scope('OnPrem')]
    procedure TestAvailablilty()
    var
        AssemblyHeader: Record "Assembly Header";
        BOMComp: Record "BOM Component";
        parentItem: Record Item;
        childItem: Record Item;
        QTYParent: Decimal;
        QTYChild: Decimal;
    begin
        Initialize();
        LibraryKitting.SetLookahead('<1M>');
        LibraryPlanning.SetDefaultSafetyLeadTime('');

        QTYParent := 1;
        QTYChild := 5;
        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child', 500, 700));
        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");

        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrder(WorkDate2, parentItem."No.", QTYParent));
        AssemblyHeader.Validate("Due Date", DMY2Date(1, 1, 2010));
        ValidateOrderAvailability(AssemblyHeader, false);
        MockItemLedgerEntry(childItem."No.", 10, AssemblyHeader."Location Code", DMY2Date(1, 1, 2010));
        ValidateInventoryMock(childItem."No.", 10);
        ValidateOrderAvailability(AssemblyHeader, true);
        MockSalesOrder(childItem."No.", 7, AssemblyHeader."Location Code", DMY2Date(1, 1, 2010));
        ValidateOrderAvailability(AssemblyHeader, false);
        NotificationLifecycleMgt.RecallAllNotifications();
        asserterror Error('') // roll back
    end;

    [Test]
    [HandlerFunctions('IsBeforeWorkDateMsgHandler,SendNotificationHandler,RecallNotificationHandler')]
    [Scope('OnPrem')]
    procedure TestAvailabilityWarning()
    var
        TempNotificationContext: Record "Notification Context" temporary;
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        BOMComp: Record "BOM Component";
        parentItem: Record Item;
        childItem: Record Item;
        UnitOfMeasure: Record "Unit of Measure";
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        LibraryInventory: Codeunit "Library - Inventory";
        QTYParent: Decimal;
        QTYChild: Decimal;
        NbNotifs: Integer;
    begin
        Initialize();
        QTYParent := 2;
        QTYChild := 1;

        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child', 500, 700));

        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");

        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrder(WorkDate2, parentItem."No.", QTYParent));
        AssemblyHeader.Validate("Due Date", DMY2Date(1, 1, 2010));
        ValidateOrderAvailability(AssemblyHeader, false);

        AssemblyLine.SetRange("Document Type", AssemblyLine."Document Type"::Order);
        AssemblyLine.SetRange("Document No.", AssemblyHeader."No.");
        AssemblyLine.FindFirst();
        AssemblyLine.ShowAvailabilityWarning();

        // WHEN we decrease the quantity so the item is available (0 items ordered)
        NotificationLifecycleMgt.GetTmpNotificationContext(TempNotificationContext);
        NbNotifs := TempNotificationContext.Count();
        EditAssemblyOrderQuantityPer(AssemblyHeader."No.", 0);

        // THEN the item availability notification is recalled
        Assert.AreEqual(NbNotifs - 1, TempNotificationContext.Count, 'Unexpected number of notifications after decreasing Quantity.');

        // WHEN we change the line type from item to resource
        EditAssemblyOrderQuantityPer(AssemblyHeader."No.", QTYChild);
        Assert.AreEqual(NbNotifs, TempNotificationContext.Count, 'Unexpected number of notifications after increasing Quantity back.');
        EditAssemblyOrderLineType(AssemblyHeader."No.", Format(AssemblyLine.Type::Resource));

        // THEN the item availability notification is recalled
        Assert.AreEqual(
          NbNotifs - 1, TempNotificationContext.Count, 'Unexpected number of notifications after changing line type to Resource.');

        // WHEN we change the line unit of measure
        // First, setup everything so we have a notification
        EditAssemblyOrderLineType(AssemblyHeader."No.", Format(AssemblyLine.Type::Item));
        EditAssemblyOrderLineNo(AssemblyHeader."No.", childItem."No.");

        SetItemInventory(childItem."No.", 10); // we buy 10 items
        LibraryInventory.CreateUnitOfMeasureCode(UnitOfMeasure);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUnitOfMeasure, childItem."No.", UnitOfMeasure.Code, 5); // 1 box contains 5 items
        EditAssemblyOrderLineUnitOfMeasure(AssemblyHeader."No.", UnitOfMeasure.Code);
        EditAssemblyOrderQuantityPer(AssemblyHeader."No.", 3); // we try to sell 3 boxes of 5 items => notif
        Assert.AreEqual(
          NbNotifs, TempNotificationContext.Count, 'Unexpected number of notifications after changing line type back to Item.');
        // set back to the base unit of measure => 3 items instead of 3 boxes
        EditAssemblyOrderLineUnitOfMeasure(AssemblyHeader."No.", childItem."Base Unit of Measure");

        // THEN the item availability notification is recalled
        Assert.AreEqual(NbNotifs - 1, TempNotificationContext.Count, 'Unexpected number of notifications after changing unit of measure.');

        asserterror Error(''); // roll back
        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    [Test]
    [HandlerFunctions('IsBeforeWorkDateMsgHandler,SendNotificationHandler,RecallNotificationHandler')]
    [Scope('OnPrem')]
    procedure TestAvailabilityWarningFields()
    var
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: Record "Assembly Line";
        BOMComp: Record "BOM Component";
        parentItem: Record Item;
        childItem: Record Item;
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        QTYParent: Decimal;
        QTYChild: Decimal;
        QTYInventory: Decimal;
        QTYPurchase: Decimal;
        QTYNewPurchase: Decimal;
    begin
        Initialize();
        LibraryKitting.SetLookahead('<1Y>');
        LibraryPlanning.SetDefaultSafetyLeadTime('');

        QTYParent := 1;
        QTYChild := 16;     // must be 16
        QTYInventory := 10;
        QTYPurchase := 5;
        QTYNewPurchase := 1;

        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child', 500, 700));

        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");

        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrder(WorkDate2, parentItem."No.", QTYParent));
        AssemblyHeader.Validate("Due Date", DMY2Date(15, 2, 2010));
        ValidateOrderAvailability(AssemblyHeader, false);

        MockItemLedgerEntry(childItem."No.", QTYInventory, AssemblyHeader."Location Code", DMY2Date(1, 1, 2008));
        MockPurchaseOrder(childItem."No.", QTYPurchase, AssemblyHeader."Location Code", DMY2Date(1, 2, 2010));

        LibraryAssembly.SetLinkToLines(AssemblyHeader, AssemblyLine);
        AssemblyLine.FindFirst();
        ValidateAvailabilityFields(AssemblyLine, QTYChild, QTYInventory, 0, QTYPurchase, false);

        MockPurchaseOrder(childItem."No.", QTYNewPurchase, AssemblyHeader."Location Code", DMY2Date(15, 2, 2010));
        ValidateAvailabilityFields(AssemblyLine, QTYChild, QTYInventory, 0, QTYPurchase + QTYNewPurchase, true);

        ValidateEarliestDate(AssemblyHeader, 0D);
        asserterror Error(''); // roll back
        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    [Test]
    [HandlerFunctions('IsBeforeWorkDateMsgHandler')]
    [Scope('OnPrem')]
    procedure TestAvailabilityFields()
    var
        AssemblyHeader: Record "Assembly Header";
        BOMComp: Record "BOM Component";
        InventorySetup: Record "Inventory Setup";
        parentItem: Record Item;
        childItem: Record Item;
        childItem2: Record Item;
        QTYParent: Decimal;
        QTYChild: Decimal;
        ExpectedDate: Date;
    begin
        Initialize();
        LibraryPlanning.SetDefaultSafetyLeadTime('<1D>');

        LibraryKitting.SetLookahead('<1M>');
        QTYParent := 8;
        QTYChild := 1;
        parentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        childItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child1', 500, 700));
        childItem2.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child2', 500, 700));

        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem."No.", QTYChild, childItem."Base Unit of Measure");
        LibraryInventory.CreateBOMComponent(
          BOMComp, parentItem."No.", BOMComp.Type::Item, childItem2."No.", QTYChild, childItem2."Base Unit of Measure");

        AssemblyHeader.Get(AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrderNo(WorkDate2, 'testAvailField',
            parentItem."No.", QTYParent));
        AssemblyHeader.Validate("Due Date", DMY2Date(1, 2, 2010));

        MockItemLedgerEntry(childItem."No.", 3, AssemblyHeader."Location Code", DMY2Date(1, 1, 2008));
        MockItemLedgerEntry(childItem2."No.", 7, AssemblyHeader."Location Code", DMY2Date(1, 1, 2008));
        ExpectedDate := DMY2Date(17, 2, 2010); // Anydate with a year of due date of line=due date of header
        MockPurchaseOrder(childItem."No.", 1, AssemblyHeader."Location Code", DMY2Date(1, 1, 2010)); // any date before due date
        MockPurchaseOrder(childItem."No.", 4, AssemblyHeader."Location Code", 20100210D); // any date between due date and expected date
        MockPurchaseOrder(childItem2."No.", 1, AssemblyHeader."Location Code", ExpectedDate);

        ValidateQtyAvailableToMake(AssemblyHeader, 4);
        InventorySetup.Get();
        ValidateEarliestDate(AssemblyHeader, CalcDate(InventorySetup."Default Safety Lead Time", ExpectedDate));
        ValidateOrderRatio(AssemblyHeader, 4);
        NotificationLifecycleMgt.RecallAllNotifications();
        asserterror Error('') // roll back
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TestRatioUOM()
    var
        AssemblyHeader: Record "Assembly Header";
        BOMComp: Record "BOM Component";
        ParentItem: Record Item;
        ChildItem: Record Item;
        ItemUOM: Record "Item Unit of Measure";
        NonBaseUOM: Record "Unit of Measure";
    begin
        Initialize();
        LibraryKitting.SetLookahead('<1M>');

        ParentItem.Get(LibraryKitting.CreateItemWithLotAndNewUOMUsingItemNo('Parent', 500, 700, 1));
        LibraryInventory.CreateUnitOfMeasureCode(NonBaseUOM);
        LibraryInventory.CreateItemUnitOfMeasure(ItemUOM, ParentItem."No.", NonBaseUOM.Code, 10);

        ChildItem.Get(LibraryKitting.CreateItemWithNewUOMUsingItemNo('Child1', 500, 700));
        LibraryInventory.CreateBOMComponent(
          BOMComp, ParentItem."No.", BOMComp.Type::Item, ChildItem."No.", 2, ChildItem."Base Unit of Measure");

        AssemblyHeader.Get(
          AssemblyHeader."Document Type"::Order, LibraryKitting.CreateOrderNo(WorkDate2, 'testAvailField', ParentItem."No.", 3));
        AssemblyHeader.Validate("Unit of Measure Code", NonBaseUOM.Code);
        AssemblyHeader.Modify();
        MockItemLedgerEntry(ChildItem."No.", 5, AssemblyHeader."Location Code", DMY2Date(1, 1, 2008));

        ValidateOrderRatio(AssemblyHeader, 0.25);
        NotificationLifecycleMgt.RecallAllNotifications();

        asserterror Error('') // roll back
    end;

    [Test]
    procedure AvailabilityOfAssemblyComponentWithFutureDemands()
    var
        AsmItem: Record Item;
        CompItem: Record Item;
        BOMComponent: Record "BOM Component";
        ItemJournalLine: Record "Item Journal Line";
        AssemblyHeader: Record "Assembly Header";
        AssemblyLine: array[2] of Record "Assembly Line";
        AssemblyInfoPaneManagement: Codeunit "Assembly Info-Pane Management";
    begin
        // [FEATURE] [Availability] [UT]
        // [SCENARIO 396510] Availability of assembly component with future demands.
        Initialize();

        // [GIVEN] Assembly item.
        LibraryInventory.CreateItem(AsmItem);
        AsmItem.Validate("Replenishment System", AsmItem."Replenishment System"::Assembly);
        AsmItem.Modify(true);

        // [GIVEN] Component item.
        LibraryInventory.CreateItem(CompItem);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AsmItem."No.", BOMComponent.Type::Item, CompItem."No.", 1, CompItem."Base Unit of Measure");

        // [GIVEN] Post 2 pcs of the component to inventory.
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, CompItem."No.", '', '', 2);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [GIVEN] Assembly order for 1 pc on WorkDate() + 1. Assembly line = "A1".
        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate() + 1, AsmItem."No.", '', 1, '');
        FindAssemblyLine(AssemblyLine[1], AssemblyHeader, CompItem."No.");

        // [GIVEN] Assembly order for 1 pc on WorkDate() + 2. Assembly line = "A2".
        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate() + 2, AsmItem."No.", '', 1, '');
        FindAssemblyLine(AssemblyLine[2], AssemblyHeader, CompItem."No.");

        // [WHEN] Invoke "CalcAvailability" function that shows item availability in the factbox for assembly line.
        // [THEN] Available quantity for the assembly line "A1" = 1.
        // [THEN] Available quantity for the assembly line "A2" = 0.
        Assert.AreEqual(
          1, AssemblyInfoPaneManagement.CalcAvailability(AssemblyLine[1]), 'Wrong available quantity for the assembly line.');
        Assert.AreEqual(
          0, AssemblyInfoPaneManagement.CalcAvailability(AssemblyLine[2]), 'Wrong available quantity for the assembly line.');
    end;

    [Test]
    procedure AvailWarningUpdatesAfterStockAddition()
    var
        AssmemblyItem: Record Item;
        ComponentItem: Record Item;
        BOMComponent: Record "BOM Component";
        ItemJournalLine: Record "Item Journal Line";
        AssemblyHeader: Record "Assembly Header";
        AssemblyOrder: TestPage "Assembly Order";
    begin
        // [SCENARIO 611481] Availability Warning should be updated after adding stock to assembly component.
        Initialize();

        // [GIVEN] Assembly Item with a component.
        LibraryInventory.CreateItem(AssmemblyItem);
        AssmemblyItem.Validate("Replenishment System", AssmemblyItem."Replenishment System"::Assembly);
        AssmemblyItem.Modify(true);

        // [GIVEN] Create Component Item with no stock.
        LibraryInventory.CreateItem(ComponentItem);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AssmemblyItem."No.", BOMComponent.Type::Item, ComponentItem."No.", LibraryRandom.RandIntInRange(1, 1), ComponentItem."Base Unit of Measure");

        // [GIVEN] Assembly order for 1 pc.
        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate2, AssmemblyItem."No.", '', LibraryRandom.RandIntInRange(1, 10), '');

        // [WHEN] Add sufficient stock via item journal.
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ComponentItem."No.", '', '', LibraryRandom.RandIntInRange(1, 10));
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");

        // [THEN] Availability warning should be cleared.
        AssemblyOrder.OpenEdit();
        AssemblyOrder.GoToRecord(AssemblyHeader);
        Assert.IsFalse(AssemblyOrder.Lines."Avail. Warning".AsBoolean(), AvailabilityWarningErr);
        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    [Test]
    procedure AvailWarningPersistedToTableAfterStockAddition()
    var
        AssemblyHeader: Record "Assembly Header";
        AssemblyItem: Record Item;
        AssemblyLine: Record "Assembly Line";
        BOMComponent: Record "BOM Component";
        ComponentItem: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        AssemblyOrder: TestPage "Assembly Order";
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 624727] Avail. Warning is persisted to Assembly Line table after posting sufficient inventory for the component.
        Initialize();

        // [GIVEN] Assembly Item "AI" with component "CI" requiring 1 pc per assembly.
        LibraryInventory.CreateItem(AssemblyItem);
        AssemblyItem.Validate("Replenishment System", AssemblyItem."Replenishment System"::Assembly);
        AssemblyItem.Modify(true);
        LibraryInventory.CreateItem(ComponentItem);
        LibraryInventory.CreateBOMComponent(
          BOMComponent, AssemblyItem."No.", BOMComponent.Type::Item, ComponentItem."No.", LibraryRandom.RandIntInRange(1, 1), ComponentItem."Base Unit of Measure");

        // [GIVEN] Assembly order  with no inventory, Avail. Warning is Yes in the table.
        LibraryAssembly.CreateAssemblyHeader(AssemblyHeader, WorkDate2, AssemblyItem."No.", '', LibraryRandom.RandIntInRange(1, 2), '');
        FindAssemblyLine(AssemblyLine, AssemblyHeader, ComponentItem."No.");
        AssemblyLine.UpdateAvailWarning();
        AssemblyLine.Modify();
        AssemblyLine.Get(AssemblyLine."Document Type", AssemblyLine."Document No.", AssemblyLine."Line No.");
        AssemblyLine.TestField("Avail. Warning", true);

        // [WHEN] Post sufficient inventory for "CI" and open the Assembly Order page.
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ComponentItem."No.", '', '', AssemblyLine."Remaining Quantity" + LibraryRandom.RandInt(10));
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        AssemblyOrder.OpenEdit();
        AssemblyOrder.GoToRecord(AssemblyHeader);
        AssemblyOrder.Close();

        // [THEN] Avail. Warning is No in the Assembly Line table.
        AssemblyLine.Get(AssemblyLine."Document Type", AssemblyLine."Document No.", AssemblyLine."Line No.");
        Assert.IsFalse(AssemblyLine."Avail. Warning", AvailabilityWarningErr);
        NotificationLifecycleMgt.RecallAllNotifications();
    end;

    [Normal]
    local procedure EditAssemblyOrderLineNo(AssemblyOrderNo: Code[20]; AssemblyLineNo: Code[20])
    begin
        // Method Edits Assembly Order's line No (item number for example).
        OpenAssemblyOrderPageByNo(AssemblyOrderNo, DummyAssemblyOrderTestPage);

        // EXECUTE: Change Line "No" on Assembly Order Through UI.
        DummyAssemblyOrderTestPage.Lines."No.".Value(AssemblyLineNo);
        DummyAssemblyOrderTestPage.Close();
    end;

    [Normal]
    local procedure EditAssemblyOrderLineUnitOfMeasure(AssemblyOrderNo: Code[20]; AssemblyLineUnitOfMeasureCode: Code[20])
    begin
        // Method Edits Assembly Order's "unit of measure".
        OpenAssemblyOrderPageByNo(AssemblyOrderNo, DummyAssemblyOrderTestPage);

        // EXECUTE: Change Line unit of measure on Assembly Order Through UI.
        DummyAssemblyOrderTestPage.Lines."Unit of Measure Code".Value(AssemblyLineUnitOfMeasureCode);
        DummyAssemblyOrderTestPage.Close();
    end;

    [Normal]
    local procedure EditAssemblyOrderLineType(AssemblyOrderNo: Code[20]; AssemblyLineType: Text)
    begin
        // Method Edits Assembly Order's line Type.
        OpenAssemblyOrderPageByNo(AssemblyOrderNo, DummyAssemblyOrderTestPage);

        // EXECUTE: Change Line type on Assembly Order Through UI.
        DummyAssemblyOrderTestPage.Lines.Type.Value(AssemblyLineType);
        DummyAssemblyOrderTestPage.Close();
    end;

    [Normal]
    local procedure EditAssemblyOrderQuantityPer(AssemblyOrderNo: Code[20]; AssemblyQuantityPer: Integer)
    begin
        // Method Edits Assembly Order's line "Quantity per".
        OpenAssemblyOrderPageByNo(AssemblyOrderNo, DummyAssemblyOrderTestPage);

        // EXECUTE: Change Demand "Quantity per" on Assembly Order Through UI.
        DummyAssemblyOrderTestPage.Lines."Quantity per".Value(Format(AssemblyQuantityPer));
        DummyAssemblyOrderTestPage.Close();
    end;

    local procedure FindAssemblyLine(var AssemblyLine: Record "Assembly Line"; AssemblyHeader: Record "Assembly Header"; ItemNo: Code[20])
    begin
        AssemblyLine.SetRange("Document Type", AssemblyHeader."Document Type");
        AssemblyLine.SetRange("Document No.", AssemblyHeader."No.");
        AssemblyLine.SetRange("No.", ItemNo);
        AssemblyLine.FindFirst();
    end;

    [Normal]
    local procedure OpenAssemblyOrderPageByNo(AssemblyOrderNoToFind: Code[20]; AssemblyOrderToReturn: TestPage "Assembly Order")
    var
        DummyAssemblyHeader: Record "Assembly Header";
    begin
        // Method Opens assembly order page for the assembly order no.
        AssemblyOrderToReturn.OpenEdit();
        Assert.IsTrue(
          AssemblyOrderToReturn.GotoKey(DummyAssemblyHeader."Document Type"::Order, AssemblyOrderNoToFind),
          'Unable to locate assembly order with order no');
    end;

    local procedure SetItemInventory(ItemNo: Code[20]; Quantity: Integer)
    var
        Item: Record Item;
        SequenceNoMgt: Codeunit "Sequence No. Mgt.";
    begin
        Item.SetRange("No.", ItemNo);
        Item.FindFirst();
        Item.Validate(Inventory, Quantity);
        Item.Modify();
        SequenceNoMgt.ClearState();
    end;

    local procedure ValidateOrderRatio(AsmHeader: Record "Assembly Header"; ExpectedAvailable: Decimal)
    var
        AssemblyLine: Record "Assembly Line";
        Result: Decimal;
        AvailableDate: Date;
    begin
        LibraryAssembly.SetLinkToLines(AsmHeader, AssemblyLine);
        LibraryAssembly.EarliestAvailableDate(AsmHeader, AssemblyLine, Result, AvailableDate);
        Assert.AreEqual(Result, ExpectedAvailable,
          StrSubstNo('Bad Able to make for Assembly order %1 Expected %2, got %3',
            AsmHeader."No.",
            ExpectedAvailable,
            Result));
    end;

    local procedure ValidateAvailabilityFields(AsmLine: Record "Assembly Line"; ExpectedQuantity: Decimal; ExpectedInventory: Decimal; ExpectedCrossRequirement: Decimal; ExpectedScheduledReceipts: Decimal; ExpectedAvailable: Boolean)
    var
        ItemCheckAvail: Codeunit "Item-Check Avail.";
        getItemNo: Code[20];
        getInventory: Decimal;
        getGrossRequirement: Decimal;
        getReservedRequirement: Decimal;
        getScheduledReceipts: Decimal;
        getReservedReceipts: Decimal;
        getCurrentQty: Decimal;
        getCurrentResQty: Decimal;
        getTotalQty: Decimal;
        getEarliestAvilabilityDate: Date;
        getUnitOfMeasure: Code[10];
    begin
        ItemCheckAvail.AssemblyLineCheck(AsmLine);
        ItemCheckAvail.FetchCalculation(getItemNo, getUnitOfMeasure, getInventory,
          getGrossRequirement, getReservedRequirement, getScheduledReceipts, getReservedReceipts,
          getCurrentQty, getCurrentResQty, getTotalQty, getEarliestAvilabilityDate);
        Assert.AreEqual(ExpectedQuantity, AsmLine."Remaining Quantity",
          StrSubstNo('Wrong Expected Quantity in %1, expected %2 - got %3', AsmLine."Document No.", ExpectedQuantity,
            AsmLine."Remaining Quantity"));
        Assert.AreEqual(ExpectedInventory, getInventory,
          StrSubstNo('Wrong Inventory in %1, expected %2 - got %3', AsmLine."Document No.", ExpectedInventory, getInventory));
        Assert.AreEqual(ExpectedCrossRequirement, getGrossRequirement,
          StrSubstNo('Wrong GrossReq. in %1, expected %2 - got %3', AsmLine."Document No.", ExpectedCrossRequirement,
            getGrossRequirement));
        Assert.AreEqual(ExpectedScheduledReceipts, getScheduledReceipts,
          StrSubstNo('Wrong ScheduledReceipts in %1, expected %2 - got %3', AsmLine."Document No.", ExpectedScheduledReceipts,
            getScheduledReceipts));
        Assert.AreEqual(ExpectedAvailable, getTotalQty >= 0,
          StrSubstNo('Wrong Availability in %1, expected %2 - got %3', AsmLine."Document No.", ExpectedAvailable, getTotalQty >= 0));
    end;

    local procedure ValidateQtyAvailableToMake(AsmHeader: Record "Assembly Header"; ExpectedQty: Decimal)
    var
        AssemblyLine: Record "Assembly Line";
        QtyAvailable: Decimal;
        EarliestDate: Date;
    begin
        LibraryAssembly.SetLinkToLines(AsmHeader, AssemblyLine);
        LibraryAssembly.EarliestAvailableDate(AsmHeader, AssemblyLine, QtyAvailable, EarliestDate);
        Assert.AreEqual(QtyAvailable, ExpectedQty,
          StrSubstNo('Wrong Availability Qty in %1, expected %2 - got %3', AsmHeader."No.", ExpectedQty, QtyAvailable));
    end;

    local procedure ValidateEarliestDate(AsmHeader: Record "Assembly Header"; ExpectedDate: Date)
    var
        AssemblyLine: Record "Assembly Line";
        QtyAvailable: Decimal;
        EarliestDate: Date;
    begin
        LibraryAssembly.SetLinkToLines(AsmHeader, AssemblyLine);
        LibraryAssembly.EarliestAvailableDate(AsmHeader, AssemblyLine, QtyAvailable, EarliestDate);
        Assert.AreEqual(EarliestDate, ExpectedDate,
          StrSubstNo('Wrong EarliestDate in %1, expected %2 - got %3', AsmHeader."No.", ExpectedDate, EarliestDate));
    end;

    local procedure ValidateInventoryMock(Itemno: Code[20]; ExpectedInventory: Decimal)
    var
        Item: Record Item;
        result: Decimal;
    begin
        Item.Get(Itemno);
        Item.CalcFields(Inventory);
        result := Item.Inventory;
        Assert.AreEqual(result, ExpectedInventory,
          StrSubstNo('Bad inventory for %1 expected %2 but got %3',
            Item."No.", ExpectedInventory, result));
    end;

    local procedure ValidateOrderAvailability(AsmHeader: Record "Assembly Header"; ExpectedAvailable: Boolean)
    var
        Result: Boolean;
    begin
        Result := LibraryAssembly.ComponentsAvailable(AsmHeader);
        Assert.AreEqual(Result, ExpectedAvailable,
          StrSubstNo('Bad Availability for components in Assembly order %1 Expected %2, got %3',
            AsmHeader."No.",
            ExpectedAvailable,
            Result));
    end;

    local procedure ValidateremainingQty(AssemblyLine: Record "Assembly Line"; ExpectedRemQty: Decimal)
    begin
        Assert.AreEqual(AssemblyLine."Quantity (Base)", ExpectedRemQty,
          StrSubstNo('Bad Remaining Qty in Assembly Line %1 Expected %2, got %3',
            AssemblyLine."Document No.",
            ExpectedRemQty,
            AssemblyLine."Quantity (Base)"));
    end;

    local procedure ValidateremainingQtyBase(AssemblyLine: Record "Assembly Line"; ExpectedRemQty: Decimal)
    begin
        Assert.AreEqual(AssemblyLine."Remaining Quantity", ExpectedRemQty,
          StrSubstNo('Bad Remaining Qty(Base) in Assembly Line %1 Expected %2, got %3',
            AssemblyLine."Document No.",
            ExpectedRemQty,
            AssemblyLine."Remaining Quantity"));
    end;

    local procedure ValidateInItemOnOrder(ItemNo: Code[20]; ExpectedQuantity: Decimal)
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Item.CalcFields("Qty. on Assembly Order");
        Assert.AreEqual(Item."Qty. on Assembly Order", ExpectedQuantity,
          StrSubstNo('Bad "Qty. on Assembly Order" for Item %1 Expected %2, got %3',
            Item."No.",
            ExpectedQuantity,
            Item."Qty. on Assembly Order"));
    end;

    local procedure ValidateInItemOnComponents(ItemNo: Code[20]; ExpectedQuantity: Decimal)
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Item.SetRange("Location Filter");
        Item.CalcFields("Qty. on Asm. Component");
        Assert.AreEqual(Item."Qty. on Asm. Component", ExpectedQuantity,
          StrSubstNo('Bad "Qty. on Assembly Order" for Item %1 Expected %2, got %3',
            Item."No.",
            ExpectedQuantity,
            Item."Qty. on Asm. Component"));
    end;

    local procedure ValidateInItemOnOrderLocation(ItemNo: Code[20]; ExpectedQuantity: Decimal; LocationCode: Code[20])
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Item.SetRange("Location Filter", LocationCode);
        Item.CalcFields("Qty. on Assembly Order");
        Assert.AreEqual(Item."Qty. on Assembly Order", ExpectedQuantity,
          StrSubstNo('Bad "Qty. on Assembly Order" for Item %1 Expected %2, got %3',
            Item."No.",
            ExpectedQuantity,
            Item."Qty. on Assembly Order"));
    end;

    local procedure ValidateInItemOnCompLocation(ItemNo: Code[20]; ExpectedQuantity: Decimal; LocationCode: Code[20])
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Item.SetRange("Location Filter", LocationCode);
        Item.CalcFields("Qty. on Asm. Component");
        Assert.AreEqual(Item."Qty. on Asm. Component", ExpectedQuantity,
          StrSubstNo('Bad "Qty. on Assembly Comp" for Item %1 Expected %2 at %4, got %3',
            Item."No.",
            ExpectedQuantity,
            Item."Qty. on Asm. Component", LocationCode));
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure UpdateLocationHandler(Question: Text[1024]; var Choice: Boolean)
    begin
        Choice := true;
    end;

    local procedure MockItemLedgerEntry(ItemNo: Code[20]; Qty: Decimal; LocationCode: Code[10]; Date: Date)
    var
        ItemLedgEntry: Record "Item Ledger Entry";
    begin
        ItemLedgEntry.Reset();
        if LastEntryNo = 0 then begin
            if ItemLedgEntry.FindLast() then;
            ItemLedgEntry."Entry No." += 1;
            LastEntryNo := ItemLedgEntry."Entry No."
        end else begin
            LastEntryNo += 1;
            ItemLedgEntry."Entry No." := LastEntryNo;
        end;
        ItemLedgEntry."Item No." := ItemNo;
        ItemLedgEntry.Quantity := Qty;
        ItemLedgEntry."Location Code" := LocationCode;
        ItemLedgEntry."Posting Date" := Date;
        ItemLedgEntry.Insert();
    end;

    local procedure MockSalesOrder(ItemNo: Code[20]; Qty: Decimal; LocationCode: Code[10]; Date: Date)
    var
        SalesLine: Record "Sales Line";
    begin
        SalesLine.Reset();
        SalesLine."Document Type" := SalesLine."Document Type"::Order;
        if LastEntryNo = 0 then begin
            if SalesLine.FindLast() then;
            SalesLine."Line No." := SalesLine."Line No." + 10000;
            LastEntryNo := SalesLine."Line No.";
        end else begin
            LastEntryNo += 10000;
            SalesLine."Line No." := LastEntryNo;
        end;
        SalesLine.Type := SalesLine.Type::Item;
        SalesLine."No." := ItemNo;
        SalesLine."Outstanding Qty. (Base)" := Qty;
        SalesLine."Location Code" := LocationCode;
        SalesLine."Shipment Date" := Date;
        SalesLine.Insert();
    end;

    local procedure MockPurchaseOrder(ItemNo: Code[20]; Qty: Decimal; LocationCode: Code[10]; Date: Date)
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Reset();
        PurchaseLine."Document Type" := PurchaseLine."Document Type"::Order;
        if LastEntryNo = 0 then begin
            if PurchaseLine.FindLast() then;
            PurchaseLine."Line No." := PurchaseLine."Line No." + 10000;
            LastEntryNo := PurchaseLine."Line No.";
        end else begin
            LastEntryNo += 10000;
            PurchaseLine."Line No." := LastEntryNo;
        end;
        PurchaseLine.Type := PurchaseLine.Type::Item;
        PurchaseLine."No." := ItemNo;
        PurchaseLine."Outstanding Qty. (Base)" := Qty;
        PurchaseLine."Outstanding Quantity" := Qty;
        PurchaseLine."Location Code" := LocationCode;
        PurchaseLine."Expected Receipt Date" := Date;
        PurchaseLine.Insert();
    end;

    [MessageHandler]
    [Scope('OnPrem')]
    procedure IsBeforeWorkDateMsgHandler(Msg: Text[1024])
    begin
        Assert.IsTrue(StrPos(Msg, MSG_IS_BEFORE_WORKDATE) > 0, '');
    end;

    [RecallNotificationHandler]
    [Scope('OnPrem')]
    procedure RecallNotificationHandler(var Notification: Notification): Boolean
    begin
    end;

    [SendNotificationHandler]
    [Scope('OnPrem')]
    procedure SendNotificationHandler(var Notification: Notification): Boolean
    begin
    end;
}

