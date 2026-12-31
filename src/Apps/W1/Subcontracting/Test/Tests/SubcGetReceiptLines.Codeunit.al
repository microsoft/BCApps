// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Setup;
using Microsoft.Inventory.Tracking;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using Microsoft.Warehouse.Activity;
using Microsoft.Warehouse.Document;
using Microsoft.Warehouse.History;

#pragma warning disable AA0215
codeunit 149927 "Subc. Get Receipt Lines"
#pragma warning restore AA0215
{
    // [FEATURE] Subcontracting Get Receipt Lines
    // Scenario matrix:
    // T1  Supported: An untracked final-operation inventory put-away receipt posts on a separate invoice.
    // T2  Supported: A tracked non-final-operation receipt posts through the capacity-only path.
    // T3  Supported: A serial-tracked final-operation receipt posts without duplicating output or capacity.
    // T4  Supported: A tracked final-operation receipt posts with expected cost posting enabled.
    // T5  Supported: A lot-tracked final-operation receipt posts without changing output tracking.
    // T6  Supported: A partial receipt posts on a separate invoice and only the received quantity is invoiced.
    // T7  Supported: A partial invoice posts and leaves the uninvoiced receipt quantity available.
    // T8  Supported: Multiple receipts from one subcontracting order post on one vendor invoice.
    // T9  Supported: Receipts from multiple production orders post on one vendor invoice.
    // T10 Supported: An alternate-UOM receipt posts with the correct capacity cost and receipt invoicing state.
    // T11 Supported: A tracked final-operation warehouse receipt posts on a separate invoice.
    // T12 Blocked: Cancel is rejected for a posted separate subcontracting invoice.
    // T13 Blocked: Cancel remains rejected after the posted receipt is deleted.
    // T14 Blocked: Correct is rejected for a posted separate subcontracting invoice.
    // T15 Blocked: Create Corrective Credit Memo is rejected for a posted separate subcontracting invoice.
    // T16 Supported: Split lot tracking supports successive partial invoices.
    // T17 Supported: Tracked receipts support partial invoices in an alternate UOM.
    // T18 Supported: A partially received tracked order can be separately invoiced.
    // T19 Supported: A directly posted tracked purchase receipt can be separately invoiced.
    // T20 Supported: A split serial-tracked final-operation receipt posts without changing output tracking.
    // T21 Supported: A tracked final-operation receipt posts with expected cost posting enabled.
    // T22 Supported: A split lot-tracked final-operation receipt posts against its existing capacity.
    // T23 Supported: A tracked final-operation warehouse receipt posts on a separate invoice.
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        SubcLibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        IsInitialized: Boolean;
        UnexpectedMessageErr: Label 'Unexpected Message: %1', Comment = '%1 = Message text';
        InsufficientReceiptCapacityErr: Label 'The uninvoiced capacity quantity for subcontracting receipt %1, line %2, is less than the quantity to invoice.', Comment = '%1 = Receipt number, %2 = Receipt line number';
        RejectedCapacityActualCostErr: Label 'Rejected capacity invoicing must not change actual cost.';
        RejectedCapacityExpectedCostErr: Label 'Rejected capacity invoicing must not change expected cost.';
        IndirectInvoiceCostErr: Label 'Indirect invoice cost must include percentage and overhead rounded per capacity entry.';

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. Get Receipt Lines");
        LibrarySetupStorage.Restore();
        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. Get Receipt Lines");

        SubcontractingMgmtLibrary.Initialize();
        SubcLibraryMfgManagement.Initialize();
        SubSetupLibrary.InitSetupFields();

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();
        SubcontractingMgmtLibrary.SetupInventorySetup();
        LibrarySetupStorage.Save(Database::"General Ledger Setup");
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");

        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Get Receipt Lines");
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T1_GetReceiptLinesFromInvtPutAwayReceiptPostsSeparateInvoice()
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        InvoiceLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WorkCenter: array[2] of Record "Work Center";
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryNo: Integer;
        CapacityLedgerEntryCount: Integer;
        OutputItemLedgerEntryCount: Integer;
        PostedInvoiceNo: Code[20];
        Quantity: Decimal;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 649862] TC-GAP-I01 A subcontracting inventory put-away receipt can be invoiced through Get Receipt Lines

        // [GIVEN] LastOperation purchase line fully received via Inventory Put-Away with one output and linked capacity cost
        Initialize();
        Quantity := LibraryRandom.RandIntInRange(5, 10);
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[2]."No.");
        SubcWarehouseLibrary.CreateLocationWithInvtPutAwaySetup(Location);

        Vendor.Get(WorkCenter[2]."Subcontractor No.");
        Vendor."Subc. Location Code" := Location.Code;
        Vendor."Location Code" := Location.Code;
        Vendor.Modify(true);

        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", Quantity, Location.Code);
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
        SubcWarehouseLibrary.CreateSubcontractingOrderFromProdOrderRouting(Item."Routing No.", WorkCenter[2]."No.", PurchaseLine);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
        SubcWarehouseLibrary.CreateInvtPutAwayFromPurchaseOrder(PurchaseHeader, WarehouseActivityHeader);
        LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);

        PurchRcptLine.SetRange("Order No.", PurchaseHeader."No.");
        PurchRcptLine.SetRange("Order Line No.", PurchaseLine."Line No.");
        PurchRcptLine.FindFirst();
        CapacityLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        CapacityLedgerEntry.SetRange("Work Center No.", WorkCenter[2]."No.");
        CapacityLedgerEntryCount := CapacityLedgerEntry.Count();
        CapacityLedgerEntry.FindFirst();
        CapacityLedgerEntryNo := CapacityLedgerEntry."Entry No.";
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        ItemLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        OutputItemLedgerEntryCount := ItemLedgerEntry.Count();

        // [WHEN] Get Receipt Lines is run for a new purchase invoice and the separate invoice is posted
        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        InvoiceLine.SetRange("Document Type", InvoiceHeader."Document Type");
        InvoiceLine.SetRange("Document No.", InvoiceHeader."No.");
        InvoiceLine.SetRange("Receipt No.", PurchRcptLine."Document No.");
        InvoiceLine.SetRange("Receipt Line No.", PurchRcptLine."Line No.");
        InvoiceLine.FindFirst();
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        // [THEN] The receipt is fully invoiced and the invoice cost remains linked to the original capacity entry
        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(0, PurchRcptLine."Qty. Rcd. Not Invoiced", 'The subcontracting receipt must be fully invoiced.');
        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PostedInvoiceNo);
        ValueEntry.SetRange("Capacity Ledger Entry No.", CapacityLedgerEntryNo);
        Assert.RecordIsNotEmpty(ValueEntry);
        ValueEntry.CalcSums("Cost Amount (Actual)");
        Assert.AreEqual(
            Round(Quantity * InvoiceLine."Direct Unit Cost"), Round(ValueEntry."Cost Amount (Actual)"),
            'The separate invoice cost must remain assigned to the original capacity ledger entry.');

        // [THEN] Posting the separate invoice does not create duplicate capacity or output entries
        CapacityLedgerEntry.Reset();
        CapacityLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        CapacityLedgerEntry.SetRange("Work Center No.", PurchRcptLine."Work Center No.");
        Assert.AreEqual(CapacityLedgerEntryCount, CapacityLedgerEntry.Count(), 'Separate invoicing must not duplicate capacity output.');
        ItemLedgerEntry.Reset();
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        ItemLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        Assert.AreEqual(OutputItemLedgerEntryCount, ItemLedgerEntry.Count(), 'Separate invoicing must not duplicate item output.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T2_GetReceiptLinesForNonLastOperationTrackedSubcontractingReceiptPostsInvoice()
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        PostedInvoiceNo: Code[20];
    begin
        // [SCENARIO 649862] A non-last-operation subcontracting receipt for a tracked item can be invoiced through Get Receipt Lines
        CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, true, false, 'NON-LAST-SN1', 1, 'NON-LAST-SN2', 1, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(0, PurchRcptLine."Qty. Rcd. Not Invoiced", 'The non-last-operation receipt must be fully invoiced.');
        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PostedInvoiceNo);
        Assert.RecordCount(ValueEntry, 1);
        ValueEntry.FindFirst();
        Assert.AreEqual(0, ValueEntry."Item Ledger Entry No.", 'A non-last-operation invoice must not reference an item ledger entry.');
        Assert.AreNotEqual(0, ValueEntry."Capacity Ledger Entry No.", 'A non-last-operation invoice must reference a capacity ledger entry.');
        CapacityLedgerEntry.Get(ValueEntry."Capacity Ledger Entry No.");
        Assert.AreEqual(ProductionOrder."No.", CapacityLedgerEntry."Order No.", 'The invoice cost must reference the correct production order.');
        Assert.AreEqual(PurchRcptLine."Work Center No.", CapacityLedgerEntry."Work Center No.", 'The invoice cost must reference the correct work center.');

        CapacityLedgerEntry.Reset();
        CapacityLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        CapacityLedgerEntry.SetRange("Work Center No.", PurchRcptLine."Work Center No.");
        Assert.AreEqual(CapacityLedgerEntryCount, CapacityLedgerEntry.Count(), 'Separate invoicing must not duplicate capacity output.');
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        ItemLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        Assert.AreEqual(OutputItemLedgerEntryCount, ItemLedgerEntry.Count(), 'Separate invoicing must not create item output for a non-last operation.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T3_GetReceiptLinesForTrackedLastOperationSubcontractingReceiptPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 657864] A separate invoice costs existing capacity without duplicating serial-tracked output.
        // [GIVEN] A fully received, uninvoiced, serial-tracked, last-operation subcontracting receipt
        Quantity := 1;
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, true, false, 'INVOICE-SN1', Quantity, '', 0, true, 0, 0, 0, '', 0, false);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T4_GetReceiptLinesForTrackedLastOperationPostsWithExpectedCostPosting()
    var
        InventorySetup: Record "Inventory Setup";
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        Quantity: Decimal;
    begin
        // [SCENARIO 657864] A tracked last-operation receipt can be invoiced with Expected Cost Posting to G/L enabled.
        // [GIVEN] Expected Cost Posting to G/L is enabled and a fully received, uninvoiced, serial-tracked, last-operation subcontracting receipt exists
        Quantity := 1;
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, true, false, 'EXPCOST-SN1', Quantity, '', 0, true, 0, 0, 0, '', 0, false, false, true);

        InventorySetup.Get();
        InventorySetup.TestField("Automatic Cost Posting", true);
        InventorySetup.TestField("Expected Cost Posting to G/L", true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, Quantity);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T5_GetReceiptLinesForLotTrackedLastOperationPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] A separate invoice preserves the existing lot-tracked production output.
        CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, false, true, 'INVOICE-LOT1', 1, 'INVOICE-LOT2', 1, true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 2);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T6_GetReceiptLinesForPartialReceiptPostsSeparateInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        PartialQuantity: Decimal;
        Quantity: Decimal;
    begin
        // [SCENARIO 649862] A partial subcontracting receipt can be invoiced through Get Receipt Lines
        Quantity := 10;
        PartialQuantity := 4;
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, false, false, '', 0, '', 0, false, 0, 0, PartialQuantity, '', 0, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(PartialQuantity, PurchRcptLine.Quantity, 'The posted receipt must contain the partial quantity.');
        Assert.AreEqual(0, PurchRcptLine."Qty. Rcd. Not Invoiced", 'The partial receipt must be fully invoiced.');
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        Assert.AreEqual(PartialQuantity, PurchaseLine."Quantity Received", 'Only the partial quantity must be received.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T7_GetReceiptLinesForPartialInvoicePostsRemainingQuantity()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        InvoiceLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        InvoiceQuantity: Decimal;
        Quantity: Decimal;
    begin
        // [SCENARIO 649862] Part of a subcontracting receipt can be invoiced through Get Receipt Lines
        Quantity := 10;
        InvoiceQuantity := 4;
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, false, false, '', 0, '', 0, false, 0, 0, 0, '', 0, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        InvoiceLine.SetRange("Document Type", InvoiceHeader."Document Type");
        InvoiceLine.SetRange("Document No.", InvoiceHeader."No.");
        InvoiceLine.SetRange("Receipt No.", PurchRcptLine."Document No.");
        InvoiceLine.SetRange("Receipt Line No.", PurchRcptLine."Line No.");
        InvoiceLine.FindFirst();
        InvoiceLine.Validate(Quantity, InvoiceQuantity);
        InvoiceLine.Modify(true);
        LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(
            Quantity - InvoiceQuantity, PurchRcptLine."Qty. Rcd. Not Invoiced",
            'The receipt must retain the quantity that was not invoiced.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T8_GetReceiptLinesForMultipleReceiptsPostsOneInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        PartialQuantity: Decimal;
        Quantity: Decimal;
    begin
        // [SCENARIO 649862] Multiple receipts from one subcontracting order can be invoiced together
        Quantity := 10;
        PartialQuantity := 4;
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, false, false, '', 0, '', 0, false, 0, 0, PartialQuantity, '', 0, false);

        WarehouseActivityHeader.SetRange(Type, "Warehouse Activity Type"::"Invt. Put-away");
        WarehouseActivityHeader.SetRange("Source Document", "Warehouse Activity Source Document"::"Purchase Order");
        WarehouseActivityHeader.SetRange("Source No.", PurchaseHeader."No.");
#pragma warning disable AA0210
        WarehouseActivityHeader.SetRange("Source Type", Database::"Purchase Line");
        WarehouseActivityHeader.SetRange("Source Subtype", PurchaseHeader."Document Type");
#pragma warning restore AA0210
        WarehouseActivityHeader.FindFirst();
        SubcWarehouseLibrary.PostPartialPutAway(WarehouseActivityHeader, Quantity - PartialQuantity);

        PurchRcptLine.Reset();
        PurchRcptLine.SetRange("Order No.", PurchaseHeader."No.");
        PurchRcptLine.SetRange("Order Line No.", PurchaseLine."Line No.");
        Assert.RecordCount(PurchRcptLine, 2);
        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        PurchRcptLine.Reset();
        PurchRcptLine.SetRange("Order No.", PurchaseHeader."No.");
        PurchRcptLine.SetRange("Order Line No.", PurchaseLine."Line No.");
        PurchRcptLine.FindSet();
        repeat
            Assert.AreEqual(0, PurchRcptLine."Qty. Rcd. Not Invoiced", 'Each receipt must be fully invoiced.');
        until PurchRcptLine.Next() = 0;
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T9_GetReceiptLinesForMultipleProductionOrdersPostsOneInvoice()
    var
        Item: array[2] of Record Item;
        ProductionOrder: array[2] of Record "Production Order";
        PurchRcptLine: array[2] of Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        PurchaseHeader: array[2] of Record "Purchase Header";
        PurchaseLine: array[2] of Record "Purchase Line";
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        PostedInvoiceNo: Code[20];
        VendorNo: Code[20];
    begin
        // [SCENARIO 649862] Receipts from multiple production orders can be posted on one vendor invoice
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item[1], Vendor, ProductionOrder[1], PurchRcptLine[1], PurchaseHeader[1], PurchaseLine[1],
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            5, false, false, '', 0, '', 0, false, 0, 0, 0, '', 0, false);
        VendorNo := Vendor."No.";
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item[2], Vendor, ProductionOrder[2], PurchRcptLine[2], PurchaseHeader[2], PurchaseLine[2],
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            7, false, false, '', 0, '', 0, false, 0, 0, 0, VendorNo, 0, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, VendorNo);
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchRcptLine[1].SetRecFilter();
        PurchGetReceipt.CreateInvLines(PurchRcptLine[1]);
        PurchRcptLine[2].SetRecFilter();
        PurchGetReceipt.CreateInvLines(PurchRcptLine[2]);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PostedInvoiceNo);
        ValueEntry.SetFilter("Capacity Ledger Entry No.", '<>%1', 0);
        Assert.RecordCount(ValueEntry, 2);
        Assert.AreNotEqual(ProductionOrder[1]."No.", ProductionOrder[2]."No.", 'The test must use two production orders.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T10_GetReceiptLinesWithAlternateUnitOfMeasurePostsSeparateInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        InvoiceLine: Record "Purchase Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        PostedInvoiceNo: Code[20];
        QtyPerUnitOfMeasure: Decimal;
        QuantityBase: Decimal;
    begin
        // [SCENARIO 649862] A subcontracting receipt with an alternate UOM can be invoiced separately
        QuantityBase := 10;
        QtyPerUnitOfMeasure := 5;
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            QuantityBase, false, false, '', 0, '', 0, false, 0, 0, 0, '', QtyPerUnitOfMeasure, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        InvoiceLine.SetRange("Document Type", InvoiceHeader."Document Type");
        InvoiceLine.SetRange("Document No.", InvoiceHeader."No.");
        InvoiceLine.SetRange("Receipt No.", PurchRcptLine."Document No.");
        InvoiceLine.FindFirst();
        Assert.AreEqual(PurchRcptLine."Unit of Measure Code", InvoiceLine."Unit of Measure Code", 'The alternate UOM code must be preserved.');
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(0, PurchRcptLine."Qty. Rcd. Not Invoiced", 'The alternate-UOM receipt must be fully invoiced.');
        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PostedInvoiceNo);
        ValueEntry.SetRange("Capacity Ledger Entry No.", CapacityLedgerEntryNo);
        Assert.RecordIsNotEmpty(ValueEntry);
        ValueEntry.CalcSums("Cost Amount (Actual)");
        Assert.AreEqual(
            Round(InvoiceLine.Quantity * InvoiceLine."Direct Unit Cost"), Round(ValueEntry."Cost Amount (Actual)"),
            'The alternate-UOM invoice cost must be posted to the original capacity ledger entry.');
    end;

    [Test]
    procedure T11_GetReceiptLinesForTrackedFinalOperationWarehouseReceiptPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] A tracked final-operation warehouse receipt can be invoiced against existing capacity.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            1, true, false, 'WHSE-INVOICE-SN1', 1, '', 0, true, 0, 0, 0, '', 0, true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T12_CancelSeparateSubcontractingInvoiceIsBlocked()
    var
        PostedInvoiceHeader: Record "Purch. Inv. Header";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO 649862] Cancel is blocked for a separate subcontracting invoice
        CreatePostedSeparateSubcontractingInvoice(PostedInvoiceHeader);

        asserterror CorrectPostedPurchInvoice.CancelPostedInvoice(PostedInvoiceHeader);

        Assert.ExpectedError('You cannot automatically reverse this posted purchase invoice because it contains lines copied from a subcontracting order receipt.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T13_CancelSeparateSubcontractingInvoiceAfterReceiptDeletionIsBlocked()
    var
        PostedInvoiceHeader: Record "Purch. Inv. Header";
        PostedInvoiceLine: Record "Purch. Inv. Line";
        PurchRcptHeader: Record "Purch. Rcpt. Header";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO 649862] Cancel remains blocked after the invoiced subcontracting receipt is deleted
        CreatePostedSeparateSubcontractingInvoice(PostedInvoiceHeader);
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        PostedInvoiceLine.SetRange("Document No.", PostedInvoiceHeader."No.");
#pragma warning disable AA0210
        PostedInvoiceLine.SetFilter("Receipt No.", '<>%1', '');
#pragma warning restore AA0210
        PostedInvoiceLine.FindFirst();
        PurchRcptHeader.Get(PostedInvoiceLine."Receipt No.");
        LibraryPurchase.SetAllowDocumentDeletionBeforeDate(PurchRcptHeader."Posting Date" + 1);
        PurchRcptHeader.Delete(true);

        asserterror CorrectPostedPurchInvoice.CancelPostedInvoice(PostedInvoiceHeader);

        Assert.ExpectedError('You cannot automatically reverse this posted purchase invoice because it contains lines copied from a subcontracting order receipt.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T14_CorrectSeparateSubcontractingInvoiceIsBlocked()
    var
        PostedInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseHeader: Record "Purchase Header";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO 649862] Correct is blocked for a separate subcontracting invoice
        CreatePostedSeparateSubcontractingInvoice(PostedInvoiceHeader);

        asserterror CorrectPostedPurchInvoice.CancelPostedInvoiceStartNewInvoice(PostedInvoiceHeader, PurchaseHeader);

        Assert.ExpectedError('You cannot automatically reverse this posted purchase invoice because it contains lines copied from a subcontracting order receipt.');
    end;

    [Test]
    [HandlerFunctions('ConfirmHandler,MessageHandler')]
    procedure T15_CreateCorrectiveCreditMemoForSeparateSubcontractingInvoiceIsBlocked()
    var
        PostedInvoiceHeader: Record "Purch. Inv. Header";
        PurchaseHeader: Record "Purchase Header";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO 649862] Create Corrective Credit Memo is blocked for a separate subcontracting invoice
        CreatePostedSeparateSubcontractingInvoice(PostedInvoiceHeader);
        Assert.IsTrue(PostedInvoiceHeader.IsFullyOpen(), 'The posted invoice must be fully open before creating a corrective credit memo.');

        asserterror CorrectPostedPurchInvoice.CreateCreditMemoCopyDocument(PostedInvoiceHeader, PurchaseHeader);

        Assert.ExpectedError('You cannot automatically reverse this posted purchase invoice because it contains lines copied from a subcontracting order receipt.');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T16_GetReceiptLinesForSplitLotsSupportsSuccessivePartialInvoices()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] Partial invoices consume only the remaining capacity of their receipt.
        CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, false, true, 'PARTIAL-LOT1', 1, 'PARTIAL-LOT2', 1, true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 0.5);
        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 1.5);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T17_GetReceiptLinesForTrackedAlternateUOMSupportsPartialInvoices()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] Invoice quantities in an alternate UOM cost the correct base capacity quantity.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            6, false, true, 'UOM-LOT1', 3, 'UOM-LOT2', 3, true, 0, 10.01, 0, '', 3, false);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 0.5);
        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 1.5);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T18_GetReceiptLinesForPartiallyReceivedTrackedOrderPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] A separate invoice does not invoice unreceived tracked production output.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, true, false, 'PARTIAL-SN1', 1, 'PARTIAL-SN2', 1, true, 0, 0, 1, '', 0, false);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 1);
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        Assert.AreEqual(1, PurchaseLine."Outstanding Quantity", 'Unreceived output must remain outstanding.');
    end;

    [Test]
    procedure T19_GetReceiptLinesForDirectTrackedReceiptPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] Direct PO receiving supports separate invoicing of lot-tracked final output.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, false, true, 'DIRECT-LOT1', 2, '', 0, true, 0, 10, 0, '', 0, false, true, false);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 2);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T20_GetReceiptLinesForSplitSerialTrackedLastOperationPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] A separate invoice costs existing capacity without duplicating split serial-tracked output.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, true, false, 'INVOICE-SN1', 1, 'INVOICE-SN2', 1, true, 0, 0, 0, '', 0, false);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 2);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T21_GetReceiptLinesForTrackedLastOperationPostsWithExpectedCostPosting()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] Expected cost posting does not prevent separate invoicing of tracked capacity.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            1, true, false, 'EXPCOST-SN1', 1, '', 0, true, 0, 0, 0, '', 0, false, false, true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T22_GetReceiptLinesForSplitLotTrackedLastOperationPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] A separate invoice preserves both lots on existing production output.
        CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, false, true, 'INVOICE-LOT1', 1, 'INVOICE-LOT2', 1, true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 2);
    end;

    [Test]
    procedure T23_GetReceiptLinesForTrackedFinalOperationWarehouseReceiptPostsInvoice()
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
    begin
        // [SCENARIO 657864] A tracked warehouse receipt uses the same capacity-only invoice path.
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            1, true, false, 'WHSE-INVOICE-SN1', 1, '', 0, true, 0, 0, 0, '', 0, true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 1);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T24_InsufficientTrackedReceiptCapacityDoesNotChangeLedgers()
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        CapacityLedgerEntryBefore: Record "Capacity Ledger Entry";
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemLedgerEntryBefore: Record "Item Ledger Entry";
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchRcptLineBefore: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseLineBefore: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        TempReservationEntry: Record "Reservation Entry" temporary;
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        ValueEntryCountBefore: Integer;
        ActualCostBefore: Decimal;
        ExpectedCostBefore: Decimal;
    begin
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            1, true, false, 'CAPACITY-SN1', 1, '', 0, true, 0, 10.01, 0, '', 0, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        CapacityLedgerEntry.Get(CapacityLedgerEntryNo);
        CapacityLedgerEntry."Invoiced Quantity" := 0.5;
        CapacityLedgerEntry.Modify();
        CapacityLedgerEntryBefore := CapacityLedgerEntry;
        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        PurchRcptLineBefore := PurchRcptLine;
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLineBefore := PurchaseLine;
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        ItemLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        ItemLedgerEntry.FindFirst();
        ItemLedgerEntryBefore := ItemLedgerEntry;
        ReservationEntry.SetRange("Item No.", Item."No.");
        if ReservationEntry.FindSet() then
            repeat
                TempReservationEntry := ReservationEntry;
                TempReservationEntry.Insert();
            until ReservationEntry.Next() = 0;
        ValueEntry.SetRange("Item No.", Item."No.");
        ValueEntryCountBefore := ValueEntry.Count();
        ValueEntry.CalcSums("Cost Amount (Actual)", "Cost Amount (Expected)");
        ActualCostBefore := ValueEntry."Cost Amount (Actual)";
        ExpectedCostBefore := ValueEntry."Cost Amount (Expected)";
        Commit();

        asserterror LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        Assert.ExpectedError(
            StrSubstNo(InsufficientReceiptCapacityErr,
                PurchRcptLine."Document No.", PurchRcptLine."Line No."));
        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        PurchRcptLine.TestField("Quantity Invoiced", PurchRcptLineBefore."Quantity Invoiced");
        PurchRcptLine.TestField("Qty. Rcd. Not Invoiced", PurchRcptLineBefore."Qty. Rcd. Not Invoiced");
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        PurchaseLine.TestField("Quantity Invoiced", PurchaseLineBefore."Quantity Invoiced");
        PurchaseLine.TestField("Qty. Rcd. Not Invoiced", PurchaseLineBefore."Qty. Rcd. Not Invoiced");
        CapacityLedgerEntry.Get(CapacityLedgerEntryNo);
        CapacityLedgerEntry.TestField(Quantity, CapacityLedgerEntryBefore.Quantity);
        CapacityLedgerEntry.TestField("Invoiced Quantity", CapacityLedgerEntryBefore."Invoiced Quantity");
        CapacityLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        CapacityLedgerEntry.SetRange("Work Center No.", CapacityLedgerEntryBefore."Work Center No.");
        Assert.RecordCount(CapacityLedgerEntry, CapacityLedgerEntryCount);
        Assert.RecordCount(ItemLedgerEntry, OutputItemLedgerEntryCount);
        ItemLedgerEntry.Get(ItemLedgerEntryBefore."Entry No.");
        ItemLedgerEntry.TestField(Quantity, ItemLedgerEntryBefore.Quantity);
        ItemLedgerEntry.TestField("Invoiced Quantity", ItemLedgerEntryBefore."Invoiced Quantity");
        ItemLedgerEntry.TestField("Serial No.", ItemLedgerEntryBefore."Serial No.");
        Assert.RecordCount(ReservationEntry, TempReservationEntry.Count());
        if TempReservationEntry.FindSet() then
            repeat
                ReservationEntry.Get(TempReservationEntry."Entry No.", TempReservationEntry.Positive);
                ReservationEntry.TestField("Quantity (Base)", TempReservationEntry."Quantity (Base)");
                ReservationEntry.TestField("Reservation Status", TempReservationEntry."Reservation Status");
                ReservationEntry.TestField("Source Type", TempReservationEntry."Source Type");
                ReservationEntry.TestField("Source ID", TempReservationEntry."Source ID");
                ReservationEntry.TestField("Source Ref. No.", TempReservationEntry."Source Ref. No.");
                ReservationEntry.TestField("Serial No.", TempReservationEntry."Serial No.");
                ReservationEntry.TestField("Lot No.", TempReservationEntry."Lot No.");
            until TempReservationEntry.Next() = 0;
        Assert.RecordCount(ValueEntry, ValueEntryCountBefore);
        ValueEntry.CalcSums("Cost Amount (Actual)", "Cost Amount (Expected)");
        Assert.AreEqual(ActualCostBefore, ValueEntry."Cost Amount (Actual)", RejectedCapacityActualCostErr);
        Assert.AreEqual(ExpectedCostBefore, ValueEntry."Cost Amount (Expected)", RejectedCapacityExpectedCostErr);
    end;

    local procedure InvoiceTrackedReceiptAndVerify(PurchRcptLine: Record "Purch. Rcpt. Line"; InvoiceQuantity: Decimal)
    begin
        InvoiceTrackedReceiptAndVerify(PurchRcptLine, InvoiceQuantity, 0, 0);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure T25_SplitTrackedReceiptInvoicePostsIndirectCapacityCosts()
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        GeneralPostingSetup: Record "General Posting Setup";
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ValueEntry: Record "Value Entry";
        Vendor: Record Vendor;
        LibraryERM: Codeunit "Library - ERM";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        TotalIndirectCost: Decimal;
    begin
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            2, true, false, 'INDIRECT-SN1', 1, 'INDIRECT-SN2', 1, true, 0, 10.01, 0, '', 0, false);
        CapacityLedgerEntry.SetRange("Document No.", PurchRcptLine."Document No.");
        CapacityLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        CapacityLedgerEntry.SetRange("Work Center No.", PurchRcptLine."Work Center No.");
        Assert.RecordCount(CapacityLedgerEntry, 2);

        GeneralPostingSetup.Get(PurchRcptLine."Gen. Bus. Posting Group", PurchRcptLine."Gen. Prod. Posting Group");
        GeneralPostingSetup.Validate("Overhead Applied Account", LibraryERM.CreateGLAccountNo());
        GeneralPostingSetup.Modify(true);

        InvoiceTrackedReceiptAndVerify(PurchRcptLine, 2, 50, 0.73);

        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Entry Type", ValueEntry."Entry Type"::"Indirect Cost");
        CapacityLedgerEntry.FindSet();
        repeat
            CapacityLedgerEntry.TestField("Operation No.", PurchRcptLine."Operation No.");
            CapacityLedgerEntry.TestField(Quantity, 1);
            CapacityLedgerEntry.TestField("Invoiced Quantity", 1);
            ValueEntry.SetRange("Capacity Ledger Entry No.", CapacityLedgerEntry."Entry No.");
            Assert.RecordCount(ValueEntry, 1);
            ValueEntry.FindFirst();
            ValueEntry.TestField("Item Ledger Entry No.", 0);
            ValueEntry.TestField("Cost Amount (Actual)", 5.74);
            ValueEntry.TestField("Cost Amount (Expected)", 0);
            TotalIndirectCost += ValueEntry."Cost Amount (Actual)";
        until CapacityLedgerEntry.Next() = 0;
        Assert.AreEqual(11.48, TotalIndirectCost, IndirectInvoiceCostErr);
    end;

    local procedure InvoiceTrackedReceiptAndVerify(PurchRcptLine: Record "Purch. Rcpt. Line"; InvoiceQuantity: Decimal; IndirectCostPct: Decimal; OverheadRate: Decimal)
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        ItemApplicationEntry: Record "Item Application Entry";
        ItemLedgerEntry: Record "Item Ledger Entry";
        TempItemLedgerEntry: Record "Item Ledger Entry" temporary;
        InvoiceHeader: Record "Purchase Header";
        InvoiceLine: Record "Purchase Line";
        PurchaseOrderLine: Record "Purchase Line";
        ReservationEntry: Record "Reservation Entry";
        ValueEntry: Record "Value Entry";
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        PostedInvoiceNo: Code[20];
        CapacityEntryCountBefore: Integer;
        ApplicationEntryCountBefore: Integer;
        RemainingReceiptQuantity: Decimal;
        CapacityInvoicedQuantityBefore: Decimal;
        OrderInvoicedQuantityBefore: Decimal;
        ExpectedAmount: Decimal;
        ExpectedInvoicedBase: Decimal;
    begin
        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        RemainingReceiptQuantity := PurchRcptLine."Qty. Rcd. Not Invoiced" - InvoiceQuantity;
        ExpectedInvoicedBase := InvoiceQuantity * PurchRcptLine."Qty. per Unit of Measure";
        PurchaseOrderLine.Get(PurchaseOrderLine."Document Type"::Order, PurchRcptLine."Order No.", PurchRcptLine."Order Line No.");
        OrderInvoicedQuantityBefore := PurchaseOrderLine."Quantity Invoiced";
        ItemLedgerEntry.SetRange("Item No.", PurchRcptLine."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        ItemLedgerEntry.SetRange("Order No.", PurchRcptLine."Prod. Order No.");
        ItemLedgerEntry.FindSet();
        repeat
            TempItemLedgerEntry := ItemLedgerEntry;
            TempItemLedgerEntry.Insert();
        until ItemLedgerEntry.Next() = 0;
        ApplicationEntryCountBefore := ItemApplicationEntry.Count();
        CapacityLedgerEntry.SetRange("Document No.", PurchRcptLine."Document No.");
        CapacityLedgerEntry.SetRange("Order No.", PurchRcptLine."Prod. Order No.");
        CapacityLedgerEntry.SetRange("Operation No.", PurchRcptLine."Operation No.");
        CapacityEntryCountBefore := CapacityLedgerEntry.Count();
        CapacityLedgerEntry.CalcSums("Invoiced Quantity");
        CapacityInvoicedQuantityBefore := CapacityLedgerEntry."Invoiced Quantity";

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, PurchRcptLine."Buy-from Vendor No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        InvoiceLine.SetRange("Document Type", InvoiceHeader."Document Type");
        InvoiceLine.SetRange("Document No.", InvoiceHeader."No.");
        InvoiceLine.SetRange(Type, InvoiceLine.Type::Item);
        Assert.RecordCount(InvoiceLine, 1);
        InvoiceLine.FindFirst();
        InvoiceLine.TestField("Receipt No.", PurchRcptLine."Document No.");
        InvoiceLine.TestField("Receipt Line No.", PurchRcptLine."Line No.");
        InvoiceLine.TestField("Prod. Order No.", PurchRcptLine."Prod. Order No.");
        InvoiceLine.TestField("Prod. Order Line No.", PurchRcptLine."Prod. Order Line No.");
        InvoiceLine.TestField("Routing No.", PurchRcptLine."Routing No.");
        InvoiceLine.TestField("Routing Reference No.", PurchRcptLine."Routing Reference No.");
        InvoiceLine.TestField("Operation No.", PurchRcptLine."Operation No.");
        InvoiceLine.TestField("Work Center No.", PurchRcptLine."Work Center No.");
        InvoiceLine.TestField("Unit of Measure Code", PurchRcptLine."Unit of Measure Code");
        InvoiceLine.TestField("Dimension Set ID", PurchRcptLine."Dimension Set ID");
        InvoiceLine.TestField("Gen. Bus. Posting Group", PurchRcptLine."Gen. Bus. Posting Group");
        InvoiceLine.TestField("Gen. Prod. Posting Group", PurchRcptLine."Gen. Prod. Posting Group");
        ReservationEntry.SetSourceFilter(
            Database::"Purchase Line", InvoiceLine."Document Type".AsInteger(), InvoiceLine."Document No.", InvoiceLine."Line No.", true);
        Assert.RecordIsEmpty(ReservationEntry);
        InvoiceLine.Validate(Quantity, InvoiceQuantity);
        InvoiceLine.Validate("Direct Unit Cost", 10.01);
        if (IndirectCostPct <> 0) or (OverheadRate <> 0) then begin
            InvoiceLine.Validate("Indirect Cost %", IndirectCostPct);
            InvoiceLine.Validate("Overhead Rate", OverheadRate);
        end;
        InvoiceLine.Modify(true);
        ExpectedAmount := Round(InvoiceQuantity * InvoiceLine."Direct Unit Cost");

        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);

        PurchRcptLine.Get(PurchRcptLine."Document No.", PurchRcptLine."Line No.");
        Assert.AreEqual(RemainingReceiptQuantity, PurchRcptLine."Qty. Rcd. Not Invoiced", 'Only the requested receipt quantity must be invoiced.');
        PurchaseOrderLine.Get(PurchaseOrderLine."Document Type", PurchaseOrderLine."Document No.", PurchaseOrderLine."Line No.");
        Assert.AreEqual(OrderInvoicedQuantityBefore + InvoiceQuantity, PurchaseOrderLine."Quantity Invoiced", 'The original order invoicing state must be updated.');
        Assert.AreEqual(CapacityEntryCountBefore, CapacityLedgerEntry.Count(), 'Invoicing must not create capacity output.');
        CapacityLedgerEntry.CalcSums("Invoiced Quantity");
        Assert.AreEqual(
            CapacityInvoicedQuantityBefore + ExpectedInvoicedBase, CapacityLedgerEntry."Invoiced Quantity",
            'The existing receipt capacity must be invoiced in base units.');
        ValueEntry.SetRange("Document Type", ValueEntry."Document Type"::"Purchase Invoice");
        ValueEntry.SetRange("Document No.", PostedInvoiceNo);
        ValueEntry.FindSet();
        repeat
            ValueEntry.TestField("Item Ledger Entry No.", 0);
            CapacityLedgerEntry.Get(ValueEntry."Capacity Ledger Entry No.");
            CapacityLedgerEntry.TestField("Document No.", PurchRcptLine."Document No.");
            CapacityLedgerEntry.TestField("Order No.", PurchRcptLine."Prod. Order No.");
            CapacityLedgerEntry.TestField("Operation No.", PurchRcptLine."Operation No.");
            CapacityLedgerEntry.TestField("Subc. Purch. Order No.", PurchRcptLine."Order No.");
            CapacityLedgerEntry.TestField("Subc. Purch. Order Line No.", PurchRcptLine."Order Line No.");
            ValueEntry.TestField("Dimension Set ID", PurchRcptLine."Dimension Set ID");
        until ValueEntry.Next() = 0;
        ValueEntry.SetRange("Entry Type", ValueEntry."Entry Type"::"Direct Cost");
        ValueEntry.CalcSums("Cost Amount (Actual)");
        Assert.AreEqual(ExpectedAmount, ValueEntry."Cost Amount (Actual)", 'Invoice cost must be assigned exactly once to existing capacity.');
        Assert.AreEqual(TempItemLedgerEntry.Count(), ItemLedgerEntry.Count(), 'Invoicing must not duplicate output.');
        TempItemLedgerEntry.FindSet();
        repeat
            ItemLedgerEntry.Get(TempItemLedgerEntry."Entry No.");
            ItemLedgerEntry.TestField("Serial No.", TempItemLedgerEntry."Serial No.");
            ItemLedgerEntry.TestField("Lot No.", TempItemLedgerEntry."Lot No.");
            ItemLedgerEntry.TestField(Quantity, TempItemLedgerEntry.Quantity);
            ItemLedgerEntry.TestField("Invoiced Quantity", TempItemLedgerEntry."Invoiced Quantity");
        until TempItemLedgerEntry.Next() = 0;
        Assert.AreEqual(ApplicationEntryCountBefore, ItemApplicationEntry.Count(), 'Capacity invoicing must not create item applications.');
    end;

    local procedure CreatePostedSeparateSubcontractingInvoice(var PostedInvoiceHeader: Record "Purch. Inv. Header")
    var
        Item: Record Item;
        ProductionOrder: Record "Production Order";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        InvoiceHeader: Record "Purchase Header";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        PurchGetReceipt: Codeunit "Purch.-Get Receipt";
        CapacityLedgerEntryCount: Integer;
        CapacityLedgerEntryNo: Integer;
        OutputItemLedgerEntryCount: Integer;
        PostedInvoiceNo: Code[20];
        Quantity: Decimal;
    begin
        CreateSubcontractingReceiptForSeparateInvoice(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount, Quantity, false);

        LibraryPurchase.CreatePurchHeader(InvoiceHeader, InvoiceHeader."Document Type"::Invoice, Vendor."No.");
        PurchRcptLine.SetRecFilter();
        PurchGetReceipt.SetPurchHeader(InvoiceHeader);
        PurchGetReceipt.CreateInvLines(PurchRcptLine);
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(InvoiceHeader, false, true);
        PostedInvoiceHeader.Get(PostedInvoiceNo);
        Commit();
    end;

    local procedure CreateSubcontractingReceiptForSeparateInvoice(
        var Item: Record Item;
        var Vendor: Record Vendor;
        var ProductionOrder: Record "Production Order";
        var PurchRcptLine: Record "Purch. Rcpt. Line";
        var PurchaseHeader: Record "Purchase Header";
        var PurchaseLine: Record "Purchase Line";
        var CapacityLedgerEntryNo: Integer;
        var CapacityLedgerEntryCount: Integer;
        var OutputItemLedgerEntryCount: Integer;
        var Quantity: Decimal;
        TrackOutput: Boolean)
    begin
        if TrackOutput then
            CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
                Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
                CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
                2, true, false, 'REV-SN1', 1, 'REV-SN2', 1, true)
        else
            CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
                Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
                CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
                LibraryRandom.RandIntInRange(5, 10), false, false, '', 0, '', 0, true);
        Quantity := PurchaseLine.Quantity;
    end;

    local procedure CreateSubcontractingReceiptForSeparateInvoiceWithTracking(
        var Item: Record Item;
        var Vendor: Record Vendor;
        var ProductionOrder: Record "Production Order";
        var PurchRcptLine: Record "Purch. Rcpt. Line";
        var PurchaseHeader: Record "Purchase Header";
        var PurchaseLine: Record "Purchase Line";
        var CapacityLedgerEntryNo: Integer;
        var CapacityLedgerEntryCount: Integer;
        var OutputItemLedgerEntryCount: Integer;
        Quantity: Decimal;
        TrackSerialOutput: Boolean;
        TrackLotOutput: Boolean;
        TrackingNo1: Code[50];
        TrackingQuantity1: Decimal;
        TrackingNo2: Code[50];
        TrackingQuantity2: Decimal;
        LastOperation: Boolean)
    begin
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, TrackSerialOutput, TrackLotOutput, TrackingNo1, TrackingQuantity1,
            TrackingNo2, TrackingQuantity2, LastOperation, 0, 0, 0, '', 0, false);
    end;

    local procedure CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
        var Item: Record Item;
        var Vendor: Record Vendor;
        var ProductionOrder: Record "Production Order";
        var PurchRcptLine: Record "Purch. Rcpt. Line";
        var PurchaseHeader: Record "Purchase Header";
        var PurchaseLine: Record "Purchase Line";
        var CapacityLedgerEntryNo: Integer;
        var CapacityLedgerEntryCount: Integer;
        var OutputItemLedgerEntryCount: Integer;
        Quantity: Decimal;
        TrackSerialOutput: Boolean;
        TrackLotOutput: Boolean;
        TrackingNo1: Code[50];
        TrackingQuantity1: Decimal;
        TrackingNo2: Code[50];
        TrackingQuantity2: Decimal;
        LastOperation: Boolean;
        StandardSubcontractedCost: Decimal;
        DirectUnitCost: Decimal;
        ReceiptQuantity: Decimal;
        ForcedVendorNo: Code[20];
        QtyPerUnitOfMeasure: Decimal;
        UseWarehouseReceipt: Boolean)
    begin
        CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
            Item, Vendor, ProductionOrder, PurchRcptLine, PurchaseHeader, PurchaseLine,
            CapacityLedgerEntryNo, CapacityLedgerEntryCount, OutputItemLedgerEntryCount,
            Quantity, TrackSerialOutput, TrackLotOutput, TrackingNo1, TrackingQuantity1,
            TrackingNo2, TrackingQuantity2, LastOperation, StandardSubcontractedCost, DirectUnitCost,
            ReceiptQuantity, ForcedVendorNo, QtyPerUnitOfMeasure, UseWarehouseReceipt, false, false);
    end;

    local procedure CreateSubcontractingReceiptForSeparateInvoiceWithTrackingAndCosts(
        var Item: Record Item;
        var Vendor: Record Vendor;
        var ProductionOrder: Record "Production Order";
        var PurchRcptLine: Record "Purch. Rcpt. Line";
        var PurchaseHeader: Record "Purchase Header";
        var PurchaseLine: Record "Purchase Line";
        var CapacityLedgerEntryNo: Integer;
        var CapacityLedgerEntryCount: Integer;
        var OutputItemLedgerEntryCount: Integer;
        Quantity: Decimal;
        TrackSerialOutput: Boolean;
        TrackLotOutput: Boolean;
        TrackingNo1: Code[50];
        TrackingQuantity1: Decimal;
        TrackingNo2: Code[50];
        TrackingQuantity2: Decimal;
        LastOperation: Boolean;
        StandardSubcontractedCost: Decimal;
        DirectUnitCost: Decimal;
        ReceiptQuantity: Decimal;
        ForcedVendorNo: Code[20];
        QtyPerUnitOfMeasure: Decimal;
        UseWarehouseReceipt: Boolean;
        UseDirectReceipt: Boolean;
        EnableExpectedCostPosting: Boolean)
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        ItemLedgerEntry: Record "Item Ledger Entry";
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        PostedWhseReceiptHeader: Record "Posted Whse. Receipt Header";
        ProdOrderLine: Record "Prod. Order Line";
        ReservationEntry: Record "Reservation Entry";
        WarehouseActivityHeader: Record "Warehouse Activity Header";
        WarehouseActivityLine: Record "Warehouse Activity Line";
        WarehouseReceiptHeader: Record "Warehouse Receipt Header";
        WorkCenter: array[2] of Record "Work Center";
        SubcontractingWorkCenterIndex: Integer;
    begin
        Assert.IsFalse(
            TrackSerialOutput and TrackLotOutput,
            'The test fixture accepts either serial or lot tracking, not both.');
        Initialize();
        if EnableExpectedCostPosting then begin
            LibraryInventory.SetAutomaticCostPosting(true);
            LibraryInventory.SetExpectedCostPosting(true);
        end;
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        if TrackSerialOutput then
            SubcWarehouseLibrary.CreateSerialTrackedItemForProductionWithSetup(Item, WorkCenter, MachineCenter)
        else
            if TrackLotOutput then
                SubcWarehouseLibrary.CreateLotTrackedItemForProductionWithSetup(Item, WorkCenter, MachineCenter)
            else
                SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);
        if QtyPerUnitOfMeasure <> 0 then
            LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, Item."No.", QtyPerUnitOfMeasure);
        if StandardSubcontractedCost <> 0 then begin
            Item.Validate("Costing Method", Item."Costing Method"::Standard);
            Item.Validate("Standard Cost", StandardSubcontractedCost);
            Item.Validate("Unit Cost", StandardSubcontractedCost);
            Item."Single-Level Subcontrd. Cost" := StandardSubcontractedCost;
            Item."Rolled-up Subcontracted Cost" := StandardSubcontractedCost;
            Item.Modify(true);
        end;
        SubcontractingWorkCenterIndex := 2;
        if not LastOperation then
            SubcontractingWorkCenterIndex := 1;
        if ForcedVendorNo <> '' then begin
            WorkCenter[SubcontractingWorkCenterIndex].Validate("Subcontractor No.", ForcedVendorNo);
            WorkCenter[SubcontractingWorkCenterIndex].Modify(true);
        end;
        SubcWarehouseLibrary.UpdateProdBomAndRoutingWithRoutingLink(Item, WorkCenter[SubcontractingWorkCenterIndex]."No.");
        if UseDirectReceipt then
            LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location)
        else
            if UseWarehouseReceipt then
                SubcWarehouseLibrary.CreateLocationWithWarehouseHandling(Location)
            else
                SubcWarehouseLibrary.CreateLocationWithInvtPutAwaySetup(Location);

        Vendor.Get(WorkCenter[SubcontractingWorkCenterIndex]."Subcontractor No.");
        Vendor."Subc. Location Code" := Location.Code;
        Vendor."Location Code" := Location.Code;
        Vendor.Modify(true);

        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", Quantity, Location.Code);
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
        SubcWarehouseLibrary.CreateSubcontractingOrderFromProdOrderRouting(
            Item."Routing No.", WorkCenter[SubcontractingWorkCenterIndex]."No.", PurchaseLine);
        if QtyPerUnitOfMeasure <> 0 then begin
            PurchaseLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
            PurchaseLine.Validate(Quantity, Quantity / QtyPerUnitOfMeasure);
            PurchaseLine.Modify(true);
        end;
        if DirectUnitCost = 0 then
            DirectUnitCost := LibraryRandom.RandDecInRange(10, 25, 2);
        PurchaseLine.Validate("Direct Unit Cost", DirectUnitCost);
        PurchaseLine.Modify(true);
        if TrackSerialOutput or TrackLotOutput then begin
            ProdOrderLine.SetRange(Status, ProductionOrder.Status);
            ProdOrderLine.SetRange("Prod. Order No.", ProductionOrder."No.");
            ProdOrderLine.FindFirst();
        end;
        if TrackSerialOutput then begin
            LibraryManufacturing.CreateProdOrderItemTracking(
                ReservationEntry, ProdOrderLine, TrackingNo1, '', TrackingQuantity1);
            if TrackingQuantity2 <> 0 then
                LibraryManufacturing.CreateProdOrderItemTracking(
                    ReservationEntry, ProdOrderLine, TrackingNo2, '', TrackingQuantity2);
        end else
            if TrackLotOutput then begin
                LibraryManufacturing.CreateProdOrderItemTracking(
                    ReservationEntry, ProdOrderLine, '', TrackingNo1, TrackingQuantity1);
                if TrackingQuantity2 <> 0 then
                    LibraryManufacturing.CreateProdOrderItemTracking(
                        ReservationEntry, ProdOrderLine, '', TrackingNo2, TrackingQuantity2);
            end;
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        if UseDirectReceipt then
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false)
        else
            if UseWarehouseReceipt then begin
                SubcWarehouseLibrary.CreateWarehouseReceiptFromPurchaseOrder(PurchaseHeader, WarehouseReceiptHeader);
                SubcWarehouseLibrary.PostWarehouseReceipt(WarehouseReceiptHeader, PostedWhseReceiptHeader);
            end else begin
                LibraryPurchase.ReleasePurchaseDocument(PurchaseHeader);
                SubcWarehouseLibrary.CreateInvtPutAwayFromPurchaseOrder(PurchaseHeader, WarehouseActivityHeader);
                if not LastOperation then
                    LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader)
                else
                    if TrackSerialOutput then begin
                        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeader.Type);
                        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
                        WarehouseActivityLine.FindSet();
                        WarehouseActivityLine.Validate("Qty. to Handle", TrackingQuantity1);
                        WarehouseActivityLine.Validate("Serial No.", TrackingNo1);
                        WarehouseActivityLine.Modify(true);
                        if TrackingQuantity2 <> 0 then begin
                            WarehouseActivityLine.Next();
                            WarehouseActivityLine.Validate("Qty. to Handle", TrackingQuantity2);
                            WarehouseActivityLine.Validate("Serial No.", TrackingNo2);
                            WarehouseActivityLine.Modify(true);
                        end;
                    end else
                        if TrackLotOutput then begin
                            WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeader.Type);
                            WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
                            WarehouseActivityLine.SetRange("Lot No.", TrackingNo1);
                            WarehouseActivityLine.FindFirst();
                            Assert.AreEqual(TrackingQuantity1, WarehouseActivityLine."Qty. (Base)", 'The first lot must retain its production tracking quantity.');
                            WarehouseActivityLine.Validate("Qty. to Handle (Base)", TrackingQuantity1);
                            WarehouseActivityLine.Modify(true);

                            WarehouseActivityLine.SetRange("Lot No.", TrackingNo2);
                            WarehouseActivityLine.FindFirst();
                            Assert.AreEqual(TrackingQuantity2, WarehouseActivityLine."Qty. (Base)", 'The second lot must retain its production tracking quantity.');
                            WarehouseActivityLine.Validate("Qty. to Handle (Base)", TrackingQuantity2);
                            WarehouseActivityLine.Modify(true);
                        end else
                            LibraryWarehouse.AutoFillQtyHandleWhseActivity(WarehouseActivityHeader);
                if ReceiptQuantity <> 0 then
                    if TrackSerialOutput or TrackLotOutput then
                        PostPartialTrackedPutAway(WarehouseActivityHeader, ReceiptQuantity)
                    else
                        SubcWarehouseLibrary.PostPartialPutAway(WarehouseActivityHeader, ReceiptQuantity)
                else
                    LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);
            end;

        PurchRcptLine.SetRange("Order No.", PurchaseHeader."No.");
        PurchRcptLine.SetRange("Order Line No.", PurchaseLine."Line No.");
        PurchRcptLine.FindFirst();
        CapacityLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        CapacityLedgerEntry.SetRange("Work Center No.", WorkCenter[SubcontractingWorkCenterIndex]."No.");
        CapacityLedgerEntryCount := CapacityLedgerEntry.Count();
        CapacityLedgerEntry.FindFirst();
        CapacityLedgerEntryNo := CapacityLedgerEntry."Entry No.";
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        ItemLedgerEntry.SetRange("Order No.", ProductionOrder."No.");
        OutputItemLedgerEntryCount := ItemLedgerEntry.Count();
    end;

    local procedure PostPartialTrackedPutAway(var WarehouseActivityHeader: Record "Warehouse Activity Header"; ReceiptQuantity: Decimal)
    var
        WarehouseActivityLine: Record "Warehouse Activity Line";
        RemainingQuantity: Decimal;
        QuantityToHandle: Decimal;
    begin
        RemainingQuantity := ReceiptQuantity;
        WarehouseActivityLine.SetRange("Activity Type", WarehouseActivityHeader.Type);
        WarehouseActivityLine.SetRange("No.", WarehouseActivityHeader."No.");
        WarehouseActivityLine.FindSet();
        repeat
            QuantityToHandle := WarehouseActivityLine."Qty. Outstanding";
            if QuantityToHandle > RemainingQuantity then
                QuantityToHandle := RemainingQuantity;
            WarehouseActivityLine.Validate("Qty. to Handle", QuantityToHandle);
            WarehouseActivityLine.Modify(true);
            RemainingQuantity -= QuantityToHandle;
        until WarehouseActivityLine.Next() = 0;
        Assert.AreEqual(0, RemainingQuantity, 'The tracked put-away must contain the requested receipt quantity.');
        LibraryWarehouse.PostInventoryActivity(WarehouseActivityHeader, false);
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
        if Message.Contains('Number of Invt. Put-away activities created') then
            exit;
        if Message.Contains('Number of Invt. Pick activities created') then
            exit;
        if Message.Contains('successfully posted and is now deleted') then
            exit;
        Error(UnexpectedMessageErr, Message);
    end;

    [ConfirmHandler]
    procedure ConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := true;
    end;
}
