// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.SalesTax;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Integration.Shopify;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.Setup;
using Microsoft.Utilities;
using System.Environment.Configuration;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Upgrade;

codeunit 139611 "Shpfy Order Refund Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        HttpShop: Record "Shpfy Shop";
        InitializeTest: Codeunit "Shpfy Initialize Test";
        LibraryAssert: Codeunit "Library Assert";
        Any: Codeunit Any;
        HttpResponses: Codeunit "Library - Variable Storage";
        ShopifyIds: Dictionary of [Text, List of [BigInteger]];
        IsInitialized: Boolean;
        ReturnsResponseTok: Label '{"nodes":[{"id":"gid://shopify/Return/%1"}],"pageInfo":{"hasNextPage":false}}', Locked = true, Comment = '%1 = Return Id';
        ReturnHeaderResponseTok: Label '{"data":{"return":{"order":{"legacyResourceId":%1},"name":"#R1","status":"CLOSED","totalQuantity":2,"returnShippingFees":%2}}}', Locked = true, Comment = '%1 = Order Id, %2 = Return shipping fees';
        ReturnLineResponseTok: Label '{"data":{"return":{"returnLineItems":{"nodes":[{"id":"gid://shopify/ReturnLineItem/%1","__typename":"ReturnLineItem","quantity":1,"refundableQuantity":0,"refundedQuantity":1,"fulfillmentLineItem":{"id":"gid://shopify/FulfillmentLineItem/%1","lineItem":{"id":"gid://shopify/LineItem/%2"}},"restockingFee":%3}],"pageInfo":{"hasNextPage":%4,"endCursor":"cursor"}}}}}', Locked = true, Comment = '%1 = Return line Id, %2 = Order line Id, %3 = Restocking fee, %4 = Has next page';
        RefundHeaderResponseTok: Label '{"data":{"refund":{"order":{"legacyResourceId":%1},"createdAt":"%2","updatedAt":"%2","note":"Updated refund","totalRefundedSet":{"shopMoney":{"amount":"5.00","currencyCode":""},"presentmentMoney":{"amount":"5.00","currencyCode":""}},"transactions":{"nodes":[]}}}}', Locked = true, Comment = '%1 = Order Id, %2 = Updated at';

    trigger OnRun()
    begin
        // [FEATURE] [Account Schedule] [Chart]
        IsInitialized := false;
    end;

    [Test]
    procedure UnitTestCreateCrMemoFromRefundWithFullyRefundedItem()
    var
        SalesHeader: Record "Sales Header";
        RefundHeader: Record "Shpfy Refund Header";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify Refund where the item is totally refunded.
        Initialize();

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo";
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        // [GIVEN] The document type Refund
        // [GIVEN] The RefundId of the refund for creating the credit Memo.
        RefundId := ShopifyIds.Get('Refund').Get(1);

        // [WHEN] Execute IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo)
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo);
        // [THEN] CancreateDocument must be true
        LibraryAssert.IsTrue(CanCreateDocument, 'The result of IReturnRefundProcess.CanCreateSalesDocumentFor must be true');

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);
        // [THEN] SalesHeader."Document Type" = Enum::"Sales Document Type"::"Credit Memo"
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'SalesHeader."Document Type" must be a Credit Memo');
        // [THEN] Test if SalesHeader."Amount Including VAT" is equal to RefundHeader."Total Refunded Amount"
        RefundHeader.Get(RefundId);
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreEqual(RefundHeader."Total Refunded Amount", SalesHeader."Amount Including VAT", 'The SalesHeader."Amount Including VAT" must be equal to RefundHeader."Total Refunded Amount".');
        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestCrMemoInheritsTaxAreaAndTaxLiable()
    var
        SalesHeader: Record "Sales Header";
        RefundHeader: Record "Shpfy Refund Header";
        OrderHeader: Record "Shpfy Order Header";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Credit memo from refund inherits Tax Area Code and Tax Liable from parent order
        Initialize();

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo"
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        RefundId := ShopifyIds.Get('Refund').Get(1);

        // [GIVEN] Parent order has Tax Area Code and Tax Liable = true
        RefundHeader.Get(RefundId);
        OrderHeader.Get(RefundHeader."Order Id");
        EnsureTaxAreaExists('SHPFY-TEST');
        OrderHeader."Tax Area Code" := 'SHPFY-TEST';
        OrderHeader."Tax Liable" := true;
        OrderHeader.Modify();

        // [WHEN] Credit memo is created from refund
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, ErrorInfo);
        LibraryAssert.IsTrue(CanCreateDocument, 'Must be able to create credit memo');
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] Credit memo has Tax Area Code and Tax Liable from parent order
        LibraryAssert.AreEqual(OrderHeader."Tax Area Code", SalesHeader."Tax Area Code", 'Credit memo Tax Area Code must match parent order');
        LibraryAssert.IsTrue(SalesHeader."Tax Liable", 'Credit memo Tax Liable must be true when parent order is Tax Liable');

        // Tear down — restore order header and remove doc link
        OrderHeader."Tax Area Code" := '';
        OrderHeader."Tax Liable" := false;
        OrderHeader.Modify();
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestCreateCrMemoFromRefundForOnlyShipment()
    var
        SalesHeader: Record "Sales Header";
        RefundHeader: Record "Shpfy Refund Header";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify Refund where only the shipment is refunded.
        Initialize();

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo";
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        // [GIVEN] The document type Refund
        // [GIVEN] The RefundId of the refund for creating the credit Memo.
        RefundId := ShopifyIds.Get('Refund').Get(2);

        // [WHEN] Execute IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo)
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo);
        // [THEN] CancreateDocument must be true
        LibraryAssert.IsTrue(CanCreateDocument, 'The result of IReturnRefundProcess.CanCreateSalesDocumentFor must be true');

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);
        // [THEN] SalesHeader."Document Type" = Enum::"Sales Document Type"::"Credit Memo"
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'SalesHeader."Document Type" must be a Credit Memo');
        // [THEN] Test if SalesHeader."Amount Including VAT" is equal to RefundHeader."Total Refunded Amount"
        RefundHeader.Get(RefundId);
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreNearlyEqual(RefundHeader."Total Refunded Amount", SalesHeader."Amount Including VAT", 0.5, 'The SalesHeader."Amount Including VAT" must be equal to RefundHeader."Total Refunded Amount".');
        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure ShippingRefundShopCurrencyExcludingVAT()
    begin
        VerifyShippingRefundUnitPrice("Shpfy Currency Handling"::"Shop Currency", false, 40);
    end;

    [Test]
    procedure ShippingRefundShopCurrencyIncludingVAT()
    begin
        VerifyShippingRefundUnitPrice("Shpfy Currency Handling"::"Shop Currency", true, 48);
    end;

    [Test]
    procedure ShippingRefundPresentmentCurrencyExcludingVAT()
    begin
        VerifyShippingRefundUnitPrice("Shpfy Currency Handling"::"Presentment Currency", false, 60);
    end;

    [Test]
    procedure ShippingRefundPresentmentCurrencyIncludingVAT()
    begin
        VerifyShippingRefundUnitPrice("Shpfy Currency Handling"::"Presentment Currency", true, 72);
    end;

    [Test]
    procedure UnitTestCreateCrMemoFromRefundWithNotRefundedItem()
    var
        SalesHeader: Record "Sales Header";
        RefundHeader: Record "Shpfy Refund Header";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify Refund where the item is not refunded.
        Initialize();

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo";
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        // [GIVEN] The document type Refund
        // [GIVEN] The RefundId of the refund for creating the credit Memo.
        RefundId := ShopifyIds.Get('Refund').Get(1);

        // [WHEN] Execute IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo)
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo);
        // [THEN] CancreateDocument must be true
        LibraryAssert.IsTrue(CanCreateDocument, 'The result of IReturnRefundProcess.CanCreateSalesDocumentFor must be true');

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);
        // [THEN] SalesHeader."Document Type" = Enum::"Sales Document Type"::"Credit Memo"
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'SalesHeader."Document Type" must be a Credit Memo');
        // [THEN] Test if SalesHeader."Amount Including VAT" is equal to RefundHeader."Total Refunded Amount"
        RefundHeader.Get(RefundId);
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreEqual(RefundHeader."Total Refunded Amount", SalesHeader."Amount Including VAT", 'The SalesHeader."Amount Including VAT" must be equal to RefundHeader."Total Refunded Amount".');

        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure PreCaptureReturnKeepsMerchandiseCredit()
    var
        RefundHeader: Record "Shpfy Refund Header";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Shop Currency");

        VerifyReturnCreditMemo(RefundHeader, 20, 0);
    end;

    [Test]
    procedure PreCaptureReturnKeepsPresentmentCurrencyCredit()
    var
        RefundHeader: Record "Shpfy Refund Header";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Presentment Currency");

        VerifyReturnCreditMemo(RefundHeader, 30, 0);
    end;

    [Test]
    procedure AuthorizationOnlyReturnKeepsMerchandiseCredit()
    var
        RefundHeader: Record "Shpfy Refund Header";
        OrderTransaction: Record "Shpfy Order Transaction";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Shop Currency");
        OrderTransaction.SetRange("Shopify Order Id", RefundHeader."Order Id");
        OrderTransaction.SetRange(Type, "Shpfy Transaction Type"::Capture);
        OrderTransaction.DeleteAll();

        VerifyReturnCreditMemo(RefundHeader, 20, 0);
    end;

    [Test]
    procedure ZeroCashReturnAfterCaptureKeepsBalancing()
    var
        RefundHeader: Record "Shpfy Refund Header";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Shop Currency");
        RefundHeader."Created At" += 2000;
        RefundHeader.Modify();

        VerifyReturnCreditMemo(RefundHeader, 0, -20);
    end;

    [Test]
    procedure ZeroCashReturnAtSaleKeepsBalancing()
    var
        RefundHeader: Record "Shpfy Refund Header";
        OrderTransaction: Record "Shpfy Order Transaction";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Shop Currency");
        OrderTransaction.SetRange("Shopify Order Id", RefundHeader."Order Id");
        OrderTransaction.SetRange(Type, "Shpfy Transaction Type"::Capture);
        OrderTransaction.FindFirst();
        OrderTransaction.Type := "Shpfy Transaction Type"::Sale;
        OrderTransaction."Created At" := RefundHeader."Created At";
        OrderTransaction.Modify();

        VerifyReturnCreditMemo(RefundHeader, 0, -20);
    end;

    [Test]
    procedure ZeroCashReturnWithoutAuthorizationKeepsBalancing()
    var
        RefundHeader: Record "Shpfy Refund Header";
        OrderTransaction: Record "Shpfy Order Transaction";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Shop Currency");
        OrderTransaction.SetRange("Shopify Order Id", RefundHeader."Order Id");
        OrderTransaction.SetRange(Type, "Shpfy Transaction Type"::Authorization);
        OrderTransaction.DeleteAll();

        VerifyReturnCreditMemo(RefundHeader, 0, -20);
    end;

    [Test]
    procedure ZeroCashReturnWithRefundTransactionKeepsBalancing()
    var
        RefundHeader: Record "Shpfy Refund Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        Initialize();
        RefundHeader := CreatePreCaptureReturn("Shpfy Currency Handling"::"Shop Currency");
        OrderRefundsHelper.CreateRefundTransaction(
            RefundHeader."Order Id", RefundHeader."Refund Id", 20, "Shpfy Transaction Status"::Failure);

        VerifyReturnCreditMemo(RefundHeader, 0, -20);
    end;

    [Test]
    procedure UnitTestCanCreateCreditMemo()
    var
        RefundsAPI: Codeunit "Shpfy Refunds API";
        RefundId1: BigInteger;
        RefundId2: BigInteger;
        RefundId3: BigInteger;
        RefundId4: BigInteger;
    begin
        // [SCENARIO] Can create credit memo check returns
        // Non-zero refund = true
        // Linked return refund = true
        // Zero and not linked refund = false
        Initialize();

        // [GIVEN] Non-zero refund
        RefundId1 := ShopifyIds.Get('Refund').Get(5);
        // [GIVEN] Linked return refund
        RefundId2 := ShopifyIds.Get('Refund').Get(4);
        // [GIVEN] Zero and not linked refund
        RefundId3 := ShopifyIds.Get('Refund').Get(6);
        // [GIVEN] Zero refund with restock type return
        RefundId4 := ShopifyIds.Get('Refund').Get(7);

        // [WHEN] Execute VerifyRefundCanCreateCreditMemo
        RefundsAPI.VerifyRefundCanCreateCreditMemo(RefundId1);
        RefundsAPI.VerifyRefundCanCreateCreditMemo(RefundId2);
        RefundsAPI.VerifyRefundCanCreateCreditMemo(RefundId3);
        asserterror RefundsAPI.VerifyRefundCanCreateCreditMemo(RefundId4);

        // [THEN] Only RefundId3 throws an error
        LibraryAssert.ExpectedError('This refund cannot be used to create a credit memo or return order because it has already been considered during order import and reduced the quantity and amounts of the order. Only refunds with a non-zero refunded amount and related to real item returns can be used to create credit memos or return orders.');
    end;

    [Test]
    procedure UnitTestFillInRefundLineWithLocation()
    var
        RefundLine: Record "Shpfy Refund Line";
        RefundsAPI: Codeunit "Shpfy Refunds API";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        RefundId: BigInteger;
        JRefundLine: JsonObject;
        ReturnLocations: Dictionary of [BigInteger, BigInteger];
        RefundLocationId: BigInteger;
        RefundLineId: BigInteger;
    begin
        // [SCENARIO] Import refund lines with location
        Initialize();

        // [GIVEN] Refund Header
        RefundId := OrderRefundsHelper.CreateRefundHeader();
        // [GIVEN] Refund Line  response
        RefundLocationId := Any.IntegerInRange(100000, 999999);
        RefundLineId := Any.IntegerInRange(100000, 999999);
        CreateRefundLineResponse(JRefundLine, RefundLineId, RefundLocationId);

        // [WHEN] Execute RefundsAPI.FillInRefundLine
        RefundsAPI.FillInRefundLine(RefundId, JRefundLine, false, ReturnLocations);

        // [THEN] Refund Line with location is created
        LibraryAssert.IsTrue(RefundLine.Get(RefundId, RefundLineId), 'Refund line not creatred');
        LibraryAssert.AreEqual(RefundLocationId, RefundLine."Location Id", 'Refund line location not set');
    end;

    [Test]
    procedure UnitTestFillInRefundLineWithReturnLocations()
    var
        RefundLine: Record "Shpfy Refund Line";
        RefundsAPI: Codeunit "Shpfy Refunds API";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        RefundId: BigInteger;
        JRefundLine: JsonObject;
        ReturnLocations: Dictionary of [BigInteger, BigInteger];
        RefundLineId: BigInteger;
        LineItemId: BigInteger;
        ReturnLocationId: BigInteger;
    begin
        // [SCENARIO] Import refund lines with locations
        Initialize();

        // [GIVEN] Refund Header
        RefundId := OrderRefundsHelper.CreateRefundHeader();
        // [GIVEN] Refund Line  response
        RefundLineId := Any.IntegerInRange(100000, 999999);
        LineItemId := Any.IntegerInRange(100000, 999999);
        CreateRefundLineResponse(JRefundLine, RefundLineId, LineItemId, 0);
        //[GIVEN] Return Locations
        ReturnLocationId := Any.IntegerInRange(100000, 999999);
        ReturnLocations.Add(LineItemId, ReturnLocationId);

        // [WHEN] Execute RefundsAPI.FillInRefundLine
        RefundsAPI.FillInRefundLine(RefundId, JRefundLine, false, ReturnLocations);

        // [THEN] Refund Line with location is created
        LibraryAssert.IsTrue(RefundLine.Get(RefundId, RefundLineId), 'Refund line not creatred');
        LibraryAssert.AreEqual(ReturnLocationId, RefundLine."Location Id", 'Refund line location not set');
    end;

    [Test]
    procedure UnitTestCreateSalesOrderLineFromRefundWithDefaultLocation()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Shop: Record "Shpfy Shop";
        Location: Record Location;
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        OrderId, OrderLineId : BigInteger;
        ReturnId: BigInteger;
    begin
        // [SCENARIO] Create sales credit memo line from refund with default location
        Initialize();

        // [GIVEN] Location
        CreateLocation(Location);

        // [GIVEN] Shop with setup to use default return location
        Shop := InitializeTest.CreateShop();
        Shop."Return Location Priority" := Enum::"Shpfy Return Location Priority"::"Default Return Location";
        Shop."Return Location" := Location.Code;
        Shop.Modify(false);

        //[GIVEN] Processed Shopify Order
        CerateProcessedShopifyOrder(OrderId, OrderLineId);
        // [GIVEN] Shopify Return
        CreateShopifyReturn(ReturnId, OrderId);
        // [GIVEN] Refund Header
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, 156.38, Shop.Code);
        // [GIVEN] Refund line without location
        OrderRefundsHelper.CreateRefundLine(RefundId, OrderLineId, 0, "Shpfy Restock Type"::Return);

        // [WHEN] Execute create credit memo
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] Credit Memo Line with default location is created
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(Location.Code, SalesLine."Location Code", 'Sales line location not set');
    end;

    [Test]
    procedure UnitTestProcessRefundWithPresentmentCurrency()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Shop: Record "Shpfy Shop";
        Currency: Record Currency;
        CurrencyExchangeRate: Record "Currency Exchange Rate";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        LibraryERM: Codeunit "Library - ERM";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        OrderId, OrderLineId : BigInteger;
        PresentmentCurrencyCode: Code[10];
        Amount: Decimal;
        PresentmentAmount: Decimal;
    begin
        // [SCENARIO] Create sales credit memo from refund with presentment currency
        Initialize();

        // [GIVEN] Shop with setup to use presentment currency handling in order processing
        Shop := InitializeTest.CreateShop();
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Presentment Currency";
        Shop.Modify(false);
        // [GIVEN] Presentment currency
        PresentmentCurrencyCode := LibraryERM.CreateCurrencyWithRounding();
        // [GIVEN] Amount and Presentment amount
        Amount := Any.DecimalInRange(999, 2);
        Currency.Get(PresentmentCurrencyCode);
        PresentmentAmount := Round(CurrencyExchangeRate.ExchangeAmtLCYToFCY(
                WorkDate(),
                PresentmentCurrencyCode,
                Amount,
                CurrencyExchangeRate.ExchangeRate(WorkDate(), PresentmentCurrencyCode)),
            Currency."Amount Rounding Precision");
        //[GIVEN] Processed Shopify Order
        CreateProcessedShopifyOrderWithPresenmentCurrency(
            OrderId,
            OrderLineId,
            Amount,
            PresentmentCurrencyCode,
            PresentmentAmount
        );
        // [GIVEN] Refund Header with presentment currency and amount
        RefundId := OrderRefundsHelper.CreateRefundHeaderWithPresentmentCurrency(
            OrderId,
            Amount,
            Shop.Code,
            PresentmentCurrencyCode,
            PresentmentAmount);
        // [GIVEN] Refund line with presenment amount
        OrderRefundsHelper.CreateRefundLineWithPresentmentCurrency(RefundId, OrderLineId, Amount, PresentmentAmount);

        // [WHEN] Execute create credit memo
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] Sales header has presentment currency
        LibraryAssert.AreEqual(PresentmentCurrencyCode, SalesHeader."Currency Code", 'Sales header should have presentment currency.');
        // [THEN] Credit Memo Line with return location is created
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(PresentmentAmount, SalesLine.Amount, 'Sales line amount should match presenment amount.')
    end;

    [Test]
    procedure UnitTestCreateSalesCrMemoLineFromRefundWithReturnLocation()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Shop: Record "Shpfy Shop";
        Location: Record Location;
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        OrderId, OrderLineId : BigInteger;
        ReturnId: BigInteger;
        LocationId: BigInteger;
    begin
        // [SCENARIO] Create sales credit memo line from refund with return location
        Initialize();

        // [GIVEN] Shop with setup to use original return location
        Shop := InitializeTest.CreateShop();
        Shop."Return Location Priority" := Enum::"Shpfy Return Location Priority"::"Original -> Default Location";
        Shop."Return Location" := '';
        Shop.Modify(false);
        // [GIVEN] Location
        CreateLocation(Location);
        // [GIVEN] Shop Location
        LocationId := CreateShopLocation(Shop.Code, Location.Code);
        //[GIVEN] Processed Shopify Order
        CerateProcessedShopifyOrder(OrderId, OrderLineId);
        // [GIVEN] Shopify Return
        CreateShopifyReturn(ReturnId, OrderId);
        // [GIVEN] Refund Header
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, 156.38, Shop.Code);
        // [GIVEN] Refund line without location
        OrderRefundsHelper.CreateRefundLine(RefundId, OrderLineId, LocationId, "Shpfy Restock Type"::Return);

        // [WHEN] Execute create credit memo
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] Credit Memo Line with return location is created
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(Location.Code, SalesLine."Location Code", 'Sales line location not set');
    end;

    [Test]
    procedure UnitTestCreateCrMemoWithOrderLine()
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        RefundHeader: Record "Shpfy Refund Header";
        Shop: Record "Shpfy Shop";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
        ShopifyOrderNoLbl: Label 'Shopify Order No.: %1', Comment = '%1 = Order No.';
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify Refund where the item is totally refunded.
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Shopify Order No. on Doc. Line" := true;
        Shop.Modify(false);

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo";
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        // [GIVEN] The document type Refund
        // [GIVEN] The RefundId of the refund for creating the credit Memo.
        RefundId := ShopifyIds.Get('Refund').Get(1);

        // [WHEN] Execute IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo)
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo);
        // [THEN] CancreateDocument must be true
        LibraryAssert.IsTrue(CanCreateDocument, 'The result of IReturnRefundProcess.CanCreateSalesDocumentFor must be true');

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);
        // [THEN] SalesHeader."Document Type" = Enum::"Sales Document Type"::"Credit Memo"
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'SalesHeader."Document Type" must be a Credit Memo');
        // [THEN] Test if a line with order info is created
        RefundHeader.Get(RefundId);
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Description, StrSubstNo(ShopifyOrderNoLbl, RefundHeader."Shopify Order No."));
        LibraryAssert.RecordIsNotEmpty(SalesLine);
        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestCreateCrMemoFailsIfNoAccountSet()
    var
        Shop: Record "Shpfy Shop";
        SalesHeader: Record "Sales Header";
        RefundHeader: Record "Shpfy Refund Header";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";        
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
        RefundAccount: Code[20];
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify Refund where only the shipment is refunded.
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        RefundAccount := Shop."Refund Account";
        Shop."Refund Account" := '';
        Shop.Modify(false);

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo";
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        // [GIVEN] The document type Refund
        // [GIVEN] The RefundId of the refund for creating the credit Memo.
        RefundId := ShopifyIds.Get('Refund').Get(2);

        // [WHEN] Execute IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo)
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo);
        // [THEN] CancreateDocument must be true
        LibraryAssert.IsTrue(CanCreateDocument, 'The result of IReturnRefundProcess.CanCreateSalesDocumentFor must be true');

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);
        // [THEN] Sales header is empty
        LibraryAssert.AreEqual(SalesHeader."No.", '', 'SalesHeader."No." must be empty');
        RefundHeader.Get(RefundId);
        LibraryAssert.AreEqual(RefundHeader."Has Processing Error", true, 'RefundHeader."Has Processing Error" must be true');

        // Tear down
        ResetProcessOnRefund(RefundId);
        Shop."Refund Account" := RefundAccount;
        Shop.Modify(false);
    end;

    [Test]
    procedure RefundIsPutOnHoldAfterFiveFailedReleaseAttempts()
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        SalesHeader: Record "Sales Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        Refund: TestPage "Shpfy Refund";
        OrderId: BigInteger;
        OrderLineId: BigInteger;
        AttemptNo: Integer;
        LastErrorDescription: Text;
        LastErrorCallStack: Text;
    begin
        // [SCENARIO] Five failed releases put the refund on hold and preserve the last error.
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        CerateProcessedShopifyOrder(OrderId, OrderLineId);
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Auto Release Sales Orders" := true;
        Shop.Modify(false);
        RefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(OrderId, 0, 0, Shop.Code));
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";

        for AttemptNo := 1 to 5 do begin
            if AttemptNo < 5 then begin
                SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundHeader."Refund Id");
                LibraryAssert.AreEqual('', SalesHeader."No.", 'A failed release must not return a sales document.');
            end else begin
                Refund.OpenEdit();
                Refund.GoToRecord(RefundHeader);
                Refund.CreateCreditMemo.Invoke();
                Refund."Failed Attempts".AssertEquals(5);
                Refund."On Hold".AssertEquals(true);
                LibraryAssert.IsFalse(Refund.CreateCreditMemo.Enabled(), 'The fifth failure must immediately disable manual creation.');
                Refund.Close();
            end;

            RefundHeader.Get(RefundHeader."Refund Id");
            RefundHeader.TestField("Failed Attempts", AttemptNo);
            RefundHeader.TestField("On Hold", AttemptNo = 5);
            RefundHeader.CalcFields("Is Processed");
            RefundHeader.TestField("Is Processed", false);
            LibraryAssert.IsTrue(
                RefundHeader.GetLastErrorDescription().Contains('There is nothing to release'),
                'The failed attempt must retain the empty-document release error.');
        end;

        LastErrorDescription := RefundHeader.GetLastErrorDescription();
        LastErrorCallStack := RefundHeader.GetLastErrorCallStack();
        LibraryAssert.AreNotEqual('', LastErrorCallStack, 'The release error call stack must be retained.');

        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundHeader."Refund Id");

        LibraryAssert.AreEqual('', SalesHeader."No.", 'A refund on hold must not be retried.');
        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.TestField("Failed Attempts", 5);
        RefundHeader.TestField("On Hold", true);
        LibraryAssert.AreEqual(LastErrorDescription, RefundHeader.GetLastErrorDescription(), 'Skipping a held refund must preserve its last error.');
        LibraryAssert.AreEqual(LastErrorCallStack, RefundHeader.GetLastErrorCallStack(), 'Skipping a held refund must preserve its call stack.');

        RefundHeader.Delete(true);
        RestoreExchangeShopSettings(OriginalShop);
    end;

    [Test]
    procedure RefundHoldCanBeEditedFromCard()
    var
        Shop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        Refund: TestPage "Shpfy Refund";
    begin
        // [SCENARIO] Users can hold a refund and clear the hold without creating a document.
        Initialize();
        Shop := InitializeTest.CreateShop();
        RefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(ShopifyIds.Get('Order').Get(1), 0, 5, Shop.Code));
        RefundHeader."Failed Attempts" := 2;
        RefundHeader.Modify(false);

        Refund.OpenEdit();
        Refund.GoToRecord(RefundHeader);
        LibraryAssert.IsTrue(Refund."On Hold".Editable(), 'The refund card must allow editing On Hold.');
        LibraryAssert.IsFalse(Refund."Failed Attempts".Editable(), 'The failed-attempt count must be read-only.');
        Refund."On Hold".SetValue(true);
        LibraryAssert.IsFalse(Refund.CreateCreditMemo.Enabled(), 'Manual creation must be disabled while the refund is on hold.');
        Refund.Close();

        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.TestField("On Hold", true);
        RefundHeader.TestField("Failed Attempts", 2);

        Refund.OpenEdit();
        Refund.GoToRecord(RefundHeader);
        LibraryAssert.IsTrue(Refund."On Hold".Editable(), 'The refund card must allow editing On Hold.');
        LibraryAssert.IsFalse(Refund."Failed Attempts".Editable(), 'The failed-attempt count must be read-only.');
        Refund."On Hold".SetValue(false);
        Refund."Failed Attempts".AssertEquals(0);
        LibraryAssert.IsTrue(Refund.CreateCreditMemo.Enabled(), 'Clearing the hold must enable manual creation.');
        Refund.Close();

        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.TestField("On Hold", false);
        RefundHeader.TestField("Failed Attempts", 0);
        RefundHeader.CalcFields("Is Processed");
        RefundHeader.TestField("Is Processed", false);

        Refund.OpenEdit();
        Refund.GoToRecord(RefundHeader);
        Refund.CreateCreditMemo.Invoke();
        Refund."Failed Attempts".AssertEquals(0);
        Refund."Is Processed".AssertEquals(true);
        Refund.Close();
    end;

    [Test]
    procedure HeldRefundPreservesErrorAndDoesNotBlockNextRefund()
    var
        Shop: Record "Shpfy Shop";
        HeldRefund: Record "Shpfy Refund Header";
        ReadyRefund: Record "Shpfy Refund Header";
        SalesHeader: Record "Sales Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        CreateSalesDocRefund: Codeunit "Shpfy Create Sales Doc. Refund";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        ErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Held refunds are skipped; the next valid refund succeeds and resets its count.
        Initialize();
        Shop := InitializeTest.CreateShop();
        HeldRefund.Get(OrderRefundsHelper.CreateRefundHeader(ShopifyIds.Get('Order').Get(1), 0, 5, Shop.Code));
        HeldRefund."Failed Attempts" := 2;
        HeldRefund.Validate("On Hold", true);
        HeldRefund.SetLastErrorDescription('Previous processing failure');
        HeldRefund.SetLastErrorCallStack('Previous processing call stack');
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";

        LibraryAssert.IsFalse(
            ReturnRefundProcess.CanCreateSalesDocumentFor("Shpfy Source Document Type"::Refund, HeldRefund."Refund Id", ErrorInfo),
            'A refund on hold must not allow manual creation.');
        LibraryAssert.IsTrue(ErrorInfo.Message.Contains('on hold'), 'The validation message must explain the hold.');
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, HeldRefund."Refund Id");
        LibraryAssert.AreEqual('', SalesHeader."No.", 'Automatic creation must skip a refund on hold.');

        CreateSalesDocRefund.SetSource(HeldRefund."Refund Id");
        CreateSalesDocRefund.Run();
        SalesHeader := CreateSalesDocRefund.GetSalesHeader();
        LibraryAssert.AreEqual('', SalesHeader."No.", 'The document creator must also respect the hold.');
        HeldRefund.Get(HeldRefund."Refund Id");
        HeldRefund.TestField("On Hold", true);
        HeldRefund.TestField("Failed Attempts", 2);
        HeldRefund.TestField("Has Processing Error", true);
        HeldRefund.CalcFields("Is Processed");
        HeldRefund.TestField("Is Processed", false);
        LibraryAssert.AreEqual('Previous processing failure', HeldRefund.GetLastErrorDescription(), 'Skipping must preserve the last error.');
        LibraryAssert.AreEqual('Previous processing call stack', HeldRefund.GetLastErrorCallStack(), 'Skipping must preserve the call stack.');

        ReadyRefund.Get(OrderRefundsHelper.CreateRefundHeader(ShopifyIds.Get('Order').Get(1), 0, 5, Shop.Code));
        ReadyRefund."Failed Attempts" := 3;
        ReadyRefund.SetLastErrorDescription('Previous processing failure');
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, ReadyRefund."Refund Id");

        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The next valid refund must still create a sales document.');
        ReadyRefund.Get(ReadyRefund."Refund Id");
        ReadyRefund.TestField("Failed Attempts", 0);
        ReadyRefund.TestField("Has Processing Error", false);
        ReadyRefund.CalcFields("Is Processed");
        ReadyRefund.TestField("Is Processed", true);
        HeldRefund.Delete(true);
    end;

    [Test]
    [HandlerFunctions('ReturnRefundHttpHandler')]
    procedure RefundSyncPreservesHoldAndFailedAttempts()
    var
        RefundHeader: Record "Shpfy Refund Header";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        RefundsAPI: Codeunit "Shpfy Refunds API";
        JRefund: JsonObject;
        JRefunds: JsonArray;
        AccessToken: SecretText;
        RefundId: BigInteger;
        UpdatedAt: DateTime;
        ImportNo: Integer;
        ExpectedFailedAttempts: Integer;
        ExpectedOnHold: Boolean;
    begin
        // [SCENARIO] Import initializes processing state; later syncs preserve it and the last error.
        Initialize();
        HttpShop := InitializeTest.CreateShop();
        AccessToken := Any.AlphabeticText(20);
        InitializeTest.RegisterAccessTokenForShop(HttpShop.GetStoreName(), AccessToken);
        CommunicationMgt.SetShop(HttpShop);
        RefundId := Any.IntegerInRange(10000000, 99999999);
        UpdatedAt := CreateDateTime(Today(), 120000T);

        for ImportNo := 1 to 3 do begin
            if ImportNo > 1 then begin
                ExpectedOnHold := ImportNo = 3;
                ExpectedFailedAttempts := 2;
                if ExpectedOnHold then
                    ExpectedFailedAttempts := 5;
                RefundHeader.Get(RefundId);
                RefundHeader.Validate("On Hold", ExpectedOnHold);
                RefundHeader."Failed Attempts" := ExpectedFailedAttempts;
                RefundHeader.SetLastErrorDescription('Previous processing failure');
            end;

            Clear(JRefund);
            Clear(JRefunds);
            JRefund.Add('legacyResourceId', RefundId);
            JRefund.Add('updatedAt', UpdatedAt);
            JRefunds.Add(JRefund);
            HttpResponses.Enqueue(StrSubstNo(RefundHeaderResponseTok, ShopifyIds.Get('Order').Get(1), Format(UpdatedAt, 0, 9)));
            HttpResponses.Enqueue('{"data":{"refund":{"refundLineItems":{"nodes":[],"pageInfo":{"hasNextPage":false}}}}}');
            HttpResponses.Enqueue('{"data":{"refund":{"refundShippingLines":{"nodes":[],"pageInfo":{"hasNextPage":false}}}}}');

            Clear(RefundsAPI);
            RefundsAPI.GetRefunds(JRefunds);

            HttpResponses.AssertEmpty();
            RefundHeader.Get(RefundId);
            RefundHeader.TestField("Updated At", UpdatedAt);
            RefundHeader.TestField("On Hold", ExpectedOnHold);
            RefundHeader.TestField("Failed Attempts", ExpectedFailedAttempts);
            if ImportNo > 1 then
                LibraryAssert.AreEqual('Previous processing failure', RefundHeader.GetLastErrorDescription(), 'Synchronization must preserve the processing error.');
            UpdatedAt += 1000;
        end;

        RefundHeader.Delete(true);
    end;

    [Test]
    procedure RefundsOnHoldCueCountsOnlyUnprocessedHolds()
    var
        Shop: Record "Shpfy Shop";
        TempCue: Record "Shpfy Cue" temporary;
        RefundHeader: Record "Shpfy Refund Header";
        DocLink: Record "Shpfy Doc. Link To Doc.";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        RefundIds: List of [BigInteger];
        RefundId: BigInteger;
        RefundNo: Integer;
        InitialCount: Integer;
    begin
        // [SCENARIO] The cue includes manual and automatic holds, but not processed or unheld refunds.
        Initialize();
        Shop := InitializeTest.CreateShop();
        TempCue.CalcFields("Refunds on Hold");
        InitialCount := TempCue."Refunds on Hold";

        for RefundNo := 1 to 4 do begin
            RefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(ShopifyIds.Get('Order').Get(1), 0, 5, Shop.Code));
            RefundIds.Add(RefundHeader."Refund Id");
            RefundHeader.Validate("On Hold", RefundNo <> 4);
            if RefundNo = 2 then
                RefundHeader."Failed Attempts" := 5;
            RefundHeader.Modify(false);
            if RefundNo = 3 then begin
                DocLink."Shopify Document Type" := "Shpfy Shop Document Type"::"Shopify Shop Refund";
                DocLink."Shopify Document Id" := RefundHeader."Refund Id";
                DocLink."Document Type" := "Shpfy Document Type"::"Sales Credit Memo";
                DocLink."Document No." := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(DocLink."Document No."));
                DocLink.Insert();
            end;
        end;

        TempCue.CalcFields("Refunds on Hold");

        LibraryAssert.AreEqual(InitialCount + 2, TempCue."Refunds on Hold", 'Only the unprocessed manual and automatic holds must be counted.');
        DocLink.Delete();
        foreach RefundId in RefundIds do begin
            RefundHeader.Get(RefundId);
            RefundHeader.Delete(true);
        end;
    end;

    [Test]
    procedure ProcessOrdersSkipsRefundsOfOtherShops()
    var
        Shop: Record "Shpfy Shop";
        OtherShop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        ProcessOrders: Codeunit "Shpfy Process Orders";
    begin
        // [SCENARIO] Processing one shop does not touch refunds that belong to another shop.
        Initialize();
        Shop := InitializeTest.CreateShop();
        RefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(ShopifyIds.Get('Order').Get(1), 0, 5, Shop.Code));
        OtherShop := Shop;
        OtherShop.Code := 'OTHER-SHOP';
        OtherShop."Return and Refund Process" := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";

        ProcessOrders.Run(OtherShop);

        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.CalcFields("Is Processed");
        RefundHeader.TestField("Is Processed", false);
        RefundHeader.TestField("Failed Attempts", 0);
        RefundHeader.Delete(true);
    end;

    [Test]
    procedure UnitTestMissingShopDoesNotBlockCrMemo()
    begin
        VerifyMissingShopDoesNotBlockRefund("Sales Document Type"::"Credit Memo");
    end;

    [Test]
    procedure UnitTestMissingShopDoesNotBlockReturnOrder()
    begin
        VerifyMissingShopDoesNotBlockRefund("Sales Document Type"::"Return Order");
    end;

    [Test]
    procedure UnitTestCreateReturnOrder()
    var
        SalesHeader: Record "Sales Header";
        Shop: Record "Shpfy Shop";
        RefundId: BigInteger;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        CanCreateDocument: Boolean;
        ErrorInfo: ErrorInfo;
    begin
        // [SCENARIO] Create a Return Order from a Shopify Refund where only the shipment is refunded.
        Initialize();

        // [GIVEN] Shop configured to process returns as Return Order
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Return Order";
        Shop.Modify(false);

        // [GIVEN] Set the process of the document: "Auto Create Credit Memo";
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        // [GIVEN] The document type Refund
        // [GIVEN] The RefundId of the refund for creating the Return Order.
        RefundId := ShopifyIds.Get('Refund').Get(2);

        // [WHEN] Execute IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo)
        CanCreateDocument := IReturnRefundProcess.CanCreateSalesDocumentFor(Enum::"Shpfy Source Document Type"::Refund, RefundId, errorInfo);
        // [THEN] CanCreateDocument must be true
        LibraryAssert.IsTrue(CanCreateDocument, 'The result of IReturnRefundProcess.CanCreateSalesDocumentFor must be true');

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);
        // [THEN] SalesHeader."Document Type" = Enum::"Sales Document Type"::"Return Order"
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Return Order", SalesHeader."Document Type", 'SalesHeader."Document Type" must be a Return Order');
        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure UnitTestUpgradeProcessReturnsAsPreservesValidSettings()
    var
        FirstUnconfiguredShop: Record "Shpfy Shop";
        SecondUnconfiguredShop: Record "Shpfy Shop";
        CreditMemoShop: Record "Shpfy Shop";
        ReturnOrderShop: Record "Shpfy Shop";
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        // [SCENARIO] Upgrade all unconfigured shops without changing valid return settings.
        Any.SetDefaultSeed();
        DeleteProcessReturnsAsUpgradeTag();
        FirstUnconfiguredShop := CreateShopForReturnsUpgrade("Sales Document Type"::Quote);
        SecondUnconfiguredShop := CreateShopForReturnsUpgrade("Sales Document Type"::Quote);
        CreditMemoShop := CreateShopForReturnsUpgrade("Sales Document Type"::"Credit Memo");
        ReturnOrderShop := CreateShopForReturnsUpgrade("Sales Document Type"::"Return Order");

        UpgradeMgt.ProcessReturnsAsUpgrade();

        FirstUnconfiguredShop.Get(FirstUnconfiguredShop.Code);
        SecondUnconfiguredShop.Get(SecondUnconfiguredShop.Code);
        CreditMemoShop.Get(CreditMemoShop.Code);
        ReturnOrderShop.Get(ReturnOrderShop.Code);
        LibraryAssert.AreEqual("Sales Document Type"::"Credit Memo", FirstUnconfiguredShop."Process Returns As", 'The first unconfigured shop must process returns as credit memos.');
        LibraryAssert.AreEqual("Sales Document Type"::"Credit Memo", SecondUnconfiguredShop."Process Returns As", 'The second unconfigured shop must process returns as credit memos.');
        LibraryAssert.AreEqual("Sales Document Type"::"Credit Memo", CreditMemoShop."Process Returns As", 'An existing credit memo setting must be preserved.');
        LibraryAssert.AreEqual("Sales Document Type"::"Return Order", ReturnOrderShop."Process Returns As", 'An existing return order setting must be preserved.');
        LibraryAssert.IsTrue(UpgradeTag.HasUpgradeTag(UpgradeMgt.GetProcessReturnsAsUpgradeTag()), 'The migration must record its upgrade tag.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure UnitTestUpgradeProcessReturnsAsRunsOnce()
    var
        Shop: Record "Shpfy Shop";
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
    begin
        // [SCENARIO] The return-setting migration does not run again after its tag is set.
        Any.SetDefaultSeed();
        DeleteProcessReturnsAsUpgradeTag();
        Shop := CreateShopForReturnsUpgrade("Sales Document Type"::Quote);
        UpgradeMgt.ProcessReturnsAsUpgrade();

        Shop.Get(Shop.Code);
        Shop."Process Returns As" := "Sales Document Type"::Quote;
        Shop.Modify(false);
        UpgradeMgt.ProcessReturnsAsUpgrade();

        Shop.Get(Shop.Code);
        LibraryAssert.AreEqual("Sales Document Type"::Quote, Shop."Process Returns As", 'A completed migration must not run again.');
    end;

    [Test]
    procedure UnitTestConsiderRefundsSubtractsTaxFromTotalAmount()
    var
        OrderHeader: Record "Shpfy Order Header";
        Shop: Record "Shpfy Shop";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderId: BigInteger;
        OrderLineId: BigInteger;
        RefundId: BigInteger;
        SubtotalAmount: Decimal;
        VATAmount: Decimal;
        RefundSubtotalAmount: Decimal;
        RefundTaxAmount: Decimal;
    begin
        // [SCENARIO] Total Amount is correctly reduced by both subtotal and tax when processing refunds.
        Initialize();

        // [GIVEN] Amounts for an order with tax
        SubtotalAmount := 1200;
        VATAmount := 300;
        RefundSubtotalAmount := 1000;
        RefundTaxAmount := 250;

        // [GIVEN] A processed Shopify order with Total Amount = Subtotal + VAT
        CreateProcessedShopifyOrderWithVAT(OrderId, OrderLineId, SubtotalAmount, VATAmount);

        // [GIVEN] Shop with "Return and Refund Process" set to "Import Only"
        Shop := InitializeTest.CreateShop();
        Shop."Return and Refund Process" := "Shpfy ReturnRefund ProcessType"::"Import Only";
        Shop.Modify(false);

        // [GIVEN] A refund with both subtotal and tax amounts
        OrderRefundsHelper.SetDefaultSeed();
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, 0, RefundSubtotalAmount + RefundTaxAmount, Shop.Code);
        OrderRefundsHelper.CreateRefundLineWithTaxAmount(RefundId, OrderLineId, RefundSubtotalAmount, RefundTaxAmount);

        // [WHEN] ConsiderRefundsInQuantityAndAmounts is executed
        OrderHeader.Get(OrderId);
        ImportOrder.SetShop(Shop.Code);
        ImportOrder.ConsiderRefundsInQuantityAndAmounts(OrderHeader);

        // [THEN] Total Amount = original total - (refund subtotal + refund tax)
        LibraryAssert.AreEqual(SubtotalAmount + VATAmount - RefundSubtotalAmount - RefundTaxAmount, OrderHeader."Total Amount", 'Total Amount must be reduced by refund subtotal and tax.');
        // [THEN] Presentment Total Amount is also correctly reduced
        LibraryAssert.AreEqual(SubtotalAmount + VATAmount - RefundSubtotalAmount - RefundTaxAmount, OrderHeader."Presentment Total Amount", 'Presentment Total Amount must be reduced by refund subtotal and tax.');
        // [THEN] VAT Amount is reduced by refund tax
        LibraryAssert.AreEqual(VATAmount - RefundTaxAmount, OrderHeader."VAT Amount", 'VAT Amount must be reduced by refund tax.');
        // [THEN] Subtotal Amount is reduced by refund subtotal
        LibraryAssert.AreEqual(SubtotalAmount - RefundSubtotalAmount, OrderHeader."Subtotal Amount", 'Subtotal Amount must be reduced by refund subtotal.');
    end;

    [Test]
    procedure UnitTestConsiderRefundsReducesLineDiscountForRefundedQuantity()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderLine: Record "Shpfy Order Line";
        Shop: Record "Shpfy Shop";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderId: BigInteger;
        OrderLineId: BigInteger;
        RefundId: BigInteger;
        UnitPrice: Decimal;
        PresentmentUnitPrice: Decimal;
        OriginalQuantity: Integer;
        OriginalDiscount: Decimal;
        PresentmentOriginalDiscount: Decimal;
        RefundQuantity: Integer;
        RefundSubtotal: Decimal;
        PresentmentRefundSubtotal: Decimal;
        ExpectedDiscount: Decimal;
        ExpectedPresentmentDiscount: Decimal;
    begin
        // [SCENARIO] When a refund removes part of a line's quantity, the line's discount amount is reduced by
        // the discount that was allocated to the removed quantity, so the remaining quantity is not over-discounted.
        Initialize();

        // [GIVEN] A line with shop unit price 48, quantity 2 and a 20% order-level discount of 19.20 (per unit 9.60)
        UnitPrice := 48;
        OriginalQuantity := 2;
        OriginalDiscount := 19.2;
        // [GIVEN] Distinct presentment values: unit price 60, discount 24.00 (20% of 120, per unit 12.00)
        PresentmentUnitPrice := 60;
        PresentmentOriginalDiscount := 24;
        // [GIVEN] A refund that removes one unit; discounted subtotals are 38.40 shop / 48.00 presentment
        RefundQuantity := 1;
        RefundSubtotal := 38.4;
        PresentmentRefundSubtotal := 48;
        // [GIVEN] The remaining unit must keep only its share of the discount: 9.60 shop / 12.00 presentment
        ExpectedDiscount := 9.6;
        ExpectedPresentmentDiscount := 12;

        // [GIVEN] A processed Shopify order with that discounted line
        CreateProcessedShopifyOrderWithDiscountedLine(OrderId, OrderLineId, UnitPrice, PresentmentUnitPrice, OriginalQuantity, OriginalDiscount, PresentmentOriginalDiscount);

        // [GIVEN] Shop with "Return and Refund Process" set to "Import Only"
        Shop := InitializeTest.CreateShop();
        Shop."Return and Refund Process" := "Shpfy ReturnRefund ProcessType"::"Import Only";
        Shop.Modify(false);

        // [GIVEN] A zero-amount (order edit) refund that removes one unit but keeps its discounted subtotal
        OrderRefundsHelper.SetDefaultSeed();
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, 0, 0, Shop.Code);
        OrderRefundsHelper.CreateRefundLineWithoutCreditMemo(RefundId, OrderLineId, RefundQuantity, UnitPrice, PresentmentUnitPrice, RefundSubtotal, PresentmentRefundSubtotal);

        // [WHEN] ConsiderRefundsInQuantityAndAmounts is executed
        OrderHeader.Get(OrderId);
        ImportOrder.SetShop(Shop.Code);
        ImportOrder.ConsiderRefundsInQuantityAndAmounts(OrderHeader);

        // [THEN] The line quantity is reduced by the refunded quantity
        OrderLine.Get(OrderId, OrderLineId);
        LibraryAssert.AreEqual(OriginalQuantity - RefundQuantity, OrderLine.Quantity, 'Quantity must be reduced by the refunded quantity.');
        // [THEN] The shop and presentment discounts are each reduced to the remaining quantity's share
        LibraryAssert.AreEqual(ExpectedDiscount, OrderLine."Discount Amount", 'Discount Amount must be reduced by the refunded quantity''s discount.');
        LibraryAssert.AreEqual(ExpectedPresentmentDiscount, OrderLine."Presentment Discount Amount", 'Presentment Discount Amount must be reduced by the refunded quantity''s presentment discount.');
    end;

    [Test]
    procedure UnitTestConsiderRefundsAggregatesMultipleRefundLinesForLineDiscount()
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderLine: Record "Shpfy Order Line";
        Shop: Record "Shpfy Shop";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        ImportOrder: Codeunit "Shpfy Import Order";
        OrderId: BigInteger;
        OrderLineId: BigInteger;
        RefundId: BigInteger;
        UnitPrice: Decimal;
        PresentmentUnitPrice: Decimal;
    begin
        // [SCENARIO] Multiple refund lines against the same order line are aggregated (CalcSums) so the line discount
        // is reduced by the combined discount of all refunded quantities, not just a single refund line.
        Initialize();

        // [GIVEN] A line with shop unit price 48, quantity 5 and a 20% discount of 48.00 (per unit 9.60)
        // [GIVEN] Distinct presentment values: unit price 60, discount 60.00 (per unit 12.00)
        UnitPrice := 48;
        PresentmentUnitPrice := 60;
        CreateProcessedShopifyOrderWithDiscountedLine(OrderId, OrderLineId, UnitPrice, PresentmentUnitPrice, 5, 48, 60);

        // [GIVEN] Shop with "Return and Refund Process" set to "Import Only"
        Shop := InitializeTest.CreateShop();
        Shop."Return and Refund Process" := "Shpfy ReturnRefund ProcessType"::"Import Only";
        Shop.Modify(false);

        // [GIVEN] Two refund lines on the same order line: one removes 1 unit, the other removes 2 units
        OrderRefundsHelper.SetDefaultSeed();
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, 0, 0, Shop.Code);
        OrderRefundsHelper.CreateRefundLineWithoutCreditMemo(RefundId, OrderLineId, 1, UnitPrice, PresentmentUnitPrice, 38.4, 48);
        OrderRefundsHelper.CreateRefundLineWithoutCreditMemo(RefundId, OrderLineId, 2, UnitPrice, PresentmentUnitPrice, 76.8, 96);

        // [WHEN] ConsiderRefundsInQuantityAndAmounts is executed
        OrderHeader.Get(OrderId);
        ImportOrder.SetShop(Shop.Code);
        ImportOrder.ConsiderRefundsInQuantityAndAmounts(OrderHeader);

        // [THEN] The 3 refunded units are removed, leaving quantity 2
        OrderLine.Get(OrderId, OrderLineId);
        LibraryAssert.AreEqual(2, OrderLine.Quantity, 'Quantity must be reduced by the combined refunded quantity.');
        // [THEN] The discount is reduced by the combined discount of the 3 refunded units: 28.80 shop / 36.00 presentment
        LibraryAssert.AreEqual(19.2, OrderLine."Discount Amount", 'Discount Amount must be reduced by the combined refunded discount.');
        LibraryAssert.AreEqual(24, OrderLine."Presentment Discount Amount", 'Presentment Discount Amount must be reduced by the combined refunded presentment discount.');
    end;

    [Test]
    procedure UnitTestCreateCrMemoFromRefundWithExchangeItem()
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        RefundHeader: Record "Shpfy Refund Header";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OrderId: BigInteger;
        OriginalOrderLineId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        ReturnId: BigInteger;
        RefundId: BigInteger;
        OriginalAmount: Decimal;
        ExchangeAmount: Decimal;
        RefundTotal: Decimal;
        ItemSalesLineCount: Integer;
        RefundAccountLineCount: Integer;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify refund that originates from a return with an exchange item.
        // [SCENARIO] The original item (returned) yields a positive-qty sales line; the exchange item (kept by customer)
        // [SCENARIO] yields a negative-qty sales line that offsets the credit memo total so it matches the Shopify refund
        // [SCENARIO] total without an extra balancing G/L Refund Account line.
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);

        OriginalAmount := 1893;
        ExchangeAmount := 365;
        RefundTotal := OriginalAmount - ExchangeAmount; // 1,528

        // [GIVEN] A processed Shopify order with two lines: an original item and an exchange item flagged Is Exchange Item.
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Total Amount" := OriginalAmount; // BC sales invoice value (exchange item excluded)
        OrderHeader."Subtotal Amount" := OriginalAmount;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Presentment Total Amount" := OriginalAmount;
        OrderHeader."Presentment Subtotal Amount" := OriginalAmount;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        OrderHeader.Modify(false);
        OriginalOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), OriginalAmount);
        ExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), ExchangeAmount);
        OrderRefundsHelper.MarkOrderLineAsExchangeItem(OrderId, ExchangeOrderLineId);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);

        // [GIVEN] A return for the original item plus an exchange item, and a refund whose total reflects the net refund.
        ReturnId := OrderRefundsHelper.CreateReturn(OrderId);
        OrderRefundsHelper.CreateReturnLine(ReturnId, OriginalOrderLineId, 'DEFECTIVE');
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, RefundTotal, Shop.Code);
        OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundId, OriginalOrderLineId, 1, OriginalAmount);
        OrderRefundsHelper.CreateExchangeRefundLine(RefundId, ExchangeOrderLineId, 1, ExchangeAmount);

        // [WHEN] CreateSalesDocument is invoked through the Auto Create Credit Memo process.
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] A Credit Memo was created.
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'Sales Header must be a Credit Memo.');

        // [THEN] The credit memo amount equals RefundHeader.Total Refunded Amount.
        RefundHeader.Get(RefundId);
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreNearlyEqual(RefundHeader."Total Refunded Amount", SalesHeader."Amount Including VAT", 0.5, 'Credit memo Amount Including VAT must equal RefundHeader."Total Refunded Amount" (no balancing G/L line should be needed).');

        // [THEN] No Sales Line of Type::"G/L Account" was added pointing at the Refund Account.
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.SetRange("No.", Shop."Refund Account");
        RefundAccountLineCount := SalesLine.Count();
        LibraryAssert.AreEqual(0, RefundAccountLineCount, 'No Sales Line of Type G/L Account pointing at Shop."Refund Account" must be created.');

        // [THEN] The credit memo contains two Type::Item lines (the original positive line and the exchange negative line).
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        ItemSalesLineCount := SalesLine.Count();
        LibraryAssert.AreEqual(2, ItemSalesLineCount, 'Credit memo must contain exactly two Type::Item lines (returned item +qty, exchange item -qty).');

        // [THEN] One item line carries a positive quantity, one a negative quantity, summing to the net refund.
        SalesLine.SetFilter(Quantity, '>%1', 0);
        LibraryAssert.IsFalse(SalesLine.IsEmpty(), 'Credit memo must contain a positive-qty Type::Item line for the returned item.');
        SalesLine.SetFilter(Quantity, '<%1', 0);
        LibraryAssert.IsFalse(SalesLine.IsEmpty(), 'Credit memo must contain a negative-qty Type::Item line for the exchange item.');

        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestCreateCrMemoFromRefundWithMoreExpensiveExchangeItem()
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        RefundHeader: Record "Shpfy Refund Header";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OrderId: BigInteger;
        OriginalOrderLineId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        ReturnId: BigInteger;
        RefundId: BigInteger;
        OriginalAmount: Decimal;
        ExchangeAmount: Decimal;
        RefundTotal: Decimal;
        ItemSalesLineCount: Integer;
        RefundAccountLineCount: Integer;
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] Create a Credit Memo from a Shopify refund whose return exchanges the returned item for a MORE expensive one.
        // [SCENARIO] Shopify floors Total Refunded Amount at 0 (the customer pays the difference), so the returned item (+qty) and
        // [SCENARIO] the exchange item (-qty) net to a negative credit memo total. No balancing G/L Refund Account line must be
        // [SCENARIO] added to force the total back up to the (zero) refund amount.
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);

        OriginalAmount := 100; // returned item
        ExchangeAmount := 250; // kept exchange item, more expensive
        RefundTotal := 0; // Shopify refunds nothing; the customer pays the 150 difference

        // [GIVEN] A processed Shopify order with the original item and an exchange item flagged Is Exchange Item.
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Total Amount" := OriginalAmount;
        OrderHeader."Subtotal Amount" := OriginalAmount;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Presentment Total Amount" := OriginalAmount;
        OrderHeader."Presentment Subtotal Amount" := OriginalAmount;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        OrderHeader.Modify(false);
        OriginalOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), OriginalAmount);
        ExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), ExchangeAmount);
        OrderRefundsHelper.MarkOrderLineAsExchangeItem(OrderId, ExchangeOrderLineId);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);

        // [GIVEN] A return for the original item and a refund whose total is 0 (kept item is more expensive).
        ReturnId := OrderRefundsHelper.CreateReturn(OrderId);
        OrderRefundsHelper.CreateReturnLine(ReturnId, OriginalOrderLineId, 'DEFECTIVE');
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, RefundTotal, Shop.Code);
        OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundId, OriginalOrderLineId, 1, OriginalAmount);
        OrderRefundsHelper.CreateExchangeRefundLine(RefundId, ExchangeOrderLineId, 1, ExchangeAmount);

        // [WHEN] CreateSalesDocument is invoked through the Auto Create Credit Memo process.
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] A Credit Memo was created.
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'Sales Header must be a Credit Memo.');

        // [THEN] No Sales Line of Type::"G/L Account" pointing at the Refund Account was added.
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.SetRange("No.", Shop."Refund Account");
        RefundAccountLineCount := SalesLine.Count();
        LibraryAssert.AreEqual(0, RefundAccountLineCount, 'No balancing G/L Refund Account line must be created when the exchange item is more expensive.');

        // [THEN] The credit memo contains exactly two Type::Item lines (returned +qty, exchange -qty).
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        ItemSalesLineCount := SalesLine.Count();
        LibraryAssert.AreEqual(2, ItemSalesLineCount, 'Credit memo must contain exactly two Type::Item lines (returned +qty, exchange -qty).');

        // [THEN] The credit memo total equals the net of the item lines (returned - exchange), not the floored refund amount.
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreNearlyEqual(OriginalAmount - ExchangeAmount, SalesHeader."Amount Including VAT", 0.5, 'Credit memo total must equal returned minus exchange amount (negative), with no balancing line.');

        // [THEN] Precondition sanity: Shopify Total Refunded Amount is 0 for this scenario.
        RefundHeader.Get(RefundId);
        LibraryAssert.AreEqual(0, RefundHeader."Total Refunded Amount", 'Total Refunded Amount must be 0 for a more-expensive-exchange refund.');

        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestExchangeCreditMemoCarriesShopifyOrderIdentifiers()
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OrderId: BigInteger;
        OriginalOrderLineId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        ReturnId: BigInteger;
        RefundId: BigInteger;
        OriginalAmount: Decimal;
        ExchangeAmount: Decimal;
        ShopifyOrderNo: Code[50];
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] A credit memo created from a return-with-exchange refund carries the Shopify order identifiers on the
        // [SCENARIO] header and on the exchange-item line, so the invoice moved out of it stays linked to the Shopify order.
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);

        OriginalAmount := 200;
        ExchangeAmount := 50;
        ShopifyOrderNo := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(ShopifyOrderNo));

        // [GIVEN] A processed Shopify order (with a Shopify order number) with an original item and an exchange item.
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Shopify Order No." := ShopifyOrderNo;
        OrderHeader."Total Amount" := OriginalAmount;
        OrderHeader."Subtotal Amount" := OriginalAmount;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Presentment Total Amount" := OriginalAmount;
        OrderHeader."Presentment Subtotal Amount" := OriginalAmount;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        OrderHeader.Modify(false);
        OriginalOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), OriginalAmount);
        ExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), ExchangeAmount);
        OrderRefundsHelper.MarkOrderLineAsExchangeItem(OrderId, ExchangeOrderLineId);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);

        // [GIVEN] A return for the original item and a refund with a returned line and an exchange line.
        ReturnId := OrderRefundsHelper.CreateReturn(OrderId);
        OrderRefundsHelper.CreateReturnLine(ReturnId, OriginalOrderLineId, 'DEFECTIVE');
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, OriginalAmount - ExchangeAmount, Shop.Code);
        OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundId, OriginalOrderLineId, 1, OriginalAmount);
        OrderRefundsHelper.CreateExchangeRefundLine(RefundId, ExchangeOrderLineId, 1, ExchangeAmount);

        // [WHEN] The credit memo is created through the Auto Create Credit Memo process.
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] The credit memo header carries the Shopify order identifiers.
        LibraryAssert.AreEqual(OrderHeader."Shopify Order Id", SalesHeader."Shpfy Order Id", 'Credit memo header must carry the Shopify Order Id.');
        LibraryAssert.AreEqual(ShopifyOrderNo, SalesHeader."Shpfy Order No.", 'Credit memo header must carry the Shopify Order No.');

        // [THEN] The exchange-item line (negative quantity) carries the Shopify order line identifiers.
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.SetFilter(Quantity, '<%1', 0);
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The exchange item must be a negative-qty item line.');
        LibraryAssert.AreEqual(ExchangeOrderLineId, SalesLine."Shpfy Order Line Id", 'Exchange line must carry the Shopify Order Line Id.');
        LibraryAssert.AreEqual(ShopifyOrderNo, SalesLine."Shpfy Order No.", 'Exchange line must carry the Shopify Order No.');

        // [THEN] The returned-item line (positive quantity) stays a pure credit line without order-line identifiers.
        SalesLine.SetRange(Quantity);
        SalesLine.SetFilter(Quantity, '>%1', 0);
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The returned item must be a positive-qty item line.');
        LibraryAssert.IsTrue(SalesLine."Shpfy Order Line Id" = 0, 'Returned line must not carry a Shopify Order Line Id.');

        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestExchangeInvoiceFromCreditMemoKeepsShopifyLink()
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        CreditMemoHeader: Record "Sales Header";
        InvoiceHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        ReleaseSalesDocument: Codeunit "Release Sales Document";
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OrderId: BigInteger;
        OriginalOrderLineId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        ReturnId: BigInteger;
        RefundId: BigInteger;
        OriginalAmount: Decimal;
        ExchangeAmount: Decimal;
        ShopifyOrderNo: Code[50];
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] Moving the negative exchange-item line out of the refund credit memo produces a sales invoice that keeps
        // [SCENARIO] the Shopify order identifiers and is linked back to the originating Shopify order (Linked Documents).
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);

        OriginalAmount := 200;
        ExchangeAmount := 50;
        ShopifyOrderNo := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(ShopifyOrderNo));

        // [GIVEN] A processed Shopify order and an exchange refund turned into a credit memo.
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Shopify Order No." := ShopifyOrderNo;
        OrderHeader."Total Amount" := OriginalAmount;
        OrderHeader."Subtotal Amount" := OriginalAmount;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Presentment Total Amount" := OriginalAmount;
        OrderHeader."Presentment Subtotal Amount" := OriginalAmount;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        OrderHeader.Modify(false);
        OriginalOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), OriginalAmount);
        ExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), ExchangeAmount);
        OrderRefundsHelper.MarkOrderLineAsExchangeItem(OrderId, ExchangeOrderLineId);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);
        ReturnId := OrderRefundsHelper.CreateReturn(OrderId);
        OrderRefundsHelper.CreateReturnLine(ReturnId, OriginalOrderLineId, 'DEFECTIVE');
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, OriginalAmount - ExchangeAmount, Shop.Code);
        OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundId, OriginalOrderLineId, 1, OriginalAmount);
        OrderRefundsHelper.CreateExchangeRefundLine(RefundId, ExchangeOrderLineId, 1, ExchangeAmount);
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        CreditMemoHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [GIVEN] The credit memo is reopened so its negative line can be moved.
        ReleaseSalesDocument.Reopen(CreditMemoHeader);

        // [WHEN] The negative exchange line is moved to a new sales invoice (Move Negative Lines).
        CopyDocumentMgt.SetProperties(true, false, true, true, true, false, false);
        InvoiceHeader."Document Type" := InvoiceHeader."Document Type"::Invoice;
        CopyDocumentMgt.CopySalesDoc(Enum::"Sales Document Type From"::"Credit Memo", CreditMemoHeader."No.", InvoiceHeader);
        InvoiceHeader.Get(InvoiceHeader."Document Type"::Invoice, InvoiceHeader."No.");

        // [THEN] The created invoice keeps the Shopify order identifiers on the header.
        LibraryAssert.AreEqual(OrderHeader."Shopify Order Id", InvoiceHeader."Shpfy Order Id", 'Exchange invoice header must keep the Shopify Order Id.');
        LibraryAssert.AreEqual(ShopifyOrderNo, InvoiceHeader."Shpfy Order No.", 'Exchange invoice header must keep the Shopify Order No.');

        // [THEN] The exchange item line on the invoice keeps the Shopify order line identifiers.
        SalesLine.SetRange("Document Type", InvoiceHeader."Document Type");
        SalesLine.SetRange("Document No.", InvoiceHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The moved exchange item must be an item line on the invoice.');
        LibraryAssert.AreEqual(ExchangeOrderLineId, SalesLine."Shpfy Order Line Id", 'Exchange invoice line must keep the Shopify Order Line Id.');

        // [THEN] The invoice is linked to the Shopify order (visible in the order's Linked Documents).
        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Order");
        DocLinkToBCDoc.SetRange("Shopify Document Id", OrderHeader."Shopify Order Id");
        DocLinkToBCDoc.SetRange("Document Type", "Shpfy Document Type"::"Sales Invoice");
        DocLinkToBCDoc.SetRange("Document No.", InvoiceHeader."No.");
        LibraryAssert.IsFalse(DocLinkToBCDoc.IsEmpty(), 'The exchange invoice must be linked to the Shopify order.');

        // Tear down
        ResetProcessOnRefund(RefundId);
    end;

    [Test]
    procedure UnitTestAutoMoveExchangeToInvoiceBeforeRelease()
    begin
        VerifyAutomaticExchangeMovement("Shpfy Move Negative Lines To"::"Sales Invoice", true);
    end;

    [Test]
    procedure UnitTestAutoMoveExchangeToInvoiceWithoutRelease()
    begin
        VerifyAutomaticExchangeMovement("Shpfy Move Negative Lines To"::"Sales Invoice", false);
    end;

    [Test]
    procedure UnitTestAutoMoveExchangeToOrderBeforeRelease()
    begin
        VerifyAutomaticExchangeMovement("Shpfy Move Negative Lines To"::"Sales Order", true);
    end;

    [Test]
    procedure UnitTestAutoMoveExchangeToOrderWithoutRelease()
    begin
        VerifyAutomaticExchangeMovement("Shpfy Move Negative Lines To"::"Sales Order", false);
    end;

    [Test]
    procedure UnitTestReturnExchangeIsNotMovedByDefault()
    begin
        VerifyExchangeRemainsOnRefundDocument("Sales Document Type"::"Return Order", "Shpfy Move Negative Lines To"::"Do Not Move", true);
    end;

    [Test]
    procedure UnitTestCreditMemoExchangeIsNotAutomaticallyMoved()
    begin
        VerifyExchangeRemainsOnRefundDocument("Sales Document Type"::"Credit Memo", "Shpfy Move Negative Lines To"::"Sales Invoice", true);
    end;

    [Test]
    procedure UnitTestReturnOrderCanRemainOpen()
    begin
        VerifyExchangeRemainsOnRefundDocument("Sales Document Type"::"Return Order", "Shpfy Move Negative Lines To"::"Do Not Move", false);
    end;

    [Test]
    procedure UnitTestCreditMemoCanRemainOpen()
    begin
        VerifyExchangeRemainsOnRefundDocument("Sales Document Type"::"Credit Memo", "Shpfy Move Negative Lines To"::"Sales Invoice", false);
    end;

    [Test]
    procedure UnitTestReturnWithoutNegativeLinesCreatesNoReplacement()
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        RefundLine: Record "Shpfy Refund Line";
        SalesHeader: Record "Sales Header";
        SalesHeaders: Record "Sales Header";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        ExchangeOrderLineId: BigInteger;
    begin
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        Shop."Process Returns As" := "Sales Document Type"::"Return Order";
        Shop."Move Negative Lines To" := "Shpfy Move Negative Lines To"::"Sales Invoice";
        Shop."Auto Release Sales Orders" := true;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);
        RefundId := CreateHigherPriceExchangeRefund(Shop, ExchangeOrderLineId);
        RefundLine.SetRange("Refund Id", RefundId);
        RefundLine.SetRange("Is Exchange Item", true);
        RefundLine.DeleteAll();
        RefundHeader.Get(RefundId);
        RefundHeader."Total Refunded Amount" := 10;
        RefundHeader.Modify(false);

        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RestoreExchangeShopSettings(OriginalShop);
        Commit();

        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The return order must be created without negative lines.');
#pragma warning disable AA0210
        SalesHeaders.SetRange("Shpfy Refund Id", RefundId);
#pragma warning restore AA0210
        LibraryAssert.AreEqual(1, SalesHeaders.Count(), 'No empty replacement document may be created.');
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreNearlyEqual(10, SalesHeader."Amount Including VAT", 0.01, 'The return amount must remain unchanged.');
    end;

    [Test]
    procedure UnitTestAutoMoveExchangeFailureRollsBackAndCanRetry()
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        SalesHeader: Record "Sales Header";
        FailedSalesHeader: Record "Sales Header";
        SalesHeaders: Record "Sales Header";
        SalesReceivablesSetup: Record "Sales & Receivables Setup";
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        InvoiceNos: Code[20];
        ProcessingError: Boolean;
        ErrorDescription: Text;
        FailedDocumentCount: Integer;
        FailedLinkCount: Integer;
    begin
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        Shop."Process Returns As" := "Sales Document Type"::"Return Order";
        Shop."Move Negative Lines To" := "Shpfy Move Negative Lines To"::"Sales Invoice";
        Shop."Auto Release Sales Orders" := true;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);
        RefundId := CreateHigherPriceExchangeRefund(Shop, ExchangeOrderLineId);
        SalesReceivablesSetup.Get();
        InvoiceNos := SalesReceivablesSetup."Invoice Nos.";
        SalesReceivablesSetup."Invoice Nos." := '';
        SalesReceivablesSetup.Modify(false);

        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        FailedSalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RefundHeader.Get(RefundId);
        ProcessingError := RefundHeader."Has Processing Error";
        ErrorDescription := RefundHeader.GetLastErrorDescription();
#pragma warning disable AA0210
        SalesHeaders.SetRange("Shpfy Refund Id", RefundId);
#pragma warning restore AA0210
        FailedDocumentCount := SalesHeaders.Count();
        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Refund");
        DocLinkToBCDoc.SetRange("Shopify Document Id", RefundId);
        FailedLinkCount := DocLinkToBCDoc.Count();

        SalesReceivablesSetup.Get();
        SalesReceivablesSetup."Invoice Nos." := InvoiceNos;
        SalesReceivablesSetup.Modify(false);
        SalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RestoreExchangeShopSettings(OriginalShop);
        Commit();

        LibraryAssert.AreEqual('', FailedSalesHeader."No.", 'Failed movement must not return a partial return order.');
        LibraryAssert.IsTrue(ProcessingError, 'The refund must expose the movement error.');
        LibraryAssert.IsTrue(StrPos(ErrorDescription, SalesReceivablesSetup.FieldCaption("Invoice Nos.")) > 0, 'The standard missing invoice number series error must be preserved.');
        LibraryAssert.AreEqual(0, FailedDocumentCount, 'Failed movement must roll back both sales documents.');
        LibraryAssert.AreEqual(0, FailedLinkCount, 'Failed movement must not mark the refund as processed.');
        VerifyMovedExchangeDocuments(SalesHeader, RefundId, ExchangeOrderLineId, "Sales Document Type"::Invoice, true);
    end;

    [Test]
    [HandlerFunctions('ExchangeMoveNotificationHandler,ExchangeMoveRecallNotificationHandler')]
    procedure UnitTestSkippedExchangeLineRollsBackAndCanRetry()
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        FailedSalesHeader: Record "Sales Header";
        SalesHeader: Record "Sales Header";
        SalesHeaders: Record "Sales Header";
        ReplacementSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        BlockedItem: Record Item;
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        BlockedExchangeOrderLineId: BigInteger;
        FailedDocumentCount: Integer;
        FailedSalesLineCount: Integer;
        FailedRefundLinkCount: Integer;
        FailedReplacementLinkCount: Integer;
        ProcessingError: Boolean;
        WasProcessed: Boolean;
        ErrorDescription: Text;
    begin
        // [SCENARIO] A skipped replacement rolls back the entire automatic move, even without auto-release.
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        Shop."Process Returns As" := "Sales Document Type"::"Return Order";
        Shop."Move Negative Lines To" := "Shpfy Move Negative Lines To"::"Sales Invoice";
        Shop."Auto Release Sales Orders" := false;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);

        // [GIVEN] A refund contains a valid replacement and a second replacement that is blocked for sales.
        RefundId := CreateRefundWithBlockedExchange(Shop, BlockedItem, ExchangeOrderLineId, BlockedExchangeOrderLineId);
        RefundHeader.Get(RefundId);

        // [WHEN] Automatic movement encounters the blocked replacement.
        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        FailedSalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RefundHeader.Get(RefundId);
        ProcessingError := RefundHeader."Has Processing Error";
        ErrorDescription := RefundHeader.GetLastErrorDescription();
        RefundHeader.CalcFields("Is Processed");
        WasProcessed := RefundHeader."Is Processed";
#pragma warning disable AA0210
        SalesHeaders.SetRange("Shpfy Refund Id", RefundId);
        SalesLine.SetRange("Shpfy Refund Id", RefundId);
#pragma warning restore AA0210
        FailedDocumentCount := SalesHeaders.Count();
        FailedSalesLineCount := SalesLine.Count();
        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Refund");
        DocLinkToBCDoc.SetRange("Shopify Document Id", RefundId);
        FailedRefundLinkCount := DocLinkToBCDoc.Count();
        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Order");
        DocLinkToBCDoc.SetRange("Shopify Document Id", RefundHeader."Order Id");
        DocLinkToBCDoc.SetRange("Document Type", "Shpfy Document Type"::"Sales Invoice");
        FailedReplacementLinkCount := DocLinkToBCDoc.Count();

        // [WHEN] The blocked item is unblocked and the same refund is retried.
        BlockedItem.Get(BlockedItem."No.");
        BlockedItem."Sales Blocked" := false;
        BlockedItem.Modify(false);
        SalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RestoreExchangeShopSettings(OriginalShop);
        NotificationLifecycleMgt.RecallAllNotifications();
        Commit();

        // [THEN] The failed attempt reported the blocked item and persisted no documents, lines, or links.
        LibraryAssert.AreEqual('', FailedSalesHeader."No.", 'An incomplete move must not return a partial document.');
        LibraryAssert.IsTrue(ProcessingError, 'The refund must expose the blocked-item error.');
        LibraryAssert.IsTrue(ErrorDescription.Contains(BlockedItem."No."), ErrorDescription);
        LibraryAssert.IsTrue(ErrorDescription.Contains(BlockedItem.FieldCaption("Sales Blocked")), ErrorDescription);
        LibraryAssert.IsFalse(WasProcessed, 'The failed refund must remain available for retry.');
        LibraryAssert.AreEqual(0, FailedDocumentCount, 'Both sales documents must be rolled back.');
        LibraryAssert.AreEqual(0, FailedSalesLineCount, 'Both documents'' sales lines must be rolled back.');
        LibraryAssert.AreEqual(0, FailedRefundLinkCount, 'The failed refund must not retain a document link.');
        LibraryAssert.AreEqual(0, FailedReplacementLinkCount, 'The order must not retain a partial replacement link.');

        // [THEN] Retrying creates one open return and one open invoice containing both replacements exactly once.
        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The unblocked refund must process successfully.');
        RefundHeader.Get(RefundId);
        LibraryAssert.IsFalse(RefundHeader."Has Processing Error", RefundHeader.GetLastErrorDescription());
        RefundHeader.CalcFields("Is Processed");
        LibraryAssert.IsTrue(RefundHeader."Is Processed", 'The successful retry must mark the refund processed.');
        LibraryAssert.AreEqual(2, SalesHeaders.Count(), 'Retry must create exactly one return and one invoice.');
        ReplacementSalesHeader.CopyFilters(SalesHeaders);
        ReplacementSalesHeader.SetRange("Document Type", "Sales Document Type"::Invoice);
        LibraryAssert.AreEqual(1, ReplacementSalesHeader.Count(), 'Retry must create exactly one replacement invoice.');
        ReplacementSalesHeader.FindFirst();
        LibraryAssert.AreEqual(ReplacementSalesHeader.Status::Open, ReplacementSalesHeader.Status, 'Auto Release off must leave the replacement open.');
        LibraryAssert.AreEqual(SalesHeader.Status::Open, SalesHeader.Status, 'Auto Release off must leave the return open.');
        SalesHeader.CalcFields("Amount Including VAT");
        ReplacementSalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreNearlyEqual(10, SalesHeader."Amount Including VAT", 0.01, 'The return amount must be preserved.');
        LibraryAssert.AreNearlyEqual(55, ReplacementSalesHeader."Amount Including VAT", 0.01, 'Both replacement amounts must be preserved.');
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", ReplacementSalesHeader."Document Type");
        SalesLine.SetRange("Document No.", ReplacementSalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.AreEqual(2, SalesLine.Count(), 'Both replacement lines must be present exactly once.');
#pragma warning disable AA0210
        SalesLine.SetRange("Shpfy Order Line Id", ExchangeOrderLineId);
#pragma warning restore AA0210
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The originally valid replacement must be present.');
        LibraryAssert.AreEqual(1, SalesLine.Quantity, 'The first replacement quantity must be preserved.');
#pragma warning disable AA0210
        SalesLine.SetRange("Shpfy Order Line Id", BlockedExchangeOrderLineId);
#pragma warning restore AA0210
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The previously blocked replacement must be present.');
        LibraryAssert.AreEqual(BlockedItem."No.", SalesLine."No.", 'The previously blocked item must be preserved.');
        LibraryAssert.AreEqual(2, SalesLine.Quantity, 'The previously blocked replacement quantity must be preserved.');
        LibraryAssert.AreEqual(1, DocLinkToBCDoc.Count(), 'The successful replacement must be linked to the order once.');
    end;

    [Test]
    [HandlerFunctions('ExchangeMoveNotificationHandler,ExchangeMoveRecallNotificationHandler')]
    procedure UnitTestCopyWarningOverrideCanBeChanged()
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        SourceSalesHeader: Record "Sales Header";
        TargetSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        BlockedItem: Record Item;
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
        NotificationLifecycleMgt: Codeunit "Notification Lifecycle Mgt.";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        ExchangeOrderLineId: BigInteger;
        BlockedExchangeOrderLineId: BigInteger;
        RemainingNegativeLineCount: Integer;
        CopyError: Text;
    begin
        // [SCENARIO] An explicit warning override can select standard copy behavior after an error.
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        Shop."Process Returns As" := "Sales Document Type"::"Return Order";
        Shop."Move Negative Lines To" := "Shpfy Move Negative Lines To"::"Do Not Move";
        Shop."Auto Release Sales Orders" := false;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);

        // [GIVEN] A committed return order contains valid and sales-blocked replacement items.
        RefundId := CreateRefundWithBlockedExchange(Shop, BlockedItem, ExchangeOrderLineId, BlockedExchangeOrderLineId);
        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SourceSalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RestoreExchangeShopSettings(OriginalShop);
        Commit();
        SourceSalesHeader.TestField("No.");
        SalesLine.SetRange("Document Type", SourceSalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SourceSalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.SetRange("No.", BlockedItem."No.");
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The source must contain the blocked replacement item.');
        SalesLine.TestField("Shpfy Order Line Id", BlockedExchangeOrderLineId);
        SalesLine.TestField(Quantity, -2);
        BlockedItem.Get(BlockedItem."No.");
        BlockedItem.TestField("Sales Blocked", true);

        // [WHEN] Warning notifications are disabled and the blocked item causes an error.
        CopyDocumentMgt.SetProperties(true, false, true, true, true, false, false);
        TargetSalesHeader."Document Type" := "Sales Document Type"::Invoice;
        asserterror CopyDocumentMgt.CopySalesDoc(
            "Sales Document Type From"::"Return Order", SourceSalesHeader."No.", TargetSalesHeader, true);
        CopyError := GetLastErrorText(false);
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SourceSalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SourceSalesHeader."No.");
#pragma warning disable AA0210
        SalesLine.SetFilter(Quantity, '<0');
#pragma warning restore AA0210
        RemainingNegativeLineCount := SalesLine.Count();

        // [WHEN] The next copy explicitly enables warning notifications with the item still blocked.
        Clear(TargetSalesHeader);
        TargetSalesHeader."Document Type" := "Sales Document Type"::Invoice;
        CopyDocumentMgt.SetProperties(true, false, true, true, true, false, false);
        CopyDocumentMgt.CopySalesDoc(
            "Sales Document Type From"::"Return Order", SourceSalesHeader."No.", TargetSalesHeader, false);
        NotificationLifecycleMgt.RecallAllNotifications();
        Commit();

        // [THEN] The first call rolled back, while the warning-enabled copy retained its skip behavior.
        LibraryAssert.IsTrue(CopyError.Contains(BlockedItem."No."), CopyError);
        LibraryAssert.IsTrue(CopyError.Contains(BlockedItem.FieldCaption("Sales Blocked")), CopyError);
        LibraryAssert.AreEqual(2, RemainingNegativeLineCount, 'A failed strict copy must preserve both source lines.');
        LibraryAssert.AreNotEqual('', TargetSalesHeader."No.", 'An explicit false override must enable standard warning handling.');
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", TargetSalesHeader."Document Type");
        SalesLine.SetRange("Document No.", TargetSalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.AreEqual(1, SalesLine.Count(), 'The legacy copy must still skip the blocked replacement.');
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(ExchangeOrderLineId, SalesLine."Shpfy Order Line Id", 'The valid replacement must still be copied.');
    end;

    [SendNotificationHandler]
    procedure ExchangeMoveNotificationHandler(var Notification: Notification): Boolean
    begin
        exit(true);
    end;

    [RecallNotificationHandler]
    procedure ExchangeMoveRecallNotificationHandler(var Notification: Notification): Boolean
    begin
        exit(true);
    end;

    [Test]
    procedure UnitTestExchangeLineDoesNotFlagProcessedOrderAsConflicting()
    var
        OrderHeader: Record "Shpfy Order Header";
        TempOrderLine: Record "Shpfy Order Line" temporary;
        Hash: Codeunit "Shpfy Hash";
        ImportOrder: Codeunit "Shpfy Import Order";
        JOrder: JsonObject;
        JShippingPrice: JsonObject;
        JShopMoney: JsonObject;
        ExchangeLineIds: List of [BigInteger];
        NoExchangeLineIds: List of [BigInteger];
        OriginalLineId: BigInteger;
        ExchangeLineId: BigInteger;
    begin
        // [SCENARIO] A processed order re-imported after a return-with-exchange (which adds an exchange line item to the Shopify
        // [SCENARIO] order) must not be flagged as conflicting, because the exchange line is handled through the refund flow.
        Initialize();

        OriginalLineId := 101;
        ExchangeLineId := 202;

        // [GIVEN] A processed order whose stored line-item redundancy and quantity reflect only the original (non-exchange) line.
        OrderHeader."Current Total Items Quantity" := 1;
        OrderHeader."Line Items Redundancy Code" := Hash.CalcHash('|' + Format(OriginalLineId));
        OrderHeader."Shipping Charges Amount" := 0;

        // [GIVEN] The re-imported order lines contain the original line plus a newly added exchange line.
        TempOrderLine.Init();
        TempOrderLine."Shopify Order Id" := 111111;
        TempOrderLine."Line Id" := OriginalLineId;
        TempOrderLine.Quantity := 1;
        TempOrderLine.Insert();
        TempOrderLine.Init();
        TempOrderLine."Shopify Order Id" := 111111;
        TempOrderLine."Line Id" := ExchangeLineId;
        TempOrderLine.Quantity := 1;
        TempOrderLine.Insert();

        // [GIVEN] The imported order JSON reports the current (post-return) quantity and unchanged shipping.
        JShopMoney.Add('amount', 0);
        JShippingPrice.Add('shopMoney', JShopMoney);
        JOrder.Add('totalShippingPriceSet', JShippingPrice);
        JOrder.Add('currentSubtotalLineItemsQuantity', 1);

        // [WHEN/THEN] With the exchange line recognized, the order is NOT flagged as conflicting.
        ExchangeLineIds.Add(ExchangeLineId);
        LibraryAssert.IsFalse(
            ImportOrder.IsImportedOrderConflictingExistingOrder(JOrder, OrderHeader, TempOrderLine, ExchangeLineIds),
            'A processed order re-imported with an added exchange line must not be treated as conflicting.');

        // [THEN] Control: without excluding the exchange line, the added line changes the redundancy hash and the order is
        // [THEN] (correctly) detected as changed - proving the exchange exclusion is what suppresses the false conflict.
        LibraryAssert.IsTrue(
            ImportOrder.IsImportedOrderConflictingExistingOrder(JOrder, OrderHeader, TempOrderLine, NoExchangeLineIds),
            'Control: the added line changes the redundancy hash, so without exchange exclusion the order is detected as changed.');
    end;

    [Test]
    procedure UnitTestDoesNotCreateCrMemoFromRefundWithPendingTransaction()
    var
        SalesHeader: Record "Sales Header";
        Shop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        OrderId, OrderLineId : BigInteger;
        ReturnId: BigInteger;
    begin
        // [SCENARIO] A credit memo is not created from a refund while it still has a pending transaction (Bug 640432).
        Initialize();

        // [GIVEN] Shop configured to auto create credit memos
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop.Modify(false);

        // [GIVEN] A processed Shopify order with a return and a refund that can create a credit memo
        CerateProcessedShopifyOrder(OrderId, OrderLineId);
        CreateShopifyReturn(ReturnId, OrderId);
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, 156.38, Shop.Code);
        OrderRefundsHelper.CreateRefundLine(RefundId, OrderLineId, "Shpfy Restock Type"::Return);
        // [GIVEN] The refund still has a pending transaction in Shopify
        OrderRefundsHelper.CreateRefundTransaction(OrderId, RefundId, 156.38, "Shpfy Transaction Status"::Pending);
        RefundHeader.Get(RefundId);
        RefundHeader."Failed Attempts" := 2;
        RefundHeader.Modify(false);

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] No sales document is created (creation is skipped and retried on a later sync)
        LibraryAssert.AreEqual('', SalesHeader."No.", 'No credit memo must be created while the refund has a pending transaction.');
        RefundHeader.Get(RefundId);
        RefundHeader.TestField("Failed Attempts", 2);
        RefundHeader.TestField("On Hold", false);
        RefundHeader.TestField("Has Processing Error", false);
    end;

    [Test]
    procedure UnitTestCreatesCrMemoFromRefundWithSucceededTransaction()
    var
        SalesHeader: Record "Sales Header";
        Shop: Record "Shpfy Shop";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        OrderId, OrderLineId : BigInteger;
        ReturnId: BigInteger;
    begin
        // [SCENARIO] The pending-transaction guard only blocks pending transactions; a succeeded transaction still creates the credit memo (Bug 640432).
        Initialize();

        // [GIVEN] Shop configured to auto create credit memos
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop.Modify(false);

        // [GIVEN] A processed Shopify order with a return and a refund that can create a credit memo
        CerateProcessedShopifyOrder(OrderId, OrderLineId);
        CreateShopifyReturn(ReturnId, OrderId);
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, 156.38, Shop.Code);
        OrderRefundsHelper.CreateRefundLine(RefundId, OrderLineId, "Shpfy Restock Type"::Return);
        // [GIVEN] The refund transaction has already succeeded
        OrderRefundsHelper.CreateRefundTransaction(OrderId, RefundId, 156.38, "Shpfy Transaction Status"::Success);

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] A credit memo is created
        LibraryAssert.AreEqual(Enum::"Sales Document Type"::"Credit Memo", SalesHeader."Document Type", 'A credit memo must be created when the refund transaction has succeeded.');
        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The credit memo must have a number.');
    end;

    [Test]
    procedure UnitTestVerifyRefundCanCreateCreditMemoErrorsWithPendingTransaction()
    var
        Shop: Record "Shpfy Shop";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        RefundsAPI: Codeunit "Shpfy Refunds API";
        RefundId: BigInteger;
        OrderId, OrderLineId : BigInteger;
        ReturnId: BigInteger;
    begin
        // [SCENARIO] Manually verifying a refund that still has a pending transaction throws an error (Bug 640432).
        Initialize();
        Shop := InitializeTest.CreateShop();

        // [GIVEN] A refund that can create a credit memo but still has a pending transaction
        CerateProcessedShopifyOrder(OrderId, OrderLineId);
        CreateShopifyReturn(ReturnId, OrderId);
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, 156.38, Shop.Code);
        OrderRefundsHelper.CreateRefundLine(RefundId, OrderLineId, "Shpfy Restock Type"::Return);
        OrderRefundsHelper.CreateRefundTransaction(OrderId, RefundId, 156.38, "Shpfy Transaction Status"::Pending);

        // [WHEN] Execute RefundsAPI.VerifyRefundCanCreateCreditMemo
        asserterror RefundsAPI.VerifyRefundCanCreateCreditMemo(RefundId);

        // [THEN] It throws the pending-transactions error
        LibraryAssert.ExpectedError('This refund cannot be used to create a credit memo or return order yet because it has one or more pending transactions. The refunded amount is only final once the related transactions succeed. Retry after the transactions are no longer pending.');
    end;

    [Test]
    [HandlerFunctions('ReturnRefundHttpHandler')]
    procedure ImportReturnFeesRetainsBothCurrenciesAndRefreshesAmounts()
    var
        ReturnHeader: Record "Shpfy Return Header";
        ReturnLine: Record "Shpfy Return Line";
        CommunicationMgt: Codeunit "Shpfy Communication Mgt.";
        ReturnsAPI: Codeunit "Shpfy Returns API";
        JReturns: JsonObject;
        AccessToken: SecretText;
        ReturnId: BigInteger;
        ReturnLineId: BigInteger;
        OrderId: BigInteger;
        ExpectedShippingFee: Decimal;
        ExpectedRestockingFee: Decimal;
        ImportNo: Integer;
    begin
        // [SCENARIO] Both return-line pages retain actual fee money; refreshes replace rather than accumulate fees.
        Initialize();
        HttpShop := InitializeTest.CreateShop();
        AccessToken := Any.AlphabeticText(20);
        InitializeTest.RegisterAccessTokenForShop(HttpShop.GetStoreName(), AccessToken);
        CommunicationMgt.SetShop(HttpShop);
        OrderId := ShopifyIds.Get('Order').Get(1);
        ReturnId := Any.IntegerInRange(10000000, 99999999);
        ReturnLineId := Any.IntegerInRange(10000000, 99999998);
        JReturns.ReadFrom(StrSubstNo(ReturnsResponseTok, ReturnId));

        for ImportNo := 1 to 3 do begin
            QueueReturnFeeResponses(OrderId, ReturnLineId, ShopifyIds.Get('OrderLine').Get(1), ImportNo < 3);
            Clear(ReturnsAPI);
            ReturnsAPI.GetReturns(OrderId, JReturns);
            HttpResponses.AssertEmpty();

            ExpectedShippingFee := 0;
            ExpectedRestockingFee := 0;
            if ImportNo < 3 then begin
                ExpectedShippingFee := 15;
                ExpectedRestockingFee := 29.73;
            end;
            ReturnHeader.Get(ReturnId);
            ReturnHeader.TestField("Return Shipping Fee Amount", ExpectedShippingFee);
            ReturnHeader.TestField("Pres. Return Shipping Fee Amt.", ExpectedShippingFee * 1.5);
            ReturnLine.SetRange("Return Id", ReturnId);
            LibraryAssert.RecordCount(ReturnLine, 2);
            ReturnLine.FindSet();
            repeat
                ReturnLine.TestField("Restocking Fee Amount", ExpectedRestockingFee);
                ReturnLine.TestField("Pres. Restocking Fee Amount", Round(ExpectedRestockingFee * 1.5, 0.01));
                ReturnLine.TestField(Quantity, 1);
            until ReturnLine.Next() = 0;
        end;
    end;

    [Test]
    procedure ExchangeCreditMemoDeductsReturnFees()
    begin
        VerifyReturnFeeDocument("Sales Document Type"::"Credit Memo", true);
    end;

    [Test]
    procedure ExchangeReturnOrderDeductsReturnFees()
    begin
        VerifyReturnFeeDocument("Sales Document Type"::"Return Order", true);
    end;

    [Test]
    procedure OrdinaryRefundDeductsReturnFeesWithoutExtraBalancing()
    begin
        VerifyReturnFeeDocument("Sales Document Type"::"Credit Memo", false);
    end;

    [Test]
    procedure MissingReturnHeaderBlocksDocumentAndCanRetry()
    var
        RefundHeader: Record "Shpfy Refund Header";
        ReturnHeader: Record "Shpfy Return Header";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] An incomplete return cannot create an exchange credit memo without its fees.
        Initialize();

        // [GIVEN] A refund whose linked return header is missing.
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, true);
        ReturnHeader.Get(RefundHeader."Return Id");
        ReturnHeader.Delete(false);

        // [WHEN] The refund is processed.
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundHeader."Refund Id");

        // [THEN] No document is linked and the missing return is reported.
        LibraryAssert.AreEqual('', SalesHeader."No.", 'A missing return header must prevent document creation.');
        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.TestField("Has Processing Error", true);
        LibraryAssert.IsTrue(
            RefundHeader.GetLastErrorDescription().Contains(ReturnHeader.TableCaption()),
            'The processing error must identify the missing return header.');
        LibraryAssert.IsTrue(RefundHeader.CheckCanCreateDocument(), 'The failed refund must remain unprocessed.');

        // [WHEN] The return header is restored and the refund is retried.
        ReturnHeader.Insert(false);
        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");

        // [THEN] Both fees are included and the processing error is cleared.
        VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -29.73);
        VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -15);
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", 304.74);
        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.TestField("Has Processing Error", false);
    end;

    [Test]
    procedure ProcessedRefundSkipsMissingReturnHeader()
    var
        RefundHeader: Record "Shpfy Refund Header";
        ReturnHeader: Record "Shpfy Return Header";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
        DocLink: Record "Shpfy Doc. Link To Doc.";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] An already processed refund remains a no-op if its return header is removed.
        Initialize();

        // [GIVEN] A processed refund whose linked return header is now missing.
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, false);
        CreateReturnFeeDocument(RefundHeader."Refund Id");
        ReturnHeader.Get(RefundHeader."Return Id");
        ReturnHeader.Delete(false);

        // [WHEN] The refund is processed again.
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundHeader."Refund Id");

        // [THEN] No additional document or processing error is created.
        LibraryAssert.AreEqual('', SalesHeader."No.", 'An already processed refund must not create another document.');
        RefundHeader.Get(RefundHeader."Refund Id");
        RefundHeader.TestField("Has Processing Error", false);
        DocLink.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Refund");
        DocLink.SetRange("Shopify Document Id", RefundHeader."Refund Id");
        LibraryAssert.RecordCount(DocLink, 1);
    end;

    [Test]
    procedure ReturnFeesUseProcessedShopCurrency()
    begin
        VerifyReturnFeeCurrency("Shpfy Currency Handling"::"Shop Currency");
    end;

    [Test]
    procedure ReturnFeesUseProcessedPresentmentCurrency()
    begin
        VerifyReturnFeeCurrency("Shpfy Currency Handling"::"Presentment Currency");
    end;

    [Test]
    procedure ReturnFeesRespectTaxInclusivePrices()
    begin
        VerifyReturnFeeTaxBasis(true);
    end;

    [Test]
    procedure ReturnFeesRespectTaxExclusivePrices()
    begin
        VerifyReturnFeeTaxBasis(false);
    end;

    [Test]
    procedure ReturnFeesAreDeductedUpfrontOnlyOnApplicableRefunds()
    var
        RefundHeader: Record "Shpfy Refund Header";
        SecondRefundHeader: Record "Shpfy Refund Header";
        ReturnLine: Record "Shpfy Return Line";
        OtherReturnLine: Record "Shpfy Return Line";
        OrderLine: Record "Shpfy Order Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OtherOrderLineId: BigInteger;
    begin
        // [SCENARIO] Charge a partial item's full fee upfront, but not another item's fee or the same fee twice.
        Initialize();
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, false);
        ReturnLine.Quantity := 2;
        ReturnLine."Refunded Quantity" := 2;
        ReturnLine."Discounted Total Amount" := 1981.58;
        ReturnLine."Presentment Disc. Total Amt." := 2972.38;
        ReturnLine."Restocking Fee Amount" := 59.45;
        ReturnLine."Pres. Restocking Fee Amount" := 89.18;
        ReturnLine.Modify();
        OrderLine.Get(RefundHeader."Order Id", ReturnLine."Order Line Id");
        OrderLine.Quantity := 2;
        OrderLine.Modify();
        RefundHeader."Total Refunded Amount" := 916.34;
        RefundHeader.Modify();

        OtherOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(
            RefundHeader."Order Id", 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 100);
        OtherReturnLine.Get(OrderRefundsHelper.CreateReturnLine(ReturnLine."Return Id", OtherOrderLineId, 'DEFECTIVE'));
        OtherReturnLine."Discounted Total Amount" := 100;
        OtherReturnLine."Presentment Disc. Total Amt." := 150;
        OtherReturnLine."Restocking Fee Amount" := 10;
        OtherReturnLine."Pres. Restocking Fee Amount" := 15;
        OtherReturnLine.Modify();

        SecondRefundHeader := RefundHeader;
        SecondRefundHeader."Refund Id" := Any.IntegerInRange(10000000, 99999999);
        SecondRefundHeader."Total Refunded Amount" := 1080.79;
        SecondRefundHeader.Insert();
        OrderRefundsHelper.CreateRefundLineForReturnedItem(SecondRefundHeader."Refund Id", ReturnLine."Order Line Id", 1, 990.79);
        OrderRefundsHelper.CreateRefundLineForReturnedItem(SecondRefundHeader."Refund Id", OtherOrderLineId, 1, 100);

        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");
        VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -59.45);
        VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -15);
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", 916.34);

        SalesHeader := CreateReturnFeeDocument(SecondRefundHeader."Refund Id");
        VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -10);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        LibraryAssert.RecordCount(SalesLine, 1);
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", 1080.79);
    end;

    [Test]
    procedure FeeFreeReturnCreatesNoFeeLines()
    var
        RefundHeader: Record "Shpfy Refund Header";
        ReturnHeader: Record "Shpfy Return Header";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        Initialize();
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, true);
        ReturnHeader.Get(ReturnLine."Return Id");
        ReturnHeader."Return Shipping Fee Amount" := 0;
        ReturnHeader."Pres. Return Shipping Fee Amt." := 0;
        ReturnHeader.Modify();
        ReturnLine."Restocking Fee Amount" := 0;
        ReturnLine."Pres. Restocking Fee Amount" := 0;
        ReturnLine.Modify();

        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        LibraryAssert.RecordIsEmpty(SalesLine);
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", 349.47);
    end;

    [Test]
    procedure ReturnLineFallbackIncludesReturnFees()
    var
        RefundHeader: Record "Shpfy Refund Header";
        RefundLine: Record "Shpfy Refund Line";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
    begin
        Initialize();
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, false);
        RefundLine.SetRange("Refund Id", RefundHeader."Refund Id");
        RefundLine.DeleteAll(true);

        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");
        VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -29.73);
        VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -15);
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", 946.06);
    end;

    [HttpClientHandler]
    internal procedure ReturnRefundHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    begin
        LibraryAssert.IsTrue(InitializeTest.VerifyRequestUrl(Request.Path, HttpShop."Shopify URL"), 'Unexpected Shopify request URL.');
        Response.Content.WriteFrom(HttpResponses.DequeueText());
        exit(false);
    end;

    local procedure QueueReturnFeeResponses(OrderId: BigInteger; ReturnLineId: BigInteger; OrderLineId: BigInteger; WithFees: Boolean)
    var
        ShippingFees: Text;
        RestockingFee: Text;
    begin
        ShippingFees := '[]';
        RestockingFee := 'null';
        if WithFees then begin
            ShippingFees := '[{"amountSet":{"shopMoney":{"amount":"10.00"},"presentmentMoney":{"amount":"15.00"}}},{"amountSet":{"shopMoney":{"amount":"5.00"},"presentmentMoney":{"amount":"7.50"}}}]';
            RestockingFee := '{"amountSet":{"shopMoney":{"amount":"29.73"},"presentmentMoney":{"amount":"44.60"}}}';
        end;
        HttpResponses.Enqueue(StrSubstNo(ReturnHeaderResponseTok, OrderId, ShippingFees));
        HttpResponses.Enqueue('{"data":{"return":{"reverseFulfillmentOrders":{"nodes":[],"pageInfo":{"hasNextPage":false}}}}}');
        HttpResponses.Enqueue(StrSubstNo(ReturnLineResponseTok, ReturnLineId, OrderLineId, RestockingFee, 'true'));
        HttpResponses.Enqueue(StrSubstNo(ReturnLineResponseTok, ReturnLineId + 1, OrderLineId, RestockingFee, 'false'));
    end;

    local procedure CreatePreCaptureReturn(CurrencyHandling: Enum "Shpfy Currency Handling") RefundHeader: Record "Shpfy Refund Header"
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        OrderLine: Record "Shpfy Order Line";
        ReturnHeader: Record "Shpfy Return Header";
        ReturnLine: Record "Shpfy Return Line";
        RefundLine: Record "Shpfy Refund Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        LibraryERM: Codeunit "Library - ERM";
        OrderLineId: BigInteger;
    begin
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Currency Handling" := CurrencyHandling;
        Shop.Modify();
        SetReturnFeeVATRate(Shop, 0);

        OrderHeader.Get(OrderRefundsHelper.CreateShopifyOrder());
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := CurrencyHandling;
        OrderHeader."VAT Included" := false;
        OrderHeader."Total Amount" := 30;
        OrderHeader."Subtotal Amount" := 30;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader."Presentment Currency Code" := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 1.5, 1.5);
        OrderHeader."Presentment Total Amount" := 45;
        OrderHeader."Presentment Subtotal Amount" := 45;
        OrderHeader."Presentment VAT Amount" := 0;
        OrderHeader.Modify();
        OrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(
            OrderHeader."Shopify Order Id", 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 10);
        OrderLine.Get(OrderHeader."Shopify Order Id", OrderLineId);
        OrderLine.Quantity := 3;
        OrderLine."Presentment Unit Price" := 15;
        OrderLine.Modify();
        OrderRefundsHelper.ProcessShopifyOrder(OrderHeader."Shopify Order Id");

        ReturnHeader.Get(OrderRefundsHelper.CreateReturn(OrderHeader."Shopify Order Id"));
        ReturnHeader."Shop Code" := Shop.Code;
        ReturnHeader."Total Quantity" := 2;
        ReturnHeader.Modify();
        ReturnLine.Get(OrderRefundsHelper.CreateReturnLine(ReturnHeader."Return Id", OrderLineId, 'DEFECTIVE'));
        ReturnLine.Quantity := 2;
        ReturnLine."Refunded Quantity" := 2;
        ReturnLine."Discounted Total Amount" := 20;
        ReturnLine."Presentment Disc. Total Amt." := 30;
        ReturnLine.Modify();

        RefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(OrderHeader."Shopify Order Id", ReturnHeader."Return Id", 0, Shop.Code));
        RefundHeader."Created At" := CreateDateTime(WorkDate(), 120000T);
        RefundHeader."Presentment Currency Code" := OrderHeader."Presentment Currency Code";
        RefundHeader.Modify();
        RefundLine.Get(RefundHeader."Refund Id", OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundHeader."Refund Id", OrderLineId, 2, 10));
        RefundLine."Presentment Amount" := 15;
        RefundLine."Presentment Subtotal Amount" := 30;
        RefundLine.Modify();

        CreateReturnOrderTransaction(RefundHeader, "Shpfy Transaction Type"::Authorization, 30, RefundHeader."Created At" - 1000);
        CreateReturnOrderTransaction(RefundHeader, "Shpfy Transaction Type"::Capture, 10, RefundHeader."Created At" + 1000);
    end;

    local procedure CreateReturnOrderTransaction(RefundHeader: Record "Shpfy Refund Header"; TransactionType: Enum "Shpfy Transaction Type"; Amount: Decimal; CreatedAt: DateTime)
    var
        OrderTransaction: Record "Shpfy Order Transaction";
    begin
        OrderTransaction."Shopify Transaction Id" := Any.IntegerInRange(100000, 9999999);
        OrderTransaction."Shopify Order Id" := RefundHeader."Order Id";
        OrderTransaction.Shop := RefundHeader."Shop Code";
        OrderTransaction.Type := TransactionType;
        OrderTransaction.Status := "Shpfy Transaction Status"::Success;
        OrderTransaction.Amount := Amount;
        OrderTransaction."Presentment Amount" := Amount * 1.5;
        OrderTransaction."Presentment Currency" := RefundHeader."Presentment Currency Code";
        OrderTransaction."Created At" := CreatedAt;
        OrderTransaction.Insert();
    end;

    local procedure VerifyReturnCreditMemo(RefundHeader: Record "Shpfy Refund Header"; ExpectedAmount: Decimal; ExpectedBalancingAmount: Decimal)
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundHeader."Refund Id");
        RefundHeader.Get(RefundHeader."Refund Id");
        LibraryAssert.AreNotEqual('', SalesHeader."No.", RefundHeader.GetLastErrorDescription());
        SalesHeader.TestField("Document Type", "Sales Document Type"::"Credit Memo");
        SalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreEqual(ExpectedAmount, SalesHeader."Amount Including VAT", 'Incorrect credit for the returned merchandise.');
        Shop.Get(RefundHeader."Shop Code");
        OrderHeader.Get(RefundHeader."Order Id");
        if OrderHeader."Processed Currency Handling" = "Shpfy Currency Handling"::"Presentment Currency" then
            SalesHeader.TestField("Currency Code", RefundHeader."Presentment Currency Code")
        else
            SalesHeader.TestField("Currency Code", Shop."Currency Code");

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.RecordCount(SalesLine, 1);
        SalesLine.FindFirst();
        SalesLine.TestField(Quantity, 2);
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.SetRange("No.", Shop."Refund Account");
        if ExpectedBalancingAmount = 0 then
            LibraryAssert.RecordIsEmpty(SalesLine)
        else begin
            LibraryAssert.RecordCount(SalesLine, 1);
            SalesLine.FindFirst();
            SalesLine.TestField("Unit Price", ExpectedBalancingAmount);
        end;
    end;

    local procedure CreateRefundWithReturnFees(var RefundHeader: Record "Shpfy Refund Header"; var ReturnLine: Record "Shpfy Return Line"; WithExchange: Boolean)
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        ReturnHeader: Record "Shpfy Return Header";
        RefundLine: Record "Shpfy Refund Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OrderLineId: BigInteger;
        ExchangeOrderLineId: BigInteger;
    begin
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop."Move Negative Lines To" := "Shpfy Move Negative Lines To"::"Do Not Move";
        Shop."Auto Release Sales Orders" := true;
        Shop.Modify();
        SetReturnFeeVATRate(Shop, 0);

        OrderHeader.Get(OrderRefundsHelper.CreateShopifyOrder());
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        OrderHeader."VAT Included" := true;
        OrderHeader."Total Amount" := 990.79;
        OrderHeader."Subtotal Amount" := 990.79;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Presentment Total Amount" := 1486.19;
        OrderHeader."Presentment Subtotal Amount" := 1486.19;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Modify();
        OrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(
            OrderHeader."Shopify Order Id", 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 990.79);
        OrderRefundsHelper.ProcessShopifyOrder(OrderHeader."Shopify Order Id");

        ReturnHeader.Get(OrderRefundsHelper.CreateReturn(OrderHeader."Shopify Order Id"));
        ReturnHeader."Shop Code" := Shop.Code;
        ReturnHeader."Return Shipping Fee Amount" := 15;
        ReturnHeader."Pres. Return Shipping Fee Amt." := 22.50;
        ReturnHeader.Modify();
        ReturnLine.Get(OrderRefundsHelper.CreateReturnLine(ReturnHeader."Return Id", OrderLineId, 'DEFECTIVE'));
        ReturnLine."Discounted Total Amount" := 990.79;
        ReturnLine."Presentment Disc. Total Amt." := 1486.19;
        ReturnLine."Restocking Fee Amount" := 29.73;
        ReturnLine."Pres. Restocking Fee Amount" := 44.60;
        ReturnLine.Modify();

        RefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(OrderHeader."Shopify Order Id", ReturnHeader."Return Id", 946.06, Shop.Code));
        RefundHeader."Pres. Tot. Refunded Amount" := 1419.09;
        RefundLine.Get(RefundHeader."Refund Id", OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundHeader."Refund Id", OrderLineId, 1, 990.79));
        RefundLine."Presentment Amount" := 1486.19;
        RefundLine."Presentment Subtotal Amount" := 1486.19;
        RefundLine.Modify();
        if WithExchange then begin
            ExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(
                OrderHeader."Shopify Order Id", 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 641.32);
            OrderRefundsHelper.MarkOrderLineAsExchangeItem(OrderHeader."Shopify Order Id", ExchangeOrderLineId);
            RefundLine.Get(RefundHeader."Refund Id", OrderRefundsHelper.CreateExchangeRefundLine(RefundHeader."Refund Id", ExchangeOrderLineId, 1, 641.32));
            RefundLine."Presentment Amount" := 961.98;
            RefundLine."Presentment Subtotal Amount" := -961.98;
            RefundLine.Modify();
            RefundHeader."Total Refunded Amount" := 304.74;
            RefundHeader."Pres. Tot. Refunded Amount" := 457.11;
        end;
        RefundHeader.Modify();
    end;

    local procedure CreateReturnFeeDocument(ShopifyRefundId: BigInteger) SalesHeader: Record "Sales Header"
    var
        RefundHeader: Record "Shpfy Refund Header";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, ShopifyRefundId);
        RefundHeader.Get(ShopifyRefundId);
        LibraryAssert.AreNotEqual('', SalesHeader."No.", RefundHeader.GetLastErrorDescription());
    end;

    local procedure VerifyReturnFeeDocument(SalesDocumentType: Enum "Sales Document Type"; WithExchange: Boolean)
    var
        Shop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        DocLink: Record "Shpfy Doc. Link To Doc.";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        Initialize();
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, WithExchange);
        Shop.Get(RefundHeader."Shop Code");
        Shop."Process Returns As" := SalesDocumentType;
        Shop.Modify();

        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");
        SalesHeader.TestField("Document Type", SalesDocumentType);
        SalesHeader.CalcFields("Amount Including VAT");
        SalesHeader.TestField("Amount Including VAT", RefundHeader."Total Refunded Amount");
        VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -29.73);
        VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -15);
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        LibraryAssert.RecordCount(SalesLine, 2);
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        SalesLine.SetRange(Quantity, 1);
        LibraryAssert.RecordCount(SalesLine, 1);
        SalesLine.SetRange(Quantity, -1);
        if WithExchange then
            LibraryAssert.RecordCount(SalesLine, 1)
        else
            LibraryAssert.RecordIsEmpty(SalesLine);
        ReturnLine.Get(ReturnLine."Return Line Id");
        ReturnLine.TestField(Quantity, 1);
        ReturnLine.TestField("Discounted Total Amount", 990.79);

        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundHeader."Refund Id");
        DocLink.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Refund");
        DocLink.SetRange("Shopify Document Id", RefundHeader."Refund Id");
        LibraryAssert.RecordCount(DocLink, 1);
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.SetRange(Quantity);
        LibraryAssert.RecordCount(SalesLine, 2);
    end;

    local procedure VerifyReturnFeeLine(SalesHeader: Record "Sales Header"; FeeDescription: Text[100]; ExpectedUnitPrice: Decimal) SalesLine: Record "Sales Line"
    var
        Shop: Record "Shpfy Shop";
        RefundHeader: Record "Shpfy Refund Header";
    begin
        RefundHeader.Get(SalesHeader."Shpfy Refund Id");
        Shop.Get(RefundHeader."Shop Code");
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Description, FeeDescription);
        LibraryAssert.RecordCount(SalesLine, 1);
        SalesLine.FindFirst();
        SalesLine.TestField(Type, SalesLine.Type::"G/L Account");
        SalesLine.TestField("No.", Shop."Refund Account");
        SalesLine.TestField(Quantity, 1);
        SalesLine.TestField("Unit Price", ExpectedUnitPrice);
        SalesLine.TestField("Shpfy Refund Id", RefundHeader."Refund Id");
        SalesLine.TestField("Allow Invoice Disc.", false);
    end;

    local procedure VerifyReturnFeeCurrency(CurrencyHandling: Enum "Shpfy Currency Handling")
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        RefundHeader: Record "Shpfy Refund Header";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
        LibraryERM: Codeunit "Library - ERM";
    begin
        Initialize();
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, true);
        Shop.Get(RefundHeader."Shop Code");
        if CurrencyHandling = CurrencyHandling::"Shop Currency" then
            Shop."Currency Handling" := "Shpfy Currency Handling"::"Presentment Currency";
        Shop.Modify();
        OrderHeader.Get(RefundHeader."Order Id");
        OrderHeader."Processed Currency Handling" := CurrencyHandling;
        OrderHeader."Presentment Currency Code" := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 1.5, 1.5);
        OrderHeader.Modify();
        RefundHeader."Presentment Currency Code" := OrderHeader."Presentment Currency Code";
        RefundHeader.Modify();

        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");
        SalesHeader.CalcFields("Amount Including VAT");
        case CurrencyHandling of
            "Shpfy Currency Handling"::"Shop Currency":
                begin
                    VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -29.73);
                    VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -15);
                    SalesHeader.TestField("Currency Code", Shop."Currency Code");
                    SalesHeader.TestField("Amount Including VAT", 304.74);
                end;
            "Shpfy Currency Handling"::"Presentment Currency":
                begin
                    VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -44.60);
                    VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -22.50);
                    SalesHeader.TestField("Currency Code", RefundHeader."Presentment Currency Code");
                    SalesHeader.TestField("Amount Including VAT", 457.11);
                end;
        end;
    end;

    local procedure VerifyReturnFeeTaxBasis(PricesIncludingVAT: Boolean)
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        RefundHeader: Record "Shpfy Refund Header";
        ReturnLine: Record "Shpfy Return Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        Initialize();
        CreateRefundWithReturnFees(RefundHeader, ReturnLine, true);
        Shop.Get(RefundHeader."Shop Code");
        SetReturnFeeVATRate(Shop, 10);
        OrderHeader.Get(RefundHeader."Order Id");
        OrderHeader."VAT Included" := PricesIncludingVAT;
        OrderHeader.Modify();

        SalesHeader := CreateReturnFeeDocument(RefundHeader."Refund Id");
        SalesHeader.TestField("Prices Including VAT", PricesIncludingVAT);
        SalesLine := VerifyReturnFeeLine(SalesHeader, 'Restocking Fee', -29.73);
        SalesLine.TestField("VAT %", 10);
        if PricesIncludingVAT then
            LibraryAssert.AreNearlyEqual(-29.73, SalesLine."Amount Including VAT", 0.01, 'The fee amount already includes VAT.')
        else
            SalesLine.TestField(Amount, -29.73);
        SalesLine := VerifyReturnFeeLine(SalesHeader, 'Return Shipping Fee', -15);
        SalesLine.TestField("VAT %", 10);
        if PricesIncludingVAT then
            LibraryAssert.AreNearlyEqual(-15, SalesLine."Amount Including VAT", 0.01, 'The fee amount already includes VAT.')
        else
            SalesLine.TestField(Amount, -15);
    end;

    local procedure SetReturnFeeVATRate(Shop: Record "Shpfy Shop"; VATRate: Decimal)
    var
        Customer: Record Customer;
        Item: Record Item;
        GLAccount: Record "G/L Account";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        Customer := InitializeTest.GetDummyCustomer();
        Item := InitializeTest.GetDummyItem();
        VATPostingSetup.Get(Customer."VAT Bus. Posting Group", Item."VAT Prod. Posting Group");
        VATPostingSetup."VAT %" := VATRate;
        VATPostingSetup.Modify();
        GLAccount.Get(Shop."Refund Account");
        VATPostingSetup.Get(Customer."VAT Bus. Posting Group", GLAccount."VAT Prod. Posting Group");
        VATPostingSetup."VAT %" := VATRate;
        VATPostingSetup.Modify();
    end;

    local procedure VerifyShippingRefundUnitPrice(CurrencyHandling: Enum "Shpfy Currency Handling"; PricesIncludingVAT: Boolean; ExpectedUnitPrice: Decimal)
    var
        Shop: Record "Shpfy Shop";
        OrderHeader: Record "Shpfy Order Header";
        RefundShippingLine: Record "Shpfy Refund Shipping Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        LibraryERM: Codeunit "Library - ERM";
        ReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
    begin
        // [SCENARIO] The shipping line on a refund credit memo uses the amounts in the processed order currency.
        Initialize();
        Shop := InitializeTest.CreateShop();
        Shop."Process Returns As" := "Sales Document Type"::"Credit Memo";
        Shop.Modify();

        // [GIVEN] A processed order and a shipping-only refund: shop 40 + 8 tax, presentment 60 + 12 tax.
        OrderHeader.Get(OrderRefundsHelper.CreateShopifyOrder());
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Processed Currency Handling" := CurrencyHandling;
        OrderHeader."Presentment Currency Code" := LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 1.5, 1.5);
        OrderHeader."VAT Included" := PricesIncludingVAT;
        OrderHeader.Processed := true;
        OrderHeader.Modify();
        RefundShippingLine."Refund Id" := OrderRefundsHelper.CreateRefundHeaderWithPresentmentCurrency(
            OrderHeader."Shopify Order Id", 48, Shop.Code, OrderHeader."Presentment Currency Code", 72);
        RefundShippingLine."Refund Shipping Line Id" := Any.IntegerInRange(100000, 999999);
        RefundShippingLine.Title := 'Shipping';
        RefundShippingLine."Subtotal Amount" := 40;
        RefundShippingLine."Tax Amount" := 8;
        RefundShippingLine."Presentment Subtotal Amount" := 60;
        RefundShippingLine."Presentment Tax Amount" := 12;
        RefundShippingLine.Insert();

        // [WHEN] Create the credit memo from the refund.
        ReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := ReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundShippingLine."Refund Id");

        // [THEN] Check the shipping charge itself, not the balancing refund line.
        SalesHeader.TestField("Document Type", "Sales Document Type"::"Credit Memo");
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::"G/L Account");
        SalesLine.SetRange("No.", Shop."Shipping Charges Account");
        SalesLine.FindFirst();
        SalesLine.TestField("Shpfy Refund Shipping Line Id", RefundShippingLine."Refund Shipping Line Id");
        LibraryAssert.AreEqual(ExpectedUnitPrice, SalesLine."Unit Price", 'Incorrect unit price on the refunded shipping charge.');
    end;

    local procedure CreateShopForReturnsUpgrade(SalesDocumentType: Enum "Sales Document Type") Shop: Record "Shpfy Shop"
    begin
        Shop.Init();
        Shop.Code := CopyStr(Any.AlphabeticText(MaxStrLen(Shop.Code)), 1, MaxStrLen(Shop.Code));
        Shop."Process Returns As" := SalesDocumentType;
        Shop.Insert(false);
    end;

    local procedure DeleteProcessReturnsAsUpgradeTag()
    var
        UpgradeMgt: Codeunit "Shpfy Upgrade Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeMgt.GetProcessReturnsAsUpgradeTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(UpgradeMgt.GetProcessReturnsAsUpgradeTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure VerifyAutomaticExchangeMovement(MoveNegativeLinesTo: Enum "Shpfy Move Negative Lines To"; AutoRelease: Boolean)
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        SalesHeader: Record "Sales Header";
        ReplacementDocumentType: Enum "Sales Document Type";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        ExchangeOrderLineId: BigInteger;
    begin
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        Shop."Process Returns As" := "Sales Document Type"::"Return Order";
        Shop."Move Negative Lines To" := MoveNegativeLinesTo;
        Shop."Auto Release Sales Orders" := AutoRelease;
        Shop."Create Invoices From Orders" := MoveNegativeLinesTo = "Shpfy Move Negative Lines To"::"Sales Order";
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);
        RefundId := CreateHigherPriceExchangeRefund(Shop, ExchangeOrderLineId);

        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RestoreExchangeShopSettings(OriginalShop);
        Commit();

        if MoveNegativeLinesTo = "Shpfy Move Negative Lines To"::"Sales Order" then
            ReplacementDocumentType := "Sales Document Type"::Order
        else
            ReplacementDocumentType := "Sales Document Type"::Invoice;
        VerifyMovedExchangeDocuments(SalesHeader, RefundId, ExchangeOrderLineId, ReplacementDocumentType, AutoRelease);
    end;

    local procedure VerifyMovedExchangeDocuments(SalesHeader: Record "Sales Header"; RefundId: BigInteger; ExchangeOrderLineId: BigInteger; ReplacementDocumentType: Enum "Sales Document Type"; AutoRelease: Boolean)
    var
        ReplacementSalesHeader: Record "Sales Header";
        SalesHeaders: Record "Sales Header";
        SalesLine: Record "Sales Line";
        RefundHeader: Record "Shpfy Refund Header";
        OrderHeader: Record "Shpfy Order Header";
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        DocumentTypeConvert: Codeunit "Shpfy BC Document Type Convert";
    begin
        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The return order must be created.');
        SalesHeader.Get(SalesHeader."Document Type", SalesHeader."No.");
        LibraryAssert.AreEqual("Sales Document Type"::"Return Order", SalesHeader."Document Type", 'The returned item must remain on a return order.');
        RefundHeader.Get(RefundId);
        LibraryAssert.IsFalse(RefundHeader."Has Processing Error", RefundHeader.GetLastErrorDescription());
        OrderHeader.Get(RefundHeader."Order Id");

#pragma warning disable AA0210
        SalesHeaders.SetRange("Shpfy Refund Id", RefundId);
#pragma warning restore AA0210
        LibraryAssert.AreEqual(2, SalesHeaders.Count(), 'Processing and retrying must create exactly one return and one replacement.');
#pragma warning disable AA0210
        ReplacementSalesHeader.SetRange("Shpfy Refund Id", RefundId);
#pragma warning restore AA0210
        ReplacementSalesHeader.SetRange("Document Type", ReplacementDocumentType);
        LibraryAssert.AreEqual(1, ReplacementSalesHeader.Count(), 'Exactly one replacement document of the configured type must exist.');
        ReplacementSalesHeader.FindFirst();
        LibraryAssert.AreEqual(OrderHeader."Shopify Order Id", ReplacementSalesHeader."Shpfy Order Id", 'The replacement must retain the Shopify order ID.');
        LibraryAssert.AreEqual(OrderHeader."Shopify Order No.", ReplacementSalesHeader."Shpfy Order No.", 'The replacement must retain the Shopify order number.');

        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.AreEqual(1, SalesLine.Count(), 'Only the returned item must remain on the return order.');
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(1, SalesLine.Quantity, 'The returned quantity must remain positive.');
        SalesLine.SetRange(Type);
#pragma warning disable AA0210
        SalesLine.SetFilter(Quantity, '<0');
#pragma warning restore AA0210
        LibraryAssert.RecordIsEmpty(SalesLine);

        SalesLine.Reset();
        SalesLine.SetRange("Document Type", ReplacementSalesHeader."Document Type");
        SalesLine.SetRange("Document No.", ReplacementSalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.AreEqual(1, SalesLine.Count(), 'The replacement item must appear exactly once.');
        SalesLine.FindFirst();
        LibraryAssert.AreEqual(1, SalesLine.Quantity, 'The moved replacement quantity must be positive.');
        LibraryAssert.AreEqual(ExchangeOrderLineId, SalesLine."Shpfy Order Line Id", 'The replacement must retain its Shopify line ID for fulfillment.');
        LibraryAssert.AreEqual(OrderHeader."Shopify Order No.", SalesLine."Shpfy Order No.", 'The replacement line must retain the Shopify order number.');

        SalesHeader.CalcFields("Amount Including VAT");
        ReplacementSalesHeader.CalcFields("Amount Including VAT");
        LibraryAssert.AreNearlyEqual(10, SalesHeader."Amount Including VAT", 0.01, 'The return must retain its original amount.');
        LibraryAssert.AreNearlyEqual(29, ReplacementSalesHeader."Amount Including VAT", 0.01, 'The replacement must retain its original amount.');
        LibraryAssert.AreNearlyEqual(19, ReplacementSalesHeader."Amount Including VAT" - SalesHeader."Amount Including VAT", 0.01, 'The exchange must retain the net additional consideration.');

        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Order");
        DocLinkToBCDoc.SetRange("Shopify Document Id", OrderHeader."Shopify Order Id");
        DocLinkToBCDoc.SetRange("Document Type", DocumentTypeConvert.Convert(ReplacementDocumentType));
        DocLinkToBCDoc.SetRange("Document No.", ReplacementSalesHeader."No.");
        LibraryAssert.AreEqual(1, DocLinkToBCDoc.Count(), 'The replacement must appear once in the order linked documents.');
        DocLinkToBCDoc.SetRange("Shopify Document Type", "Shpfy Shop Document Type"::"Shopify Shop Refund");
        DocLinkToBCDoc.SetRange("Shopify Document Id", RefundId);
        DocLinkToBCDoc.SetRange("Document Type", "Shpfy Document Type"::"Sales Return Order");
        DocLinkToBCDoc.SetRange("Document No.", SalesHeader."No.");
        LibraryAssert.AreEqual(1, DocLinkToBCDoc.Count(), 'The return order must remain linked to the refund.');

        if AutoRelease then begin
            LibraryAssert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'The return order must be released after movement.');
            LibraryAssert.AreEqual(ReplacementSalesHeader.Status::Released, ReplacementSalesHeader.Status, 'The replacement must be released after movement.');
        end else begin
            LibraryAssert.AreEqual(SalesHeader.Status::Open, SalesHeader.Status, 'Auto Release off must leave the return order open.');
            LibraryAssert.AreEqual(ReplacementSalesHeader.Status::Open, ReplacementSalesHeader.Status, 'Auto Release off must leave the replacement open.');
        end;
    end;

    local procedure VerifyExchangeRemainsOnRefundDocument(DocumentType: Enum "Sales Document Type"; MoveNegativeLinesTo: Enum "Shpfy Move Negative Lines To"; AutoRelease: Boolean)
    var
        Shop: Record "Shpfy Shop";
        OriginalShop: Record "Shpfy Shop";
        SalesHeader: Record "Sales Header";
        SalesHeaders: Record "Sales Header";
        SalesLine: Record "Sales Line";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        RefundId: BigInteger;
        ExchangeOrderLineId: BigInteger;
    begin
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalShop := Shop;
        Shop."Process Returns As" := DocumentType;
        Shop."Move Negative Lines To" := MoveNegativeLinesTo;
        Shop."Auto Release Sales Orders" := AutoRelease;
        Shop."Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        Shop.Modify(false);
        RefundId := CreateHigherPriceExchangeRefund(Shop, ExchangeOrderLineId);

        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, RefundId);
        RestoreExchangeShopSettings(OriginalShop);
        Commit();

        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The refund document must be created.');
        LibraryAssert.AreEqual(DocumentType, SalesHeader."Document Type", 'The existing refund document type must be preserved.');
        if AutoRelease then
            LibraryAssert.AreEqual(SalesHeader.Status::Released, SalesHeader.Status, 'The refund document must be released when Auto Release is on.')
        else
            LibraryAssert.AreEqual(SalesHeader.Status::Open, SalesHeader.Status, 'The refund document must remain open when Auto Release is off.');
#pragma warning disable AA0210
        SalesHeaders.SetRange("Shpfy Refund Id", RefundId);
#pragma warning restore AA0210
        LibraryAssert.AreEqual(1, SalesHeaders.Count(), 'No replacement document may be created.');
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        SalesLine.SetRange(Type, SalesLine.Type::Item);
        LibraryAssert.AreEqual(2, SalesLine.Count(), 'Both exchange items must remain on the original document.');
#pragma warning disable AA0210
        SalesLine.SetFilter(Quantity, '<0');
#pragma warning restore AA0210
        LibraryAssert.IsTrue(SalesLine.FindFirst(), 'The replacement must remain as a negative line.');
        LibraryAssert.AreEqual(ExchangeOrderLineId, SalesLine."Shpfy Order Line Id", 'The negative line must still identify the replacement item.');
    end;

    local procedure RestoreExchangeShopSettings(OriginalShop: Record "Shpfy Shop")
    var
        Shop: Record "Shpfy Shop";
    begin
        Shop.Get(OriginalShop.Code);
        Shop."Process Returns As" := OriginalShop."Process Returns As";
        Shop."Move Negative Lines To" := OriginalShop."Move Negative Lines To";
        Shop."Auto Release Sales Orders" := OriginalShop."Auto Release Sales Orders";
        Shop."Create Invoices From Orders" := OriginalShop."Create Invoices From Orders";
        Shop."Currency Handling" := OriginalShop."Currency Handling";
        Shop.Modify(false);
    end;

    local procedure CreateRefundWithBlockedExchange(Shop: Record "Shpfy Shop"; var BlockedItem: Record Item; var ExchangeOrderLineId: BigInteger; var BlockedExchangeOrderLineId: BigInteger) RefundId: BigInteger
    var
        RefundHeader: Record "Shpfy Refund Header";
        OrderLine: Record "Shpfy Order Line";
        ItemTemplMgt: Codeunit "Item Templ. Mgt.";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        IsHandled: Boolean;
    begin
        RefundId := CreateHigherPriceExchangeRefund(Shop, ExchangeOrderLineId);
        RefundHeader.Get(RefundId);
        ItemTemplMgt.CreateItemFromTemplate(BlockedItem, IsHandled, Shop."Item Templ. Code");
        BlockedItem."Sales Blocked" := true;
        BlockedItem.Modify(false);
        BlockedExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(
            RefundHeader."Order Id", 20001, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 13);
        OrderLine.Get(RefundHeader."Order Id", BlockedExchangeOrderLineId);
        OrderLine."Item No." := BlockedItem."No.";
        OrderLine.Quantity := 2;
        OrderLine."Is Exchange Item" := true;
        OrderLine.Modify(false);
        OrderRefundsHelper.CreateExchangeRefundLine(RefundId, BlockedExchangeOrderLineId, 2, 13);
    end;

    local procedure CreateHigherPriceExchangeRefund(Shop: Record "Shpfy Shop"; var ExchangeOrderLineId: BigInteger) RefundId: BigInteger
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        OrderId: BigInteger;
        OriginalOrderLineId: BigInteger;
        ReturnId: BigInteger;
    begin
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Shop Code" := Shop.Code;
        OrderHeader."Shopify Order No." := CopyStr(UpperCase(Any.AlphabeticText(10)), 1, MaxStrLen(OrderHeader."Shopify Order No."));
        OrderHeader."Total Amount" := 10;
        OrderHeader."Subtotal Amount" := 10;
        OrderHeader."VAT Amount" := 0;
        OrderHeader."Presentment Total Amount" := 10;
        OrderHeader."Presentment Subtotal Amount" := 10;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Shop Currency";
        OrderHeader.Modify(false);
        OriginalOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 10);
        ExchangeOrderLineId := OrderRefundsHelper.CreateOrderLineWithUnitPrice(OrderId, 20000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), 29);
        OrderRefundsHelper.MarkOrderLineAsExchangeItem(OrderId, ExchangeOrderLineId);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);
        ReturnId := OrderRefundsHelper.CreateReturn(OrderId);
        OrderRefundsHelper.CreateReturnLine(ReturnId, OriginalOrderLineId, 'DEFECTIVE');
        RefundId := OrderRefundsHelper.CreateRefundHeader(OrderId, ReturnId, 0, Shop.Code);
        OrderRefundsHelper.CreateRefundLineForReturnedItem(RefundId, OriginalOrderLineId, 1, 10);
        OrderRefundsHelper.CreateExchangeRefundLine(RefundId, ExchangeOrderLineId, 1, 29);
    end;

    local procedure VerifyMissingShopDoesNotBlockRefund(DocumentType: Enum "Sales Document Type")
    var
        Shop: Record "Shpfy Shop";
        MissingShop: Record "Shpfy Shop";
        MissingRefundHeader: Record "Shpfy Refund Header";
        ValidRefundHeader: Record "Shpfy Refund Header";
        FailedSalesHeader: Record "Sales Header";
        SalesHeader: Record "Sales Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
        IReturnRefundProcess: Interface "Shpfy IReturnRefund Process";
        OriginalDocumentType: Enum "Sales Document Type";
        MissingShopCode: Code[20];
        ProcessingError: Boolean;
        WasProcessed: Boolean;
        ErrorDescription: Text;
        ErrorCallStack: Text;
    begin
        // [SCENARIO] A refund with a missing shop reports an error without blocking the next refund.
        Initialize();
        Shop := InitializeTest.CreateShop();
        OriginalDocumentType := Shop."Process Returns As";
        Shop."Process Returns As" := DocumentType;
        Shop.Modify(false);
        MissingShopCode := CopyStr(Any.AlphabeticText(MaxStrLen(Shop.Code)), 1, MaxStrLen(Shop.Code));
        LibraryAssert.IsFalse(MissingShop.Get(MissingShopCode), 'The missing shop must not exist.');
        ValidRefundHeader.Get(ShopifyIds.Get('Refund').Get(2));
        MissingRefundHeader.Get(OrderRefundsHelper.CreateRefundHeader(
            ValidRefundHeader."Order Id", 0, ValidRefundHeader."Total Refunded Amount", MissingShopCode));

        IReturnRefundProcess := "Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        FailedSalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, MissingRefundHeader."Refund Id");
        MissingRefundHeader.Get(MissingRefundHeader."Refund Id");
        ProcessingError := MissingRefundHeader."Has Processing Error";
        ErrorDescription := MissingRefundHeader.GetLastErrorDescription();
        ErrorCallStack := MissingRefundHeader.GetLastErrorCallStack();
        MissingRefundHeader.CalcFields("Is Processed");
        WasProcessed := MissingRefundHeader."Is Processed";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument("Shpfy Source Document Type"::Refund, ValidRefundHeader."Refund Id");

        MissingRefundHeader.Delete(true);
        Shop.Get(Shop.Code);
        Shop."Process Returns As" := OriginalDocumentType;
        Shop.Modify(false);
        ResetProcessOnRefund(ValidRefundHeader."Refund Id");
        Commit();

        LibraryAssert.AreEqual('', FailedSalesHeader."No.", 'The failed refund must not return a sales document.');
        LibraryAssert.IsTrue(ProcessingError, 'The refund must expose the missing-shop error.');
        LibraryAssert.IsTrue(ErrorDescription.Contains(MissingShopCode), 'The error must identify the missing shop.');
        LibraryAssert.AreNotEqual('', ErrorCallStack, 'The refund must preserve the error call stack.');
        LibraryAssert.IsFalse(WasProcessed, 'The failed refund must remain unprocessed.');
        LibraryAssert.AreNotEqual('', SalesHeader."No.", 'The next valid refund must create a sales document.');
        LibraryAssert.AreEqual(DocumentType, SalesHeader."Document Type", 'The sales document type must match the shop setting.');
    end;

    local procedure Initialize()
    var
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        Any.SetDefaultSeed();
        HttpResponses.Clear();

        if IsInitialized then
            exit;

        InitializeTest.Run();
        ShopifyIds := OrderRefundsHelper.CreateShopifyDocuments();

        IsInitialized := true;
        Commit();
    end;

    local procedure EnsureTaxAreaExists(TaxAreaCode: Code[20])
    var
        TaxArea: Record "Tax Area";
    begin
        if not TaxArea.Get(TaxAreaCode) then begin
            TaxArea.Code := TaxAreaCode;
            TaxArea.Insert();
        end;
    end;

    local procedure ResetProcessOnRefund(ReFundId: Integer)
    var
        ShpfyDocLinkToDoc: Record "Shpfy Doc. Link To Doc.";
    begin
        ShpfyDocLinkToDoc.SetRange("Shopify Document Type", ShpfyDocLinkToDoc."Shopify Document Type"::"Shopify Shop Refund");
        ShpfyDocLinkToDoc.SetRange("Shopify Document Id", ReFundId);
        ShpfyDocLinkToDoc.DeleteAll();
    end;

    local procedure CreateRefundLineResponse(var JRefundLine: JsonObject; RefundLineId: BigInteger; RefundLocationId: BigInteger)
    var
        LineItemId: BigInteger;
    begin
        LineItemId := Any.IntegerInRange(100000, 999999);
        CreateRefundLineResponse(JRefundLine, RefundLineId, LineItemId, RefundLocationId);
    end;

    local procedure CreateRefundLineResponse(var JRefundLine: JsonObject; RefundLineId: BigInteger; LineItemId: BigInteger; RefundLocationId: BigInteger)
    var
        RefundLineLbl: Label '{"id": "gid://shopify/RefundLineItem/%1", "lineItem": {"id": "gid://shopify/LineItem/%2"}, "quantity": 1, "restockType": "no_restock", "location": {"legacyResourceId": %3}}', Comment = '%1 = RefundLineId, %2 = LineItemId, %3 = RefundLocationId', Locked = true;
    begin
        JRefundLine.ReadFrom(StrSubstNo(RefundLineLbl, RefundLineId, LineItemId, RefundLocationId));
    end;

    local procedure CerateProcessedShopifyOrder(var OrderId: BigInteger; var OrderLineId: BigInteger)
    var
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderLineId := OrderRefundsHelper.CreateOrderLine(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999));
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);
    end;

    local procedure CreateProcessedShopifyOrderWithPresenmentCurrency(var OrderId: BigInteger; var OrderLineId: BigInteger; Amount: Decimal; PresentmentCurrencyCode: Code[10]; PresentmentAmount: Decimal)
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderLine: Record "Shpfy Order Line";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Total Amount" := Amount;
        OrderHeader."Subtotal Amount" := Amount;
        OrderHeader."Presentment Currency Code" := PresentmentCurrencyCode;
        OrderHeader."Presentment Total Amount" := PresentmentAmount;
        OrderHeader."Presentment Subtotal Amount" := PresentmentAmount;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader."VAT Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader."Processed Currency Handling" := "Shpfy Currency Handling"::"Presentment Currency";
        OrderHeader.Modify(false);

        OrderLineId := OrderRefundsHelper.CreateOrderLine(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999));
        OrderLine.Get(OrderId, OrderLineId);
        OrderLine."Presentment Unit Price" := PresentmentAmount;
        OrderLine.Modify(false);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);
    end;

    local procedure CreateShopifyReturn(var ReturnId: BigInteger; OrderId: BigInteger)
    var
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        OrderRefundsHelper.SetDefaultSeed();
        ReturnId := OrderRefundsHelper.CreateReturn(OrderId);
        OrderRefundsHelper.CreateReturnLine(ReturnId, OrderId, '');
        OrderRefundsHelper.CreateUnverifiedReturnLine(ReturnId, '');
    end;

    local procedure CreateProcessedShopifyOrderWithVAT(var OrderId: BigInteger; var OrderLineId: BigInteger; SubtotalAmount: Decimal; VATAmount: Decimal)
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader."Subtotal Amount" := SubtotalAmount;
        OrderHeader."Total Amount" := SubtotalAmount + VATAmount;
        OrderHeader."VAT Amount" := VATAmount;
        OrderHeader."Presentment Subtotal Amount" := SubtotalAmount;
        OrderHeader."Presentment Total Amount" := SubtotalAmount + VATAmount;
        OrderHeader."Presentment VAT Amount" := VATAmount;
        OrderHeader."Shipping Charges Amount" := 0;
        OrderHeader.Processed := true;
        OrderHeader.Modify(false);

        OrderLineId := OrderRefundsHelper.CreateOrderLine(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999));
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);
    end;

    local procedure CreateProcessedShopifyOrderWithDiscountedLine(var OrderId: BigInteger; var OrderLineId: BigInteger; UnitPrice: Decimal; PresentmentUnitPrice: Decimal; Quantity: Integer; DiscountAmount: Decimal; PresentmentDiscountAmount: Decimal)
    var
        OrderHeader: Record "Shpfy Order Header";
        OrderRefundsHelper: Codeunit "Shpfy Order Refunds Helper";
    begin
        OrderRefundsHelper.SetDefaultSeed();
        OrderId := OrderRefundsHelper.CreateShopifyOrder();
        OrderHeader.Get(OrderId);
        OrderHeader.Processed := true;
        OrderHeader.Modify(false);

        OrderLineId := OrderRefundsHelper.CreateDiscountedOrderLine(OrderId, 10000, Any.IntegerInRange(100000, 999999), Any.IntegerInRange(100000, 999999), UnitPrice, PresentmentUnitPrice, Quantity, DiscountAmount, PresentmentDiscountAmount);
        OrderRefundsHelper.ProcessShopifyOrder(OrderId);
    end;

    local procedure CreateLocation(var Location: Record Location)
    begin
        Location.Init();
        Location.Code := CopyStr(Any.AlphanumericText(10), 1, MaxStrLen(Location.Code));
        Location.Insert();
    end;

    local procedure CreateShopLocation(ShopCode: Code[20]; LocationCode: Code[10]): BigInteger
    var
        ShopLocation: Record "Shpfy Shop Location";
    begin
        ShopLocation.Init();
        ShopLocation."Shop Code" := ShopCode;
        ShopLocation.Id := Any.IntegerInRange(100000, 999999);
        ShopLocation."Default Location Code" := LocationCode;
        ShopLocation.Insert(false);
        exit(ShopLocation.Id);
    end;
}
