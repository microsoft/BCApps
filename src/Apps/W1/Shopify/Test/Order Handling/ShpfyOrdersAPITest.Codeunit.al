// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.SalesTax;
using Microsoft.Foundation.Address;
using Microsoft.Foundation.NoSeries;
using Microsoft.Integration.Shopify;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.Setup;
using System.TestLibraries.Utilities;

codeunit 139608 "Shpfy Orders API Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;
    EventSubscriberInstance = Manual;

    var
        Shop: Record "Shpfy Shop";
        LibraryAssert: Codeunit "Library Assert";
        LibraryRandom: Codeunit "Library - Random";
        InitializeTest: Codeunit "Shpfy Initialize Test";
        HttpResponses: Codeunit "Library - Variable Storage";
        ShpfyOrdersAPITest: Codeunit "Shpfy Orders API Test";
        Any: Codeunit Any;
        CompanyLocationId: BigInteger;
        IsInitialized: Boolean;
        PlanRefreshExpected: Boolean;
        PlanRefreshCallCount: Integer;
        OrdersToImportChannelLiableMismatchTxt: Label 'Orders to import Channel Liable Taxes mismatch when %1.', Locked = true;
        OrderLevelTaxLineExpectedTxt: Label 'An order-level tax line should exist when %1.', Locked = true;
        ChannelLiableFlagMismatchTxt: Label 'Channel Liable flag mismatch when %1.', Locked = true;
        OrderHeaderChannelLiableMismatchTxt: Label 'Order header Channel Liable Taxes mismatch when %1.', Locked = true;
        DowngradedPlanShopResponseTok: Label '{"data":{"shop":{"name":"Test","plan":{"publicDisplayName":"Basic Shopify","partnerDevelopment":false,"shopifyPlus":false},"weightUnit":"KILOGRAMS"}},"extensions":{"cost":{"requestedQueryCost":1,"actualQueryCost":1,"throttleStatus":{"maximumAvailable":2000.0,"currentlyAvailable":1999,"restoreRate":100.0}}}}', Locked = true;

    [Test]
    procedure UnitTestExtractShopifyOrdersToImport()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        OrdersAPI: Codeunit "Shpfy Orders API";
        Cursor: Text;
        JOrdersToImport: JsonObject;
    begin
        // [SCENARIO] Create a randpom expected Json structure for the OrdersToImport and see of all orders are available in the "Shpfy Orders to Import" table.
        // [SCENARIO] At start we reset the "Shpfy Orders to Import" table so we can see how many record are added.
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        // [GIVEN] the orders to import as a json structure.
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        // [GIVEN] the cursor text varable for retreiving the last cursor.

        // [WHEN] Execute ShpfyOrdersAPI.ExtractShopifyOrdersToImport
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);
        // [THEN] The result must be true.
        LibraryAssert.IsTrue(OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor), 'Extracting orders must return true.');

        // [THEN] The last cursor must have lenght of 92 characters.
        LibraryAssert.AreEqual(92, StrLen(Cursor), 'The cursor has a lenght of 92 characters');

        // [THEN] The number of orders that where imported must be the same as in the table "Shpfy Order to Import".
        LibraryAssert.AreEqual(OrderHandlingHelper.CountOrdersToImport(JOrdersToImport), OrdersToImport.Count, 'All orders to import are in the "Shpfy Orders to Import" table');
    end;

    [Test]
    procedure UnitTestExtractB2BShopifyOrdersToImport()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        OrdersAPI: Codeunit "Shpfy Orders API";
        Cursor: Text;
        JOrdersToImport: JsonObject;
    begin
        // [SCENARIO] Create a randpom expected Json structure for the OrdersToImport and see of all orders are available in the "Shpfy Orders to Import" table.
        // [SCENARIO] At start we reset the "Shpfy Orders to Import" table so we can see how many record are added.
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        // [GIVEN] the orders to import as a json structure.
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(true);
        // [GIVEN] the cursor text varable for retreiving the last cursor.

        // [WHEN] Execute ShpfyOrdersAPI.ExtractShopifyOrdersToImport
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);
        // [THEN] The result must be true.
        LibraryAssert.IsTrue(OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor), 'Extracting orders must return true.');

        // [THEN] The number of orders with Purchasing Entity = Company that where imported must be the same as in the table "Shpfy Order to Import".
        OrdersToImport.SetRange("Purchasing Entity", OrdersToImport."Purchasing Entity"::Company);
        LibraryAssert.AreEqual(OrderHandlingHelper.CountOrdersToImport(JOrdersToImport), OrdersToImport.Count, 'All orders to import are in the "Shpfy Orders to Import" table');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrder()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
    begin
        // [SCENARIO] Import a Shopify order from the "Shpfy Orders to Import" record.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] the order to import as a json structure.
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);

        // [WHEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);

        // [THEN] ShpfyOrdersToImport.Id = ShpfyOrderHeader."Shopify Order Id"
        LibraryAssert.AreEqual(OrdersToImport.Id, OrderHeader."Shopify Order Id", 'ShpfyOrdersToImport.Id = ShpfyOrderHeader."Shopify Order Id"');

        // [THEN] ShpfyOrdersToImport."Order No." = ShpfyOrderHeader."Shopify Order No."
        LibraryAssert.AreEqual(OrdersToImport."Order No.", OrderHeader."Shopify Order No.", 'ShpfyOrdersToImport."Order No." = ShpfyOrderHeader."Shopify Order No."');

        // [THEN] ShpfyOrdersToImport."Order Amount" = ShpfyOrderHeader."Total Amount"
        LibraryAssert.AreEqual(OrdersToImport."Order Amount", OrderHeader."Total Amount", 'ShpfyOrdersToImport."Order Amount" = ShpfyOrderHeader."Total Amount"');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrderStoresRetailLocation()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
    begin
        // [SCENARIO] Retail location metadata is stored on the Shopify order header during import.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] the order to import as a json structure containing retail location info.
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);

        // [WHEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);

        // [THEN] Retail location details are stored on the order header
        LibraryAssert.AreEqual(1234567890L, OrderHeader."Retail Location Id", 'Retail location id must be stored on the order header.');
        LibraryAssert.AreEqual('Retail Test Location', OrderHeader."Retail Location Name", 'Retail location name must be stored on the order header.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportB2BShopifyOrder()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
    begin
        // [SCENARIO] Import a Shopify order from the "Shpfy Orders to Import" record.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Company Mapping Type" := "Shpfy Company Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] the order to import as a json structure.
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, true);

        // [WHEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);

        // [THEN] ShpfyOrdersToImport.Id = ShpfyOrderHeader."Shopify Order Id"
        LibraryAssert.AreEqual(OrdersToImport.Id, OrderHeader."Shopify Order Id", 'ShpfyOrdersToImport.Id = ShpfyOrderHeader."Shopify Order Id"');

        // [THEN] ShpfyOrdersToImport."Order No." = ShpfyOrderHeader."Shopify Order No."
        LibraryAssert.AreEqual(OrdersToImport."Order No.", OrderHeader."Shopify Order No.", 'ShpfyOrdersToImport."Order No." = ShpfyOrderHeader."Shopify Order No."');

        // [THEN] ShpfyOrderHeader.B2B = true
        LibraryAssert.IsTrue(OrderHeader.B2B, 'ShpfyOrderHeader.B2B = true');

        // [THEN] ShpfyOrderHeader."Company Id" is not empty
        LibraryAssert.AreNotEqual(OrderHeader."Company Id", '', 'ShpfyOrderHeader."Company Id" is not empty');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestDoMappingsOnAShopifyOrder()
    var
        OrderHeader: Record "Shpfy Order Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderMapping: Codeunit "Shpfy Order Mapping";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        Result: Boolean;
    begin
        // [SCENARIO] Creating a random Shopify Order and try to map customer and product data.
        // [SCENARIO] If everithing succeed the function will return true.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);

        // [WHEN] ShpfyOrderMapping.DoMapping(ShpfyOrderHeader)
        Result := OrderMapping.DoMapping(OrderHeader);

        // [THEN] The result must be true if everthing is mapped.
        LibraryAssert.IsTrue(Result, 'Order Mapping must succeed.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestDoMappingsOnAB2BShopifyOrder()
    var
        OrderHeader: Record "Shpfy Order Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderMapping: Codeunit "Shpfy Order Mapping";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        Result: Boolean;
    begin
        // [SCENARIO] Creating a random Shopify Order and try to map customer and product data.
        // [SCENARIO] If everithing succeed the function will return true.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Company Mapping Type" := "Shpfy Company Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, true);

        // [WHEN] ShpfyOrderMapping.DoMapping(ShpfyOrderHeader)
        Result := OrderMapping.DoMapping(OrderHeader);

        // [THEN] The result must be true if everthing is mapped.
        LibraryAssert.IsTrue(Result, 'Order Mapping must succeed.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestDoMappingsOnAB2BShopifyOrderImportLocation()
    var
        OrderHeader: Record "Shpfy Order Header";
        CompanyLocation: Record "Shpfy Company Location";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderMapping: Codeunit "Shpfy Order Mapping";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] Creating a random Shopify Order and try to map customer and product data.
        // [SCENARIO] If everithing succeed the function will return true.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Company Mapping Type" := "Shpfy Company Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, true);
        OrderHeader."Company Location Id" := Any.IntegerInRange(100000, 999999);
        OrderHeader.Modify();
        CompanyLocationId := OrderHeader."Company Location Id";

        // [GIVEN] Register Expected Outbound API Requests.


        // [WHEN] ShpfyOrderMapping.DoMapping(ShpfyOrderHeader)
        OrderMapping.DoMapping(OrderHeader);

        // [THEN] Company Location must be mapped correctly
        CompanyLocation.Get(OrderHeader."Company Location Id");
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrderAndCreateSalesDocument()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] Creating a random Shopify Order and try to map customer and product data.
        // [SCENARIO] When the sales document is created, everything will be mapped and the sales document must exist.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        Commit();

        // [WHEN]
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');

        case SalesHeader."Document Type" of
            "Sales Document Type"::Order:
                // [THEN] ShShpfyOrderHeader."Sales Order No." = SalesHeader."No."
                LibraryAssert.AreEqual(OrderHeader."Sales Order No.", SalesHeader."No.", 'ShpfyOrderHeader."Sales Order No." = SalesHeader."No."');
            "Sales document Type"::Invoice:
                // [THEN] ShShpfyOrderHeader."Sales Invoice No." = SalesHeader."No."
                LibraryAssert.AreEqual(OrderHeader."Sales Invoice No.", SalesHeader."No.", 'ShpfyOrderHeader."Sales Invoice No." = SalesHeader."No."');
            else
                Error('Invalid Document Type');
        end;
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestLongCompanyNamesReachSalesDocument()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        RefundHeader: Record "Shpfy Refund Header";
        ReturnHeader: Record "Shpfy Return Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
        SellToCompanyName: Text;
        BillToCompanyName: Text;
        ShipToCompanyName: Text;
    begin
        // [SCENARIO 665445] Preserve company names up to 100 characters through order import and sales document creation.
        Initialize();
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        Shop."Name Source" := "Shpfy Name Source"::CompanyName;
        Shop."Auto Create Orders" := false;
        Shop.Modify();
        SellToCompanyName := Any.AlphabeticText(100);
        BillToCompanyName := Any.AlphabeticText(101);
        ShipToCompanyName := 'Northwind International Manufacturing and Distribution Limited';
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);
        JShopifyOrder.GetObject('displayAddress').Replace('company', SellToCompanyName);
        JShopifyOrder.GetObject('billingAddress').Replace('company', BillToCompanyName);
        JShopifyOrder.GetObject('shippingAddress').Replace('company', ShipToCompanyName);

        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);

        LibraryAssert.AreEqual(SellToCompanyName, OrderHeader."Sell-to Customer Full Name", 'Import must preserve the full sell-to company name.');
        LibraryAssert.AreEqual(CopyStr(BillToCompanyName, 1, 100), OrderHeader."Bill-to Full Name", 'Import must truncate the bill-to company name only at 100 characters.');
        LibraryAssert.AreEqual(ShipToCompanyName, OrderHeader."Ship-to Full Name", 'Import must preserve the full ship-to company name.');
#if not CLEAN30
#pragma warning disable AL0432
        LibraryAssert.AreEqual(CopyStr(SellToCompanyName, 1, 50), OrderHeader."Sell-to Customer Name", 'Import must populate the legacy sell-to name.');
        LibraryAssert.AreEqual(CopyStr(BillToCompanyName, 1, 50), OrderHeader."Bill-to Name", 'Import must populate the legacy bill-to name.');
        LibraryAssert.AreEqual(CopyStr(ShipToCompanyName, 1, 50), OrderHeader."Ship-to Name", 'Import must populate the legacy ship-to name.');
#pragma warning restore AL0432
#endif
        RefundHeader."Order Id" := OrderHeader."Shopify Order Id";
        RefundHeader.CalcFields("Sell-to Customer Full Name", "Bill-to Customer Full Name");
        LibraryAssert.AreEqual(OrderHeader."Sell-to Customer Full Name", RefundHeader."Sell-to Customer Full Name", 'Refunds must show the full sell-to name.');
        LibraryAssert.AreEqual(OrderHeader."Bill-to Full Name", RefundHeader."Bill-to Customer Full Name", 'Refunds must show the full bill-to name.');
        ReturnHeader."Order Id" := OrderHeader."Shopify Order Id";
        ReturnHeader.CalcFields("Sell-to Customer Full Name", "Bill-to Customer Full Name");
        LibraryAssert.AreEqual(OrderHeader."Sell-to Customer Full Name", ReturnHeader."Sell-to Customer Full Name", 'Returns must show the full sell-to name.');
        LibraryAssert.AreEqual(OrderHeader."Bill-to Full Name", ReturnHeader."Bill-to Customer Full Name", 'Returns must show the full bill-to name.');
        Commit();

        ProcessOrders.ProcessShopifyOrder(OrderHeader);

        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'A sales document must be created from the Shopify order.');
        LibraryAssert.AreEqual(SellToCompanyName, SalesHeader."Sell-to Customer Name", 'The sales document must preserve the full sell-to company name.');
        LibraryAssert.AreEqual(CopyStr(BillToCompanyName, 1, 100), SalesHeader."Bill-to Name", 'The sales document must preserve the imported bill-to company name.');
        LibraryAssert.AreEqual(ShipToCompanyName, SalesHeader."Ship-to Name", 'The sales document must preserve the full ship-to company name.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportB2BShopifyOrderAndCreateSalesDocument()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] Creating a random Shopify Order and try to map customer and product data.
        // [SCENARIO] When the sales document is created, everything will be mapped and the sales document must exist.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, true);
        Commit();

        // [WHEN]
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');

        case SalesHeader."Document Type" of
            "Sales Document Type"::Order:
                // [THEN] ShShpfyOrderHeader."Sales Order No." = SalesHeader."No."
                LibraryAssert.AreEqual(OrderHeader."Sales Order No.", SalesHeader."No.", 'ShpfyOrderHeader."Sales Order No." = SalesHeader."No."');
            "Sales document Type"::Invoice:
                // [THEN] ShShpfyOrderHeader."Sales Invoice No." = SalesHeader."No."
                LibraryAssert.AreEqual(OrderHeader."Sales Invoice No.", SalesHeader."No.", 'ShpfyOrderHeader."Sales Invoice No." = SalesHeader."No."');
            else
                Error('Invalid Document Type');
        end;
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentTaxPriorityCode()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        TaxArea: Record "Tax Area";
        ShopifyTaxArea: Record "Shpfy Tax Area";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When the sales document is created, tax priority is taken from the shop.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Tax Area Priority" := Shop."Tax Area Priority"::"Ship-to -> Sell-to -> Bill-to";
        Shop."County Source" := Shop."County Source"::"Code";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Shopify Tax Area and BC Tax Area
        CreateTaxArea(TaxArea, ShopifyTaxArea, Shop);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Ship-to City" := ShopifyTaxArea.County;
        OrderHeader."Ship-to Country/Region Code" := ShopifyTaxArea."Country/Region Code";
        OrderHeader."Ship-to County" := ShopifyTaxArea."County Code";
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order with correct tax area
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Tax Area Code", TaxArea.Code, 'Tax Area Code is taken from the ship-to address');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentTaxPriorityName()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        TaxArea: Record "Tax Area";
        ShopifyTaxArea: Record "Shpfy Tax Area";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When the sales document is created, tax priority is taken from the shop
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Tax Area Priority" := Shop."Tax Area Priority"::"Sell-to -> Ship-to -> Bill-to";
        Shop."County Source" := Shop."County Source"::"Name";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Shopify Tax Area and BC Tax Area
        CreateTaxArea(TaxArea, ShopifyTaxArea, Shop);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Sell-to City" := ShopifyTaxArea.County;
        OrderHeader."Sell-to Country/Region Code" := ShopifyTaxArea."Country/Region Code";
        OrderHeader."Sell-to County" := CopyStr(ShopifyTaxArea.County, 1, MaxStrLen(OrderHeader."Sell-to County"));
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order with correct tax area
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Tax Area Code", TaxArea.Code, 'Tax Area Code is taken from the sell-to address');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentTaxPriorityEmpty()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        TaxArea: Record "Tax Area";
        ShopifyTaxArea: Record "Shpfy Tax Area";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When the sales document is created, tax area is empty if there is no mapping
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Tax Area Priority" := Shop."Tax Area Priority"::"Ship-to -> Sell-to -> Bill-to";
        Shop."County Source" := Shop."County Source"::"Code";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Shopify Tax Area and BC Tax Area
        CreateTaxArea(TaxArea, ShopifyTaxArea, Shop);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Ship-to City" := ShopifyTaxArea.County;
        OrderHeader."Ship-to Country/Region Code" := ShopifyTaxArea."Country/Region Code";
        OrderHeader."Ship-to County" := ShopifyTaxArea."County Code";
        OrderHeader.Modify();

        // [GIVEN] Delete tax area mapping
        ShopifyTaxArea.Delete();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order with correct tax area
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Tax Area Code", '', 'Tax Area Code is empty');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentTaxLiable()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        TaxArea: Record "Tax Area";
        ShopifyTaxArea: Record "Shpfy Tax Area";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] Tax Liable from Shpfy Tax Area flows to the sales document
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Tax Area Priority" := Shop."Tax Area Priority"::"Ship-to -> Sell-to -> Bill-to";
        Shop."County Source" := Shop."County Source"::"Code";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Shopify Tax Area with Tax Liable = true
        CreateTaxArea(TaxArea, ShopifyTaxArea, Shop);

        // [GIVEN] Order imported and mapped
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Ship-to City" := ShopifyTaxArea.County;
        OrderHeader."Ship-to Country/Region Code" := ShopifyTaxArea."Country/Region Code";
        OrderHeader."Ship-to County" := ShopifyTaxArea."County Code";
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document has Tax Area Code and Tax Liable
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Tax Area Code", TaxArea.Code, 'Tax Area Code is set');
        LibraryAssert.IsTrue(SalesHeader."Tax Liable", 'Tax Liable must be true when Tax Area has Tax Liable');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentTaxExempt()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        TaxArea: Record "Tax Area";
        ShopifyTaxArea: Record "Shpfy Tax Area";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] Tax Exempt order gets Tax Area Code but Tax Liable stays false
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Tax Area Priority" := Shop."Tax Area Priority"::"Ship-to -> Sell-to -> Bill-to";
        Shop."County Source" := Shop."County Source"::"Code";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Shopify Tax Area with Tax Liable = true
        CreateTaxArea(TaxArea, ShopifyTaxArea, Shop);

        // [GIVEN] Order imported with Tax Exempt = true
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Ship-to City" := ShopifyTaxArea.County;
        OrderHeader."Ship-to Country/Region Code" := ShopifyTaxArea."Country/Region Code";
        OrderHeader."Ship-to County" := ShopifyTaxArea."County Code";
        OrderHeader."Tax Exempt" := true;
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document has Tax Area Code but Tax Liable = false
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Tax Area Code", TaxArea.Code, 'Tax Area Code is set even for tax exempt orders');
        LibraryAssert.IsFalse(SalesHeader."Tax Liable", 'Tax Liable must be false when order is Tax Exempt');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentReserve()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderLine: Record "Shpfy Order Line";
        SalesHeader: Record "Sales Header";
        ShopifyCustomer: Record "Shpfy Customer";
        Customer: Record Customer;
        Item: Record Item;
        ShopifyVariant: Record "Shpfy Variant";
        SalesLine: Record "Sales Line";
        ItemJournalLine: Record "Item Journal Line";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySales: Codeunit "Library - Sales";
        OrderHeaderId: BigInteger;
    begin
        // [SCENARIO] If a customer has the reserve option set to always, the order line will be reserved
        Initialize();

        // [GIVEN] A Shopify sales order
        Shop := CommunicationMgt.GetShopRecord();
        LibrarySales.CreateCustomer(Customer);
        Customer.Reserve := Customer.Reserve::Always;
        Customer.Modify();

        ShopifyCustomer.Id := LibraryRandom.RandIntInRange(100000, 999999);
        ShopifyCustomer."Customer SystemId" := Customer.SystemId;
        ShopifyCustomer."Shop Id" := Shop."Shop Id";
        ShopifyCustomer.Insert();

        OrderHeader."Customer Id" := ShopifyCustomer.Id;
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Shopify Order Id" := LibraryRandom.RandIntInRange(100000, 999999);
        OrderHeaderId := OrderHeader."Shopify Order Id";
        OrderHeader.Insert();

        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", '', '', 10);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
        ShopifyVariant."Item SystemId" := Item.SystemId;
        ShopifyVariant.Id := LibraryRandom.RandIntInRange(100000, 999999);
        ShopifyVariant."Shop Code" := Shop.Code;
        ShopifyVariant.Insert();
        OrderLine."Shopify Order Id" := OrderHeader."Shopify Order Id";
        OrderLine."Shopify Variant Id" := ShopifyVariant.Id;
        OrderLine.Quantity := 1;
        OrderLine.Insert();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);

        // [THEN] Sales document is created from Shopify order and order line is reserved
        SalesHeader.SetRange("Shpfy Order Id", OrderHeaderId);
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange("No.", Item."No.");
        SalesLine.FindFirst();
        SalesLine.CalcFields("Reserved Quantity");
        LibraryAssert.AreNotEqual(SalesLine."Reserved Quantity", 0, 'Order line is reserved');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrderHighRisk()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        RiskLevel: Enum "Shpfy Risk Level";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
    begin
        // [SCENARIO] Import a high risk Shopify order from the "Shpfy Orders to Import" record
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] the order to import as a json structure.
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);

        // [WHEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);
        CreateOrderRisk(OrderHeader."Shopify Order Id", RiskLevel::High);

        // [THEN] Order is high risk
        OrderHeader.CalcFields("High Risk");
        LibraryAssert.IsTrue(OrderHeader."High Risk", 'Order is high risk');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrderLowRisk()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        RiskLevel: Enum "Shpfy Risk Level";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
    begin
        // [SCENARIO] Import a low risk Shopify order from the "Shpfy Orders to Import" record
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] the order to import as a json structure.
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);

        // [WHEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);
        CreateOrderRisk(OrderHeader."Shopify Order Id", RiskLevel::Low);

        // [THEN] Order is high risk
        OrderHeader.CalcFields("High Risk");
        LibraryAssert.IsFalse(OrderHeader."High Risk", 'Order is not high risk');
    end;

    [Test]
    procedure UnitTestExtractShopifyOrdersToImportHighRisk()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        OrdersAPI: Codeunit "Shpfy Orders API";
        Cursor: Text;
        JOrdersToImport: JsonObject;
        JOrder: JsonToken;
        JOrders: JsonArray;
        JAssessments: JsonArray;
        JAssessment: JsonToken;
    begin
        // [SCENARIO] Create a random expected Json structure for the OrdersToImport with high risk
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        // [GIVEN] the orders to import as a json structure.
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        JOrdersToImport.GetObject('data').GetObject('orders').GetArray('edges').Get(0, JOrder);
        JAssessments := JOrder.AsObject().GetObject('node').GetObject('risk').GetArray('assessments');
        foreach JAssessment in JAssessments do
            JAssessment.AsObject().Replace('riskLevel', 'HIGH');
        JOrders.Add(JOrder);
        JOrdersToImport.GetObject('data').GetObject('orders').Replace('edges', JOrders);

        // [WHEN] Execute ShpfyOrdersAPI.ExtractShopifyOrdersToImport
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);

        // [THEN] Order is high risk
        OrdersToImport.FindLast();
        LibraryAssert.IsTrue(OrdersToImport."High Risk", 'Order is high risk');
    end;

    [Test]
    procedure UnitTestExtractShopifyOrdersToImportLowRisk()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        OrdersAPI: Codeunit "Shpfy Orders API";
        Cursor: Text;
        JOrdersToImport: JsonObject;
        JOrder: JsonToken;
        JOrders: JsonArray;
        JAssessments: JsonArray;
        JAssessment: JsonToken;
    begin
        // [SCENARIO] Create a random expected Json structure for the OrdersToImport with low risk
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        // [GIVEN] the orders to import as a json structure.
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        JOrdersToImport.GetObject('data').GetObject('orders').GetArray('edges').Get(0, JOrder);
        JAssessments := JOrder.AsObject().GetObject('node').GetObject('risk').GetArray('assessments');
        foreach JAssessment in JAssessments do
            JAssessment.AsObject().Replace('riskLevel', 'LOW');
        JOrders.Add(JOrder);
        JOrdersToImport.GetObject('data').GetObject('orders').Replace('edges', JOrders);

        // [WHEN] Execute ShpfyOrdersAPI.ExtractShopifyOrdersToImport
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);

        // [THEN] Order is high risk
        OrdersToImport.FindLast();
        LibraryAssert.IsFalse(OrdersToImport."High Risk", 'Order is not high risk');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrderDueDate()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
        DueDate: Date;
        DueDateTime: DateTime;
        TempTime: Text;
    begin
        // [SCENARIO] Import Shopify order from the "Shpfy Orders to Import" record with due date
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Order to import as a json structure with payment terms
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);
        DueDate := LibraryRandom.RandDate(10);
        JShopifyOrder.Replace('paymentTerms', OrderHandlingHelper.CreatePaymentTermsAsJson(CreateDateTime(DueDate, 120000T)));

        // [WHEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);

        // [THEN] Due date is set
        TempTime := Format(CreateDateTime(DueDate, 120000T), 0, 9);
        Evaluate(DueDateTime, TempTime);
        LibraryAssert.AreEqual(OrderHeader."Due Date", DT2Date(DueDateTime), 'Due date is set');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesDocumentWithPresentmentCurrency()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        ShopifyCustomer: Record "Shpfy Customer";
        Item: Record Item;
        SalesLine: Record "Sales Line";
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        LibraryERM: Codeunit "Library - ERM";
        Amount: Decimal;
        PresentmentAmount: Decimal;
        PresentmentCurrencyCode: Code[10];
    begin
        // [SCENARIO] For shop with currency handling set to "Presentment Currency", the sales document is created with the presentment currency
        Initialize();

        // [GIVEN] Shop with currency handling set to "Presentment Currency"
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Currency Handling" := Shop."Currency Handling"::"Presentment Currency";
        Shop.Modify(false);
        // [GIVEN] Presentment currency
        PresentmentCurrencyCode := LibraryERM.CreateCurrencyWithRounding();
        // [GIVEN] Amount and Presentment amount
        Amount := LibraryRandom.RandDec(999, 2);
        Currency.Get(PresentmentCurrencyCode);
        PresentmentAmount := Round(CurrencyExchangeRate.ExchangeAmtLCYToFCY(
                WorkDate(),
                PresentmentCurrencyCode,
                Amount,
                CurrencyExchangeRate.ExchangeRate(WorkDate(), PresentmentCurrencyCode)),
            Currency."Amount Rounding Precision");
        // [GIVEN] Customer
        CreateShopifyCustomer(Shop, ShopifyCustomer);
        // [GIVEN] Item
        CreateItem(Item, Amount);
        // [GIVEN] Shopify order
        CreatePresentmentShopifyOrder(
            Shop,
            OrderHeader,
            ShopifyCustomer,
            Item,
            Amount,
            PresentmentAmount,
            PresentmentCurrencyCode);

        Commit(); // Commit to make ProcessShopifyOrder Codeunit.Run() execution work

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);

        // [THEN] Currency handling is stored on the processed order
        OrderHeader.Get(OrderHeader."Shopify Order Id");
        LibraryAssert.AreEqual(
            Enum::"Shpfy Currency Handling"::"Presentment Currency",
            OrderHeader."Processed Currency Handling",
            'Processed currency handling should match the shop setting');
        // [THEN] Sales document is created from Shopify order and order line is reserved
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Currency Code", PresentmentCurrencyCode, 'Sales document is created with presentment currency');
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange("No.", Item."No.");
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(PresentmentAmount, SalesLine.Amount, 'Sales line amount should match presentment amount');
        // [THEN] Restore Shop currency handling
        Shop."Currency Handling" := Shop."Currency Handling"::"Shop Currency";
        Shop.Modify(false);
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportShopifyOrderAndCreateSalesDocumentDueDate()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        DueDate: Date;
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
        TempTime: Text;
        DueDateTime: DateTime;
    begin
        // [SCENARIO] Creating a random Shopify Order and try to map customer and product data.
        // [SCENARIO] When the sales document is created, everything will be mapped and the sales document must exist.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);
        DueDate := LibraryRandom.RandDate(10);
        JShopifyOrder.Replace('paymentTerms', OrderHandlingHelper.CreatePaymentTermsAsJson(CreateDateTime(DueDate, 120000T)));
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JShopifyOrder, JShopifyLineItems);
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order with due date
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        TempTime := Format(CreateDateTime(DueDate, 120000T), 0, 9);
        Evaluate(DueDateTime, TempTime);
        LibraryAssert.AreEqual(SalesHeader."Due Date", DT2Date(DueDateTime), 'Due date is set');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportFulfilledShopifyOrderAndCreateSalesDocument()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] Creating a random fulfilled Shopify Order and try to map customer and product data.
        // [SCENARIO] When the sales document is created, everything will be mapped and the sales document must exist.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        Shop."Create Invoices From Orders" := false;
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] ShpfyImportOrder.ImportOrder
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created from Shopify order
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Document Type", SalesHeader."Document Type"::Order, 'Sales document is a sales order');
        LibraryAssert.AreEqual(OrderHeader."Sales Order No.", SalesHeader."No.", 'ShpfyOrderHeader."Sales Order No." = SalesHeader."No."');
    end;

    [Test]
    procedure ChannelLiableFlagMissingDefaultsToFalseOnOrdersToImport()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrdersAPI: Codeunit "Shpfy Orders API";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        Cursor: Text;
        JOrdersToImport: JsonObject;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an orders-to-import payload missing taxLines.
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        Shop := CommunicationMgt.GetShopRecord();
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        PrepareOrdersToImportChannelLiableScenario(ChannelLiableScenario::Missing, JOrdersToImport, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Orders are extracted from Shopify.
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);

        // [THEN] Channel Liable flag on the staging record defaults to false.
        OrdersToImport.Reset();
        LibraryAssert.IsTrue(OrdersToImport.FindLast(), 'Orders to import record is created');
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrdersToImport."Channel Liable Taxes", StrSubstNo(OrdersToImportChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    procedure ChannelLiableFlagTrueIsStoredOnOrdersToImport()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrdersAPI: Codeunit "Shpfy Orders API";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        Cursor: Text;
        JOrdersToImport: JsonObject;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an orders-to-import payload with channelLiable set to true.
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        Shop := CommunicationMgt.GetShopRecord();
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        PrepareOrdersToImportChannelLiableScenario(ChannelLiableScenario::TrueValue, JOrdersToImport, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Orders are extracted from Shopify.
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);

        // [THEN] Channel Liable flag on the staging record is true.
        OrdersToImport.Reset();
        LibraryAssert.IsTrue(OrdersToImport.FindLast(), 'Orders to import record is created');
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrdersToImport."Channel Liable Taxes", StrSubstNo(OrdersToImportChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    procedure ChannelLiableFlagFalseIsStoredOnOrdersToImport()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrdersAPI: Codeunit "Shpfy Orders API";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        Cursor: Text;
        JOrdersToImport: JsonObject;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an orders-to-import payload with channelLiable set to false.
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        Shop := CommunicationMgt.GetShopRecord();
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        PrepareOrdersToImportChannelLiableScenario(ChannelLiableScenario::FalseValue, JOrdersToImport, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Orders are extracted from Shopify.
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);

        // [THEN] Channel Liable flag on the staging record is false.
        OrdersToImport.Reset();
        LibraryAssert.IsTrue(OrdersToImport.FindLast(), 'Orders to import record is created');
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrdersToImport."Channel Liable Taxes", StrSubstNo(OrdersToImportChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    procedure ChannelLiableFlagNullDefaultsToFalseOnOrdersToImport()
    var
        OrdersToImport: Record "Shpfy Orders to Import";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrdersAPI: Codeunit "Shpfy Orders API";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        Cursor: Text;
        JOrdersToImport: JsonObject;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an orders-to-import payload with channelLiable provided as null.
        Initialize();
        Clear(OrdersToImport);
        if not OrdersToImport.IsEmpty then
            OrdersToImport.DeleteAll();

        Shop := CommunicationMgt.GetShopRecord();
        JOrdersToImport := OrderHandlingHelper.GetOrdersToImport(false);
        PrepareOrdersToImportChannelLiableScenario(ChannelLiableScenario::NullValue, JOrdersToImport, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Orders are extracted from Shopify.
        OrdersAPI.ExtractShopifyOrdersToImport(Shop, JOrdersToImport, Cursor);

        // [THEN] Channel Liable flag on the staging record defaults to false.
        OrdersToImport.Reset();
        LibraryAssert.IsTrue(OrdersToImport.FindLast(), 'Orders to import record is created');
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrdersToImport."Channel Liable Taxes", StrSubstNo(OrdersToImportChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure ChannelLiableFlagMissingDefaultsToFalse()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        OrderTaxLine: Record "Shpfy Order Tax Line";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JOrder: JsonObject;
        JLineItems: JsonArray;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        OrderTaxLineFound: Boolean;
    begin
        // [GIVEN] Shopify shop context and an order JSON with the taxLines array removed.
        Initialize();

        Shop := CommunicationMgt.GetShopRecord();
        ImportOrder.SetShop(Shop.Code);

        JOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JLineItems, false);

        JOrder.Remove('taxLines');

        ExpectedChannelLiable := false;
        ScenarioName := 'missing taxLines';

        // [WHEN] Order is imported

        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JOrder, JLineItems);

        // [THEN] Channel Liable in tax line and order header is set properly
        OrderTaxLine.Reset();
        OrderTaxLine.SetRange("Parent Id", OrderHeader."Shopify Order Id");

        OrderTaxLineFound := not OrderTaxLine.IsEmpty();
        LibraryAssert.IsFalse(OrderTaxLineFound, 'Order-level tax lines should not be created when taxLines array is missing.');

        OrderHeader.CalcFields("Channel Liable Taxes");
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrderHeader."Channel Liable Taxes", StrSubstNo(OrderHeaderChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure ChannelLiableFlagTrueIsImported()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        OrderTaxLine: Record "Shpfy Order Tax Line";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JOrder: JsonObject;
        JLineItems: JsonArray;
        ExpectedHasRecord: Boolean;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        OrderTaxLineFound: Boolean;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an order JSON with channelLiable explicitly set to true.
        Initialize();

        Shop := CommunicationMgt.GetShopRecord();
        ImportOrder.SetShop(Shop.Code);

        JOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JLineItems, false);

        JOrder.Remove('taxLines');

        PrepareChannelLiableWithTaxLines(ChannelLiableScenario::TrueValue, JOrder, ExpectedHasRecord, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Order is imported
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JOrder, JLineItems);

        // [THEN] Channel Liable in tax line and order header is set properly
        OrderTaxLine.Reset();
        OrderTaxLine.SetRange("Parent Id", OrderHeader."Shopify Order Id");

        OrderTaxLineFound := OrderTaxLine.FindFirst();
        if ExpectedHasRecord then begin
            LibraryAssert.IsTrue(OrderTaxLineFound, StrSubstNo(OrderLevelTaxLineExpectedTxt, ScenarioName));
            if OrderTaxLineFound then
                LibraryAssert.AreEqual(ExpectedChannelLiable, OrderTaxLine."Channel Liable", StrSubstNo(ChannelLiableFlagMismatchTxt, ScenarioName));
        end else
            LibraryAssert.IsFalse(OrderTaxLineFound, 'Order-level tax lines should not be created when taxLines array is missing.');

        OrderHeader.CalcFields("Channel Liable Taxes");
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrderHeader."Channel Liable Taxes", StrSubstNo(OrderHeaderChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure ChannelLiableFlagFalseIsImported()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        OrderTaxLine: Record "Shpfy Order Tax Line";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JOrder: JsonObject;
        JLineItems: JsonArray;
        ExpectedHasRecord: Boolean;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        OrderTaxLineFound: Boolean;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an order JSON with channelLiable explicitly set to false.
        Initialize();

        Shop := CommunicationMgt.GetShopRecord();
        ImportOrder.SetShop(Shop.Code);

        JOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JLineItems, false);

        JOrder.Remove('taxLines');

        PrepareChannelLiableWithTaxLines(ChannelLiableScenario::FalseValue, JOrder, ExpectedHasRecord, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Order is imported
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JOrder, JLineItems);

        // [THEN] Channel Liable in tax line and order header is set properly
        OrderTaxLine.Reset();
        OrderTaxLine.SetRange("Parent Id", OrderHeader."Shopify Order Id");

        OrderTaxLineFound := OrderTaxLine.FindFirst();
        if ExpectedHasRecord then begin
            LibraryAssert.IsTrue(OrderTaxLineFound, StrSubstNo(OrderLevelTaxLineExpectedTxt, ScenarioName));
            if OrderTaxLineFound then
                LibraryAssert.AreEqual(ExpectedChannelLiable, OrderTaxLine."Channel Liable", StrSubstNo(ChannelLiableFlagMismatchTxt, ScenarioName));
        end else
            LibraryAssert.IsFalse(OrderTaxLineFound, 'Order-level tax lines should not be created when taxLines array is missing.');

        OrderHeader.CalcFields("Channel Liable Taxes");
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrderHeader."Channel Liable Taxes", StrSubstNo(OrderHeaderChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure ChannelLiableFlagNullDefaultsToFalse()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        OrderTaxLine: Record "Shpfy Order Tax Line";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JOrder: JsonObject;
        JLineItems: JsonArray;
        ExpectedHasRecord: Boolean;
        ExpectedChannelLiable: Boolean;
        ScenarioName: Text;
        OrderTaxLineFound: Boolean;
        ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue;
    begin
        // [GIVEN] Shopify shop context and an order JSON with channelLiable provided as null.
        Initialize();

        Shop := CommunicationMgt.GetShopRecord();
        ImportOrder.SetShop(Shop.Code);

        JOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JLineItems, false);

        JOrder.Remove('taxLines');

        PrepareChannelLiableWithTaxLines(ChannelLiableScenario::NullValue, JOrder, ExpectedHasRecord, ExpectedChannelLiable, ScenarioName);

        // [WHEN] Order is imported
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, OrdersToImport, ImportOrder, JOrder, JLineItems);

        // [THEN] Channel Liable in tax line and order header is set properly
        OrderTaxLine.Reset();
        OrderTaxLine.SetRange("Parent Id", OrderHeader."Shopify Order Id");

        OrderTaxLineFound := OrderTaxLine.FindFirst();
        if ExpectedHasRecord then begin
            LibraryAssert.IsTrue(OrderTaxLineFound, StrSubstNo(OrderLevelTaxLineExpectedTxt, ScenarioName));
            if OrderTaxLineFound then
                LibraryAssert.AreEqual(ExpectedChannelLiable, OrderTaxLine."Channel Liable", StrSubstNo(ChannelLiableFlagMismatchTxt, ScenarioName));
        end else
            LibraryAssert.IsFalse(OrderTaxLineFound, 'Order-level tax lines should not be created when taxLines array is missing.');

        OrderHeader.CalcFields("Channel Liable Taxes");
        LibraryAssert.AreEqual(ExpectedChannelLiable, OrderHeader."Channel Liable Taxes", StrSubstNo(OrderHeaderChannelLiableMismatchTxt, ScenarioName));
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportOrderPropagatesUseShopifyOrderNo()
    var
        OrderHeader: Record "Shpfy Order Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When Shop."Use Shopify Order No." is true, importing an order propagates the setting to OrderHeader.
        Initialize();

        // [GIVEN] Shopify Shop with "Use Shopify Order No." enabled
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        Shop."Use Shopify Order No." := true;
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [WHEN] Shopify order is imported
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);

        // [THEN] OrderHeader."Use Shopify Order No." = true
        LibraryAssert.IsTrue(OrderHeader."Use Shopify Order No.", 'OrderHeader."Use Shopify Order No." should be true when Shop setting is enabled');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestImportOrderPropagatesUseShopifyOrderNoDisabled()
    var
        OrderHeader: Record "Shpfy Order Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When Shop."Use Shopify Order No." is false, importing an order propagates the setting to OrderHeader.
        Initialize();

        // [GIVEN] Shopify Shop with "Use Shopify Order No." disabled
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        Shop."Use Shopify Order No." := false;
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [WHEN] Shopify order is imported
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);

        // [THEN] OrderHeader."Use Shopify Order No." = false
        LibraryAssert.IsFalse(OrderHeader."Use Shopify Order No.", 'OrderHeader."Use Shopify Order No." should be false when Shop setting is disabled');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesOrderWithShopifyOrderNo()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When "Use Shopify Order No." is enabled, the created Sales Order uses the Shopify order number as its document number.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Sales Order number series allows manual entry
        SetManualNosOnOrderNoSeries();

        // [GIVEN] Imported Shopify order with "Use Shopify Order No." enabled
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Use Shopify Order No." := true;
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created with Shopify Order No. as document number
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(OrderHeader."Shopify Order No.", SalesHeader."No.", 'Sales document number should equal Shopify Order No.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesOrderWithoutShopifyOrderNo()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When "Use Shopify Order No." is disabled, the created Sales Order uses the standard number series.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Imported Shopify order with "Use Shopify Order No." disabled
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Use Shopify Order No." := false;
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales document is created with a number from the number series, not the Shopify Order No.
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreNotEqual(OrderHeader."Shopify Order No.", SalesHeader."No.", 'Sales document number should not equal Shopify Order No. when feature is disabled');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesOrderWithShopifyOrderNoInvalidChar()
    var
        OrderHeader: Record "Shpfy Order Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When "Use Shopify Order No." is enabled and the Shopify Order No. starts with "@", processing fails with an error.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Sales Order number series allows manual entry
        SetManualNosOnOrderNoSeries();

        // [GIVEN] Imported Shopify order with invalid Shopify Order No. starting with "@"
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Use Shopify Order No." := true;
        OrderHeader."Shopify Order No." := '@INVALID123';
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Order has an error because Shopify Order No. starts with "@"
        LibraryAssert.IsTrue(OrderHeader."Has Error", 'Order should have an error when Shopify Order No. starts with @');
        LibraryAssert.IsTrue(OrderHeader."Error Message".Contains('@'), 'Error message should mention the invalid character @');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure UnitTestCreateSalesInvoiceWithShopifyOrderNo()
    var
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ImportOrder: Codeunit "Shpfy Import Order";
        ProcessOrders: Codeunit "Shpfy Process Orders";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
    begin
        // [SCENARIO] When "Use Shopify Order No." is enabled and a fulfilled order creates an invoice, the Sales Invoice uses the Shopify order number.
        Initialize();

        // [GIVEN] Shopify Shop with "Create Invoices From Orders" enabled
        Shop := CommunicationMgt.GetShopRecord();
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        Shop."Create Invoices From Orders" := true;
        if not Shop.Modify() then
            Shop.Insert();
        ImportOrder.SetShop(Shop.Code);

        // [GIVEN] Sales Invoice number series allows manual entry
        SetManualNosOnInvoiceNoSeries();

        // [GIVEN] Imported fulfilled Shopify order with "Use Shopify Order No." enabled
        OrderHandlingHelper.ImportShopifyOrder(Shop, OrderHeader, ImportOrder, false);
        OrderHeader."Use Shopify Order No." := true;
        OrderHeader."Fulfillment Status" := "Shpfy Order Fulfill. Status"::Fulfilled;
        OrderHeader.Modify();
        Commit();

        // [WHEN] Order is processed
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
        OrderHeader.GetBySystemId(OrderHeader.SystemId);

        // [THEN] Sales Invoice is created with the Shopify Order No. as document number
        SalesHeader.SetRange("Shpfy Order Id", OrderHeader."Shopify Order Id");
        LibraryAssert.IsTrue(SalesHeader.FindLast(), 'Sales document is created from Shopify order');
        LibraryAssert.AreEqual(SalesHeader."Document Type", SalesHeader."Document Type"::Invoice, 'Sales document should be an Invoice for fulfilled orders');
        LibraryAssert.AreEqual(OrderHeader."Shopify Order No.", SalesHeader."No.", 'Sales Invoice number should equal Shopify Order No.');
    end;

    [Test]
    procedure UnitTestTipFlagNotPropagatedToSubsequentOrderLines()
    var
        OrderLine: Record "Shpfy Order Line";
        ImportOrder: Codeunit "Shpfy Import Order";
        JOrderLines: JsonArray;
        JEmptyArray: JsonArray;
        JTipLine: JsonObject;
        JRegularLine: JsonObject;
        JNull: JsonValue;
        GidLbl: Label 'gid://shopify/LineItem/%1', Locked = true, Comment = '%1 = Line Id';
        OrderId: BigInteger;
        TipLineId: BigInteger;
        RegularLineId: BigInteger;
    begin
        // [SCENARIO] When an order contains a Tip line followed by a regular line, the Tip flag must not carry over to the regular line.
        Initialize();

        OrderId := LibraryRandom.RandIntInRange(100000, 999999);
        TipLineId := LibraryRandom.RandIntInRange(10000, 49999);
        RegularLineId := LibraryRandom.RandIntInRange(50000, 99999);

        // [GIVEN] A Tip order line in JSON form
        JNull.SetValueToNull();
        JTipLine.Add('id', StrSubstNo(GidLbl, TipLineId));
        JTipLine.Add('name', 'Tip');
        JTipLine.Add('product', JNull);
        JTipLine.Add('discountAllocations', JEmptyArray);

        // [GIVEN] A regular order line in JSON form that follows the Tip line
        JRegularLine.Add('id', StrSubstNo(GidLbl, RegularLineId));
        JRegularLine.Add('name', 'Product');
        JRegularLine.Add('discountAllocations', JEmptyArray);

        JOrderLines.Add(JTipLine);
        JOrderLines.Add(JRegularLine);

        // [WHEN] Order lines are imported from the JSON array
        ImportOrder.ImportCreateAndUpdateOrderLinesFromMock(OrderId, JOrderLines);
        Commit();

        // [THEN] The Tip line has the Tip flag set to true
        LibraryAssert.IsTrue(OrderLine.Get(OrderId, TipLineId), 'Tip order line must exist');
        LibraryAssert.IsTrue(OrderLine.Tip, 'Tip flag must be set on the Tip order line');

        // [THEN] The regular line does not have the Tip flag carried over from the previous Tip line
        LibraryAssert.IsTrue(OrderLine.Get(OrderId, RegularLineId), 'Regular order line must exist');
        LibraryAssert.IsFalse(OrderLine.Tip, 'Tip flag must not be propagated to the subsequent regular order line');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure TestGetShopSettingsClearsStaleAdvancedShopifyPlanFlag()
    var
        LocalShop: Record "Shpfy Shop";
    begin
        // [SCENARIO] A plan downgrade clears cached plan and staff-access flags.
        Initialize();

        // [GIVEN] Shop has a stale "Advanced Shopify Plan" flag set to true
        LocalShop.Get(Shop.Code);
        LocalShop."Advanced Shopify Plan" := true;
        LocalShop."Can Access Staff Members" := true;
        LocalShop.Modify(false);

        // [GIVEN] The HTTP handler is primed to return a downgraded-plan response
        PlanRefreshExpected := true;

        // [WHEN] GetShopSettings is called
        LocalShop.GetShopSettings();

        // [THEN] The Advanced Shopify Plan flag is cleared based on the live response
        LibraryAssert.IsFalse(LocalShop."Advanced Shopify Plan", 'Stale Advanced Shopify Plan flag should be refreshed to false after plan downgrade.');
        LibraryAssert.IsFalse(LocalShop."Can Access Staff Members", 'A plan downgrade must clear cached staff access.');
        LibraryAssert.AreEqual(1, PlanRefreshCallCount, 'GetShopSettings should issue exactly one plan-refresh query.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    procedure TestSyncOrdersFromShopifyReportRefreshesAdvancedShopifyPlanFlag()
    var
        ShopFilter: Record "Shpfy Shop";
        OrdersToImport: Record "Shpfy Orders to Import";
        SyncOrdersFromShopify: Report "Shpfy Sync Orders from Shopify";
    begin
        // [SCENARIO] Batch sync refreshes plan and staff access before importing orders.
        Initialize();

        // [GIVEN] Shop has a stale "Advanced Shopify Plan" flag set to true
        Shop.Get(Shop.Code);
        Shop."Advanced Shopify Plan" := true;
        Shop."Can Access Staff Members" := true;
        Shop."Auto Create Orders" := false;
        Shop.Modify(false);
        Commit();

        // [GIVEN] No orders are queued so the report only exercises the Shop dataitem trigger
        OrdersToImport.SetRange("Shop Code", Shop.Code);
        OrdersToImport.DeleteAll(false);

        // [GIVEN] The HTTP handler is primed to return a downgraded-plan response
        PlanRefreshExpected := true;

        // [WHEN] The "Sync Orders from Shopify" report runs against this shop
        ShopFilter.SetRange(Code, Shop.Code);
        SyncOrdersFromShopify.SetTableView(ShopFilter);
        SyncOrdersFromShopify.UseRequestPage(false);
        SyncOrdersFromShopify.Run();

        // [THEN] The Advanced Shopify Plan flag is refreshed on the persisted Shop record
        Shop.Get(Shop.Code);
        LibraryAssert.IsFalse(Shop."Advanced Shopify Plan", 'Bulk sync report should refresh Advanced Shopify Plan flag before importing orders.');
        LibraryAssert.IsFalse(Shop."Can Access Staff Members", 'Bulk sync report must persist refreshed staff access before importing orders.');
        LibraryAssert.AreEqual(1, PlanRefreshCallCount, 'Bulk sync report should issue exactly one plan-refresh query.');
    end;

    [Test]
    [HandlerFunctions('OrdersAPIHttpHandler')]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TestAutoCreateOrderStoresCurrencyHandlingUsedForSalesDocument()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        SalesHeader: Record "Sales Header";
        ShopFilter: Record "Shpfy Shop";
        SyncOrdersFromShopify: Report "Shpfy Sync Orders from Shopify";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JShopifyOrder: JsonObject;
        JShopifyLineItems: JsonArray;
        EntryNo: Integer;
        OrderId: BigInteger;
    begin
        Initialize();

        Shop := CommunicationMgt.GetShopRecord();
        Shop."Auto Create Orders" := true;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Presentment Currency";
        Shop.Modify(false);

        JShopifyOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JShopifyLineItems, false);
        EntryNo := OrdersToImport."Entry No.";
        OrderId := OrdersToImport.Id;
        OrdersToImport.Reset();
        OrdersToImport.SetFilter("Entry No.", '<>%1', EntryNo);
        OrdersToImport.DeleteAll(false);
        EnqueueAutoCreateOrderResponses(JShopifyOrder, JShopifyLineItems);
        Commit();

        ShopFilter.SetRange(Code, Shop.Code);
        SyncOrdersFromShopify.SetTableView(ShopFilter);
        SyncOrdersFromShopify.UseRequestPage(false);
        BindSubscription(ShpfyOrdersAPITest);
        SyncOrdersFromShopify.Run();
        UnbindSubscription(ShpfyOrdersAPITest);
        HttpResponses.AssertEmpty();

        OrderHeader.Get(OrderId);
        LibraryAssert.IsTrue(OrderHeader.Processed, 'Shopify order should be processed automatically');
        LibraryAssert.AreEqual(
            Enum::"Shpfy Currency Handling"::"Shop Currency",
            OrderHeader."Processed Currency Handling",
            'Automatically processed order should store the currency handling used for the sales document');
        SalesHeader.SetRange("Shpfy Order Id", OrderId);
        LibraryAssert.IsTrue(SalesHeader.FindFirst(), 'Sales document should be created automatically');
        LibraryAssert.AreEqual(Shop."Currency Code", SalesHeader."Currency Code", 'Sales document should use the shop currency');

        Shop.Get(Shop.Code);
        Shop."Auto Create Orders" := false;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestUnverifiedReturnGiftCardIsNotExchangeItem()
    var
        OrderLine: Record "Shpfy Order Line";
        OrdersToImport: Record "Shpfy Orders to Import";
        ImportResponses: List of [Text];
    begin
        // [SCENARIO] An unverified POS return is refunded to a gift card that Shopify adds as an exchange line, with no refund to offset it.
        Initialize();

        // [GIVEN] A fulfilled order whose only line is the gift card issued by an unverified return
        ImportResponses := CreateGiftCardExchangeOrder(OrdersToImport, 'UnverifiedReturnLineItem');

        // [WHEN] The order is imported
        ImportOrderWithResponses(OrdersToImport, ImportResponses);

        // [THEN] The gift card is not an exchange item
        GetGiftCardOrderLine(OrdersToImport.Id, OrderLine);
        LibraryAssert.IsFalse(OrderLine."Is Exchange Item", 'An unverified-return gift card must stay on the sales invoice.');
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestVerifiedReturnGiftCardRemainsExchangeItem()
    var
        OrderLine: Record "Shpfy Order Line";
        OrdersToImport: Record "Shpfy Orders to Import";
        ImportResponses: List of [Text];
    begin
        // [SCENARIO] A gift card exchanged on a verified return is offset on the credit memo, so it stays off the sales invoice.
        Initialize();

        // [GIVEN] A fulfilled order whose only line is a gift card exchanged on a verified return
        ImportResponses := CreateGiftCardExchangeOrder(OrdersToImport, 'ReturnLineItem');

        // [WHEN] The order is imported
        ImportOrderWithResponses(OrdersToImport, ImportResponses);

        // [THEN] The gift card remains an exchange item
        GetGiftCardOrderLine(OrdersToImport.Id, OrderLine);
        LibraryAssert.IsTrue(OrderLine."Is Exchange Item", 'A gift card on a verified return must remain an exchange item.');
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestReimportClearsStaleExchangeFlagOnUnverifiedReturnGiftCard()
    var
        OrderLine: Record "Shpfy Order Line";
        OrdersToImport: Record "Shpfy Orders to Import";
        ImportResponses: List of [Text];
    begin
        // [SCENARIO] Orders imported before the fix have the unverified-return gift card flagged as an exchange item.
        Initialize();

        // [GIVEN] An imported unverified-return gift card order whose gift card line is flagged as an exchange item
        ImportResponses := CreateGiftCardExchangeOrder(OrdersToImport, 'UnverifiedReturnLineItem');
        ImportOrderWithResponses(OrdersToImport, ImportResponses);
        GetGiftCardOrderLine(OrdersToImport.Id, OrderLine);
        OrderLine."Is Exchange Item" := true;
        OrderLine.Modify();

        // [WHEN] The order is imported again
        ImportOrderWithResponses(OrdersToImport, ImportResponses);

        // [THEN] The exchange flag is cleared
        OrderLine.Get(OrderLine."Shopify Order Id", OrderLine."Line Id");
        LibraryAssert.IsFalse(OrderLine."Is Exchange Item", 'Reimport must clear the stale exchange flag.');
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestUnverifiedReturnGiftCardCreatesReleasedInvoice()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ImportResponses: List of [Text];
    begin
        // [SCENARIO] An unverified-return gift card order is invoiced with the gift card, so the invoice can be released.
        Initialize();

        // [GIVEN] An imported unverified-return gift card order
        ImportResponses := CreateGiftCardExchangeOrder(OrdersToImport, 'UnverifiedReturnLineItem');
        ImportOrderWithResponses(OrdersToImport, ImportResponses);

        // [WHEN] The order is processed
        ProcessImportedOrder(OrdersToImport.Id);

        // [THEN] A released invoice with only the gift card line on the sold gift card account is created
        OrderHeader.Get(OrdersToImport.Id);
        LibraryAssert.IsFalse(OrderHeader."Has Error", OrderHeader."Error Message");
        SalesHeader.Get(SalesHeader."Document Type"::Invoice, OrderHeader."Sales Invoice No.");
        LibraryAssert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'The gift-card invoice must be released.');
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        LibraryAssert.AreEqual(1, SalesLine.Count(), 'The invoice must contain only the gift-card line.');
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(SalesLine.Type::"G/L Account", SalesLine.Type, 'The gift card must be invoiced on a G/L account.');
        LibraryAssert.AreEqual(Shop."Sold Gift Card Account", SalesLine."No.", 'The gift card must use the sold gift-card account.');
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestReimportProcessedUnverifiedReturnGiftCardOrderIsNotConflicting()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrdersToImport: Record "Shpfy Orders to Import";
        ImportResponses: List of [Text];
    begin
        // [SCENARIO] The invoiced gift card is still a Shopify exchange line, so reimporting the order must not count as an order edit.
        Initialize();

        // [GIVEN] An imported and processed unverified-return gift card order
        ImportResponses := CreateGiftCardExchangeOrder(OrdersToImport, 'UnverifiedReturnLineItem');
        ImportOrderWithResponses(OrdersToImport, ImportResponses);
        ProcessImportedOrder(OrdersToImport.Id);

        // [WHEN] The order is imported again
        ImportOrderWithResponses(OrdersToImport, ImportResponses);

        // [THEN] The processed order is not flagged as edited in Shopify
        OrderHeader.Get(OrdersToImport.Id);
        LibraryAssert.IsTrue(OrderHeader.Processed, OrderHeader."Error Message");
        LibraryAssert.IsFalse(OrderHeader."Has Order State Error", 'Reimporting the invoiced gift card must not flag an order edit.');
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestUnverifiedReturnGiftCardRemovesSyntheticRefundLine()
    var
        RefundHeader: Record "Shpfy Refund Header";
        RefundLine: Record "Shpfy Refund Line";
        GiftCardLineId: BigInteger;
        ItemLineId: BigInteger;
    begin
        // [SCENARIO] Refund import must not offset a gift card that order import invoices for an unverified return.
        Initialize();

        // [GIVEN] A refund for an unverified return that exchanged a gift card and an item, with a gift-card refund line from an earlier import
        CreateGiftCardExchangeRefund("Shpfy Return Line Type"::Unverified, RefundHeader, GiftCardLineId, ItemLineId);

        // [WHEN] The refund is imported
        ImportGiftCardExchangeRefund(RefundHeader, GiftCardLineId, ItemLineId);

        // [THEN] The gift-card refund line is removed and the item keeps its negative exchange line
        LibraryAssert.IsFalse(RefundLine.Get(RefundHeader."Refund Id", -GiftCardLineId), 'An unverified-return gift card must not have a synthetic exchange refund line.');
        RefundLine.Get(RefundHeader."Refund Id", -ItemLineId);
        LibraryAssert.AreEqual(-1, RefundLine.Quantity, 'The exchanged item must keep its negative exchange quantity.');
    end;

    [Test]
    [HandlerFunctions('ExchangeImportHttpHandler')]
    procedure TestVerifiedReturnGiftCardKeepsSyntheticRefundLine()
    var
        RefundHeader: Record "Shpfy Refund Header";
        RefundLine: Record "Shpfy Refund Line";
        GiftCardLineId: BigInteger;
        ItemLineId: BigInteger;
    begin
        // [SCENARIO] Refund import still offsets a gift card exchanged on a verified return.
        Initialize();

        // [GIVEN] A refund for a verified return that exchanged a gift card and an item, with a gift-card refund line from an earlier import
        CreateGiftCardExchangeRefund("Shpfy Return Line Type"::Default, RefundHeader, GiftCardLineId, ItemLineId);

        // [WHEN] The refund is imported
        ImportGiftCardExchangeRefund(RefundHeader, GiftCardLineId, ItemLineId);

        // [THEN] Both the gift card and the item have negative exchange refund lines
        RefundLine.Get(RefundHeader."Refund Id", -GiftCardLineId);
        LibraryAssert.AreEqual(-1, RefundLine.Quantity, 'The verified-return gift card must keep its negative exchange quantity.');
        RefundLine.Get(RefundHeader."Refund Id", -ItemLineId);
        LibraryAssert.AreEqual(-1, RefundLine.Quantity, 'The exchanged item must keep its negative exchange quantity.');
    end;

    local procedure CreateGiftCardExchangeOrder(var OrdersToImport: Record "Shpfy Orders to Import"; ReturnLineType: Text) ImportResponses: List of [Text]
    var
        OrderHandlingHelper: Codeunit "Shpfy Order Handling Helper";
        JOrder: JsonObject;
        JOrderLines: JsonArray;
        JOrderLine: JsonToken;
        JReturns: JsonObject;
        OrderJson: Text;
        OrderLinesJson: Text;
        ReturnResponse: Text;
        ReturnId: BigInteger;
        EmptyResponseTok: Label '{"data":{}}', Locked = true;
        OrderResponseTok: Label '{"data":{"order":%1}}', Locked = true, Comment = '%1 = Order JSON';
        OrderLinesResponseTok: Label '{"data":{"order":{"lineItems":{"nodes":%1,"pageInfo":{"hasNextPage":false}}}}}', Locked = true, Comment = '%1 = Line items JSON';
        OrderReturnsTok: Label '{"nodes":[{"id":"gid://shopify/Return/%1"}],"pageInfo":{"hasNextPage":false}}', Locked = true, Comment = '%1 = Return Id';
        ExchangeLineItemsResponseTok: Label '{"data":{"order":{"returns":{"nodes":[{"id":"gid://shopify/Return/%1","exchangeLineItems":{"nodes":[{"lineItems":[{"id":"%2"}]}]}}],"pageInfo":{"hasNextPage":false}}}}}', Locked = true, Comment = '%1 = Return Id, %2 = Gift card line item GID';
        ReturnResponseTok: Label '{"data":{"return":{"name":"R1","status":"CLOSED","totalQuantity":1,"order":{"legacyResourceId":%1},"reverseFulfillmentOrders":{"nodes":[],"pageInfo":{"hasNextPage":false}},"returnLineItems":{"nodes":[{"__typename":"%2","id":"gid://shopify/%2/%3","quantity":1}],"pageInfo":{"hasNextPage":false}}}}}', Locked = true, Comment = '%1 = Order Id, %2 = Return line type, %3 = Return line Id';
    begin
        Any.SetDefaultSeed();
        ReturnId := Any.IntegerInRange(100000, 999999);
        Shop.Get(Shop.Code);
        Shop."Return and Refund Process" := "Shpfy ReturnRefund ProcessType"::"Import Only";
        Shop."Customer Mapping Type" := "Shpfy Customer Mapping"::"By EMail/Phone";
        Shop."Sold Gift Card Account" := Shop."Refund Account";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop."Auto Release Sales Orders" := true;
        Shop."Create Invoices From Orders" := true;
        Shop."Shopify Order No. on Doc. Line" := false;
        Shop."Order Attributes To Shopify" := false;
        Shop."Archive Processed Orders" := false;
        Shop."Fulfillment Service Activated" := true;
        Shop.Modify();

        // A fulfilled, returned order whose only line is the gift card handed out as the exchange item.
        JOrder := OrderHandlingHelper.CreateShopifyOrderAsJson(Shop, OrdersToImport, JOrderLines, false);
        // The sync report fills Shop Code in production.
        OrdersToImport."Shop Code" := Shop.Code;
        OrdersToImport.Modify();
        JOrder.Replace('displayFulfillmentStatus', 'FULFILLED');
        JOrder.Add('returnStatus', 'RETURNED');
        JReturns.ReadFrom(StrSubstNo(OrderReturnsTok, ReturnId));
        JOrder.Add('returns', JReturns);
        JOrderLines.Get(0, JOrderLine);
        JOrderLine.AsObject().Add('isGiftCard', true);
        JOrder.WriteTo(OrderJson);
        JOrderLines.WriteTo(OrderLinesJson);

        ImportResponses.Add(StrSubstNo(OrderResponseTok, OrderJson));
        ImportResponses.Add(StrSubstNo(OrderLinesResponseTok, OrderLinesJson));
        ImportResponses.Add(StrSubstNo(ExchangeLineItemsResponseTok, ReturnId, JOrderLine.AsObject().GetText('id')));
        // Fulfillment orders, shipping lines and transactions.
        ImportResponses.Add(EmptyResponseTok);
        ImportResponses.Add(EmptyResponseTok);
        ImportResponses.Add(EmptyResponseTok);
        // Return header, return locations and return lines.
        ReturnResponse := StrSubstNo(ReturnResponseTok, OrdersToImport.Id, ReturnLineType, ReturnId);
        ImportResponses.Add(ReturnResponse);
        ImportResponses.Add(ReturnResponse);
        ImportResponses.Add(ReturnResponse);
        // Fulfillments.
        ImportResponses.Add(EmptyResponseTok);
    end;

    local procedure ImportOrderWithResponses(OrdersToImport: Record "Shpfy Orders to Import"; ImportResponses: List of [Text])
    var
        ImportOrder: Codeunit "Shpfy Import Order";
        ImportResponse: Text;
    begin
        foreach ImportResponse in ImportResponses do
            HttpResponses.Enqueue(ImportResponse);
        ImportOrder.Run(OrdersToImport);
        HttpResponses.AssertEmpty();
    end;

    local procedure GetGiftCardOrderLine(OrderId: BigInteger; var OrderLine: Record "Shpfy Order Line")
    begin
        OrderLine.SetRange("Shopify Order Id", OrderId);
        OrderLine.SetRange("Gift Card", true);
        OrderLine.FindFirst();
    end;

    local procedure ProcessImportedOrder(OrderId: BigInteger)
    var
        OrderHeader: Record "Shpfy Order Header";
        ProcessOrders: Codeunit "Shpfy Process Orders";
    begin
        OrderHeader.Get(OrderId);
        Commit();
        ProcessOrders.ProcessShopifyOrder(OrderHeader);
    end;

    local procedure CreateGiftCardExchangeRefund(ReturnLineType: Enum "Shpfy Return Line Type"; var RefundHeader: Record "Shpfy Refund Header"; var GiftCardLineId: BigInteger; var ItemLineId: BigInteger)
    var
        RefundLine: Record "Shpfy Refund Line";
        ReturnLine: Record "Shpfy Return Line";
    begin
        Any.SetDefaultSeed();
        GiftCardLineId := Any.IntegerInRange(100000, 999999);
        ItemLineId := GiftCardLineId + 1;
        RefundHeader."Refund Id" := Any.IntegerInRange(100000, 999999);
        RefundHeader."Order Id" := Any.IntegerInRange(100000, 999999);
        RefundHeader."Return Id" := Any.IntegerInRange(100000, 999999);
        // Whole seconds survive the SQL round trip, so GetRefundHeader skips the header request.
        RefundHeader."Updated At" := CreateDateTime(Today(), 120000T);
        RefundHeader."Shop Code" := Shop.Code;
        RefundHeader.Insert();
        ReturnLine."Return Line Id" := Any.IntegerInRange(100000, 999999);
        ReturnLine."Return Id" := RefundHeader."Return Id";
        ReturnLine.Type := ReturnLineType;
        ReturnLine.Insert();

        RefundLine."Refund Id" := RefundHeader."Refund Id";
        RefundLine."Refund Line Id" := -GiftCardLineId;
        RefundLine."Order Line Id" := GiftCardLineId;
        RefundLine."Is Exchange Item" := true;
        RefundLine.Insert();
    end;

    local procedure ImportGiftCardExchangeRefund(RefundHeader: Record "Shpfy Refund Header"; GiftCardLineId: BigInteger; ItemLineId: BigInteger)
    var
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        RefundsAPI: Codeunit "Shpfy Refunds API";
        JRefund: JsonObject;
        JRefunds: JsonArray;
        EmptyResponseTok: Label '{"data":{}}', Locked = true;
        ExchangeLinesResponseTok: Label '{"data":{"refund":{"return":{"exchangeLineItems":{"pageInfo":{"hasNextPage":false},"nodes":[{"quantity":1,"lineItems":[{"id":"gid://shopify/LineItem/%1","isGiftCard":true,"originalUnitPriceSet":{"shopMoney":{"amount":100},"presentmentMoney":{"amount":100}}}]},{"quantity":1,"lineItems":[{"id":"gid://shopify/LineItem/%2","isGiftCard":false,"originalUnitPriceSet":{"shopMoney":{"amount":100},"presentmentMoney":{"amount":100}}}]}]}}}}}', Locked = true, Comment = '%1 = Gift card line item Id, %2 = Item line item Id';
    begin
        CommunicationMgt.SetShop(Shop);
        // Return locations, refund lines and refund shipping lines.
        HttpResponses.Enqueue(EmptyResponseTok);
        HttpResponses.Enqueue(EmptyResponseTok);
        HttpResponses.Enqueue(EmptyResponseTok);
        HttpResponses.Enqueue(StrSubstNo(ExchangeLinesResponseTok, GiftCardLineId, ItemLineId));
        JRefund.Add('legacyResourceId', RefundHeader."Refund Id");
        JRefund.Add('updatedAt', RefundHeader."Updated At");
        JRefunds.Add(JRefund);
        RefundsAPI.GetRefunds(JRefunds);
        HttpResponses.AssertEmpty();
    end;

    [HttpClientHandler]
    internal procedure ExchangeImportHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        LibraryAssert.IsTrue(InitializeTest.VerifyRequestUrl(Request.Path, Shop."Shopify URL"), 'Unexpected Shopify request URL.');
        Response.Content.WriteFrom(HttpResponses.DequeueText());
        exit(false);
    end;

    local procedure CreateTaxArea(var TaxArea: Record "Tax Area"; var ShopifyTaxArea: Record "Shpfy Tax Area"; ShopParam: Record "Shpfy Shop")
    var
        ShopifyCustomerTemplate: Record "Shpfy Customer Template";
        CountryRegion: Record "Country/Region";
        CountryRegionCode: Code[20];
        CountyCode: Code[2];
        County: Text[30];
    begin
        CountryRegion.FindFirst();
        CountryRegionCode := CountryRegion.Code;
        Evaluate(CountyCode, Any.AlphabeticText(MaxStrLen(CountyCode)));
        County := CopyStr(Any.AlphabeticText(MaxStrLen(County)), 1, MaxStrLen(County));
        ShopifyCustomerTemplate."Shop Code" := ShopParam.Code;
        ShopifyCustomerTemplate."Country/Region Code" := CountryRegionCode;
        if ShopifyCustomerTemplate.Insert() then;
        ShopifyTaxArea."Country/Region Code" := CountryRegionCode;
        ShopifyTaxArea."County Code" := CountyCode;
        ShopifyTaxArea.County := County;
        ShopifyTaxArea."Tax Area Code" := CountyCode;
        ShopifyTaxArea."Tax Liable" := true;
        if ShopifyTaxArea.Insert() then;
        TaxArea.Code := CountyCode;
        if TaxArea.Insert() then;
    end;

    local procedure CreateOrderRisk(ShopifyOrderId: BigInteger; RiskLevel: Enum "Shpfy Risk Level")
    var
        OrderRisk: Record "Shpfy Order Risk";
        LineNo: Integer;
    begin
        if OrderRisk.FindLast() then
            LineNo := OrderRisk."Line No." + 1
        else
            LineNo := 1;

        Clear(OrderRisk);
        OrderRisk."Order Id" := ShopifyOrderId;
        OrderRisk."Line No." := LineNo;
        OrderRisk.Level := RiskLevel;
        OrderRisk.Insert();
    end;

    local procedure CreateItem(var Item: Record Item; Amount: Decimal)
    var
        LibraryInventory: Codeunit "Library - Inventory";
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Unit Price", Amount);
        Item.Validate("Last Direct Cost", Amount);
        Item.Modify(true);
    end;

    local procedure CreatePresentmentShopifyOrder(
        ShopParam: Record "Shpfy Shop";
        var OrderHeader: Record "Shpfy Order Header";
        ShopifyCustomer: Record "Shpfy Customer";
        Item: Record Item;
        Amount: Decimal;
        PresentmentAmount: Decimal;
        PresentmentCurrencyCode: Code[10])
    var
        OrderLine: Record "Shpfy Order Line";
        ShopifyVariant: Record "Shpfy Variant";
    begin
        OrderHeader."Customer Id" := ShopifyCustomer.Id;
        OrderHeader."Shop Code" := ShopParam.Code;
        OrderHeader."Presentment Currency Code" := PresentmentCurrencyCode;
        OrderHeader."Presentment Total Amount" := PresentmentAmount;
        OrderHeader."Total Amount" := Amount;

        OrderHeader."Shopify Order Id" := LibraryRandom.RandIntInRange(100000, 999999);
        OrderHeader.Insert(false);

        ShopifyVariant."Item SystemId" := Item.SystemId;
        ShopifyVariant.Id := LibraryRandom.RandIntInRange(100000, 999999);
        ShopifyVariant."Shop Code" := ShopParam.Code;
        ShopifyVariant.Insert(false);
        OrderLine."Shopify Order Id" := OrderHeader."Shopify Order Id";
        OrderLine."Shopify Variant Id" := ShopifyVariant.Id;
        OrderLine."Unit Price" := Amount;
        OrderLine."Presentment Unit Price" := PresentmentAmount;
        OrderLine.Quantity := 1;
        OrderLine.Insert(false);
    end;

    local procedure CreateShopifyCustomer(ShopParam: Record "Shpfy Shop"; var ShopifyCustomer: Record "Shpfy Customer")
    var
        Customer: Record Customer;
        LibrarySales: Codeunit "Library - Sales";
    begin
        LibrarySales.CreateCustomer(Customer);
        ShopifyCustomer.Id := LibraryRandom.RandIntInRange(100000, 999999);
        ShopifyCustomer."Customer SystemId" := Customer.SystemId;
        ShopifyCustomer."Shop Id" := ShopParam."Shop Id";
        ShopifyCustomer.Insert(false);
    end;

    local procedure Initialize()
    var
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        AccessToken: SecretText;
    begin
        // Reset per-test mock state so a previous test's assertion failure cannot leak
        // the plan-refresh flag into the next test and corrupt unrelated HTTP calls.
        PlanRefreshExpected := false;
        PlanRefreshCallCount := 0;
        HttpResponses.Clear();

        if IsInitialized then
            exit;

        Codeunit.Run(Codeunit::"Shpfy Initialize Test");
        Shop := CommunicationMgt.GetShopRecord();

        AccessToken := LibraryRandom.RandText(20);
        InitializeTest.RegisterAccessTokenForShop(Shop.GetStoreName(), AccessToken);

        IsInitialized := true;
    end;

    [HttpClientHandler]
    internal procedure OrdersAPIHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Body: Text;
    begin
        if not InitializeTest.VerifyRequestUrl(Request.Path, Shop."Shopify URL") then
            exit(true);

        if HttpResponses.Length() > 0 then begin
            Response.Content.WriteFrom(HttpResponses.DequeueText());
            exit(false);
        end;

        if PlanRefreshExpected and (PlanRefreshCallCount = 0) then begin
            PlanRefreshCallCount += 1;
            Response.Content.WriteFrom(DowngradedPlanShopResponseTok);
            exit(false);
        end;

        if CompanyLocationId <> 0 then begin
            Body := NavApp.GetResourceAsText('Order Handling/CompanyLocationResult.txt', TextEncoding::UTF8);
            Response.Content.WriteFrom(Body.Replace('{{LocationId}}', Format(CompanyLocationId)));
            CompanyLocationId := 0;
        end else
            Response.Content.WriteFrom('{"data":{}}');
        exit(false);
    end;

    local procedure EnqueueAutoCreateOrderResponses(JShopifyOrder: JsonObject; JShopifyLineItems: JsonArray)
    var
        HeaderData: JsonObject;
        HeaderResponse: JsonObject;
        LineData: JsonObject;
        LineItems: JsonObject;
        LineOrder: JsonObject;
        LinePageInfo: JsonObject;
        LineResponse: JsonObject;
    begin
        HttpResponses.Enqueue(DowngradedPlanShopResponseTok);
        HttpResponses.Enqueue('{"data":{}}');

        HeaderData.Add('order', JShopifyOrder);
        HeaderResponse.Add('data', HeaderData);
        HttpResponses.Enqueue(Format(HeaderResponse));

        LinePageInfo.Add('hasNextPage', false);
        LinePageInfo.Add('endCursor', '');
        LineItems.Add('pageInfo', LinePageInfo);
        LineItems.Add('nodes', JShopifyLineItems);
        LineOrder.Add('lineItems', LineItems);
        LineData.Add('order', LineOrder);
        LineResponse.Add('data', LineData);
        HttpResponses.Enqueue(Format(LineResponse));
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Shpfy Order Events", OnBeforeProcessSalesDocument, '', false, false)]
    local procedure ChangeCurrencyHandlingOnBeforeProcessSalesDocument(var ShopifyOrderHeader: Record "Shpfy Order Header")
    var
        ShopToUpdate: Record "Shpfy Shop";
    begin
        ShopToUpdate.Get(ShopifyOrderHeader."Shop Code");
        ShopToUpdate."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        ShopToUpdate.Modify(false);
    end;

    local procedure PrepareOrdersToImportChannelLiableScenario(ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue; var JOrdersToImport: JsonObject; var ExpectedChannelLiable: Boolean; var ScenarioName: Text)
    var
        JOrder: JsonToken;
        JOrders: JsonArray;
        JNode: JsonObject;
        JTaxLines: JsonArray;
        JTaxLine: JsonObject;
        JNull: JsonValue;
    begin
        JOrdersToImport.GetObject('data').GetObject('orders').GetArray('edges').Get(0, JOrder);
        JNode := JOrder.AsObject().GetObject('node');

        if JNode.Contains('taxLines') then
            JNode.Remove('taxLines');

        Clear(JTaxLine);
        Clear(JTaxLines);

        case ChannelLiableScenario of
            ChannelLiableScenario::Missing:
                begin
                    ExpectedChannelLiable := false;
                    ScenarioName := 'missing taxLines';
                end;
            ChannelLiableScenario::TrueValue:
                begin
                    JTaxLine.Add('channelLiable', true);
                    JTaxLines.Add(JTaxLine);
                    JNode.Add('taxLines', JTaxLines);

                    ScenarioName := Format(ChannelLiableScenario);
                    ExpectedChannelLiable := true;
                end;
            ChannelLiableScenario::FalseValue:
                begin
                    JTaxLine.Add('channelLiable', false);
                    JTaxLines.Add(JTaxLine);
                    JNode.Add('taxLines', JTaxLines);

                    ScenarioName := Format(ChannelLiableScenario);
                    ExpectedChannelLiable := false;
                end;
            ChannelLiableScenario::NullValue:
                begin
                    JNull.SetValueToNull();
                    JTaxLine.Add('channelLiable', JNull);
                    JTaxLines.Add(JTaxLine);
                    JNode.Add('taxLines', JTaxLines);

                    ScenarioName := Format(ChannelLiableScenario);
                    ExpectedChannelLiable := false;
                end;
        end;

        Clear(JOrders);
        JOrders.Add(JOrder);
        JOrdersToImport.GetObject('data').GetObject('orders').Replace('edges', JOrders);
    end;

    local procedure PrepareChannelLiableWithTaxLines(ChannelLiableScenario: Option Missing,TrueValue,FalseValue,NullValue; var JOrder: JsonObject; var ExpectedHasRecord: Boolean; var ExpectedChannelLiable: Boolean; var ScenarioName: Text)
    var
        JTaxLines: JsonArray;
        JTaxLine: JsonObject;
        JPriceSet: JsonObject;
        JShopMoney: JsonObject;
        JPresentmentMoney: JsonObject;
        JNull: JsonValue;
    begin
        ExpectedHasRecord := true;
        ScenarioName := Format(ChannelLiableScenario);

        Clear(JTaxLine);
        Clear(JTaxLines);
        Clear(JPriceSet);
        Clear(JShopMoney);
        Clear(JPresentmentMoney);

        JTaxLine.Add('title', 'VAT');
        JTaxLine.Add('rate', 0.10);
        JTaxLine.Add('ratePercentage', 10);

        JShopMoney.Add('amount', '10');
        JPriceSet.Add('shopMoney', JShopMoney);

        JPresentmentMoney.Add('amount', '10');
        JPriceSet.Add('presentmentMoney', JPresentmentMoney);

        JTaxLine.Add('priceSet', JPriceSet);

        case ChannelLiableScenario of
            ChannelLiableScenario::TrueValue:
                begin
                    JTaxLine.Add('channelLiable', true);
                    ExpectedChannelLiable := true;
                end;
            ChannelLiableScenario::FalseValue:
                begin
                    JTaxLine.Add('channelLiable', false);
                    ExpectedChannelLiable := false;
                end;
            ChannelLiableScenario::NullValue:
                begin
                    JNull.SetValueToNull();
                    JTaxLine.Add('channelLiable', JNull);
                    ExpectedChannelLiable := false;
                end;
        end;

        JTaxLines.Add(JTaxLine);
        JOrder.Add('taxLines', JTaxLines);
    end;

    local procedure SetManualNosOnOrderNoSeries()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        NoSeries: Record "No. Series";
    begin
        SalesReceivablesSetup.Get();
        if NoSeries.Get(SalesReceivablesSetup."Order Nos.") then begin
            NoSeries."Manual Nos." := true;
            NoSeries.Modify();
        end;
    end;

    local procedure SetManualNosOnInvoiceNoSeries()
    var
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        NoSeries: Record "No. Series";
    begin
        SalesReceivablesSetup.Get();
        if NoSeries.Get(SalesReceivablesSetup."Invoice Nos.") then begin
            NoSeries."Manual Nos." := true;
            NoSeries.Modify();
        end;
    end;
}
