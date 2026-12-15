// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.QualityManagement;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Tracking;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.QualityManagement.Configuration.GenerationRule;
using Microsoft.QualityManagement.Configuration.SourceConfiguration;
using Microsoft.QualityManagement.Configuration.Template;
using Microsoft.QualityManagement.Document;
using Microsoft.QualityManagement.Setup;
using Microsoft.Sales.Customer;
using Microsoft.Sales.Document;
using Microsoft.Test.QualityManagement.TestLibraries;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.Journal;
using Microsoft.Warehouse.Ledger;
using Microsoft.Warehouse.Structure;
using Microsoft.Warehouse.Tracking;
using System.TestLibraries.Utilities;

codeunit 139958 "Qlty. Tests - Receiving Integ."
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    var
        LibraryAssert: Codeunit "Library Assert";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        QltyInspectionUtility: Codeunit "Qlty. Inspection Utility";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        IsInitialized: Boolean;
        WhseReceiptToTransferConfigTok: Label 'WRTOTRANSFER', Locked = true;
        ChangedDescriptionTxt: Label 'Changed by the company', Locked = true;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_LotTracked()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from a lot-tracked purchase order when receiving

        // [GIVEN] A WMS location, quality inspection template, and generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order with lot tracking is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on purchase order receive
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code, lot number, and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match purchase.');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity (base) should match.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_OnPurchPost()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        DummyReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from a purchase order without lot tracking when receiving

        // [GIVEN] A WMS location, quality inspection template, and generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A standard item (not lot-tracked) is created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] A purchase order is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, DummyReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on purchase order receive
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithWhseJournalLine_LotTracked_OnReceiptPost()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from warehouse journal line for lot-tracked item on receipt post

        // [GIVEN] A full WMS location, quality inspection template, and warehouse journal generation rule are set up
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Journal Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order with lot tracking is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt post
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptPost;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received through warehouse receipt
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code, lot number, and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match purchase.');

        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithWhseJournalLine_LotTracked_OnReceiptCreate()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from warehouse receipt line for lot-tracked item on receipt create

        // [GIVEN] A full WMS location, quality inspection template, and warehouse receipt line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Receipt Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order with lot tracking is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt create
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptCreate;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received through warehouse receipt
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code and lot number
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match purchase.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithWhseJournalLine()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        DummyReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from warehouse journal line for standard item on receipt post

        // [GIVEN] A full WMS location, quality inspection template, and warehouse journal generation rule are set up
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Journal Line", QltyInspectionGenRule);

        // [GIVEN] A standard item (not lot-tracked) is created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] A purchase order is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, DummyReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt post
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptPost;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received through warehouse receipt
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithReceiptLine_LotTracked_OnReceiptPost()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from purchase line for lot-tracked item on warehouse receipt post

        // [GIVEN] A full WMS location, quality inspection template, and purchase line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order with lot tracking is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt post
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptPost;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received through warehouse receipt
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code and lot number
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match purchase.');
        LibraryAssert.AreEqual(PurOrdPurchaseLine."Document No.", QltyInspectionHeader."Source Document No.", 'Inspection source document should be for purchase order.');
        LibraryAssert.AreEqual(PurOrdPurchaseLine."Line No.", QltyInspectionHeader."Source Document Line No.", 'Inspection source document line no. should match purchase order line.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithReceiptLine_LotTracked_OnReceiptCreate()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from purchase line for lot-tracked item on warehouse receipt create

        // [GIVEN] A full WMS location, quality inspection template, and purchase line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order with lot tracking is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt create
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptCreate;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received through warehouse receipt
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match purchase.');
        LibraryAssert.AreEqual(PurOrdPurchaseLine."Document No.", QltyInspectionHeader."Source Document No.", 'Inspection source document should be for purchase order.');
        LibraryAssert.AreEqual(PurOrdPurchaseLine."Line No.", QltyInspectionHeader."Source Document Line No.", 'Inspection source document line no. should match purchase order line.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithReceiptLine()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        DummyReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from purchase line for standard item on warehouse receipt create

        // [GIVEN] A full WMS location, quality inspection template, and purchase line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateFullWMSLocation(Location, 1);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A standard item (not lot-tracked) is created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] A purchase order is created and released
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, DummyReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt create
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptCreate;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received through warehouse receipt
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
    end;

    [Test]
    procedure AttemptCreateInspectionWithReceiptLine_Transfer_OnReceiptCreate()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO 9977] Creating a warehouse receipt for an inbound transfer order creates an inspection from a warehouse receipt line rule

        // [GIVEN] Quality management setup, a quality inspection template, and a warehouse receipt line generation rule
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Receipt Line", QltyInspectionGenRule);

        // [GIVEN] A From location, an in-transit location, and a To location that requires warehouse receipts
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, true, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        // [GIVEN] An item with inventory at the From location
        LibraryInventory.CreateItem(Item);
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, PurOrderPurchaseHeader, PurOrdPurchaseLine);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A transfer order to the To location is released and shipped
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt create
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptCreate;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] A warehouse receipt is created for the transfer order
        LibraryWarehouse.CreateWhseReceiptFromTO(TransferHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created for the transfer line at the To location
        LibraryAssert.AreEqual(BeforeCount + 1, QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(TransferLine."Document No.", QltyInspectionHeader."Source Document No.", 'Inspection source document should be the transfer order.');
        LibraryAssert.AreEqual(TransferLine."Line No.", QltyInspectionHeader."Source Document Line No.", 'Inspection source document line no. should match the transfer line.');
        LibraryAssert.AreEqual(ToLocation.Code, QltyInspectionHeader."Location Code", 'Location code should match the To location.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithReceiptLine_Transfer_LotTracked_OnReceiptCreate()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO 9977] Creating a warehouse receipt for a lot-tracked inbound transfer order creates an inspection for the shipped lot

        // [GIVEN] Quality management setup, a quality inspection template, and a warehouse receipt line generation rule
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Receipt Line", QltyInspectionGenRule);

        // [GIVEN] A From location, an in-transit location, and a To location that requires warehouse receipts
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, true, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        // [GIVEN] A lot-tracked item with inventory of one lot at the From location
        QltyInspectionUtility.CreateLotTrackedItem(Item);
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A transfer order for that lot to the To location is released and shipped
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 100);
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', ReservationEntry."Lot No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt create
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptCreate;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] A warehouse receipt is created for the transfer order
        LibraryWarehouse.CreateWhseReceiptFromTO(TransferHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created for the shipped lot of the transfer line
        LibraryAssert.AreEqual(BeforeCount + 1, QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match the shipped lot.');
        LibraryAssert.AreEqual(TransferLine."Document No.", QltyInspectionHeader."Source Document No.", 'Inspection source document should be the transfer order.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithReceiptLine_SalesReturn_OnReceiptCreate()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Customer: Record Customer;
        RtnOrderSalesHeader: Record "Sales Header";
        RtnSalesLine: Record "Sales Line";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySales: Codeunit "Library - Sales";
        BeforeCount: Integer;
    begin
        // [SCENARIO 9977] Creating a warehouse receipt for a sales return order creates an inspection from a warehouse receipt line rule

        // [GIVEN] Quality management setup, a quality inspection template, and a warehouse receipt line generation rule
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Receipt Line", QltyInspectionGenRule);

        // [GIVEN] A location that requires warehouse receipts
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, true, false);

        // [GIVEN] A released sales return order for an item at that location
        LibraryInventory.CreateItem(Item);
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesReturnOrderWithLocation(RtnOrderSalesHeader, Customer."No.", Location.Code);
        LibrarySales.CreateSalesLine(RtnSalesLine, RtnOrderSalesHeader, RtnSalesLine.Type::Item, Item."No.", 100);
        LibrarySales.ReleaseSalesDocument(RtnOrderSalesHeader);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt create
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptCreate;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] A warehouse receipt is created for the sales return order
        LibraryWarehouse.CreateWhseReceiptFromSalesReturnOrder(RtnOrderSalesHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created for the sales return line at the location
        LibraryAssert.AreEqual(BeforeCount + 1, QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(RtnSalesLine."Document No.", QltyInspectionHeader."Source Document No.", 'Inspection source document should be the sales return order.');
        LibraryAssert.AreEqual(RtnSalesLine."Line No.", QltyInspectionHeader."Source Document Line No.", 'Inspection source document line no. should match the sales return line.');
        LibraryAssert.AreEqual(Location.Code, QltyInspectionHeader."Location Code", 'Location code should match the receipt location.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AttemptCreateInspectionWithWhseJournalLine_Transfer_ReceiptLineRule_OnReceiptPost()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        WarehouseReceiptHeader: Record "Warehouse Receipt Header";
        WarehouseReceiptLine: Record "Warehouse Receipt Line";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO 9977] Posting a warehouse receipt for an inbound transfer order creates an inspection from a warehouse receipt line rule

        // [GIVEN] Quality management setup, a quality inspection template, and a warehouse receipt line generation rule
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Receipt Line", QltyInspectionGenRule);

        // [GIVEN] The generation rule is set to trigger on warehouse receipt post, so creating the receipt does not create an inspection
        QltyInspectionGenRule."Warehouse Receipt Trigger" := QltyInspectionGenRule."Warehouse Receipt Trigger"::OnWarehouseReceiptPost;
        QltyInspectionGenRule.Modify();

        // [GIVEN] A From location, an in-transit location, and a To location with bins that requires warehouse receipts
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateFullWMSLocation(ToLocation, 1);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        // [GIVEN] An item with inventory at the From location
        LibraryInventory.CreateItem(Item);
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, PurOrderPurchaseHeader, PurOrdPurchaseLine);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A transfer order to the To location is released and shipped, and a warehouse receipt is created for it
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);
        LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);
        LibraryWarehouse.CreateWhseReceiptFromTO(TransferHeader);
        WarehouseReceiptLine.SetRange("Source Type", Database::"Transfer Line");
        WarehouseReceiptLine.SetRange("Source Subtype", 1);
        WarehouseReceiptLine.SetRange("Source No.", TransferHeader."No.");
        WarehouseReceiptLine.FindFirst();
        WarehouseReceiptHeader.Get(WarehouseReceiptLine."No.");
        LibraryWarehouse.AutofillQtyToRecvWhseReceipt(WarehouseReceiptHeader);

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The warehouse receipt is posted
        LibraryWarehouse.PostWhseReceipt(WarehouseReceiptHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created for the transfer line at the To location
        LibraryAssert.AreEqual(BeforeCount + 1, QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(TransferLine."Document No.", QltyInspectionHeader."Source Document No.", 'Inspection source document should be the transfer order.');
        LibraryAssert.AreEqual(ToLocation.Code, QltyInspectionHeader."Location Code", 'Location code should match the To location.');
    end;

    [Test]
    procedure AttemptCreateInspectionOnSalesReturnPost_LotTracked()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        Customer: Record Customer;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        OrderSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        RtnOrderSalesHeader: Record "Sales Header";
        RtnSalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryRandom: Codeunit "Library - Random";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        UnitPrice: Decimal;
        UnitCost: Decimal;
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from sales return order for lot-tracked item on receive post

        // [GIVEN] A WMS location, quality inspection template, and sales line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Sales Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item with unit cost and price is created
        QltyInspectionUtility.CreateLotTrackedItem(Item);
        UnitCost := LibraryRandom.RandDecInDecimalRange(1, 10, 2);
        UnitPrice := LibraryRandom.RandDecInDecimalRange(2, 20, 2);
        Item."Unit Cost" := UnitCost;
        Item."Unit Price" := UnitPrice;
        Item.Modify();

        // [GIVEN] A purchase order is created, received, and inventory is available
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A sales order is created and shipped with lot tracking
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(OrderSalesHeader, OrderSalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, OrderSalesHeader, SalesLine.Type::Item, Item."No.", 100);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Validate("Qty. to Ship", 100);
        SalesLine.Modify();
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', ReservationEntry."Lot No.", 100);
        LibrarySales.PostSalesDocument(OrderSalesHeader, true, false);

        // [GIVEN] A sales return order is created with lot tracking and released
        LibrarySales.CreateSalesReturnOrderWithLocation(RtnOrderSalesHeader, Customer."No.", Location.Code);
        LibrarySales.CreateSalesLineWithUnitPrice(RtnSalesLine, RtnOrderSalesHeader, Item."No.", UnitPrice, 100);
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, RtnSalesLine, '', ReservationEntry."Lot No.", 100);
        LibrarySales.ReleaseSalesDocument(RtnOrderSalesHeader);

        // [GIVEN] The generation rule is set to trigger on sales return order receive
        QltyInspectionGenRule."Sales Return Trigger" := QltyInspectionGenRule."Sales Return Trigger"::OnSalesReturnOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The sales return order is posted to receive
        LibrarySales.PostSalesDocument(RtnOrderSalesHeader, true, false);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match purchase.');
    end;

    [Test]
    procedure AttemptCreateInspectionOnSalesReturnPost()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        Customer: Record Customer;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        OrderSalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        RtnOrderSalesHeader: Record "Sales Header";
        RtnSalesLine: Record "Sales Line";
        DummyReservationEntry: Record "Reservation Entry";
        LibraryRandom: Codeunit "Library - Random";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySales: Codeunit "Library - Sales";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        UnitPrice: Decimal;
        UnitCost: Decimal;
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from sales return order for standard item on receive post

        // [GIVEN] A WMS location, quality inspection template, and sales line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Sales Line", QltyInspectionGenRule);

        // [GIVEN] A standard item with unit cost and price is created
        UnitCost := LibraryRandom.RandDecInDecimalRange(1, 10, 2);
        UnitPrice := LibraryRandom.RandDecInDecimalRange(2, 20, 2);
        LibraryInventory.CreateItemWithUnitPriceAndUnitCost(Item, UnitPrice, UnitCost);

        // [GIVEN] A purchase order is created, received, and inventory is available
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, DummyReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A sales order is created and shipped
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(OrderSalesHeader, OrderSalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, OrderSalesHeader, SalesLine.Type::Item, Item."No.", 100);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Validate("Qty. to Ship", 100);
        SalesLine.Modify();
        LibrarySales.PostSalesDocument(OrderSalesHeader, true, false);

        // [GIVEN] A sales return order is created and released
        LibrarySales.CreateSalesReturnOrderWithLocation(RtnOrderSalesHeader, Customer."No.", Location.Code);
        LibrarySales.CreateSalesLineWithUnitPrice(RtnSalesLine, RtnOrderSalesHeader, Item."No.", UnitPrice, 100);
        LibrarySales.ReleaseSalesDocument(RtnOrderSalesHeader);

        // [GIVEN] The generation rule is set to trigger on sales return order receive
        QltyInspectionGenRule."Sales Return Trigger" := QltyInspectionGenRule."Sales Return Trigger"::OnSalesReturnOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The sales return order is posted to receive
        LibrarySales.PostSalesDocument(RtnOrderSalesHeader, true, false);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AttemptCreateInspectionOn_OnTransferReceivePost_LotTracked_Direct()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        OrderTransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from direct transfer order for lot-tracked item on receive post

        // [GIVEN] From and To locations are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, false, false);

        // [GIVEN] A quality inspection template and transfer line generation rule are set up
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Transfer Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created with lot number series
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order is created, received at From location, and inventory is available with lot tracking
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A direct transfer order is created from From location to To location with lot tracking
        OrderTransferHeader.Init();
        OrderTransferHeader.Insert(true);
        OrderTransferHeader.Validate("Transfer-from Code", FromLocation.Code);
        OrderTransferHeader.Validate("Transfer-to Code", ToLocation.Code);
        OrderTransferHeader.Validate("Direct Transfer", true);
        OrderTransferHeader.Modify();

        LibraryWarehouse.CreateTransferLine(OrderTransferHeader, TransferLine, Item."No.", 100);
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', ReservationEntry."Lot No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(OrderTransferHeader);

        // [GIVEN] The generation rule is set to trigger on transfer order receive post
        QltyInspectionGenRule."Transfer Order Trigger" := QltyInspectionGenRule."Transfer Order Trigger"::OnTransferOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The transfer order is posted to receive
        Codeunit.Run(Codeunit::"TransferOrder-Post Transfer", OrderTransferHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code, location, lot number, and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ToLocation.Code, QltyInspectionHeader."Location Code", 'Location code should match the "To" Location');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Lot no. should match source');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure AttemptCreateInspectionOn_OnTransferReceivePost_Direct()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        OrderTransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        UnusedReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from direct transfer order for standard item on receive post

        // [GIVEN] From and To locations are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, false, false);

        // [GIVEN] A quality inspection template and transfer line generation rule are set up
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Transfer Line", QltyInspectionGenRule);

        // [GIVEN] A standard item is created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] A purchase order is created, received at From location, and inventory is available
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, UnusedReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A direct transfer order is created from From location to To location and released
        OrderTransferHeader.Init();
        OrderTransferHeader.Insert(true);
        OrderTransferHeader.Validate("Transfer-from Code", FromLocation.Code);
        OrderTransferHeader.Validate("Transfer-to Code", ToLocation.Code);
        OrderTransferHeader.Validate("Direct Transfer", true);
        OrderTransferHeader.Modify();

        LibraryWarehouse.CreateTransferLine(OrderTransferHeader, TransferLine, Item."No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(OrderTransferHeader);

        // [GIVEN] The generation rule is set to trigger on transfer order receive post
        QltyInspectionGenRule."Transfer Order Trigger" := QltyInspectionGenRule."Transfer Order Trigger"::OnTransferOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The transfer order is posted to receive
        Codeunit.Run(Codeunit::"TransferOrder-Post Transfer", OrderTransferHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code, location, and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ToLocation.Code, QltyInspectionHeader."Location Code", 'Location code should match the "To" Location');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure AttemptCreateInspectionOn_OnTransferReceivePost_LotTracked()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        OrderTransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from transfer order with in-transit for lot-tracked item on receive post

        // [GIVEN] From, To, and In-Transit locations are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, false, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        // [GIVEN] A quality inspection template and transfer line generation rule are set up
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Transfer Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created with lot number series
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order is created, received at From location, and inventory is available with lot tracking
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A transfer order is created with in-transit location, lot tracking is assigned, and it is released
        LibraryWarehouse.CreateTransferHeader(OrderTransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(OrderTransferHeader, TransferLine, Item."No.", 100);
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', ReservationEntry."Lot No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(OrderTransferHeader);

        // [GIVEN] The generation rule is set to trigger on transfer order receive post
        QltyInspectionGenRule."Transfer Order Trigger" := QltyInspectionGenRule."Transfer Order Trigger"::OnTransferOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The transfer order is posted to ship and receive
        LibraryWarehouse.PostTransferOrder(OrderTransferHeader, true, true);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code, location, lot number, and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ToLocation.Code, QltyInspectionHeader."Location Code", 'Location code should match the "To" Location');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match source');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure AttemptCreateInspectionOn_OnTransferReceivePost_MultipleLots_UsesLotQuantity()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        ItemJournalTemplate: Record "Item Journal Template";
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
        OrderTransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryUtility: Codeunit "Library - Utility";
        FirstLotNo: Code[50];
        SecondLotNo: Code[50];
        BeforeCount: Integer;
    begin
        // [SCENARIO 654801] Transfer receipt inspections for a line split across several lots use each lot quantity, not the transfer line total

        // [GIVEN] From, To, and In-Transit locations are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, false, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        // [GIVEN] A quality inspection template and transfer line generation rule are set up
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Transfer Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item with 2 units of lot A and 4 units of lot B at the From location
        QltyInspectionUtility.CreateLotTrackedItem(Item);
        FirstLotNo := LibraryUtility.GenerateGUID();
        SecondLotNo := LibraryUtility.GenerateGUID();
        LibraryInventory.CreateItemJournalTemplateByType(ItemJournalTemplate, ItemJournalTemplate.Type::Item);
        LibraryInventory.CreateItemJournalBatch(ItemJournalBatch, ItemJournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(ItemJournalLine, ItemJournalTemplate.Name, ItemJournalBatch.Name, ItemJournalLine."Entry Type"::"Positive Adjmt.", Item."No.", 6);
        ItemJournalLine.Validate("Location Code", FromLocation.Code);
        ItemJournalLine.Modify(true);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', FirstLotNo, 2);
        LibraryItemTracking.CreateItemJournalLineItemTracking(ReservationEntry, ItemJournalLine, '', SecondLotNo, 4);
        LibraryInventory.PostItemJournalLine(ItemJournalTemplate.Name, ItemJournalBatch.Name);

        // [GIVEN] A released transfer order with one line of 6 split into lot A = 2 and lot B = 4
        LibraryWarehouse.CreateTransferHeader(OrderTransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(OrderTransferHeader, TransferLine, Item."No.", 6);
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', FirstLotNo, 2);
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', SecondLotNo, 4);
        LibraryWarehouse.ReleaseTransferOrder(OrderTransferHeader);

        // [GIVEN] The generation rule is set to trigger on transfer order receive post
        QltyInspectionGenRule."Transfer Order Trigger" := QltyInspectionGenRule."Transfer Order Trigger"::OnTransferOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The transfer order is posted to ship and receive
        LibraryWarehouse.PostTransferOrder(OrderTransferHeader, true, true);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One inspection per lot is created, each with the quantity of its own lot
        LibraryAssert.AreEqual(BeforeCount + 2, QltyInspectionHeader.Count(), 'Should be one inspection per lot.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.SetRange("Source Lot No.", FirstLotNo);
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(2, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match the first lot quantity.');
        QltyInspectionHeader.SetRange("Source Lot No.", SecondLotNo);
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(4, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match the second lot quantity.');
    end;

    [Test]
    procedure AttemptCreateInspectionOn_OnTransferReceivePost()
    var
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        OrderTransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        DummyReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        UnusedItemVariant: Code[10];
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from transfer order with in-transit for standard item on receive post

        // [GIVEN] From, To, and In-Transit locations are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(FromLocation, false, false, false, false, false);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, false, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        // [GIVEN] A quality inspection template and transfer line generation rule are set up
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Transfer Line", QltyInspectionGenRule);

        // [GIVEN] A standard item is created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] A purchase order is created, received at From location, and inventory is available
        UnusedItemVariant := '';
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, Vendor, UnusedItemVariant, PurOrderPurchaseHeader, PurOrdPurchaseLine, DummyReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        // [GIVEN] A transfer order is created with in-transit location and released
        LibraryWarehouse.CreateTransferHeader(OrderTransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(OrderTransferHeader, TransferLine, Item."No.", 100);
        LibraryWarehouse.ReleaseTransferOrder(OrderTransferHeader);

        // [GIVEN] The generation rule is set to trigger on transfer order receive post
        QltyInspectionGenRule."Transfer Order Trigger" := QltyInspectionGenRule."Transfer Order Trigger"::OnTransferOrderPostReceive;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The transfer order is posted to ship and receive
        LibraryWarehouse.PostTransferOrder(OrderTransferHeader, true, true);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code, location, and quantity
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ToLocation.Code, QltyInspectionHeader."Location Code", 'Location code should match the "To" Location');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure WarehouseIntegration_AttemptCreateInspectionWithWhseJournalLine()
    var
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyManagementSetup: Record "Qlty. Management Setup";
        Location: Record Location;
        WarehouseJournalTemplate: Record "Warehouse Journal Template";
        WarehouseJournalBatch: Record "Warehouse Journal Batch";
        ReclassWarehouseJournalLine: Record "Warehouse Journal Line";
        ReclassWarehouseJournalWhseItemTrackingLine: Record "Whse. Item Tracking Line";
        Item: Record Item;
        Bin: Record Bin;
        WarehouseEntry: Record "Warehouse Entry";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        QltyInspectionHeaderForCounting: Record "Qlty. Inspection Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from warehouse journal line with warehouse movement integration

        // [GIVEN] Setup is ensured and a quality inspection template is created
        Initialize();
        LibraryERMCountryData.CreateVATData();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 1);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Entry", QltyInspectionGenRule);

        // [GIVEN] A full WMS location is created with bins and zones
        LibraryWarehouse.CreateFullWMSLocation(Location, 3);

        // [GIVEN] A warehouse journal template and batch are created for reclassification
        QltyManagementSetup.Get();
        LibraryWarehouse.CreateWhseJournalTemplate(WarehouseJournalTemplate, WarehouseJournalTemplate.Type::Reclassification);
        LibraryWarehouse.CreateWhseJournalBatch(WarehouseJournalBatch, WarehouseJournalTemplate.Name, Location.Code);
        QltyManagementSetup."Whse. Reclass. Batch Name" := WarehouseJournalBatch.Name;
        QltyManagementSetup.Modify();

        // [GIVEN] A lot-tracked item is created with lot number series
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order is created, received, and inventory is available with lot tracking
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, PurchaseHeader, PurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurchaseHeader, PurchaseLine);

        // [GIVEN] A warehouse entry is found for the received lot-tracked item in a bin
        WarehouseEntry.SetRange("Entry Type", WarehouseEntry."Entry Type"::Movement);
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Lot No.", ReservationEntry."Lot No.");
        WarehouseEntry.SetFilter("Zone Code", '<>%1', 'RECEIVE');
        WarehouseEntry.FindFirst();

        // [GIVEN] A warehouse reclassification journal line is created to move items between bins
        QltyInspectionUtility.SetCurrLocationWhseEmployee(Location.Code);
        QltyInspectionUtility.CreateReclassWhseJournalLine(ReclassWarehouseJournalLine, WarehouseJournalTemplate.Name, WarehouseJournalBatch.Name, Location.Code,
            WarehouseEntry."Zone Code", WarehouseEntry."Bin Code", ReclassWarehouseJournalLine."Entry Type"::Movement, Item."No.", 50);

        Bin.SetRange("Location Code", Location.Code);
        Bin.SetRange("Zone Code", WarehouseEntry."Zone Code");
        Bin.SetFilter(Code, '<>%1', WarehouseEntry."Bin Code");
        Bin.FindFirst();

        ReclassWarehouseJournalLine."From Zone Code" := WarehouseEntry."Zone Code";
        ReclassWarehouseJournalLine."From Bin Code" := WarehouseEntry."Bin Code";
        ReclassWarehouseJournalLine."To Zone Code" := WarehouseEntry."Zone Code";
        ReclassWarehouseJournalLine."To Bin Code" := Bin.Code;
        ReclassWarehouseJournalLine."Lot No." := ReservationEntry."Lot No.";
        ReclassWarehouseJournalLine."New Lot No." := ReclassWarehouseJournalLine."Lot No.";
        ReclassWarehouseJournalLine."Source Line No." := PurchaseLine."Line No.";
        ReclassWarehouseJournalLine."Source Type" := Database::"Purchase Line";
        ReclassWarehouseJournalLine."Source Subtype" := PurchaseHeader."Document Type".AsInteger();
        ReclassWarehouseJournalLine."Source No." := PurchaseHeader."No.";
        ReclassWarehouseJournalLine.Modify();
        LibraryItemTracking.CreateWhseJournalLineItemTracking(ReclassWarehouseJournalWhseItemTrackingLine, ReclassWarehouseJournalLine, '', ReservationEntry."Lot No.", 50);
        ReclassWarehouseJournalWhseItemTrackingLine."New Lot No." := ReclassWarehouseJournalWhseItemTrackingLine."Lot No.";
        ReclassWarehouseJournalWhseItemTrackingLine.Modify();

        // [GIVEN] The generation rule is set to trigger on warehouse movement register
        QltyInspectionGenRule."Warehouse Movement Trigger" := QltyInspectionGenRule."Warehouse Movement Trigger"::OnWhseMovementRegister;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeaderForCounting.Count();

        // [WHEN] The warehouse journal line is registered
        LibraryWarehouse.RegisterWhseJournalLine(WarehouseJournalTemplate.Name, WarehouseJournalBatch.Name, Location.Code, true);

        // [THEN] One quality inspection is created with matching template code, lot number, and quantity
        LibraryAssert.AreEqual(BeforeCount + 1, QltyInspectionHeaderForCounting.Count(), 'Should be one new inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match.');
        LibraryAssert.AreEqual(50, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match.');
    end;

    [Test]
    procedure WarehouseIntegration_CreateInspectionDuringReceive()
    var
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyManagementSetup: Record "Qlty. Management Setup";
        Location: Record Location;
        WarehouseJournalTemplate: Record "Warehouse Journal Template";
        WarehouseJournalBatch: Record "Warehouse Journal Batch";
        Item: Record Item;
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        ForCountQltyInspectionHeader: Record "Qlty. Inspection Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        OrdQltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection during warehouse receipt process for lot-tracked items into bin

        // [GIVEN] Quality management setup with template and warehouse entry generation rule are configured
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 1);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Entry", QltyInspectionGenRule);

        // [GIVEN] A full WMS location with warehouse journal template and batch are set up
        LibraryWarehouse.CreateFullWMSLocation(Location, 3);

        QltyManagementSetup.Get();
        LibraryWarehouse.CreateWhseJournalTemplate(WarehouseJournalTemplate, WarehouseJournalTemplate.Type::Reclassification);
        LibraryWarehouse.CreateWhseJournalBatch(WarehouseJournalBatch, WarehouseJournalTemplate.Name, Location.Code);
        QltyManagementSetup."Whse. Reclass. Batch Name" := WarehouseJournalBatch.Name;
        QltyManagementSetup.Modify();

        // [GIVEN] The generation rule is set to trigger on movement into bin and a lot-tracked item is created
        QltyInspectionGenRule."Warehouse Movement Trigger" := QltyInspectionGenRule."Warehouse Movement Trigger"::OnWhseMovementRegister;
        QltyInspectionGenRule.Modify();

        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order is created and released
        OrdQltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, PurchaseHeader, PurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);

        BeforeCount := ForCountQltyInspectionHeader.Count();

        // [WHEN] The purchase order is received
        OrdQltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurchaseHeader, PurchaseLine);

        // [THEN] One quality inspection is created with matching template code, lot number, and full received quantity
        LibraryAssert.AreEqual(BeforeCount + 1, ForCountQltyInspectionHeader.Count(), 'Should be one new inspection created during receive.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match.');
        LibraryAssert.AreEqual(100, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match full received quantity.');
    end;

    [Test]
    procedure WarehouseIntegration_SalesPickShipBin()
    var
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        Location: Record Location;
        Zone: Record Zone;
        BinType: Record "Bin Type";
        WarehouseEntry: Record "Warehouse Entry";
        Item: Record Item;
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        ForCountQltyInspectionHeader: Record "Qlty. Inspection Header";
        Customer: Record Customer;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        OrdQltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection during warehouse pick operation from storage bin to ship bin for sales order

        // [GIVEN] Quality management setup with template and warehouse entry generation rule are configured
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 1);
        QltyInspectionGenRule.DeleteAll();

        // [GIVEN] A full WMS location is created and a lot-tracked item is available in inventory
        LibraryWarehouse.CreateFullWMSLocation(Location, 3);

        QltyInspectionUtility.CreateLotTrackedItem(Item);
        OrdQltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, PurchaseHeader, PurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        OrdQltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurchaseHeader, PurchaseLine);

        // [GIVEN] A warehouse entry is found and the bin type is configured for picking
        WarehouseEntry.SetRange("Entry Type", WarehouseEntry."Entry Type"::Movement);
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Lot No.", ReservationEntry."Lot No.");
        WarehouseEntry.SetFilter("Zone Code", '<>%1', 'RECEIVE');
        WarehouseEntry.FindFirst();

        Zone.Get(Location.Code, WarehouseEntry."Zone Code");
        BinType.Get(Zone."Bin Type Code");
        if not BinType.Pick then begin
            BinType.Pick := true;
            BinType.Modify();
        end;

        // [GIVEN] A sales order is created with lot tracking and warehouse shipment is prepared
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 50);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Modify();
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', ReservationEntry."Lot No.", 50);
        LibrarySales.ReleaseSalesDocument(SalesHeader);

        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        WarehouseShipmentHeader.SetRange("Location Code", Location.Code);
        WarehouseShipmentHeader.FindFirst();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [GIVEN] The generation rule is set to trigger on movement into bin
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Entry", QltyInspectionGenRule);
        QltyInspectionGenRule."Warehouse Movement Trigger" := QltyInspectionGenRule."Warehouse Movement Trigger"::OnWhseMovementRegister;
        QltyInspectionGenRule.Modify();

        BeforeCount := ForCountQltyInspectionHeader.Count();

        // [WHEN] The warehouse pick activity is registered to move items to ship bin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Item No.", Item."No.");
        WarehouseActivityLine.SetRange("Location Code", Location.Code);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] One quality inspection is created with matching template code, lot number, and picked quantity
        LibraryAssert.AreEqual(BeforeCount + 1, ForCountQltyInspectionHeader.Count(), 'Should be one new inspection created during warehouse pick to ship bin.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match.');
        LibraryAssert.AreEqual(50, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match picked quantity.');
    end;

    [Test]
    procedure WarehouseIntegration_SalesPickShipBin_PartialPick_UsesMovedQuantity()
    var
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        Location: Record Location;
        Zone: Record Zone;
        BinType: Record "Bin Type";
        WarehouseEntry: Record "Warehouse Entry";
        Item: Record Item;
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        ForCountQltyInspectionHeader: Record "Qlty. Inspection Header";
        Customer: Record Customer;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        ReservationEntry: Record "Reservation Entry";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        OrdQltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO 654801] A partial warehouse pick creates an inspection with the moved quantity, not the quantity to handle of the source document tracking

        // [GIVEN] A full WMS location with a lot-tracked item in inventory and a pickable storage bin
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 1);
        QltyInspectionGenRule.DeleteAll();
        LibraryWarehouse.CreateFullWMSLocation(Location, 3);
        QltyInspectionUtility.CreateLotTrackedItem(Item);
        OrdQltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, PurchaseHeader, PurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        OrdQltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurchaseHeader, PurchaseLine);

        WarehouseEntry.SetRange("Entry Type", WarehouseEntry."Entry Type"::Movement);
        WarehouseEntry.SetRange("Location Code", Location.Code);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Lot No.", ReservationEntry."Lot No.");
        WarehouseEntry.SetFilter("Zone Code", '<>%1', 'RECEIVE');
        WarehouseEntry.FindFirst();
        Zone.Get(Location.Code, WarehouseEntry."Zone Code");
        BinType.Get(Zone."Bin Type Code");
        if not BinType.Pick then begin
            BinType.Pick := true;
            BinType.Modify();
        end;

        // [GIVEN] A lot-tracked sales order of 50 with a warehouse shipment and a pick
        LibrarySales.CreateCustomer(Customer);
        LibrarySales.CreateSalesHeader(SalesHeader, SalesHeader."Document Type"::Order, Customer."No.");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 50);
        SalesLine.Validate("Location Code", Location.Code);
        SalesLine.Modify();
        LibraryItemTracking.CreateSalesOrderItemTracking(ReservationEntry, SalesLine, '', ReservationEntry."Lot No.", 50);
        LibrarySales.ReleaseSalesDocument(SalesHeader);
        LibraryWarehouse.CreateWhseShipmentFromSO(SalesHeader);
        WarehouseShipmentHeader.SetRange("Location Code", Location.Code);
        WarehouseShipmentHeader.FindFirst();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [GIVEN] A generation rule triggered on warehouse movement register
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Entry", QltyInspectionGenRule);
        QltyInspectionGenRule."Warehouse Movement Trigger" := QltyInspectionGenRule."Warehouse Movement Trigger"::OnWhseMovementRegister;
        QltyInspectionGenRule.Modify();

        // [GIVEN] Only 30 of the 50 units are set to be handled on the pick
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Item No.", Item."No.");
        WarehouseActivityLine.SetRange("Location Code", Location.Code);
        WarehouseActivityLine.FindSet(true);
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        repeat
            WarehouseActivityLine.Validate("Qty. to Handle", 30);
            WarehouseActivityLine.Modify(true);
        until WarehouseActivityLine.Next() = 0;

        BeforeCount := ForCountQltyInspectionHeader.Count();

        // [WHEN] The partial pick is registered
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] One inspection is created with the moved quantity
        LibraryAssert.AreEqual(BeforeCount + 1, ForCountQltyInspectionHeader.Count(), 'Should be one new inspection created during the partial warehouse pick.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(30, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match the moved quantity.');
    end;

    [Test]
    procedure WarehouseIntegration_TransferPickShipBin()
    var
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        FromLocation: Record Location;
        ToLocation: Record Location;
        InTransitLocation: Record Location;
        Zone: Record Zone;
        BinType: Record "Bin Type";
        WarehouseEntry: Record "Warehouse Entry";
        Item: Record Item;
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        ForCountQltyInspectionHeader: Record "Qlty. Inspection Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        ReservationEntry: Record "Reservation Entry";
        WarehouseShipmentHeader: Record "Warehouse Shipment Header";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection during warehouse pick operation from storage bin to ship bin for transfer order

        // [GIVEN] Quality management setup with template and warehouse entry generation rule are configured
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 1);
        QltyInspectionGenRule.DeleteAll();

        // [GIVEN] From, To, and In-Transit locations are set up with lot-tracked item in inventory
        LibraryWarehouse.CreateFullWMSLocation(FromLocation, 3);
        LibraryWarehouse.CreateLocationWMS(ToLocation, false, false, false, false, false);
        LibraryWarehouse.CreateInTransitLocation(InTransitLocation);

        QltyInspectionUtility.CreateLotTrackedItem(Item);
        QltyPurOrderGenerator.CreatePurchaseOrder(100, FromLocation, Item, PurchaseHeader, PurchaseLine, ReservationEntry);
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        QltyPurOrderGenerator.ReceivePurchaseOrder(FromLocation, PurchaseHeader, PurchaseLine);

        // [GIVEN] A warehouse entry is found and the bin type is configured for picking
        WarehouseEntry.SetRange("Entry Type", WarehouseEntry."Entry Type"::Movement);
        WarehouseEntry.SetRange("Location Code", FromLocation.Code);
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Lot No.", ReservationEntry."Lot No.");
        WarehouseEntry.SetFilter("Zone Code", '<>%1', 'RECEIVE');
        WarehouseEntry.FindFirst();

        Zone.Get(FromLocation.Code, WarehouseEntry."Zone Code");
        BinType.Get(Zone."Bin Type Code");
        if not BinType.Pick then begin
            BinType.Pick := true;
            BinType.Modify();
        end;

        // [GIVEN] A transfer order is created with lot tracking and warehouse shipment is prepared
        LibraryWarehouse.CreateTransferHeader(TransferHeader, FromLocation.Code, ToLocation.Code, InTransitLocation.Code);
        LibraryWarehouse.CreateTransferLine(TransferHeader, TransferLine, Item."No.", 50);
        LibraryItemTracking.CreateTransferOrderItemTracking(ReservationEntry, TransferLine, '', ReservationEntry."Lot No.", 50);
        LibraryWarehouse.ReleaseTransferOrder(TransferHeader);

        LibraryWarehouse.CreateWhseShipmentFromTO(TransferHeader);
        WarehouseShipmentHeader.SetRange("Location Code", FromLocation.Code);
        WarehouseShipmentHeader.FindFirst();
        LibraryWarehouse.CreatePick(WarehouseShipmentHeader);

        // [GIVEN] The generation rule is set to trigger on movement into bin
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Warehouse Entry", QltyInspectionGenRule);
        QltyInspectionGenRule."Warehouse Movement Trigger" := QltyInspectionGenRule."Warehouse Movement Trigger"::OnWhseMovementRegister;
        QltyInspectionGenRule.Modify();

        BeforeCount := ForCountQltyInspectionHeader.Count();

        // [WHEN] The warehouse pick activity is registered to move items to ship bin
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityLine."Activity Type"::Pick);
        WarehouseActivityLine.SetRange("Item No.", Item."No.");
        WarehouseActivityLine.SetRange("Location Code", FromLocation.Code);
        WarehouseActivityLine.FindFirst();
        WarehouseActivityHeader.Get(WarehouseActivityHeader.Type::Pick, WarehouseActivityLine."No.");
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.RegisterWhseActivity(WarehouseActivityHeader);

        // [THEN] One quality inspection is created with matching template code, lot number, and picked quantity
        LibraryAssert.AreEqual(BeforeCount + 1, ForCountQltyInspectionHeader.Count(), 'Should be one new inspection created during warehouse pick to ship bin.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(ReservationEntry."Lot No.", QltyInspectionHeader."Source Lot No.", 'Inspection lot no. should match.');
        LibraryAssert.AreEqual(50, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match picked quantity.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_MultiLot_OnPurchRelease()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        QltyManagementSetup: Record "Qlty. Management Setup";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        FirstReservationEntry: Record "Reservation Entry";
        SecondReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create quality inspections from purchase line with multiple lot tracking on purchase release

        // [GIVEN] A WMS location and quality inspection template with purchase line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        LibrarySetupStorage.Save(Database::"Qlty. Management Setup");
        QltyManagementSetup.Get();
        QltyManagementSetup."Inspection Creation Option" := QltyManagementSetup."Inspection Creation Option"::"Always create new inspection";
        QltyManagementSetup.Modify();

        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created with lot number series
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order is created with one reservation entry
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, '', PurOrderPurchaseHeader, PurOrdPurchaseLine, FirstReservationEntry);

        // [GIVEN] The reservation entry is split into two lots of 50 each
        SecondReservationEntry.TransferFields(FirstReservationEntry);
        SecondReservationEntry."Entry No." := 0;
        SecondReservationEntry.Validate("Quantity (Base)", 50);
        FirstReservationEntry.Validate("Quantity (Base)", 50);
        FirstReservationEntry.Modify();
        SecondReservationEntry.Insert();

        // [GIVEN] The generation rule is set to trigger on purchase order release
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderRelease;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is released
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] Two quality inspections are created, each with matching template code and quantity of 50
        LibraryAssert.AreEqual((BeforeCount + 2), QltyInspectionHeader.Count(), 'Should be two inspections created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindSet();
        repeat
            LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
            LibraryAssert.AreEqual(50, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity(base) should match reservation entry quantity, not qty. to receive.');
        until QltyInspectionHeader.Next() = 0;

        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_LotTracked_Unassigned_OnPurchRelease()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from purchase line with lot-tracked item but unassigned lot on purchase release

        // [GIVEN] A WMS location and quality inspection template with purchase line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A lot-tracked item is created with lot number series
        QltyInspectionUtility.CreateLotTrackedItem(Item);

        // [GIVEN] A purchase order is created with a reservation entry that is then deleted to simulate unassigned lot
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, '', PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);

        ReservationEntry.Delete();

        // [GIVEN] The generation rule is set to trigger on purchase order release
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderRelease;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [GIVEN] The quantity to receive is set to 50
        PurOrdPurchaseLine.Validate("Qty. to Receive (Base)", 50);
        PurOrdPurchaseLine.Modify();

        // [WHEN] The purchase order is released
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code and quantity matching qty. to receive
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(50, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity (base) should match qty. to receive.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLine_Untracked_OnPurchRelease()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        DummyReservationEntry: Record "Reservation Entry";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        // [SCENARIO] Create a quality inspection from purchase line with untracked item on purchase release

        // [GIVEN] A WMS location and quality inspection template with purchase line generation rule are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        // [GIVEN] A standard item without item tracking is created
        LibraryInventory.CreateItem(Item);

        // [GIVEN] A purchase order is created for the untracked item
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, Vendor, '', PurOrderPurchaseHeader, PurOrdPurchaseLine, DummyReservationEntry);

        // [GIVEN] The generation rule is set to trigger on purchase order release
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderRelease;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        // [GIVEN] The quantity to receive is set to 50
        PurOrdPurchaseLine.Validate("Qty. to Receive (Base)", 50);
        PurOrdPurchaseLine.Modify();

        // [WHEN] The purchase order is released
        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One quality inspection is created with matching template code and quantity matching qty. to receive
        LibraryAssert.AreEqual((BeforeCount + 1), QltyInspectionHeader.Count(), 'Should be one inspection created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindFirst();
        LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
        LibraryAssert.AreEqual(50, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity (base) should match qty. to receive.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_SerialTracked_OnPurchRelease()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        IWXOrdQltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        BeforeCount: Integer;
    begin
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);

        QltyInspectionUtility.CreateSerialTrackedItem(Item);

        IWXOrdQltyPurOrderGenerator.CreatePurchaseOrder(2, Location, Item, Vendor, '', PurOrderPurchaseHeader, PurOrdPurchaseLine, ReservationEntry);

        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderRelease;
        QltyInspectionGenRule.Modify();

        BeforeCount := QltyInspectionHeader.Count();

        LibraryPurchase.ReleasePurchaseDocument(PurOrderPurchaseHeader);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        LibraryAssert.AreEqual(BeforeCount + 2, QltyInspectionHeader.Count(), 'Should be two inspections created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindSet();
        repeat
            LibraryAssert.AreEqual(QltyInspectionTemplateHdr.Code, QltyInspectionHeader."Template Code", 'Template code should match provided template');
            LibraryAssert.AreEqual(1, QltyInspectionHeader."Source Quantity (Base)", 'Inspection quantity (base) should be 1 for serial-tracked items.');
        until QltyInspectionHeader.Next() = 0;
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_OnPurchPost_ClearsTrackingBufferFilters()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        QltyReceivingBufferSubscr: Codeunit "Qlty. Receiving Buffer Subscr.";
        BeforeCount: Integer;
    begin
        // [SCENARIO 9979] Receiving a purchase order hands the posting tracking buffer back without the filter the receiving integration applied to it

        // [GIVEN] A location, quality inspection template, and generation rule triggered on purchase order receive are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderPostReceive;
        QltyInspectionGenRule.Modify();

        // [GIVEN] A purchase order for a lot-tracked item
        QltyInspectionUtility.CreateLotTrackedItem(Item);
        QltyPurOrderGenerator.CreatePurchaseOrder(100, Location, Item, PurOrderPurchaseHeader, PurOrdPurchaseLine);

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received
        BindSubscription(QltyReceivingBufferSubscr);
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);
        UnbindSubscription(QltyReceivingBufferSubscr);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] The receiving integration ran and created the inspection
        LibraryAssert.AreEqual(BeforeCount + 1, QltyInspectionHeader.Count(), 'Should be one inspection created.');

        // [THEN] Posting stores its item tracking with no "Quantity Handled (Base)" filter left on its buffer
        LibraryAssert.IsTrue(QltyReceivingBufferSubscr.WasInsertTrackingSpecificationRaised(), 'Posting should store the item tracking of the received line.');
        LibraryAssert.AreEqual('', QltyReceivingBufferSubscr.GetQtyHandledFilterOnInsertTrackingSpecification(), 'The receiving integration must not leave a filter on the posting tracking buffer.');
    end;

    [Test]
    procedure AttemptCreateInspectionWithPurchaseLineAndTracking_MultiLot_OnPurchPost_PassesSingleTrackingRecord()
    var
        Location: Record Location;
        QltyInspectionTemplateHdr: Record "Qlty. Inspection Template Hdr.";
        QltyInspectionGenRule: Record "Qlty. Inspection Gen. Rule";
        QltyInspectionHeader: Record "Qlty. Inspection Header";
        Item: Record Item;
        Vendor: Record Vendor;
        PurOrderPurchaseHeader: Record "Purchase Header";
        PurOrdPurchaseLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryUtility: Codeunit "Library - Utility";
        QltyPurOrderGenerator: Codeunit "Qlty. Pur. Order Generator";
        QltyReceivingBufferSubscr: Codeunit "Qlty. Receiving Buffer Subscr.";
        AttemptTrackingBufferCount: Integer;
        InspectedLotNos: List of [Code[50]];
        FirstLotNo: Code[50];
        SecondLotNo: Code[50];
        BeforeCount: Integer;
    begin
        // [SCENARIO 9979] Receiving a purchase line with two lots hands each inspection attempt a buffer holding only its own lot

        // [GIVEN] A location, quality inspection template, and generation rule triggered on purchase order receive are set up
        Initialize();
        LibraryWarehouse.CreateLocationWMS(Location, false, false, false, false, false);
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.CreateTemplate(QltyInspectionTemplateHdr, 3);
        QltyInspectionGenRule.DeleteAll();
        QltyInspectionUtility.CreatePrioritizedRule(QltyInspectionTemplateHdr, Database::"Purchase Line", QltyInspectionGenRule);
        QltyInspectionGenRule."Purchase Order Trigger" := QltyInspectionGenRule."Purchase Order Trigger"::OnPurchaseOrderPostReceive;
        QltyInspectionGenRule.Modify();

        // [GIVEN] A purchase order line for a lot-tracked item, tracked as two lots of 40 and 60
        QltyInspectionUtility.CreateLotTrackedItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchaseOrderWithLocation(PurOrderPurchaseHeader, Vendor."No.", Location.Code);
        LibraryPurchase.CreatePurchaseLine(PurOrdPurchaseLine, PurOrderPurchaseHeader, PurOrdPurchaseLine.Type::Item, Item."No.", 100);
        FirstLotNo := LibraryUtility.GenerateRandomCode(ReservationEntry.FieldNo("Lot No."), Database::"Reservation Entry");
        LibraryItemTracking.CreatePurchOrderItemTracking(ReservationEntry, PurOrdPurchaseLine, '', FirstLotNo, 40);
        SecondLotNo := LibraryUtility.GenerateRandomCode(ReservationEntry.FieldNo("Lot No."), Database::"Reservation Entry");
        LibraryItemTracking.CreatePurchOrderItemTracking(ReservationEntry, PurOrdPurchaseLine, '', SecondLotNo, 60);

        BeforeCount := QltyInspectionHeader.Count();

        // [WHEN] The purchase order is received
        BindSubscription(QltyReceivingBufferSubscr);
        QltyPurOrderGenerator.ReceivePurchaseOrder(Location, PurOrderPurchaseHeader, PurOrdPurchaseLine);
        UnbindSubscription(QltyReceivingBufferSubscr);

        QltyInspectionGenRule.Delete();
        QltyInspectionTemplateHdr.Delete();

        // [THEN] One inspection attempt is made per lot, each handed a buffer that holds only that lot
        LibraryAssert.AreEqual(2, QltyReceivingBufferSubscr.GetAttemptTrackingBufferCounts().Count(), 'Should be one inspection attempt per lot.');
        foreach AttemptTrackingBufferCount in QltyReceivingBufferSubscr.GetAttemptTrackingBufferCounts() do
            LibraryAssert.AreEqual(1, AttemptTrackingBufferCount, 'Each inspection attempt should receive a single tracking record.');
        LibraryAssert.IsTrue(QltyReceivingBufferSubscr.GetAttemptLotNos().Contains(FirstLotNo), 'The first lot should be handed to an inspection attempt.');
        LibraryAssert.IsTrue(QltyReceivingBufferSubscr.GetAttemptLotNos().Contains(SecondLotNo), 'The second lot should be handed to an inspection attempt.');

        // [THEN] One inspection is created per lot with that lot's quantity
        LibraryAssert.AreEqual(BeforeCount + 2, QltyInspectionHeader.Count(), 'Should be two inspections created.');
        QltyInspectionHeader.SetRange("Source Item No.", Item."No.");
        QltyInspectionHeader.FindSet();
        repeat
            InspectedLotNos.Add(QltyInspectionHeader."Source Lot No.");
            case QltyInspectionHeader."Source Lot No." of
                FirstLotNo:
                    LibraryAssert.AreEqual(40, QltyInspectionHeader."Source Quantity (Base)", 'The first lot inspection quantity (base) should match its lot.');
                SecondLotNo:
                    LibraryAssert.AreEqual(60, QltyInspectionHeader."Source Quantity (Base)", 'The second lot inspection quantity (base) should match its lot.');
                else
                    LibraryAssert.Fail('Each inspection should be for one of the received lots.');
            end;
        until QltyInspectionHeader.Next() = 0;
        LibraryAssert.IsTrue(InspectedLotNos.Contains(FirstLotNo) and InspectedLotNos.Contains(SecondLotNo), 'Each received lot should have its own inspection.');
    end;

    [Test]
    procedure EnsureWhseReceiptToTransferConfig_CreatesMissingConfig()
    var
        QltyInspectSourceConfig: Record "Qlty. Inspect. Source Config.";
        QltyInspectSrcFldConf: Record "Qlty. Inspect. Src. Fld. Conf.";
        TempTransferLine: Record "Transfer Line" temporary;
        TempWarehouseReceiptLine: Record "Warehouse Receipt Line" temporary;
    begin
        // [SCENARIO 9977] A company without the warehouse receipt to transfer line source configuration gets it with its field mappings, as the upgrade does

        // [GIVEN] Quality management setup without the WRTOTRANSFER source configuration
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        if QltyInspectSourceConfig.Get(WhseReceiptToTransferConfigTok) then
            QltyInspectSourceConfig.Delete(true);

        // [WHEN] The configuration is ensured
        QltyInspectionUtility.EnsureWhseReceiptToTransferConfigExists();

        // [THEN] The configuration maps warehouse receipt lines of transfers to transfer lines
        QltyInspectSourceConfig.Get(WhseReceiptToTransferConfigTok);
        LibraryAssert.AreEqual(Database::"Warehouse Receipt Line", QltyInspectSourceConfig."From Table No.", 'The configuration should start from warehouse receipt lines.');
        LibraryAssert.AreEqual(Database::"Transfer Line", QltyInspectSourceConfig."To Table No.", 'The configuration should lead to transfer lines.');
        LibraryAssert.AreEqual('WHERE(Source Type=CONST(5741))', QltyInspectSourceConfig."From Table Filter", 'The configuration should only read receipt lines of transfers.');

        // [THEN] The source document and line fields are mapped
        QltyInspectSrcFldConf.SetRange(Code, QltyInspectSourceConfig.Code);
        LibraryAssert.AreEqual(2, QltyInspectSrcFldConf.Count(), 'The configuration should have two field mappings.');
        QltyInspectSrcFldConf.SetRange("From Field No.", TempWarehouseReceiptLine.FieldNo("Source No."));
        QltyInspectSrcFldConf.SetRange("To Field No.", TempTransferLine.FieldNo("Document No."));
        LibraryAssert.RecordIsNotEmpty(QltyInspectSrcFldConf);
        QltyInspectSrcFldConf.SetRange("From Field No.", TempWarehouseReceiptLine.FieldNo("Source Line No."));
        QltyInspectSrcFldConf.SetRange("To Field No.", TempTransferLine.FieldNo("Line No."));
        LibraryAssert.RecordIsNotEmpty(QltyInspectSrcFldConf);
    end;

    [Test]
    procedure EnsureWhseReceiptToTransferConfig_KeepsExistingConfig()
    var
        QltyInspectSourceConfig: Record "Qlty. Inspect. Source Config.";
        QltyInspectSrcFldConf: Record "Qlty. Inspect. Src. Fld. Conf.";
    begin
        // [SCENARIO 9977] A company that already has a WRTOTRANSFER source configuration keeps it as it is

        // [GIVEN] A WRTOTRANSFER source configuration with a changed description and one field mapping removed
        Initialize();
        QltyInspectionUtility.EnsureSetupExists();
        QltyInspectionUtility.EnsureWhseReceiptToTransferConfigExists();
        QltyInspectSourceConfig.Get(WhseReceiptToTransferConfigTok);
        QltyInspectSourceConfig.Description := ChangedDescriptionTxt;
        QltyInspectSourceConfig.Modify();
        QltyInspectSrcFldConf.SetRange(Code, QltyInspectSourceConfig.Code);
        QltyInspectSrcFldConf.FindFirst();
        QltyInspectSrcFldConf.Delete();

        // [WHEN] The configuration is ensured
        QltyInspectionUtility.EnsureWhseReceiptToTransferConfigExists();

        // [THEN] The description and the remaining field mapping are unchanged
        QltyInspectSourceConfig.Get(WhseReceiptToTransferConfigTok);
        LibraryAssert.AreEqual(ChangedDescriptionTxt, QltyInspectSourceConfig.Description, 'An existing configuration should keep its description.');
        LibraryAssert.AreEqual(1, QltyInspectSrcFldConf.Count(), 'No field mapping should be added to an existing configuration.');

        // Restore the shipped configuration for the other tests of this codeunit.
        QltyInspectSourceConfig.Delete(true);
        QltyInspectionUtility.EnsureWhseReceiptToTransferConfigExists();
    end;

    local procedure Initialize()
    begin
        if IsInitialized then
            exit;

        LibraryERMCountryData.CreateVATData();
        IsInitialized := true;
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerTrue(Question: Text; var Reply: Boolean)
    begin
        Reply := true;
    end;

    [ConfirmHandler]
    procedure ConfirmHandlerFalse(Question: Text; var Reply: Boolean)
    begin
        Reply := false;
    end;

    [MessageHandler]
    procedure MessageHandler(MessageText: Text)
    begin
    end;
}
