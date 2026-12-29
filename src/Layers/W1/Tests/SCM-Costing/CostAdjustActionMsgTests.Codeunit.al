codeunit 137124 "Cost Adjust Action Msg. Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Item] [Cost Adjustment] [Action Message]
    end;

    var
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        ItemNoNotInCustomDimensionsErr: Label 'Custom Dimensions must contain item %1. Custom Dimensions: %2', Comment = '%1 = item number, %2 = custom dimensions';
        CustomDimensionsNotValidJsonErr: Label 'Custom Dimensions must be valid JSON. Custom Dimensions: %1', Comment = '%1 = custom dimensions';
        IncompleteItemDetailsErr: Label 'Custom Dimensions must contain the item number, actual cost and expected cost for every logged item.';
        ItemDetailsNotLimitedErr: Label 'Custom Dimensions must list fewer items than were found when the details exceed the field length.';
        DimensionValueErr: Label 'Custom Dimensions value %1 is wrong. Custom Dimensions: %2', Comment = '%1 = dimension key, %2 = custom dimensions';
        ResidualAmountDimensionTok: Label '%1 #%2', Locked = true, Comment = '%1 = column caption, %2 = sequence number of the logged item';

    [Test]
    [Scope('OnPrem')]
    procedure SignalLoggingDisabledThroughSetting()
    var
        InventorySetup: Record "Inventory Setup";
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
    begin
        // [SCENARIO] CheckCostingEnabled adds a signal if no signal exists
        Initialize();

        // [GIVEN] Inventory Setup is not set to require automatic cost adjustment
        InventorySetup.GetRecordOnce();
        InventorySetup."Disable Cost Adjmt. Signals" := true;
        InventorySetup."Automatic Cost Adjustment" := InventorySetup."Automatic Cost Adjustment"::Never;
        InventorySetup.Modify();

        // [WHEN] A sales order is created and posted
        CreateSalesOrderAndPost();

        // [THEN] Verify that the Signal is logged and has expected values
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Cost Adjustment Not Running");
        Assert.RecordIsEmpty(CostAdjmtActionMessage);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckCostingEnabledLogsSignalIfNoSignalExists()
    var
        InventorySetup: Record "Inventory Setup";
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
    begin
        // [SCENARIO] CheckCostingEnabled adds a signal if no signal exists
        Initialize();

        // [GIVEN] Inventory Setup is not set to require automatic cost adjustment
        InventorySetup.GetRecordOnce();
        if InventorySetup.AutomaticCostAdjmtRequired() then begin
            InventorySetup."Automatic Cost Adjustment" := InventorySetup."Automatic Cost Adjustment"::Never;
            InventorySetup.Modify();
        end;

        // [WHEN] A sales order is created and posted
        CreateSalesOrderAndPost();

        // [THEN] Verify that the Signal is logged and has expected values
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Cost Adjustment Not Running");
        Assert.RecordCount(CostAdjmtActionMessage, 1);

        CostAdjmtActionMessage.FindFirst();
        CostAdjmtActionMessage.TestField("Type", CostAdjmtActionMessage.Type::"Cost Adjustment Not Running");
        CostAdjmtActionMessage.TestField(Active, true);

        // [WHEN] A sales order is created and posted
        CreateSalesOrderAndPost();

        // [THEN] Verify that the Signal is not logged again
        Assert.RecordCount(CostAdjmtActionMessage, 1);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure CheckCostingEnabledLogsInactiveSignalCostingIsEnabled()
    var
        InventorySetup: Record "Inventory Setup";
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
    begin
        // [SCENARIO] CheckCostingEnabled adds a signal with active = false if CheckCostingEnabled returns true
        Initialize();

        // [GIVEN] Inventory Setup is not set to require automatic cost adjustment
        InventorySetup.GetRecordOnce();
        if not InventorySetup.AutomaticCostAdjmtRequired() then begin
            InventorySetup."Automatic Cost Adjustment" := InventorySetup."Automatic Cost Adjustment"::Month;
            InventorySetup.Modify();
        end;

        // [WHEN] A sales order is created and posted
        CreateSalesOrderAndPost();

        // [THEN] Verify that the Signal is logged and has expected values
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Cost Adjustment Not Running");
        Assert.RecordCount(CostAdjmtActionMessage, 1);

        CostAdjmtActionMessage.FindFirst();
        CostAdjmtActionMessage.TestField("Type", CostAdjmtActionMessage.Type::"Cost Adjustment Not Running");
        CostAdjmtActionMessage.TestField(Active, false);
    end;

    [Test]
    procedure ItemsExcludedfromCostAdjustmentLoggedAfterCostAdjustment()
    var
        Item: Record Item;
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
    begin
        // [SCENARIO] Cost adjust logs items excluded from cost adjustment
        Initialize();

        // [GIVEN] Enable automatic cost posting
        EnableAutomaticCostPosting();

        // [GIVEN] Create an item, mark 'Cost is Adjusted' as false and 'Excluded from Cost Adjustment' as true
        CreateItem(Item);
        Item."Excluded from Cost Adjustment" := true;
        Item."Cost is Adjusted" := false;
        Item.Modify(true);

        // [WHEN] Create a sales order and post
        CreateSalesOrderAndPost();

        // [THEN] Verify that the item is excluded from cost adjustment signal is logged
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Item Excluded from Cost Adjustment");
        Assert.RecordCount(CostAdjmtActionMessage, 1);
    end;

    [Test]
    [HandlerFunctions('AdjustCostItemEntriesRequestPageHandler')]
    procedure SuboptimalAvgCostSettingsLoggedAfterCostAdjustmentIfMoreUnadjustedAvgCostEntryPtsExist()
    var
        Item: Record Item;
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
    begin
        // [SCENARIO] Cost adjust logs suboptimal average cost settings
        Initialize();

        // [GIVEN] Enable automatic cost posting
        DisableAutomaticCostPosting();

        // [GIVEN] Create an item and create "many" unadjusted average cost adjmt entry points
        CreateItem(Item);

        CreateAvgCostAdjmtEntryPoint(30, Item."No.", false);

        // [WHEN] "Adjust Cost - Item Entries" report is run
        Commit();
        Report.Run(Report::"Adjust Cost - Item Entries");

        // [THEN] Verify that "Suboptimal Avg. Cost Settings" signal is logged
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Suboptimal Avg. Cost Settings");
        Assert.RecordCount(CostAdjmtActionMessage, 1);
    end;

    [Test]
    procedure DataDiscrepancyLoggedAfterCostAdjustmentIfThereAreResidualCosts()
    var
        Item: Record Item;
        ValueEntry: Record "Value Entry";
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
        CostAdjmtSignals: Codeunit "Cost Adjmt. Signals";
    begin
        // [SCENARIO] Run all tests logs data discrepancy signal
        Initialize();

        // [GIVEN] Enable automatic cost posting
        DisableAutomaticCostPosting();

        // [GIVEN] Create an item and create value entries where there is residual cost
        CreateItem(Item);
        ValueEntry.Init();
        ValueEntry."Item No." := Item."No.";
        ValueEntry."Cost Amount (Actual)" := 1;
        ValueEntry.Insert();

        // [WHEN] Run all checks
        CostAdjmtSignals.RunAllTests();

        // [THEN] Verify that "Data Discrepancy" signal is logged
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Data Discrepancy");
        Assert.RecordCount(CostAdjmtActionMessage, 1);
    end;

    [Test]
    procedure DataDiscrepancyLoggedForMultipleItemsWithResidualActualCost()
    var
        FirstItem: Record Item;
        SecondItem: Record Item;
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
        CostAdjmtSignals: Codeunit "Cost Adjmt. Signals";
        FirstCostAmountActual: Decimal;
        SecondCostAmountActual: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 640844] Run Checks logs one data discrepancy signal when several items with zero inventory have residual actual cost
        Initialize();

        // [GIVEN] Automatic cost adjustment is disabled
        DisableAutomaticCostPosting();

        // [GIVEN] Two items with zero inventory and residual actual cost 12.5 and 37.25
        FirstCostAmountActual := 12.5;
        SecondCostAmountActual := 37.25;
        CreateItemWithResidualCost(FirstItem, FirstCostAmountActual, 0);
        CreateItemWithResidualCost(SecondItem, SecondCostAmountActual, 0);

        // [WHEN] Run all checks
        CostAdjmtSignals.RunAllTests();

        // [THEN] One "Data Discrepancy" signal is logged and it lists both items with their residual amounts
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Data Discrepancy");
        Assert.RecordCount(CostAdjmtActionMessage, 1);
        CostAdjmtActionMessage.FindFirst();
        VerifyItemDetailsInCustomDimensions(CostAdjmtActionMessage, FirstItem."No.", FirstCostAmountActual, 0);
        VerifyItemDetailsInCustomDimensions(CostAdjmtActionMessage, SecondItem."No.", SecondCostAmountActual, 0);
    end;

    [Test]
    procedure DataDiscrepancyLoggedForItemsWithResidualActualAndExpectedCost()
    var
        ActualCostItem: Record Item;
        ExpectedCostItem: Record Item;
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
        CostAdjmtSignals: Codeunit "Cost Adjmt. Signals";
        CostAmountActual: Decimal;
        CostAmountExpected: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 640844] Run Checks logs one data discrepancy signal when items with zero inventory have residual actual and expected cost
        Initialize();

        // [GIVEN] Automatic cost adjustment is disabled
        DisableAutomaticCostPosting();

        // [GIVEN] An item with zero inventory and residual actual cost 18.4
        CostAmountActual := 18.4;
        CreateItemWithResidualCost(ActualCostItem, CostAmountActual, 0);

        // [GIVEN] An item with zero inventory and residual expected cost 26.75
        CostAmountExpected := 26.75;
        CreateItemWithResidualCost(ExpectedCostItem, 0, CostAmountExpected);

        // [WHEN] Run all checks
        CostAdjmtSignals.RunAllTests();

        // [THEN] One "Data Discrepancy" signal is logged and it lists both items with their residual amounts
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Data Discrepancy");
        Assert.RecordCount(CostAdjmtActionMessage, 1);
        CostAdjmtActionMessage.FindFirst();
        VerifyItemDetailsInCustomDimensions(CostAdjmtActionMessage, ActualCostItem."No.", CostAmountActual, 0);
        VerifyItemDetailsInCustomDimensions(CostAdjmtActionMessage, ExpectedCostItem."No.", 0, CostAmountExpected);
    end;

    [Test]
    procedure DataDiscrepancyLoggedForItemWithResidualActualAndExpectedCost()
    var
        Item: Record Item;
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
        CostAdjmtSignals: Codeunit "Cost Adjmt. Signals";
        CostAmountActual: Decimal;
        CostAmountExpected: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 640844] Run Checks logs one data discrepancy signal when an item with zero inventory has both residual actual and expected cost
        Initialize();

        // [GIVEN] Automatic cost adjustment is disabled
        DisableAutomaticCostPosting();

        // [GIVEN] An item with zero inventory, residual actual cost 42.1 and residual expected cost 15.35
        CostAmountActual := 42.1;
        CostAmountExpected := 15.35;
        CreateItemWithResidualCost(Item, CostAmountActual, CostAmountExpected);

        // [WHEN] Run all checks
        CostAdjmtSignals.RunAllTests();

        // [THEN] One "Data Discrepancy" signal is logged and it lists the item with both residual amounts
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Data Discrepancy");
        Assert.RecordCount(CostAdjmtActionMessage, 1);
        CostAdjmtActionMessage.FindFirst();
        VerifyItemDetailsInCustomDimensions(CostAdjmtActionMessage, Item."No.", CostAmountActual, CostAmountExpected);
    end;

    [Test]
    procedure DataDiscrepancyDetailsStayValidWhenTheyExceedFieldLength()
    var
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
        CostAdjmtSignals: Codeunit "Cost Adjmt. Signals";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 640844] Run Checks keeps the data discrepancy details valid and complete per item when all items do not fit in the field
        Initialize();

        // [GIVEN] Automatic cost adjustment is disabled
        DisableAutomaticCostPosting();

        // [GIVEN] 20 items with 20-character numbers, zero inventory, residual actual cost 1,234,567.89 and residual expected cost 7,654,321.98
        // [GIVEN] Each item adds about 110 characters of details, so all 20 items exceed the 2,048-character field
        CreateItemsWithLongNoAndLargeResidualCost(20, 1234567.89, 7654321.98);

        // [WHEN] Run all checks
        CostAdjmtSignals.RunAllTests();

        // [THEN] One "Data Discrepancy" signal is logged
        CostAdjmtActionMessage.SetRange(Type, CostAdjmtActionMessage.Type::"Data Discrepancy");
        Assert.RecordCount(CostAdjmtActionMessage, 1);

        // [THEN] Its details are valid JSON with complete details for each listed item, and fewer than 20 items are listed
        CostAdjmtActionMessage.FindFirst();
        VerifyCustomDimensionsLimitedToCompleteItems(CostAdjmtActionMessage, 20);
    end;

    local procedure Initialize()
    var
        CostAdjmtActionMessage: Record "Cost Adjmt. Action Message";
        InventorySetup: Record "Inventory Setup";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Cost Adjust Action Msg. Tests");

        // Enable cost adjustment signal logging
        InventorySetup.GetRecordOnce();
        InventorySetup."Disable Cost Adjmt. Signals" := false;
        InventorySetup.Modify();

        // Delete all signals
        CostAdjmtActionMessage.DeleteAll();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Cost Adjust Action Msg. Tests");
    end;

    local procedure CreateAvgCostAdjmtEntryPoint(NoOfEntries: Integer; ItemNo: Code[20]; CostIsAdjusted: Boolean)
    var
        AvgCostAdjmtEntryPoint: Record "Avg. Cost Adjmt. Entry Point";
        Index: Integer;
        ValuationDate: Date;
    begin
        ValuationDate := WorkDate() - NoOfEntries;
        for Index := 1 to NoOfEntries do begin
            AvgCostAdjmtEntryPoint.Init();
            AvgCostAdjmtEntryPoint."Item No." := ItemNo;
            AvgCostAdjmtEntryPoint."Valuation Date" := ValuationDate;
            AvgCostAdjmtEntryPoint."Cost Is Adjusted" := CostIsAdjusted;
            AvgCostAdjmtEntryPoint.Insert();
            ValuationDate := ValuationDate + 1;
        end;
    end;

    local procedure EnableAutomaticCostPosting()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.GetRecordOnce();
        InventorySetup."Automatic Cost Adjustment" := InventorySetup."Automatic Cost Adjustment"::Always;
        InventorySetup.Modify();
    end;

    local procedure DisableAutomaticCostPosting()
    var
        InventorySetup: Record "Inventory Setup";
    begin
        InventorySetup.GetRecordOnce();
        InventorySetup."Automatic Cost Adjustment" := InventorySetup."Automatic Cost Adjustment"::Never;
        InventorySetup.Modify();
    end;

    local procedure CreateSalesOrderAndPost(): Code[20]
    var
        Item: Record Item;
        Customer: Record Customer;
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        CreateCustomer(Customer, false, '');
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        CreateItem(Item);
        CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", LibraryRandom.RandDec(100, 2)); // Use Random Quantity.
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, false));  // Post Shipment.
    end;

    local procedure CreateCustomer(var Customer: Record Customer; CombineShipments: Boolean; CustomerPriceGroupCode: Code[10])
    begin
        LibrarySales.CreateCustomer(Customer);
        Customer.Validate("Combine Shipments", CombineShipments);
        Customer.Validate("Customer Price Group", CustomerPriceGroupCode);
        Customer.Modify(true);
    end;

    local procedure CreateItem(var Item: Record Item)
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Unit Price", LibraryRandom.RandDec(100, 2));  // Use random Unit Price.
        Item.Modify(true);
    end;

    local procedure CreateItemWithResidualCost(var Item: Record Item; CostAmountActual: Decimal; CostAmountExpected: Decimal)
    var
        ValueEntry: Record "Value Entry";
    begin
        CreateItem(Item);
        ValueEntry.Init();
        ValueEntry."Entry No." := LibraryUtility.GetNewRecNo(ValueEntry, ValueEntry.FieldNo("Entry No."));
        ValueEntry."Item No." := Item."No.";
        ValueEntry."Cost Amount (Actual)" := CostAmountActual;
        ValueEntry."Cost Amount (Expected)" := CostAmountExpected;
        ValueEntry.Insert();
    end;

    local procedure VerifyItemDetailsInCustomDimensions(CostAdjmtActionMessage: Record "Cost Adjmt. Action Message"; ItemNo: Code[20]; CostAmountActual: Decimal; CostAmountExpected: Decimal)
    var
        ResidualAmountItems: Query "Residual Amount - Items";
        CustomDimensions: JsonObject;
        ItemIndex: Integer;
    begin
        Assert.IsTrue(
          CustomDimensions.ReadFrom(CostAdjmtActionMessage."Custom Dimensions"),
          StrSubstNo(CustomDimensionsNotValidJsonErr, CostAdjmtActionMessage."Custom Dimensions"));
        ItemIndex := FindItemIndexInCustomDimensions(CustomDimensions, ItemNo, CostAdjmtActionMessage."Custom Dimensions");
        VerifyCustomDimensionValue(
          CustomDimensions, GetItemDimensionKey(ResidualAmountItems.ColumnCaption(Cost_Amount_Actual), ItemIndex),
          Format(CostAmountActual), CostAdjmtActionMessage."Custom Dimensions");
        VerifyCustomDimensionValue(
          CustomDimensions, GetItemDimensionKey(ResidualAmountItems.ColumnCaption(Cost_Amount_Expected), ItemIndex),
          Format(CostAmountExpected), CostAdjmtActionMessage."Custom Dimensions");
    end;

    local procedure FindItemIndexInCustomDimensions(CustomDimensions: JsonObject; ItemNo: Code[20]; CustomDimensionsText: Text): Integer
    var
        ResidualAmountItems: Query "Residual Amount - Items";
        ItemNoToken: JsonToken;
        ItemIndex: Integer;
    begin
        for ItemIndex := 1 to CustomDimensions.Keys().Count() div 3 do
            if CustomDimensions.Get(GetItemDimensionKey(ResidualAmountItems.ColumnCaption(Item_No), ItemIndex), ItemNoToken) then
                if ItemNoToken.AsValue().AsText() = ItemNo then
                    exit(ItemIndex);
        Assert.Fail(StrSubstNo(ItemNoNotInCustomDimensionsErr, ItemNo, CustomDimensionsText));
    end;

    local procedure VerifyCustomDimensionValue(CustomDimensions: JsonObject; DimensionKey: Text; ExpectedValue: Text; CustomDimensionsText: Text)
    var
        DimensionToken: JsonToken;
    begin
        Assert.IsTrue(CustomDimensions.Get(DimensionKey, DimensionToken), StrSubstNo(DimensionValueErr, DimensionKey, CustomDimensionsText));
        Assert.AreEqual(ExpectedValue, DimensionToken.AsValue().AsText(), StrSubstNo(DimensionValueErr, DimensionKey, CustomDimensionsText));
    end;

    local procedure GetItemDimensionKey(ColumnCaption: Text; ItemIndex: Integer): Text
    begin
        exit(StrSubstNo(ResidualAmountDimensionTok, ColumnCaption, ItemIndex));
    end;

    local procedure CreateItemsWithLongNoAndLargeResidualCost(NoOfItems: Integer; CostAmountActual: Decimal; CostAmountExpected: Decimal)
    var
        Item: Record Item;
        ValueEntry: Record "Value Entry";
        Index: Integer;
    begin
        for Index := 1 to NoOfItems do begin
            CreateItem(Item);
            Item.Rename(LibraryUtility.GenerateRandomCode20(Item.FieldNo("No."), Database::Item));
            ValueEntry.Init();
            ValueEntry."Entry No." := LibraryUtility.GetNewRecNo(ValueEntry, ValueEntry.FieldNo("Entry No."));
            ValueEntry."Item No." := Item."No.";
            ValueEntry."Cost Amount (Actual)" := CostAmountActual;
            ValueEntry."Cost Amount (Expected)" := CostAmountExpected;
            ValueEntry.Insert();
        end;
    end;

    local procedure VerifyCustomDimensionsLimitedToCompleteItems(CostAdjmtActionMessage: Record "Cost Adjmt. Action Message"; NoOfItemsFound: Integer)
    var
        ResidualAmountItems: Query "Residual Amount - Items";
        CustomDimensions: JsonObject;
        NoOfDimensions: Integer;
        ItemIndex: Integer;
    begin
        Assert.IsTrue(
          CustomDimensions.ReadFrom(CostAdjmtActionMessage."Custom Dimensions"),
          StrSubstNo(CustomDimensionsNotValidJsonErr, CostAdjmtActionMessage."Custom Dimensions"));
        NoOfDimensions := CustomDimensions.Keys().Count();
        Assert.AreEqual(0, NoOfDimensions mod 3, IncompleteItemDetailsErr);
        Assert.IsTrue(NoOfDimensions > 0, IncompleteItemDetailsErr);
        Assert.IsTrue(NoOfDimensions < NoOfItemsFound * 3, ItemDetailsNotLimitedErr);
        for ItemIndex := 1 to NoOfDimensions div 3 do begin
            Assert.IsTrue(CustomDimensions.Contains(GetItemDimensionKey(ResidualAmountItems.ColumnCaption(Item_No), ItemIndex)), IncompleteItemDetailsErr);
            Assert.IsTrue(CustomDimensions.Contains(GetItemDimensionKey(ResidualAmountItems.ColumnCaption(Cost_Amount_Actual), ItemIndex)), IncompleteItemDetailsErr);
            Assert.IsTrue(CustomDimensions.Contains(GetItemDimensionKey(ResidualAmountItems.ColumnCaption(Cost_Amount_Expected), ItemIndex)), IncompleteItemDetailsErr);
        end;
    end;

    local procedure CreateSalesLine(var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header"; Type: Enum "Sales Line Type"; ItemNo: Code[20]; Quantity: Decimal): Code[20]
    begin
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, Type, ItemNo, Quantity);
        SalesLine.Validate("Unit Price", LibraryRandom.RandDec(100, 2)); // Use random Unit Price.
        SalesLine.Modify(true);
        exit(SalesLine."No.");
    end;

    [RequestPageHandler]
    procedure AdjustCostItemEntriesRequestPageHandler(var RequestPage: TestRequestPage "Adjust Cost - Item Entries")
    begin
        RequestPage.OK().Invoke();
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(ConfirmMessage: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;
}

