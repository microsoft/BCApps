codeunit 137162 "SCM Order Promising UI"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Order] [Sales] [Order Promising] [SCM] [UI]
        isInitialized := false;
    end;

    var
        ItemJournalBatch: Record "Item Journal Batch";
        LocationBlue: Record Location;
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryRandom: Codeunit "Library - Random";
        isInitialized: Boolean;
        PlannedDeliveryDateErr: Label 'Incorrect Planned Delivery Date on Order Promising Line.';
        EarliestShipmentDateErr: Label 'Incorrect Earliest Shipment Date on Order Promising Line.';
        StartNewCalculationQst: Label 'Do you want to start a new calculation? The dates shown in this window will be replaced.';
        RestartNotCompletedErr: Label 'The new calculation was not completed. Run Available-to-Promise or Capable-to-Promise again before you accept the dates.';
        ClearFiltersBeforeAcceptErr: Label 'The new calculation includes lines that are hidden by the filters in this window. Remove the filters before you accept the dates.';
        OrderPromisingLineCountErr: Label 'Incorrect number of Order Promising Lines after restarting the calculation.';
        RequisitionLineQuantityErr: Label 'The requisition lines of the restarted calculation must cover the sales quantity once.';

    [Test]
    [HandlerFunctions('OrderPromisingLinesRestartYesModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure CapableToPromiseAfterAvailableToPromiseRestartsCalculationOnConfirmYes()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CalculatedDate: Date;
    begin
        // [FEATURE] [Capable to Promise] [Available to Promise] [UI]
        // [SCENARIO 662891] A second calculation in the same Order Promising Lines window restarts the calculation when the user confirms.
        Initialize();

        // [GIVEN] Sales order for an item with lead time calculation.
        CreateItemWithLeadTimeCalculation(Item);
        CalculatedDate := GetEarliestDeliveryDate(Item, '');
        CreateSalesOrder(
          SalesHeader, SalesLine, CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item."No.", '', LibraryRandom.RandDec(100, 2));

        // [WHEN] Run Available-to-Promise, then Capable-to-Promise in the same window, confirm the restart and accept.
        LibraryVariableStorage.Enqueue(true);
        OpenOrderPromisingFromSalesLine(SalesLine);

        // [THEN] The confirmation is shown and the sales line gets the Capable-to-Promise result of the restarted calculation.
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(LibraryVariableStorage.DequeueDate(), SalesLine."Planned Delivery Date", PlannedDeliveryDateErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OrderPromisingLinesRestartNoModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure CapableToPromiseAfterAvailableToPromiseKeepsLinesOnConfirmNo()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        CalculatedDate: Date;
    begin
        // [FEATURE] [Capable to Promise] [Available to Promise] [UI]
        // [SCENARIO 662891] A second calculation in the same Order Promising Lines window does nothing when the user declines the restart.
        Initialize();

        // [GIVEN] Sales order for an item with lead time calculation and no inventory, so Capable-to-Promise would create requisition lines.
        CreateItemWithLeadTimeCalculation(Item);
        CalculatedDate := GetEarliestDeliveryDate(Item, '');
        CreateSalesOrder(
          SalesHeader, SalesLine, CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item."No.", '', LibraryRandom.RandDec(100, 2));

        // [WHEN] Run Available-to-Promise, then Capable-to-Promise in the same window and decline the restart.
        LibraryVariableStorage.Enqueue(SalesHeader."No.");
        LibraryVariableStorage.Enqueue(false);
        OpenOrderPromisingFromSalesLine(SalesLine);

        // [THEN] Capable-to-Promise is not run and the calculated lines are unchanged. Verified in OrderPromisingLinesRestartNoModalPageHandler.
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OrderPromisingLinesRepeatedCTPModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure RepeatedCapableToPromiseReplacesPreviousCalculation()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        RequisitionLine: Record "Requisition Line";
        CalculatedDate: Date;
    begin
        // [FEATURE] [Capable to Promise] [UI]
        // [SCENARIO 662891] Running Capable-to-Promise twice in the same window and confirming the restart replaces the requisition lines of the first calculation.
        Initialize();

        // [GIVEN] Sales order for an item with lead time calculation and no inventory.
        CreateItemWithLeadTimeCalculation(Item);
        CalculatedDate := GetEarliestDeliveryDate(Item, '');
        CreateSalesOrder(
          SalesHeader, SalesLine, CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item."No.", '', LibraryRandom.RandDec(100, 2));

        // [WHEN] Run Capable-to-Promise twice in the same window, confirm the restart and accept.
        LibraryVariableStorage.Enqueue(true);
        OpenOrderPromisingFromSalesLine(SalesLine);

        // [THEN] The sales line gets the result of the second calculation and only its requisition lines remain, covering the sales quantity once.
        SalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.");
        Assert.AreEqual(LibraryVariableStorage.DequeueDate(), SalesLine."Planned Delivery Date", PlannedDeliveryDateErr);
        RequisitionLine.SetRange("Order Promising ID", SalesHeader."No.");
        RequisitionLine.CalcSums("Quantity (Base)");
        Assert.AreEqual(SalesLine."Quantity (Base)", RequisitionLine."Quantity (Base)", RequisitionLineQuantityErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OrderPromisingLinesFailedRestartModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure FailedCapableToPromiseRestartKeepsReservationCleanupOnClose()
    var
        Item: Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        RequisitionLine: Record "Requisition Line";
        CalculatedDate: Date;
        Quantity: Integer;
    begin
        // [FEATURE] [Capable to Promise] [Reservation] [UI]
        // [SCENARIO 662891] When a restarted Capable-to-Promise fails, closing the window without Accept still cancels the reservations of the previous calculation.
        Initialize();

        // [GIVEN] Item with Reserve = Never, lead time calculation and inventory that covers only part of the sales order.
        CreateItemWithLeadTimeCalculation(Item);
        Item.Validate(Reserve, Item.Reserve::Never);
        Item.Modify(true);
        Quantity := LibraryRandom.RandInt(10);
        CreateAndPostItemJournalLine(Item."No.", LocationBlue.Code, Quantity);
        CalculatedDate := GetEarliestDeliveryDate(Item, LocationBlue.Code);
        CreateSalesOrder(
          SalesHeader, SalesLine, CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item."No.", LocationBlue.Code, 2 * Quantity);

        // [WHEN] Run Capable-to-Promise, make the order promising setup incomplete, run Capable-to-Promise again, confirm the restart and close the window without Accept.
        LibraryVariableStorage.Enqueue(SalesLine."Document No.");
        LibraryVariableStorage.Enqueue(SalesLine."Line No.");
        OpenOrderPromisingFromSalesLine(SalesLine);

        // [THEN] The restarted calculation fails, Accept is blocked and closing the window removes the reservations and requisition lines of the first calculation.
        VerifySalesLineReservations(SalesLine."Document No.", SalesLine."Line No.", false);
        RequisitionLine.SetRange("Order Promising ID", SalesHeader."No.");
        Assert.RecordIsEmpty(RequisitionLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OrderPromisingLinesFilteredRestartModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure RestartWithPageFilterRebuildsAllSourceLines()
    var
        Item: array[2] of Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        CalculatedDate: Date;
    begin
        // [FEATURE] [Capable to Promise] [Available to Promise] [UI]
        // [SCENARIO 662891] Restarting the calculation while the page is filtered rebuilds every source line once, independently of the page filter.
        Initialize();

        // [GIVEN] Sales order with two lines for different items with lead time calculation.
        CreateItemWithLeadTimeCalculation(Item[1]);
        CreateItemWithLeadTimeCalculation(Item[2]);
        CalculatedDate := GetEarliestDeliveryDate(Item[1], '');
        CreateSalesOrder(
          SalesHeader, SalesLine[1], CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item[1]."No.", '', LibraryRandom.RandDec(100, 2));
        LibrarySales.CreateSalesLine(SalesLine[2], SalesHeader, SalesLine[2].Type::Item, Item[2]."No.", LibraryRandom.RandDec(100, 2));

        // [WHEN] Open Order Promising Lines for the order, run Available-to-Promise, filter the page on the first item, run Capable-to-Promise and confirm the restart.
        LibraryVariableStorage.Enqueue(Item[1]."No.");
        LibraryVariableStorage.Enqueue(true);
        OpenOrderPromisingFromSalesHeader(SalesHeader);

        // [THEN] Without the filter, the page shows one calculated line per sales line and no stale copies.
        Assert.AreEqual(2, LibraryVariableStorage.DequeueInteger(), OrderPromisingLineCountErr);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OrderPromisingLinesFailedAcceptModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure FailedAcceptDoesNotSkipCleanupOfRestartedCalculation()
    var
        Item: array[2] of Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        RequisitionLine: Record "Requisition Line";
        CalculatedDate: Date;
    begin
        // [FEATURE] [Capable to Promise] [Available to Promise] [UI]
        // [SCENARIO 662891] When Accept fails, a restarted calculation that is closed without Accept is still cleaned up.
        Initialize();

        // [GIVEN] Sales order with two lines for different items with lead time calculation and no inventory.
        CreateItemWithLeadTimeCalculation(Item[1]);
        CreateItemWithLeadTimeCalculation(Item[2]);
        CalculatedDate := GetEarliestDeliveryDate(Item[1], '');
        CreateSalesOrder(
          SalesHeader, SalesLine[1], CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item[1]."No.", '', LibraryRandom.RandDec(100, 2));
        LibrarySales.CreateSalesLine(SalesLine[2], SalesHeader, SalesLine[2].Type::Item, Item[2]."No.", LibraryRandom.RandDec(100, 2));

        // [WHEN] Run Available-to-Promise, delete the second sales line, try to accept, restart with Capable-to-Promise and close the window without Accept.
        LibraryVariableStorage.Enqueue(SalesLine[2]."Document No.");
        LibraryVariableStorage.Enqueue(SalesLine[2]."Line No.");
        LibraryVariableStorage.Enqueue(SalesHeader."No.");
        LibraryVariableStorage.Enqueue(true);
        OpenOrderPromisingFromSalesHeader(SalesHeader);

        // [THEN] Accept fails and closing the window removes the requisition lines of the restarted calculation.
        RequisitionLine.SetRange("Order Promising ID", SalesHeader."No.");
        Assert.RecordIsEmpty(RequisitionLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OrderPromisingLinesFilteredAcceptModalPageHandler,StartNewCalculationConfirmHandler')]
    [Scope('OnPrem')]
    procedure AcceptAfterRestartRequiresFiltersThatHideLinesToBeCleared()
    var
        Item: array[2] of Record Item;
        SalesHeader: Record "Sales Header";
        SalesLine: array[2] of Record "Sales Line";
        AcceptedSalesLine: Record "Sales Line";
        CalculatedDate: Date;
        i: Integer;
    begin
        // [FEATURE] [Capable to Promise] [Available to Promise] [UI]
        // [SCENARIO 662891] After a restart, Accept is blocked while page filters hide calculated lines, so every calculated line updates its source.
        Initialize();

        // [GIVEN] Sales order with two lines for different items with lead time calculation.
        CreateItemWithLeadTimeCalculation(Item[1]);
        CreateItemWithLeadTimeCalculation(Item[2]);
        CalculatedDate := GetEarliestDeliveryDate(Item[1], '');
        CreateSalesOrder(
          SalesHeader, SalesLine[1], CalculatedDate, CalcDate('<' + Format(LibraryRandom.RandInt(5)) + 'D>', CalculatedDate),
          Item[1]."No.", '', LibraryRandom.RandDec(100, 2));
        LibrarySales.CreateSalesLine(SalesLine[2], SalesHeader, SalesLine[2].Type::Item, Item[2]."No.", LibraryRandom.RandDec(100, 2));

        // [WHEN] Run Available-to-Promise, filter the page on the first item, restart with Capable-to-Promise and accept, then remove the filter and accept.
        LibraryVariableStorage.Enqueue(Item[1]."No.");
        LibraryVariableStorage.Enqueue(true);
        OpenOrderPromisingFromSalesHeader(SalesHeader);

        // [THEN] Accept with the filter fails, and Accept without the filter updates both sales lines with the restarted calculation.
        for i := 1 to 2 do begin
            AcceptedSalesLine.SetRange("Document Type", SalesHeader."Document Type");
            AcceptedSalesLine.SetRange("Document No.", SalesHeader."No.");
            AcceptedSalesLine.SetRange("No.", LibraryVariableStorage.DequeueText());
            AcceptedSalesLine.FindFirst();
            Assert.AreEqual(LibraryVariableStorage.DequeueDate(), AcceptedSalesLine."Planned Delivery Date", PlannedDeliveryDateErr);
        end;
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(CODEUNIT::"SCM Order Promising UI");
        LibraryVariableStorage.Clear();
        LibrarySetupStorage.Restore();

        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(CODEUNIT::"SCM Order Promising UI");

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();

        LibrarySales.SetOrderNoSeriesInSetup();
        LibraryPurchase.SetOrderNoSeriesInSetup();
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(LocationBlue);
        ItemJournalSetup();

        LibrarySetupStorage.Save(DATABASE::"Order Promising Setup");

        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(CODEUNIT::"SCM Order Promising UI");
    end;

    local procedure ItemJournalSetup()
    var
        ItemJournalTemplate: Record "Item Journal Template";
    begin
        ItemJournalTemplate.SetRange(Recurring, false);
        LibraryInventory.SelectItemJournalTemplateName(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        ItemJournalTemplate.Validate("No. Series", LibraryUtility.GetGlobalNoSeriesCode());
        ItemJournalTemplate.Modify(true);

        LibraryInventory.SelectItemJournalBatchName(ItemJournalBatch, ItemJournalTemplate.Type, ItemJournalTemplate.Name);
        ItemJournalBatch.Validate("No. Series", '');
        ItemJournalBatch.Modify(true);
    end;

    local procedure CreateAndPostItemJournalLine(ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItemJournalLine(
          ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
          ItemJournalLine."Entry Type"::"Positive Adjmt.", ItemNo, Quantity);
        ItemJournalLine.Validate("Location Code", LocationCode);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name);
    end;

    local procedure CreateItemWithLeadTimeCalculation(var Item: Record Item)
    var
        LeadTimeCalculation: DateFormula;
    begin
        LibraryInventory.CreateItem(Item);
        Evaluate(LeadTimeCalculation, '<' + Format(LibraryRandom.RandInt(5)) + 'D>');
        Item.Validate("Lead Time Calculation", LeadTimeCalculation);
        Item.Modify(true);
    end;

    local procedure CreateSalesOrder(var SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; PostingDate: Date; RequestedDeliveryDate: Date; ItemNo: Code[20]; LocationCode: Code[10]; Quantity: Decimal)
    var
        Customer: Record Customer;
    begin
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        SalesHeader.Validate("Posting Date", PostingDate);
        SalesHeader.Validate("Order Date", PostingDate);
        SalesHeader.Validate("Requested Delivery Date", RequestedDeliveryDate);
        SalesHeader.Modify(true);

        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, ItemNo, Quantity);
        if LocationCode <> '' then
            SalesLine.Validate("Location Code", LocationCode);
        SalesLine.Modify(true);
    end;

    local procedure GetEarliestDeliveryDate(Item: Record Item; LocationCode: Code[10]) Result: Date
    var
        InventorySetup: Record "Inventory Setup";
        OrderPromisingSetup: Record "Order Promising Setup";
        Location: Record Location;
    begin
        InventorySetup.Get();
        OrderPromisingSetup.Get();
        Result := CalcDate('<' + Format(Item."Lead Time Calculation") + '>', WorkDate());
        Result := CalcDate('<' + Format(InventorySetup."Default Safety Lead Time") + '>', Result);
        Result := CalcDate('<' + Format(OrderPromisingSetup."Offset (Time)") + '>', Result);

        if LocationCode <> '' then begin
            Location.Get(LocationCode);
            Result := CalcDate('<' + Format(Location."Inbound Whse. Handling Time") + '>', Result);
            Result := CalcDate('<' + Format(Location."Outbound Whse. Handling Time") + '>', Result);
        end;
    end;

    local procedure OpenOrderPromisingFromSalesLine(OrderSalesLine: Record "Sales Line")
    var
        SalesOrder: TestPage "Sales Order";
    begin
        SalesOrder.OpenEdit();
        SalesOrder.FILTER.SetFilter("No.", OrderSalesLine."Document No.");
        SalesOrder.SalesLines.GotoRecord(OrderSalesLine);
        SalesOrder.SalesLines.OrderPromising.Invoke();
    end;

    local procedure OpenOrderPromisingFromSalesHeader(SalesHeader: Record "Sales Header")
    var
        SalesOrder: TestPage "Sales Order";
    begin
        SalesOrder.OpenEdit();
        SalesOrder.GoToRecord(SalesHeader);
        SalesOrder.OrderPromising.Invoke();
    end;

    local procedure VerifySalesLineReservations(DocumentNo: Code[20]; LineNo: Integer; ReservationsExist: Boolean)
    var
        ReservationEntry: Record "Reservation Entry";
    begin
        ReservationEntry.SetSourceFilter(
          DATABASE::"Sales Line", "Sales Document Type"::Order.AsInteger(), DocumentNo, LineNo, true);
        ReservationEntry.SetRange("Reservation Status", ReservationEntry."Reservation Status"::Reservation);
        if ReservationsExist then
            Assert.RecordIsNotEmpty(ReservationEntry)
        else
            Assert.RecordIsEmpty(ReservationEntry);
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesRestartYesModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    begin
        OrderPromisingLines.AvailableToPromise.Invoke();
        OrderPromisingLines.CapableToPromise.Invoke();
        OrderPromisingLines.First();
        LibraryVariableStorage.Enqueue(OrderPromisingLines."Planned Delivery Date".AsDate());
        OrderPromisingLines.AcceptButton.Invoke();
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesRestartNoModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    var
        RequisitionLine: Record "Requisition Line";
        EarliestShipmentDate: Date;
        PlannedDeliveryDate: Date;
    begin
        RequisitionLine.SetRange("Order Promising ID", LibraryVariableStorage.DequeueText());
        OrderPromisingLines.AvailableToPromise.Invoke();
        OrderPromisingLines.First();
        EarliestShipmentDate := OrderPromisingLines."Earliest Shipment Date".AsDate();
        PlannedDeliveryDate := OrderPromisingLines."Planned Delivery Date".AsDate();

        OrderPromisingLines.CapableToPromise.Invoke();

        Assert.RecordIsEmpty(RequisitionLine);
        OrderPromisingLines.First();
        OrderPromisingLines."Earliest Shipment Date".AssertEquals(EarliestShipmentDate);
        OrderPromisingLines."Planned Delivery Date".AssertEquals(PlannedDeliveryDate);
        OrderPromisingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesRepeatedCTPModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    begin
        OrderPromisingLines.CapableToPromise.Invoke();
        OrderPromisingLines.CapableToPromise.Invoke();
        OrderPromisingLines.First();
        LibraryVariableStorage.Enqueue(OrderPromisingLines."Planned Delivery Date".AsDate());
        OrderPromisingLines.AcceptButton.Invoke();
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesFailedRestartModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    var
        OrderPromisingSetup: Record "Order Promising Setup";
        DocumentNo: Code[20];
        LineNo: Integer;
    begin
        OrderPromisingLines.CapableToPromise.Invoke();
        DocumentNo := CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(DocumentNo));
        LineNo := LibraryVariableStorage.DequeueInteger();
        VerifySalesLineReservations(DocumentNo, LineNo, true);

        OrderPromisingSetup.Get();
        OrderPromisingSetup."Order Promising Template" := '';
        OrderPromisingSetup.Modify();
        // Keep the test data and the first calculation when asserterror rolls back the transaction.
        Commit();

        LibraryVariableStorage.Enqueue(true);
        asserterror OrderPromisingLines.CapableToPromise.Invoke();
        Assert.ExpectedTestFieldError(OrderPromisingSetup.FieldCaption("Order Promising Template"), '');
        VerifySalesLineReservations(DocumentNo, LineNo, true);

        asserterror OrderPromisingLines.AcceptButton.Invoke();
        Assert.ExpectedError(RestartNotCompletedErr);

        OrderPromisingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesFilteredRestartModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    var
        LineCount: Integer;
    begin
        OrderPromisingLines.AvailableToPromise.Invoke();
        OrderPromisingLines.Filter.SetFilter("Item No.", LibraryVariableStorage.DequeueText());
        OrderPromisingLines.CapableToPromise.Invoke();

        OrderPromisingLines.Filter.SetFilter("Item No.", '');
        if OrderPromisingLines.First() then
            repeat
                LineCount += 1;
                Assert.AreNotEqual(0D, OrderPromisingLines."Earliest Shipment Date".AsDate(), EarliestShipmentDateErr);
            until not OrderPromisingLines.Next();
        LibraryVariableStorage.Enqueue(LineCount);

        OrderPromisingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesFailedAcceptModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    var
        DeletedSalesLine: Record "Sales Line";
        RequisitionLine: Record "Requisition Line";
        DocumentNo: Code[20];
        LineNo: Integer;
    begin
        OrderPromisingLines.AvailableToPromise.Invoke();

        DocumentNo := CopyStr(LibraryVariableStorage.DequeueText(), 1, MaxStrLen(DocumentNo));
        LineNo := LibraryVariableStorage.DequeueInteger();
        DeletedSalesLine.Get(DeletedSalesLine."Document Type"::Order, DocumentNo, LineNo);
        DeletedSalesLine.Delete(true);
        // Keep the test data and the calculation when asserterror rolls back the transaction.
        Commit();

        asserterror OrderPromisingLines.AcceptButton.Invoke();
        Assert.ExpectedErrorCannotFind(Database::"Sales Line");

        RequisitionLine.SetRange("Order Promising ID", LibraryVariableStorage.DequeueText());
        OrderPromisingLines.CapableToPromise.Invoke();
        Assert.RecordIsNotEmpty(RequisitionLine);

        OrderPromisingLines.OK().Invoke();
    end;

    [ModalPageHandler]
    procedure OrderPromisingLinesFilteredAcceptModalPageHandler(var OrderPromisingLines: TestPage "Order Promising Lines")
    begin
        OrderPromisingLines.AvailableToPromise.Invoke();
        OrderPromisingLines.Filter.SetFilter("Item No.", LibraryVariableStorage.DequeueText());
        OrderPromisingLines.CapableToPromise.Invoke();
        // Keep the test data and the restarted calculation when asserterror rolls back the transaction.
        Commit();

        asserterror OrderPromisingLines.AcceptButton.Invoke();
        Assert.ExpectedError(ClearFiltersBeforeAcceptErr);

        OrderPromisingLines.Filter.SetFilter("Item No.", '');
        if OrderPromisingLines.First() then
            repeat
                LibraryVariableStorage.Enqueue(OrderPromisingLines."Item No.".Value());
                LibraryVariableStorage.Enqueue(OrderPromisingLines."Planned Delivery Date".AsDate());
            until not OrderPromisingLines.Next();

        OrderPromisingLines.AcceptButton.Invoke();
    end;

    [ConfirmHandler]
    procedure StartNewCalculationConfirmHandler(ConfirmMessage: Text[1024]; var Reply: Boolean)
    begin
        Assert.ExpectedMessage(StartNewCalculationQst, ConfirmMessage);
        Reply := LibraryVariableStorage.DequeueBoolean();
    end;
}
