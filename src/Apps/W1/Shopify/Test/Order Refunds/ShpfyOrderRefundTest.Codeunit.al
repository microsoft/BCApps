// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Finance.Currency;
using Microsoft.Finance.SalesTax;
using Microsoft.Integration.Shopify;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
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

    var
        InitializeTest: Codeunit "Shpfy Initialize Test";
        LibraryAssert: Codeunit "Library Assert";
        Any: Codeunit Any;
        ShopifyIds: Dictionary of [Text, List of [BigInteger]];
        IsInitialized: Boolean;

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

        // [WHEN] Execute IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId)
        IReturnRefundProcess := Enum::"Shpfy ReturnRefund ProcessType"::"Auto Create Credit Memo";
        SalesHeader := IReturnRefundProcess.CreateSalesDocument(Enum::"Shpfy Source Document Type"::Refund, RefundId);

        // [THEN] No sales document is created (creation is skipped and retried on a later sync)
        LibraryAssert.AreEqual('', SalesHeader."No.", 'No credit memo must be created while the refund has a pending transaction.');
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
