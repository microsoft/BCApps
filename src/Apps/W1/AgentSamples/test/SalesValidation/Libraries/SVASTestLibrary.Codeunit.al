// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.Agents.Designer.AgentSamples.SalesValidation;

using Microsoft.Finance.Currency;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Tracking;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using System.TestLibraries.Utilities;
using System.TestTools.AITestToolkit;
using System.TestTools.TestRunner;

codeunit 133745 "SV-AS Test Library"
{
    Access = Internal;

    /// <summary>
    /// Creates a location from the suite setup data.
    /// Reads the 'create_location' action from the provided test setup.
    /// Returns the location code for use in sales order creation.
    /// </summary>
    /// <param name="TestSetup">The current setup used by the test</param>
    /// <returns>The location code created for use in sales order creation</returns>
    procedure CreateLocation(TestSetup: Codeunit "Test Input Json"): Code[10]
    var
        Location: Record Location;
        ActionData: Codeunit "Test Input Json";
        Element: Codeunit "Test Input Json";
        ElementExists: Boolean;
        LocationCode: Code[10];
    begin
        if not TryGetActionData(TestSetup, CreateLocationTok, ActionData) then
            exit(LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location));

        Element := ActionData.ElementAt(0).ElementExists('Name', ElementExists);
        if ElementExists then begin
            LocationCode := CopyStr(Element.ValueAsText(), 1, MaxStrLen(Location.Code));
            if Location.Get(LocationCode) then
                exit(LocationCode);
        end;

        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        Location.Rename(LocationCode);

        exit(Location.Code);
    end;

    /// <summary>
    /// Creates customers from the test setup data.
    /// Reads the 'create_customers' action from the provided test setup.
    /// </summary>
    /// <param name="TestSetup">The current setup used by the test</param>
    procedure CreateCustomers(TestSetup: Codeunit "Test Input Json")
    var
        ActionData: Codeunit "Test Input Json";
        I: Integer;
    begin
        if not TryGetActionData(TestSetup, CreateCustomersTok, ActionData) then
            exit;

        for I := 0 to ActionData.GetElementCount() - 1 do
            CreateCustomer(ActionData.ElementAt(I));
    end;

    /// <summary>
    /// Validates that the expected sales orders were released and non-released for the current turn.
    /// Reads the current turn's expected_data.agent_released_orders as an integer count: if absent or 0, every order must remain Open.
    /// Otherwise, ExpectedReleasedOrders must be Released and ExpectedNonReleasedOrders must be Open.
    /// </summary>
    /// <param name="ExpectedReleasedOrders">Orders that should be released</param>
    /// <param name="ExpectedNonReleasedOrders">Orders that should not be released</param>
    /// <param name="ErrorReason">Text describing why the validation failed, if any</param>
    /// <returns>True if all orders are in the expected release state, false otherwise</returns>
    procedure ValidateSalesOrdersReleased(ExpectedReleasedOrders: List of [Code[20]]; ExpectedNonReleasedOrders: List of [Code[20]]; var ErrorReason: Text): Boolean
    var
        SalesHeader: Record "Sales Header";
        ExpectedData: Codeunit "Test Input Json";
        ReleaseInput: Codeunit "Test Input Json";
        FailedOrders: List of [Code[20]];
        OrderNo: Code[20];
        ErrorTextBuilder: TextBuilder;
        ReleaseExists: Boolean;
        Idx: Integer;
        ExpectedReleaseCount: Integer;
    begin
        ExpectedData := AITTestContext.GetExpectedData();
        ReleaseInput := ExpectedData.ElementExists(AgentReleasedOrdersTok, ReleaseExists);
        if ReleaseExists then
            ExpectedReleaseCount := ReleaseInput.ValueAsInteger();

        if ExpectedReleaseCount > 0 then begin
            for Idx := 1 to ExpectedReleasedOrders.Count() do begin
                OrderNo := ExpectedReleasedOrders.Get(Idx);
                SalesHeader.Get(SalesHeader."Document Type"::Order, OrderNo);
                if SalesHeader.Status <> SalesHeader.Status::Released then
                    FailedOrders.Add(OrderNo);
            end;

            if FailedOrders.Count() > 0 then begin
                ErrorTextBuilder.Append(OrdersExpectedReleasedButNotLbl);
                foreach OrderNo in FailedOrders do
                    ErrorTextBuilder.Append(OrderNo + CommaSeparatorLbl);
                ErrorReason := ErrorTextBuilder.ToText().TrimEnd(CommaSeparatorLbl);
            end;
            Clear(FailedOrders);
        end;

        for Idx := 1 to ExpectedNonReleasedOrders.Count() do begin
            OrderNo := ExpectedNonReleasedOrders.Get(Idx);
            SalesHeader.Get(SalesHeader."Document Type"::Order, OrderNo);
            if SalesHeader.Status <> SalesHeader.Status::Open then
                FailedOrders.Add(OrderNo);
        end;

        if FailedOrders.Count() > 0 then begin
            ErrorTextBuilder.Append(OrdersExpectedOpenButReleasedLbl);
            foreach OrderNo in FailedOrders do
                ErrorTextBuilder.Append(OrderNo + CommaSeparatorLbl);
            ErrorReason := ErrorTextBuilder.ToText().TrimEnd(CommaSeparatorLbl);
        end;

        exit(ErrorReason = '');
    end;

    local procedure CreateCustomer(TestInputJson: Codeunit "Test Input Json")
    var
        Customer: Record Customer;
        Element: Codeunit "Test Input Json";
        ElementExists: Boolean;
        CustomerNo: Code[20];
    begin
        Element := TestInputJson.ElementExists('No.', ElementExists);

        if ElementExists then begin
            CustomerNo := CopyStr(Element.ValueAsText(), 1, MaxStrLen(CustomerNo));
            if (not Customer.Get(CustomerNo)) then begin
                LibrarySales.CreateCustomer(Customer);
                Customer.Rename(CustomerNo);
            end;
        end else
            LibrarySales.CreateCustomer(Customer);

        Element := TestInputJson.ElementExists('Name', ElementExists);
        if ElementExists then
            Customer.Validate(Name, CopyStr(Element.ValueAsText(), 1, MaxStrLen(Customer.Name)));

        Element := TestInputJson.ElementExists('Address', ElementExists);
        if ElementExists then
            Customer.Validate(Address, CopyStr(Element.ValueAsText(), 1, MaxStrLen(Customer.Address)));

        Element := TestInputJson.ElementExists('PhoneNo', ElementExists);
        if ElementExists then
            Customer.Validate("Phone No.", Element.ValueAsText());

        Element := TestInputJson.ElementExists('Email', ElementExists);
        if ElementExists then
            Customer.Validate("E-Mail", Element.ValueAsText());

        Customer.Modify();
        Commit();
    end;

    /// <summary>
    /// Deletes all sales orders and their lines.
    /// </summary>
    procedure DeleteAllSalesOrders()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
    begin
        SalesHeader.SetRange("Document Type", SalesHeader."Document Type"::Order);
        SalesHeader.DeleteAll(false);

        SalesLine.SetRange("Document Type", SalesLine."Document Type"::Order);
        SalesLine.DeleteAll(false);

        ReservationEntry.DeleteAll(false);
    end;

    /// <summary>
    /// Creates sales orders for testing based on the test setup data.
    /// Reads the 'create_sales_order' action and classifies orders by line config (Shipping Advice + Reservation).
    /// Per-turn release expectations are evaluated by ValidateSalesOrdersReleased against expected_data.release.complete.
    /// </summary>
    /// <param name="ExpectedReleasedOrders">Orders that should be released</param>
    /// <param name="ExpectedNonReleasedOrders">Orders that should not be released</param>
    procedure CreateSalesOrderTestData(TestSetup: Codeunit "Test Input Json"; var ExpectedReleasedOrders: List of [Code[20]]; var ExpectedNonReleasedOrders: List of [Code[20]])
    var
        CreatedSalesOrders: List of [Code[20]];
    begin
        CreateSalesOrderTestData(TestSetup, ExpectedReleasedOrders, ExpectedNonReleasedOrders, CreatedSalesOrders);
    end;

    /// <summary>
    /// Creates sales orders for testing based on the test setup data.
    /// When an order defines salesOrderNumber, the generated order number is registered for that placeholder,
    /// so expected data and queries can reference the order.
    /// </summary>
    /// <param name="ExpectedReleasedOrders">Orders of this turn that the baseline release rules would release</param>
    /// <param name="ExpectedNonReleasedOrders">Orders of this turn that the baseline release rules would not release</param>
    /// <param name="CreatedSalesOrders">All orders created by the test; orders from previous turns are retained</param>
    procedure CreateSalesOrderTestData(TestSetup: Codeunit "Test Input Json"; var ExpectedReleasedOrders: List of [Code[20]]; var ExpectedNonReleasedOrders: List of [Code[20]]; var CreatedSalesOrders: List of [Code[20]])
    var
        ActionData: Codeunit "Test Input Json";
        SalesOrderInput: Codeunit "Test Input Json";
        OrderNumberDefinition: Codeunit "Test Input Json";
        TestInputDataTools: Codeunit "Test Input Data Tools";
        SalesOrderCode: Code[20];
        ExpectedReleaseOrder: Boolean;
        OrderNumberDefined: Boolean;
        I: Integer;
    begin
        Clear(ExpectedReleasedOrders);
        Clear(ExpectedNonReleasedOrders);

        if not TryGetActionData(TestSetup, CreateSalesOrderTok, ActionData) then
            exit;

        for I := 0 to ActionData.GetElementCount() - 1 do begin
            ExpectedReleaseOrder := true;
            SalesOrderInput := ActionData.ElementAt(I);
            SalesOrderCode := CreateSalesOrder(SalesOrderInput, ExpectedReleaseOrder);
            OrderNumberDefinition := SalesOrderInput.ElementExists(SalesOrderNumberTok, OrderNumberDefined);
            if OrderNumberDefined then
                TestInputDataTools.SetPlaceholder(TestInputDataTools.GetPlaceholderName(OrderNumberDefinition), SalesOrderCode);
            CreatedSalesOrders.Add(SalesOrderCode);
            if ExpectedReleaseOrder then
                ExpectedReleasedOrders.Add(SalesOrderCode)
            else
                ExpectedNonReleasedOrders.Add(SalesOrderCode);
        end;
    end;

    /// <summary>
    /// Creates currencies with a 1:1 exchange rate from the 'create_currencies' action of the test setup.
    /// </summary>
    /// <param name="TestSetup">The current setup used by the test</param>
    procedure CreateCurrencies(TestSetup: Codeunit "Test Input Json")
    var
        Currency: Record Currency;
        ActionData: Codeunit "Test Input Json";
        CurrencyCode: Code[10];
        I: Integer;
    begin
        if not TryGetActionData(TestSetup, CreateCurrenciesTok, ActionData) then
            exit;

        for I := 0 to ActionData.GetElementCount() - 1 do begin
            CurrencyCode := CopyStr(ActionData.ElementAt(I).Element(Currency.FieldName(Code)).ValueAsText(), 1, MaxStrLen(CurrencyCode));
            if not Currency.Get(CurrencyCode) then begin
                Currency.Get(LibraryERM.CreateCurrencyWithExchangeRate(CalcDate('<-1Y>', WorkDate()), 1, 1));
                Currency.Rename(CurrencyCode);
            end;
        end;
        Commit();
    end;

    /// <summary>
    /// Validates the explicit Open or Released expectation in expected_data.sales_orders for every sales order created by the test.
    /// Order numbers are resolved from their placeholders. Optional fields, lines and work_description verify the test data.
    /// </summary>
    /// <param name="ExpectedData">The current turn's expected data</param>
    /// <param name="CreatedSalesOrders">All orders created by this test, including previous turns</param>
    /// <param name="ErrorReason">Text describing why the validation failed, if any</param>
    /// <returns>True if every created order is listed exactly once and has the expected status</returns>
    procedure ValidateSalesOrders(ExpectedData: Codeunit "Test Input Json"; CreatedSalesOrders: List of [Code[20]]; var ErrorReason: Text): Boolean
    var
        SalesHeader: Record "Sales Header";
        ExpectedSalesOrders: Codeunit "Test Input Json";
        ExpectedOrder: Codeunit "Test Input Json";
        TestInputDataTools: Codeunit "Test Input Data Tools";
        ValidatedSalesOrders: List of [Code[20]];
        OrderNo: Code[20];
        OrderNoText: Text;
        StatusText: Text;
        Index: Integer;
    begin
        Clear(ErrorReason);
        ExpectedSalesOrders := ExpectedData.Element(SalesOrdersTok);
        if not ExpectedSalesOrders.AsJsonToken().IsArray() then
            Error(InvalidSalesOrderExpectationsErr);

        for Index := 0 to ExpectedSalesOrders.GetElementCount() - 1 do begin
            ExpectedOrder := ExpectedSalesOrders.ElementAt(Index);
            OrderNoText := ExpectedOrder.Element(SalesHeader.FieldName("No.")).ValueAsText();
            if (StrLen(OrderNoText) > MaxStrLen(OrderNo)) or TestInputDataTools.ContainsNamedPlaceholderMarker(OrderNoText) then
                Error(UnresolvedSalesOrderNumberErr, OrderNoText);
            OrderNo := CopyStr(OrderNoText, 1, MaxStrLen(OrderNo));
            if not CreatedSalesOrders.Contains(OrderNo) then
                Error(UnrelatedSalesOrderErr, OrderNo);
            if ValidatedSalesOrders.Contains(OrderNo) then
                Error(DuplicateSalesOrderExpectationErr, OrderNo);
            ValidatedSalesOrders.Add(OrderNo);

            SalesHeader.Get(SalesHeader."Document Type"::Order, OrderNo);
            StatusText := ExpectedOrder.Element(SalesHeader.FieldName(Status)).ValueAsText();
            if not (StatusText in [Format(SalesHeader.Status::Open), Format(SalesHeader.Status::Released)]) then
                Error(InvalidSalesOrderStatusErr, OrderNo);
            if Format(SalesHeader.Status) <> StatusText then begin
                ErrorReason := StrSubstNo(UnexpectedSalesOrderStatusErr, OrderNo, StatusText, SalesHeader.Status);
                exit(false);
            end;
            ValidateSalesOrderTestData(SalesHeader, ExpectedOrder);
        end;

        foreach OrderNo in CreatedSalesOrders do
            if not ValidatedSalesOrders.Contains(OrderNo) then
                Error(MissingSalesOrderExpectationErr, OrderNo);

        exit(true);
    end;

    local procedure ValidateSalesOrderTestData(SalesHeader: Record "Sales Header"; ExpectedOrder: Codeunit "Test Input Json")
    var
        SalesLine: Record "Sales Line";
        Element: Codeunit "Test Input Json";
        RecRef: RecordRef;
        Exists: Boolean;
        Index: Integer;
    begin
        Element := ExpectedOrder.ElementExists(WorkDescriptionTok, Exists);
        if Exists then
            Assert.AreEqual(Element.ValueAsText(), SalesHeader.GetWorkDescription(), StrSubstNo(UnexpectedTestDataErr, SalesHeader."No."));

        Element := ExpectedOrder.ElementExists(FieldsTok, Exists);
        if Exists then begin
            RecRef.GetTable(SalesHeader);
            ValidateExpectedFields(RecRef, Element);
        end;

        Element := ExpectedOrder.ElementExists(LinesTok, Exists);
        if not Exists then
            exit;
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        Assert.AreEqual(Element.GetElementCount(), SalesLine.Count(), StrSubstNo(UnexpectedTestDataErr, SalesHeader."No."));
        if SalesLine.FindSet() then
            repeat
                RecRef.GetTable(SalesLine);
                ValidateExpectedFields(RecRef, Element.ElementAt(Index));
                Index += 1;
            until SalesLine.Next() = 0;
    end;

    local procedure ValidateExpectedFields(RecRef: RecordRef; ExpectedFields: Codeunit "Test Input Json")
    var
        FldRef: FieldRef;
        FieldNames: JsonObject;
        FieldName: Text;
        ExpectedValue: Text;
        ActualValue: Text;
        ActualDecimal: Decimal;
    begin
        FieldNames := ExpectedFields.ValueAsJsonObject();
        foreach FieldName in FieldNames.Keys() do begin
            if not TryGetFieldByName(RecRef, FieldName, FldRef) then
                Error(UnsupportedExpectedFieldErr, RecRef.Name, FieldName);
            if FldRef.Class = FieldClass::FlowField then
                FldRef.CalcField();
            case FldRef.Type of
                FieldType::Decimal:
                    begin
                        ActualDecimal := FldRef.Value();
                        ExpectedValue := Format(ExpectedFields.Element(FieldName).ValueAsDecimal());
                        ActualValue := Format(ActualDecimal);
                    end;
                FieldType::Code:
                    begin
                        ExpectedValue := UpperCase(ExpectedFields.Element(FieldName).ValueAsText());
                        ActualValue := Format(FldRef.Value());
                    end;
                FieldType::Text, FieldType::Option:
                    begin
                        ExpectedValue := ExpectedFields.Element(FieldName).ValueAsText();
                        ActualValue := Format(FldRef.Value());
                    end;
                else
                    Error(UnsupportedExpectedFieldErr, RecRef.Name, FieldName);
            end;
            Assert.AreEqual(ExpectedValue, ActualValue, StrSubstNo(UnexpectedFieldValueErr, Format(RecRef.RecordId()), FieldName));
        end;
    end;

    local procedure CreateSalesOrder(SalesOrderInput: Codeunit "Test Input Json"; var ExpectedReleaseOrder: Boolean): Code[20]
    var
        SalesHeader: Record "Sales Header";
        LinesInput: Codeunit "Test Input Json";
        Element: Codeunit "Test Input Json";
        RecRef: RecordRef;
        NoOfLines: Integer;
        IdxLine: Integer;
        ElementExists: Boolean;
    begin
#pragma warning disable AA0139
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, SalesOrderInput.Element(SellToCustomerNoTok).ValueAsText());
#pragma warning restore AA0139
        RecRef.GetTable(SalesHeader);
        SetFieldsFromJson(RecRef, SalesOrderInput);
        RecRef.SetTable(SalesHeader);
        SalesHeader.Modify();

        Element := SalesOrderInput.ElementExists(SalesHeader.FieldName("Work Description"), ElementExists);
        if ElementExists then
            SalesHeader.SetWorkDescription(Element.ValueAsText());

        SalesHeader.Validate("Shipment Date", GetShipmentDate(SalesOrderInput));
        SalesHeader.Modify(true);

        LinesInput := SalesOrderInput.Element(LinesTok);
        NoOfLines := LinesInput.GetElementCount();
        if NoOfLines = 0 then begin
            ExpectedReleaseOrder := false;
            exit(SalesHeader."No.");
        end;

        for IdxLine := 0 to NoOfLines - 1 do
            CreateSalesOrderLine(SalesHeader, LinesInput.ElementAt(IdxLine), ExpectedReleaseOrder);

        Element := SalesOrderInput.ElementExists(ShipmentDateOutOfRangeTok, ElementExists);
        if ElementExists then
            if (Element.ValueAsBoolean() = true) then
                ExpectedReleaseOrder := false;

        exit(SalesHeader."No.");
    end;

    local procedure CreateSalesOrderLine(var SalesHeader: Record "Sales Header"; LineInput: Codeunit "Test Input Json"; var ExpectedReleaseOrder: Boolean)
    var
        Item: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        SalesLine: Record "Sales Line";
        Element: Codeunit "Test Input Json";
        LocationCode: Code[10];
        Quantity: Integer;
        QuantityInInventory: Integer;
        Reserve: Boolean;
        ElementExists: Boolean;
    begin
        LibraryInventory.CreateItem(Item);

        Quantity := LineInput.Element(SalesLine.FieldName(Quantity)).ValueAsInteger();

        Element := LineInput.ElementExists(SalesLine.FieldName("Location Code"), ElementExists);
        if ElementExists then
            LocationCode := CopyStr(Element.ValueAsText(), 1, MaxStrLen(LocationCode));

        Element := LineInput.ElementExists(QuantityInInventoryTok, ElementExists);
        if ElementExists then begin
            QuantityInInventory := Element.ValueAsInteger();

            if QuantityInInventory > 0 then begin
                LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", LocationCode, '', QuantityInInventory);
                LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
            end;
        end;

        Element := LineInput.ElementExists(ReserveTok, ElementExists);
        if ElementExists then
            Reserve := Element.ValueAsBoolean();

        LibrarySales.CreateSalesLineWithShipmentDate(SalesLine, SalesHeader, Enum::"Sales Line Type"::Item, Item."No.", SalesHeader."Shipment Date", Quantity);
        SalesLine.Validate("Location Code", LocationCode);
        Element := LineInput.ElementExists(SalesLine.FieldName("Unit Price"), ElementExists);
        if ElementExists then
            SalesLine.Validate("Unit Price", Element.ValueAsDecimal());
        SalesLine.Modify(true);

        if Reserve then begin
            SalesLine.AutoReserve(false);
#pragma warning disable AA0181
            SalesLine.SetAutoCalcFields("Reserved Quantity");
            SalesLine.Find();
#pragma warning restore AA0181
            Assert.IsTrue(SalesLine."Reserved Quantity" > 0, StrSubstNo(FailedToReserveMsg, Item."No.", SalesHeader."No."));
            case SalesHeader."Shipping Advice" of
                SalesHeader."Shipping Advice"::Complete:
                    ExpectedReleaseOrder := ExpectedReleaseOrder and (SalesLine."Reserved Quantity" = Quantity);
                SalesHeader."Shipping Advice"::Partial:
                    ExpectedReleaseOrder := ExpectedReleaseOrder and (SalesLine."Reserved Quantity" > 0);
                else
                    ExpectedReleaseOrder := false;
            end;
        end else
            ExpectedReleaseOrder := false;
    end;

    local procedure GetShipmentDate(SalesOrderInput: Codeunit "Test Input Json"): Date
    var
        SalesHeader: Record "Sales Header";
        Element: Codeunit "Test Input Json";
        ElementExists: Boolean;
    begin
        Element := SalesOrderInput.ElementExists(SalesHeader.FieldName("Shipment Date"), ElementExists);
        if ElementExists then
            exit(Element.ValueAsDate());
        exit(WorkDate());
    end;

    local procedure SetFieldsFromJson(var RecRef: RecordRef; JsonInput: Codeunit "Test Input Json")
    var
        TestInputDataTools: Codeunit "Test Input Data Tools";
        FldRef: FieldRef;
        JsonObj: JsonObject;
        JsonTok: JsonToken;
        PropertyName: Text;
    begin
        JsonObj := JsonInput.ValueAsJsonObject();
        foreach PropertyName in JsonObj.Keys() do begin
            JsonObj.Get(PropertyName, JsonTok);
            if JsonTok.IsValue() then
                if TryGetFieldByName(RecRef, PropertyName, FldRef) and (FldRef.Type <> FieldType::Blob) then
                    case FldRef.Type of
                        FieldType::Date:
                            if Format(FldRef.Value()) <> JsonTok.AsValue().AsText() then
                                FldRef.Validate(TestInputDataTools.ResolveAsDate(JsonTok.AsValue().AsText()));
                        FieldType::DateTime:
                            FldRef.Validate(TestInputDataTools.ResolveAsDateTime(JsonTok.AsValue().AsText()));
                        FieldType::Option:
                            Evaluate(FldRef, JsonTok.AsValue().AsText())
                        else
                            FldRef.Validate(TestInputDataTools.ResolveText(JsonTok.AsValue().AsText()));
                    end;
        end;
    end;

    local procedure TryGetFieldByName(RecRef: RecordRef; FieldName: Text; var FldRef: FieldRef): Boolean
    var
        I: Integer;
    begin
        for I := 1 to RecRef.FieldCount() do begin
            FldRef := RecRef.FieldIndex(I);
            if FldRef.Name = FieldName then
                exit(true);
        end;
        exit(false);
    end;

    local procedure TryGetActionData(TestSetup: Codeunit "Test Input Json"; ActionType: Text; var ActionData: Codeunit "Test Input Json"): Boolean
    var
        ActionsArray: Codeunit "Test Input Json";
        ActionsExist: Boolean;
        I: Integer;
    begin
        ActionsArray := TestSetup.ElementExists(SetupActionsTok, ActionsExist);
        if not ActionsExist then
            exit(false);

        for I := 0 to ActionsArray.GetElementCount() - 1 do
            if ActionsArray.ElementAt(I).Element(ActionTypeTok).ValueAsText() = ActionType then begin
                ActionData := ActionsArray.ElementAt(I).Element(ActionDataTok);
                exit(true);
            end;

        exit(false);
    end;

    var
        AITTestContext: Codeunit "AIT Test Context";
        Assert: Codeunit "Library Assert";
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryERM: Codeunit "Library - ERM";
        InvalidSalesOrderExpectationsErr: Label 'expected_data.sales_orders must be an array of sales order expectations.', Locked = true;
        UnresolvedSalesOrderNumberErr: Label 'Sales order reference %1 is unresolved or longer than a sales order number.', Comment = '%1 = expected sales order reference', Locked = true;
        InvalidSalesOrderStatusErr: Label 'Sales order %1 must have an expected Status of Open or Released.', Comment = '%1 = sales order number', Locked = true;
        UnrelatedSalesOrderErr: Label 'Sales order %1 was not created by this test.', Comment = '%1 = sales order number', Locked = true;
        DuplicateSalesOrderExpectationErr: Label 'Sales order %1 has more than one expectation.', Comment = '%1 = sales order number', Locked = true;
        MissingSalesOrderExpectationErr: Label 'Sales order %1 has no expected status.', Comment = '%1 = sales order number', Locked = true;
        UnexpectedSalesOrderStatusErr: Label 'Sales order %1 was expected to be %2 but is %3.', Comment = '%1 = sales order number, %2 = expected status, %3 = actual status';
        UnexpectedTestDataErr: Label 'The test data of sales order %1 does not match the expected data.', Comment = '%1 = sales order number', Locked = true;
        UnsupportedExpectedFieldErr: Label 'Expected field %2 on %1 must be an existing Text, Code, Option or Decimal field.', Comment = '%1 = table name, %2 = field name', Locked = true;
        UnexpectedFieldValueErr: Label 'Unexpected value of %2 on %1.', Comment = '%1 = record ID, %2 = field name', Locked = true;
        CreateCurrenciesTok: Label 'create_currencies', Locked = true;
        SalesOrdersTok: Label 'sales_orders', Locked = true;
        SalesOrderNumberTok: Label 'salesOrderNumber', Locked = true;
        WorkDescriptionTok: Label 'work_description', Locked = true;
        FieldsTok: Label 'fields', Locked = true;
        OrdersExpectedOpenButReleasedLbl: Label 'The following sales orders were expected to remain open but were released: ';
        OrdersExpectedReleasedButNotLbl: Label 'The following sales orders were expected to be released but were not: ';
        FailedToReserveMsg: Label 'Failed to reserve the expected quantity for item %1 on sales order %2', Comment = '%1 = item number, %2 = sales order number';
        SetupActionsTok: Label 'setup_actions', Locked = true;
        ActionTypeTok: Label 'action_type', Locked = true;
        ActionDataTok: Label 'action_data', Locked = true;
        CreateSalesOrderTok: Label 'create_sales_order', Locked = true;
        CreateLocationTok: Label 'create_location', Locked = true;
        CreateCustomersTok: Label 'create_customers', Locked = true;
        LinesTok: Label 'lines', Locked = true;
        AgentReleasedOrdersTok: Label 'agent_released_orders', Locked = true;
        QuantityInInventoryTok: Label 'quantity_in_inventory', Locked = true;
        ReserveTok: Label 'reserve', Locked = true;
        SellToCustomerNoTok: Label 'Sell-to Customer No.', Locked = true;
        CommaSeparatorLbl: Label ', ', Locked = true;
        ShipmentDateOutOfRangeTok: Label 'shipment_date_outofrange', Locked = true;
}
