// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Integration.Shopify.Test;

using Microsoft.Integration.Shopify;
using Microsoft.Inventory.Item;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;
using Microsoft.Utilities;
using System.TestLibraries.Utilities;

codeunit 139695 "Shpfy Invoices Test"
{
    Subtype = Test;
    TestType = Uncategorized;
    TestPermissions = Disabled;
    TestHttpRequestPolicy = BlockOutboundRequests;

    var
        Customer: Record Customer;
        Item: Record Item;
        Shop: Record "Shpfy Shop";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySales: Codeunit "Library - Sales";
        LibraryAssert: Codeunit "Library Assert";
        InitializeTest: Codeunit "Shpfy Initialize Test";
        OutboundHttpRequests: Codeunit "Library - Variable Storage";
        IsInitialized: Boolean;
        FullDraftOrder: Boolean;
        ShopifyOrderId: BigInteger;
        ShopifyOrderNo: Code[50];

    #region Test Methods
    [Test]
    procedure UnitTestCopyInvoice()
    var
        SalesHeader: Record "Sales Header";
        OrderId: BigInteger;
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Shopify related fields are not copied to the new invoice
        Initialize();

        // [GIVEN] Posted sales invoice with Shopify related fields and empty invoice
        OrderId := LibraryRandom.RandIntInRange(10000, 99999);
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, OrderId);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, Customer."No.");

        // [WHEN] Copy the invoice
        CopySalesDocument(SalesHeader, InvoiceNo);

        // [THEN] Shopify related fields are not copied
        LibraryAssert.IsTrue(SalesHeader."Shpfy Order Id" = 0, 'Shpfy Order Id is not copied');
    end;

    [Test]
    procedure UnitTestGroupedInvoiceLinksAllShopifyOrders()
    var
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        GroupedInvoice: Record "Sales Header";
        SalesShipmentLine: Record "Sales Shipment Line";
        SalesGetShipment: Codeunit "Sales-Get Shipment";
        GroupedInvoiceNo: Code[20];
        ShipmentNo1: Code[20];
        ShipmentNo2: Code[20];
        OrderId1: BigInteger;
        OrderId2: BigInteger;
    begin
        // [SCENARIO] A grouped invoice is linked to every originating Shopify order
        Initialize();

        OrderId1 := LibraryRandom.RandIntInRange(100000, 199999);
        OrderId2 := LibraryRandom.RandIntInRange(200000, 299999);
        ShipmentNo1 := CreateAndPostShopifySalesShipment(OrderId1);
        ShipmentNo2 := CreateAndPostShopifySalesShipment(OrderId2);

        LibrarySales.CreateSalesHeader(GroupedInvoice, GroupedInvoice."Document Type"::Invoice, Customer."No.");
        SalesGetShipment.SetSalesHeader(GroupedInvoice);
        SalesShipmentLine.SetRange("Document No.", ShipmentNo1);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        SalesShipmentLine.SetRange("Document No.", ShipmentNo2);
        SalesGetShipment.CreateInvLines(SalesShipmentLine);
        GroupedInvoiceNo := LibrarySales.PostSalesDocument(GroupedInvoice, true, true);

        LibraryAssert.IsTrue(
            DocLinkToBCDoc.Get(
                "Shpfy Shop Document Type"::"Shopify Shop Order", OrderId1,
                "Shpfy Document Type"::"Posted Sales Invoice", GroupedInvoiceNo),
            'The first Shopify order should be linked to the grouped invoice');
        LibraryAssert.IsTrue(
            DocLinkToBCDoc.Get(
                "Shpfy Shop Document Type"::"Shopify Shop Order", OrderId2,
                "Shpfy Document Type"::"Posted Sales Invoice", GroupedInvoiceNo),
            'The second Shopify order should be linked to the grouped invoice');
    end;

    [Test]
    procedure UnitTestMapPostedSalesInvoice()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SalesInvoiceLine: Record "Sales Invoice Line";
        TempOrderHeader: Record "Shpfy Order Header" temporary;
        TempOrderLine: Record "Shpfy Order Line" temporary;
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        OrderId: BigInteger;
        InvoiceNo: Code[20];
        OrderTaxLines: Dictionary of [Text, Decimal];
    begin
        // [SCENARIO] Header and lines are mapped correctly
        Initialize();

        // [GIVEN] Posted sales invoice
        OrderId := LibraryRandom.RandIntInRange(10000, 99999);
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, OrderId);
        SalesInvoiceHeader.Get(InvoiceNo);
        SalesInvoiceLine.SetRange("Document No.", InvoiceNo);
        SalesInvoiceLine.FindFirst();

        // [WHEN] Map the posted invoice
        PostedInvoiceExport.MapPostedSalesInvoiceData(SalesInvoiceHeader, TempOrderHeader, TempOrderLine, OrderTaxLines);

        // [THEN] Header is mapped correctly
        LibraryAssert.AreEqual(TempOrderHeader."Sales Invoice No.", SalesInvoiceHeader."No.", 'Sales Invoice No. is mapped correctly');
        LibraryAssert.AreEqual(TempOrderHeader."Sales Order No.", SalesInvoiceHeader."Order No.", 'Sales Order No. is mapped correctly');
        LibraryAssert.AreEqual(TempOrderHeader."Created At", SalesInvoiceHeader.SystemCreatedAt, 'Created At is mapped correctly');
        LibraryAssert.IsTrue(TempOrderHeader.Confirmed, 'Confirmed is mapped correctly');
        LibraryAssert.AreEqual(TempOrderHeader."Updated At", SalesInvoiceHeader.SystemModifiedAt, 'Updated At is mapped correctly');
        LibraryAssert.AreEqual(TempOrderHeader."Document Date", SalesInvoiceHeader."Document Date", 'Document Date is mapped correctly');
        SalesInvoiceHeader.CalcFields(Amount, "Amount Including VAT", "Invoice Discount Amount");
        LibraryAssert.AreEqual(TempOrderHeader."VAT Amount", SalesInvoiceHeader."Amount Including VAT" - SalesInvoiceHeader.Amount, 'VAT Amount is mapped correctly');
        LibraryAssert.AreEqual(TempOrderHeader."Discount Amount", SalesInvoiceHeader."Invoice Discount Amount", 'Discount Amount is mapped correctly');
        LibraryAssert.AreEqual(TempOrderHeader."Fulfillment Status", Enum::"Shpfy Order Fulfill. Status"::Fulfilled, 'Fulfillment Status is mapped correctly');

        // [THEN] Lines are mapped correctly
        LibraryAssert.AreEqual(TempOrderLine.Description, SalesInvoiceLine.Description, 'Description is mapped correctly');
        LibraryAssert.AreEqual(TempOrderLine.Quantity, SalesInvoiceLine.Quantity, 'Quantity is mapped correctly');
        LibraryAssert.AreEqual(TempOrderLine."Item No.", SalesInvoiceLine."No.", 'Item No. is mapped correctly');
        LibraryAssert.AreEqual(TempOrderLine."Variant Code", SalesInvoiceLine."Variant Code", 'Variant Code is mapped correctly');
        LibraryAssert.IsFalse(TempOrderLine."Gift Card", 'Gift Card is mapped correctly');
        LibraryAssert.IsFalse(TempOrderLine.Taxable, 'Taxable is mapped correctly');
        LibraryAssert.AreEqual(TempOrderLine."Unit Price", SalesInvoiceLine."Unit Price", 'Unit Price is mapped correctly');
    end;

    [Test]
    procedure UnitTestMapZeroQuantityLine()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        TempOrderHeader: Record "Shpfy Order Header" temporary;
        TempOrderLine: Record "Shpfy Order Line" temporary;
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        OrderId: BigInteger;
        InvoiceNo: Code[20];
        OrderTaxLines: Dictionary of [Text, Decimal];
    begin
        // [SCENARIO] Lines with zero quantity are not mapped
        Initialize();

        // [GIVEN] Posted sales invoice with two lines, one with zero quantity
        OrderId := LibraryRandom.RandIntInRange(10000, 99999);
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, true, OrderId);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [WHEN] Map the posted invoice
        PostedInvoiceExport.MapPostedSalesInvoiceData(SalesInvoiceHeader, TempOrderHeader, TempOrderLine, OrderTaxLines);

        // [THEN] Only one line is mapped
        LibraryAssert.RecordCount(TempOrderLine, 1);
    end;

    [Test]
    procedure UnitTestExportWithoutSettingEnabled()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SyncInvoicestoShpfy: Report "Shpfy Sync Invoices to Shpfy";
        InvoiceNo: Code[20];
        PostedInvoiceSyncNotSetErr: Label 'Posted Invoice Sync is not enabled for this shop.';
        ErrorMessage: Text;
    begin
        // [SCENARIO] Sales invoice export without the setup enabled is not exported
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);
        Shop."Posted Invoice Sync" := false;
        Shop.Modify(false);

        // [GIVEN] Posted sales invoice
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [WHEN] Execute the posted sales invoice export report
        SyncInvoicestoShpfy.SetShop(Shop.Code);
        SyncInvoicestoShpfy.UseRequestPage(false);
        asserterror SyncInvoicestoShpfy.Run();
        ErrorMessage := GetLastErrorText();

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.IsTrue(ErrorMessage.Contains(PostedInvoiceSyncNotSetErr), 'Posted Invoice Sync should not be executed.');
    end;

    [Test]
    procedure UnitTestExportWithoutShopifyCustomerOrCompanySet()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        ShpfyCustomer: Record "Shpfy Customer";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Sales invoice export without the Shopify customer or company set.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);
        Shop."Posted Invoice Sync" := true;
        Shop.Modify(false);

        // [GIVEN] There is no Shopify customer or company set
        ShpfyCustomer.DeleteAll(false);

        // [GIVEN] Posted sales invoice
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [WHEN] Execute the posted sales invoice export
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(Format(-2), Format(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Order Id is not set correctly.');
    end;

    [Test]
    procedure UnitTestExportWithoutShopifyPaymentTerms()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PaymentTerms: Record "Shpfy Payment Terms";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Sales invoice export without the Shopify payment terms set up.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);
        Shop."Posted Invoice Sync" := true;
        Shop.Modify(false);

        // [GIVEN] Posted sales invoice
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] There is no Shopify payment terms set
        PaymentTerms.DeleteAll(false);

        // [WHEN] Execute the posted sales invoice export
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(Format(-2), Format(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Order Id is not set correctly.');
    end;

    [Test]
    procedure UnitTestBlankInvoicePaymentTermsWithoutPrimaryAreSkipped()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        SkippedRecord: Record "Shpfy Skipped Record";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
    begin
        Initialize();
        CreateInvoiceWithBlankPaymentTerms(SalesInvoiceHeader);
        CreatePaymentTermsMapping(1, '', false, 'NET');
        CreatePaymentTermsMapping(2, 'MAPPED', false, 'NET');
        PostedInvoiceExport.SetShop(Shop.Code);

        PostedInvoiceExport.Run(SalesInvoiceHeader);

        SalesInvoiceHeader.Get(SalesInvoiceHeader."No.");
        LibraryAssert.AreEqual(-2L, SalesInvoiceHeader."Shpfy Order Id", 'Blank invoice terms without a primary mapping must be skipped.');
        SkippedRecord.SetRange("Record ID", SalesInvoiceHeader.RecordId);
        LibraryAssert.RecordCount(SkippedRecord, 1);
    end;

    [Test]
    [HandlerFunctions('InvoicesHttpHandler')]
    procedure UnitTestBlankInvoicePaymentTermsUsePrimaryMapping()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        Initialize();
        CreateInvoiceWithBlankPaymentTerms(SalesInvoiceHeader);
        CreatePaymentTermsMapping(1, '', false, 'NET');
        CreatePaymentTermsMapping(2, '', true, 'FIXED');

        VerifyInvoicePaymentTermsRequest(SalesInvoiceHeader, 2);
    end;

    [Test]
    [HandlerFunctions('InvoicesHttpHandler')]
    procedure UnitTestInvoicePaymentTermsPreferExactMatchThenPrimary()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
    begin
        Initialize();
        CreateInvoiceWithBlankPaymentTerms(SalesInvoiceHeader);
        CreatePaymentTermsMapping(1, '', true, 'NET');
        CreatePaymentTermsMapping(2, 'MAPPED', false, 'RECEIPT');
        SalesInvoiceHeader."Payment Terms Code" := 'MAPPED';
        SalesInvoiceHeader.Modify(false);

        VerifyInvoicePaymentTermsRequest(SalesInvoiceHeader, 2);

        SalesInvoiceHeader.Get(SalesInvoiceHeader."No.");
        SalesInvoiceHeader."Payment Terms Code" := 'UNMAPPED';
        SalesInvoiceHeader.Modify(false);
        VerifyInvoicePaymentTermsRequest(SalesInvoiceHeader, 1);
    end;

    [Test]
    procedure UnitTestExportWithDefaultCustomerFromSetup()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Sales invoice export with the default customer same as the bill-to customer.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Posted sales invoice
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [GIVEN] Default customer is set to the bill-to customer
        Shop."Default Customer No." := SalesInvoiceHeader."Bill-to Customer No.";
        Shop.Modify(false);

        // [WHEN] Execute the posted sales invoice export
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(Format(-2), Format(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Order Id is not set correctly.');
        IsInitialized := false;
    end;

    [Test]
    procedure UnitTestExportWithFractionQuantity()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Sales invoice export with fraction quantity.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Posted sales invoice with fraction quantity
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, LibraryRandom.RandDec(5, 2), false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [WHEN] Execute the posted sales invoice export
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(Format(-2), Format(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Order Id is not set correctly.');
    end;

    [Test]
    procedure UnitTestExportWithCustomerTemplateSet()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Sales invoice export with Shopify customer template set up.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Posted sales invoice with fraction quantity
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [GIVEN] Created Shopify customer template
        CreateCustomerTemplate(SalesInvoiceHeader."Bill-to Customer No.");

        // [WHEN] Execute the posted sales invoice export
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(Format(-2), Format(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Order Id is not set correctly.');
        IsInitialized := false;
    end;

    [Test]
    [HandlerFunctions('InvoicesHttpHandler')]
    procedure UnitTestExportWithoutCreatedDraftOrder()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        InvoiceNo: Code[20];
    begin
        // [SCENARIO] Sales invoice export without successfuly created draft order.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Posted sales invoice with fraction quantity
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [WHEN] Execute the posted sales invoice export
        FullDraftOrder := false;
        OutboundHttpRequests.Clear();
        OutboundHttpRequests.Enqueue('DraftOrderCreate');
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(Format(-1), Format(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Order Id is not set correctly.');
    end;

    [Test]
    [HandlerFunctions('InvoicesHttpHandler')]
    procedure UnitTestSuccessfulSalesInvoiceExportUpdatesOrderInformation()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        OrderId: BigInteger;
        InvoiceNo: Code[20];
        OrderNo: Code[50];
    begin
        // [SCENARIO] Sales invoice exported successfully updates posted sales invoice with Shopify order information.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Shopify order id and no
        OrderId := LibraryRandom.RandIntInRange(10000, 99999);
        OrderNo := CopyStr(LibraryRandom.RandText(10), 1, MaxStrLen(OrderNo));

        // [GIVEN] Posted sales invoice with fraction quantity
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [WHEN] Execute the posted sales invoice export
        FullDraftOrder := true;
        ShopifyOrderId := OrderId;
        ShopifyOrderNo := OrderNo;
        OutboundHttpRequests.Clear();
        OutboundHttpRequests.Enqueue('DraftOrderCreate');
        OutboundHttpRequests.Enqueue('DraftOrderComplete');
        OutboundHttpRequests.Enqueue('FulfillmentOrder');
        OutboundHttpRequests.Enqueue('FulfillmentCreate');
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Posted sales invoice is not exported
        LibraryAssert.AreEqual(OrderId, SalesInvoiceHeader."Shpfy Order Id", 'Shpfy Order Id is not set correctly.');
        LibraryAssert.AreEqual(OrderNo, SalesInvoiceHeader."Shpfy Order No.", 'Shpfy Order No. is not set correctly.');
        IsInitialized := false;
    end;

    [Test]
    [HandlerFunctions('InvoicesHttpHandler')]
    procedure UnitTestSuccessfulSalesInvoiceExportCreatesProcessedRecord()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        InvoiceHeader: Record "Shpfy Invoice Header";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        OrderId: BigInteger;
        InvoiceNo: Code[20];
        OrderNo: Code[50];
    begin
        // [SCENARIO] Sales invoice exported successfully creates shopify invoice header record.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Shopify order id and no
        OrderId := LibraryRandom.RandIntInRange(10000, 99999);
        OrderNo := CopyStr(LibraryRandom.RandText(10), 1, MaxStrLen(OrderNo));

        // [GIVEN] Posted sales invoice with fraction quantity
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [WHEN] Execute the posted sales invoice export
        FullDraftOrder := true;
        ShopifyOrderId := OrderId;
        ShopifyOrderNo := OrderNo;
        OutboundHttpRequests.Clear();
        OutboundHttpRequests.Enqueue('DraftOrderCreate');
        OutboundHttpRequests.Enqueue('DraftOrderComplete');
        OutboundHttpRequests.Enqueue('FulfillmentOrder');
        OutboundHttpRequests.Enqueue('FulfillmentCreate');
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Shopify invoice header is created
        LibraryAssert.IsTrue(InvoiceHeader.Get(SalesInvoiceHeader."Shpfy Order Id"), 'Shpfy Invoice Header is not created.');
        IsInitialized := false;
    end;

    [Test]
    [HandlerFunctions('InvoicesHttpHandler')]
    procedure UnitTestSuccessfulSalesInvoiceExportCreatesDocumentLink()
    var
        SalesInvoiceHeader: Record "Sales Invoice Header";
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        BCDocumentTypeConvert: Codeunit "Shpfy BC Document Type Convert";
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        OrderId: BigInteger;
        InvoiceNo: Code[20];
        OrderNo: Code[50];
    begin
        // [SCENARIO] Sales invoice exported successfully creates document link.
        Initialize();

        // [GIVEN] Shopify Shop
        Shop.Get(Shop.Code);

        // [GIVEN] Shopify order id and no
        OrderId := LibraryRandom.RandIntInRange(10000, 99999);
        OrderNo := CopyStr(LibraryRandom.RandText(10), 1, MaxStrLen(OrderNo));

        // [GIVEN] Posted sales invoice with fraction quantity
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [GIVEN] Created Shopify company
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");

        // [GIVEN] Created payment terms
        CreatePrimaryPaymentTerms();

        // [WHEN] Execute the posted sales invoice export
        FullDraftOrder := true;
        ShopifyOrderId := OrderId;
        ShopifyOrderNo := OrderNo;
        OutboundHttpRequests.Clear();
        OutboundHttpRequests.Enqueue('DraftOrderCreate');
        OutboundHttpRequests.Enqueue('DraftOrderComplete');
        OutboundHttpRequests.Enqueue('FulfillmentOrder');
        OutboundHttpRequests.Enqueue('FulfillmentCreate');
        PostedInvoiceExport.SetShop(Shop.Code);
        PostedInvoiceExport.Run(SalesInvoiceHeader);
        SalesInvoiceHeader.Get(InvoiceNo);

        // [THEN] Shopify document link is created
        LibraryAssert.IsTrue(
            DocLinkToBCDoc.Get(
                "Shpfy Shop Document Type"::"Shopify Shop Order",
                SalesInvoiceHeader."Shpfy Order Id",
                BCDocumentTypeConvert.Convert(SalesInvoiceHeader),
                SalesInvoiceHeader."No."),
            'Shpfy document link is not created.'
        );
        IsInitialized := false;
    end;
    #endregion

    #region Local Procedures
    local procedure Initialize()
    var
        ShpfyCustomer: Record "Shpfy Customer";
        ShopifyCustomerTemplate: Record "Shpfy Customer Template";
        DocLinkToBCDoc: Record "Shpfy Doc. Link To Doc.";
        InvoiceHeader: Record "Shpfy Invoice Header";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        AccessToken: SecretText;
    begin
        if IsInitialized then
            exit;

        Codeunit.Run(Codeunit::"Shpfy Initialize Test");

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryInventory.CreateItem(Item);
        LibraryInventory.SetAutomaticCostAdjmtNever();
        LibrarySales.CreateCustomer(Customer);
        InitializeTest.CreateVATPostingSetup(
            Customer."Gen. Bus. Posting Group", Item."Gen. Prod. Posting Group",
            Customer."VAT Bus. Posting Group", Item."VAT Prod. Posting Group");
        ShopifyCustomerTemplate.DeleteAll(false);
        InvoiceHeader.DeleteAll(false);
        DocLinkToBCDoc.DeleteAll(false);
        ShpfyCustomer.DeleteAll(false);

        Shop := InitializeTest.CreateShop();
        Shop."Weight Unit" := Shop."Weight Unit"::Kilograms;
        Shop.Modify(false);

        AccessToken := LibraryRandom.RandText(20);
        InitializeTest.RegisterAccessTokenForShop(Shop.GetStoreName(), AccessToken);

        IsInitialized := true;
        Commit();
    end;

    local procedure CreateAndPostSalesInvoice(
        LocalItem: Record Item;
        LocalCustomer: Record Customer;
        Quantity: Decimal;
        AddComment: Boolean;
        OrderId: BigInteger
    ): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Invoice, LocalCustomer."No.");
        SalesHeader."Shpfy Order Id" := OrderId;
        SalesHeader.Modify(false);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, LocalItem."No.", Quantity);
        if AddComment then begin
            LibrarySales.CreateSalesLineSimple(SalesLine, SalesHeader);
            SalesLine."Type" := SalesLine.Type::" ";
            SalesLine.Description := 'Comment';
        end;
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, true));
    end;

    local procedure CreateAndPostShopifySalesShipment(OrderId: BigInteger): Code[20]
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        DocumentLinkMgt: Codeunit "Shpfy Document Link Mgt.";
    begin
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        SalesHeader."Shpfy Order Id" := OrderId;
        SalesHeader.Modify(false);
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 1);
        DocumentLinkMgt.CreateNewDocumentLink(
            "Shpfy Shop Document Type"::"Shopify Shop Order", OrderId,
            "Shpfy Document Type"::"Sales Order", SalesHeader."No.");
        exit(LibrarySales.PostSalesDocument(SalesHeader, true, false));
    end;

    local procedure CopySalesDocument(var ToSalesHeader: Record "Sales Header"; DocNo: Code[20])
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        CopyDocumentMgt.SetProperties(true, false, false, false, false, false, false);
        CopyDocumentMgt.CopySalesDoc("Sales Document Type From"::"Posted Invoice", DocNo, ToSalesHeader);
    end;

    local procedure CreateShopifyCustomer(CustomerNo: Code[20])
    var
        LocalCustomer: Record Customer;
        ShpfyCustomer: Record "Shpfy Customer";
    begin
        LocalCustomer.Get(CustomerNo);

        if ShopifyCustomerEmpty(LocalCustomer.SystemId) then begin
            ShpfyCustomer.Init();
            ShpfyCustomer.Id := LibraryRandom.RandInt(99999);
            ShpfyCustomer."Customer SystemId" := LocalCustomer.SystemId;
            ShpfyCustomer.Insert(false);
        end;
    end;

    local procedure CreatePrimaryPaymentTerms()
    var
        PaymentTerms: Record "Shpfy Payment Terms";
    begin
        if PrimaryPaymentTermsEmpty() then begin
            PaymentTerms.Init();
            PaymentTerms."Shop Code" := Shop.Code;
            PaymentTerms.Id := LibraryRandom.RandInt(99999);
            PaymentTerms."Is Primary" := true;
            PaymentTerms.Insert(false);
        end;
    end;

    local procedure CreateInvoiceWithBlankPaymentTerms(var SalesInvoiceHeader: Record "Sales Invoice Header")
    var
        PaymentTerms: Record "Shpfy Payment Terms";
        InvoiceNo: Code[20];
    begin
        Shop.Get(Shop.Code);
        Shop."Logging Mode" := Shop."Logging Mode"::All;
        Shop.Modify(false);
        PaymentTerms.SetRange("Shop Code", Shop.Code);
        PaymentTerms.DeleteAll(false);
        Item.Get(Item."No.");
        Item."Unit Price" := 1000.80;
        Item.Modify(false);
        InvoiceNo := CreateAndPostSalesInvoice(Item, Customer, 1, false, 0);
        SalesInvoiceHeader.Get(InvoiceNo);
        SalesInvoiceHeader."Payment Terms Code" := '';
        SalesInvoiceHeader.Modify(false);
        SalesInvoiceHeader.CalcFields("Remaining Amount");
        LibraryAssert.IsTrue(SalesInvoiceHeader."Remaining Amount" > 0, 'The payment terms fixture must be unpaid.');
        CreateShopifyCustomer(SalesInvoiceHeader."Bill-to Customer No.");
    end;

    local procedure CreatePaymentTermsMapping(Id: BigInteger; PaymentTermsCode: Code[10]; IsPrimary: Boolean; PaymentTermsType: Code[20])
    var
        PaymentTerms: Record "Shpfy Payment Terms";
    begin
        PaymentTerms."Shop Code" := Shop.Code;
        PaymentTerms.Id := Id;
        PaymentTerms."Payment Terms Code" := PaymentTermsCode;
        PaymentTerms."Is Primary" := IsPrimary;
        PaymentTerms.Type := PaymentTermsType;
        PaymentTerms.Insert(false);
    end;

    local procedure VerifyInvoicePaymentTermsRequest(SalesInvoiceHeader: Record "Sales Invoice Header"; ExpectedPaymentTermsId: BigInteger)
    var
        TempOrderHeader: Record "Shpfy Order Header" temporary;
        TempOrderLine: Record "Shpfy Order Line" temporary;
        PostedInvoiceExport: Codeunit "Shpfy Posted Invoice Export";
        DraftOrdersAPI: Codeunit "Shpfy Draft Orders API";
        OrderTaxLines: Dictionary of [Text, Decimal];
        GraphQuery: TextBuilder;
        JRequest: JsonObject;
        JQuery: JsonToken;
        Query: Text;
    begin
        FullDraftOrder := false;
        OutboundHttpRequests.Clear();
        OutboundHttpRequests.Enqueue('DraftOrderCreate');
        PostedInvoiceExport.SetShop(Shop.Code);

        PostedInvoiceExport.MapPostedSalesInvoiceData(SalesInvoiceHeader, TempOrderHeader, TempOrderLine, OrderTaxLines);
        DraftOrdersAPI.SetShop(Shop.Code);
        GraphQuery := DraftOrdersAPI.CreateDraftOrderGQLRequest(TempOrderHeader, TempOrderLine, OrderTaxLines);
        JRequest.ReadFrom(GraphQuery.ToText());
        JRequest.Get('query', JQuery);
        Query := JQuery.AsValue().AsText();
        LibraryAssert.IsTrue(
            Query.Contains('paymentTermsTemplateId: "gid://shopify/PaymentTermsTemplate/' + Format(ExpectedPaymentTermsId) + '"'),
            'The draft order must use the exact nonblank mapping or the explicit primary fallback.');

        PostedInvoiceExport.Run(SalesInvoiceHeader);

        LibraryAssert.AreEqual(0, OutboundHttpRequests.Length(), 'The invoice must reach draft order creation.');
    end;

    local procedure PrimaryPaymentTermsEmpty(): Boolean
    var
        PaymentTerms: Record "Shpfy Payment Terms";
    begin
        PaymentTerms.SetRange("Shop Code", Shop.Code);
        PaymentTerms.SetRange("Is Primary", true);
        exit(PaymentTerms.IsEmpty());
    end;

    local procedure ShopifyCustomerEmpty(CustomerId: Guid): Boolean
    var
        ShpfyCustomer: Record "Shpfy Customer";
    begin
        ShpfyCustomer.SetRange("Customer SystemId", CustomerId);
        exit(ShpfyCustomer.IsEmpty());
    end;

    local procedure CreateCustomerTemplate(CustomerNo: Code[20])
    var
        ShopifyCustomerTemplate: Record "Shpfy Customer Template";
        LibraryERM: Codeunit "Library - ERM";
    begin
        ShopifyCustomerTemplate.Init();
        ShopifyCustomerTemplate."Default Customer No." := CustomerNo;
        ShopifyCustomerTemplate."Shop Code" := Shop.Code;
        ShopifyCustomerTemplate."Country/Region Code" := LibraryERM.CreateCountryRegion();
        ShopifyCustomerTemplate.Insert(false);
    end;
    #endregion

    #region HttpClientHandler
    [HttpClientHandler]
    internal procedure InvoicesHttpHandler(Request: TestHttpRequestMessage; var Response: TestHttpResponseMessage): Boolean
    var
        Body: Text;
        ResponseKey: Text;
    begin
        if not InitializeTest.VerifyRequestUrl(Request.Path, Shop."Shopify URL") then
            exit(true);

        ResponseKey := OutboundHttpRequests.DequeueText();
        case ResponseKey of
            'DraftOrderCreate':
                if FullDraftOrder then
                    Response.Content.WriteFrom(NavApp.GetResourceAsText('Invoices/DraftOrderCreationResult.txt', TextEncoding::UTF8))
                else
                    Response.Content.WriteFrom(NavApp.GetResourceAsText('Invoices/DraftOrderEmptyResult.txt', TextEncoding::UTF8));
            'DraftOrderComplete':
                begin
                    Body := NavApp.GetResourceAsText('Invoices/DraftOrderCompleteResult.txt', TextEncoding::UTF8);
                    Response.Content.WriteFrom(StrSubstNo(Body, ShopifyOrderId, ShopifyOrderNo));
                end;
            'FulfillmentOrder':
                Response.Content.WriteFrom(NavApp.GetResourceAsText('Invoices/FulfillmentOrderResult.txt', TextEncoding::UTF8));
            'FulfillmentCreate':
                Response.Content.WriteFrom(NavApp.GetResourceAsText('Invoices/FulfillmentCreateResult.txt', TextEncoding::UTF8));
        end;
        exit(false);
    end;
    #endregion
}
