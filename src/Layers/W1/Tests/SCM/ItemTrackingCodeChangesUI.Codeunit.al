namespace Microsoft.Inventory.Tracking;

using Microsoft.Inventory.Counting.Document;
using Microsoft.Inventory.Counting.Recording;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Setup;
using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;
using Microsoft.Service.Item;
using Microsoft.Warehouse.Ledger;
using System.TestLibraries.Utilities;
using System.Utilities;

codeunit 137935 "Item Tracking Code Changes UI"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Item Tracking Code Change] [UI]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryCosting: Codeunit "Library - Costing";
        LibraryErrorMessage: Codeunit "Library - Error Message";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryItemTracking: Codeunit "Library - Item Tracking";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryPostInventoryToGL: Codeunit "Library - Post Inventory To GL";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        IsInitialized: Boolean;
        ItemTrackingCodeChangeQst: Label 'Existing posted entries for this item keep their original tracking information; their history is not rewritten to match the new code. If you later reverse, undo, apply, or return against those older entries, you may need to enter or clear tracking manually in Item Tracking Lines and check the cost before posting. If Exact Cost Reversing Mandatory is enabled, you may need to temporarily disable it. Do you want to change the Item Tracking Code?';
        OpenItemLedgerEntriesExistErr: Label 'You cannot change Item Tracking Code for item %1 because one or more open item ledger entries exist.', Comment = '%1 = Item No.';
        RecordsExistErr: Label 'You cannot change Item Tracking Code for item %1 because one or more %2 records exist.', Comment = '%1 = Item No., %2 = Table Caption';

    [Test]
    [HandlerFunctions('ConfirmItemTrackingCodeChangeYes,MessageHandler')]
    procedure ItemCardConfirmsAdvancedItemTrackingCodeChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemCard: TestPage "Item Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Confirming an advanced tracking-code change from the Item Card applies and logs the change.
        Initialize();

        // [GIVEN] Eligible historical item "I" and a lot-tracking code.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        Commit();

        // [WHEN] The user changes the tracking code on the Item Card and confirms.
        ItemCard.OpenEdit();
        ItemCard.GoToRecord(Item);
        ItemCard."Item Tracking Code".SetValue(ItemTrackingCode.Code);
        ItemCard.Close();

        // [THEN] The Slice-defined confirmation is shown and the change is applied and logged.
        Assert.AreEqual(ItemTrackingCodeChangeQst, LibraryVariableStorage.DequeueText(), 'The confirmation question is incorrect.');
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
        VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ConfirmItemTrackingCodeChangeNo,MessageHandler')]
    procedure ItemCardCancelsAdvancedItemTrackingCodeChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
        ItemCard: TestPage "Item Card";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Declining an advanced tracking-code change from the Item Card preserves the item and audit log.
        Initialize();

        // [GIVEN] Eligible historical item "I" and a lot-tracking code.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        Commit();

        // [WHEN] The user changes the tracking code on the Item Card but declines the confirmation.
        ItemCard.OpenEdit();
        ItemCard.GoToRecord(Item);
        ItemCard."Item Tracking Code".SetValue(ItemTrackingCode.Code);

        // [THEN] Validation is silently cancelled and no change or audit entry is created.
        Assert.AreEqual(ItemTrackingCodeChangeQst, LibraryVariableStorage.DequeueText(), 'The confirmation question is incorrect.');
        ItemCard."Item Tracking Code".AssertEquals('');
        ItemCard.Close();
        VerifyItemTrackingCode(Item."No.", '');
        ItemTrackingCodeChangeLog.SetRange("Item No.", Item."No.");
        Assert.RecordIsEmpty(ItemTrackingCodeChangeLog);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedByOpenItemLedgerEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change while an item ledger entry remains open.
        Initialize();

        // [GIVEN] Item "I" with an open historical item ledger entry.
        CreateItemWithOpenHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The open-entry error is collected.
        Assert.ExpectedMessage(StrSubstNo(OpenItemLedgerEntriesExistErr, Item."No."), ErrorMessages.Description.Value);
    end;

    [Test]
    procedure TrackingChangeIsBlockedWhenCostIsNotAdjusted()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change before item costs are adjusted.
        Initialize();

        // [GIVEN] Item "I" with closed history whose costs have not been adjusted.
        CreateClosedItemHistory(Item, WorkDate() - 1, false, false);
        Item.Validate("Cost is Adjusted", false);
        Item.Modify();
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The cost-adjustment error is collected.
        Assert.ExpectedMessage(Item.FieldCaption("Cost is Adjusted"), ErrorMessages.Description.Value);
    end;

    [Test]
    procedure TrackingChangeIsBlockedWhenCostIsNotPostedToGL()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        InventorySetup: Record "Inventory Setup";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change before adjusted inventory costs are posted to the general ledger.
        Initialize();

        // [GIVEN] Item "I" with adjusted costs that have not been posted to the general ledger.
        InventorySetup.Get();
        LibraryInventory.SetAutomaticCostPosting(false);
        CreateClosedItemHistory(Item, WorkDate() - 1, true, false);
        LibraryInventory.SetAutomaticCostPosting(InventorySetup."Automatic Cost Posting");
        Item.TestField("Cost is Adjusted", true);
        Item.CalcFields("Cost is Posted to G/L");
        Item.TestField("Cost is Posted to G/L", false);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The cost-posting error is collected.
        Assert.ExpectedMessage(Item.FieldCaption("Cost is Posted to G/L"), ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedForItemWithExpirationCalculation()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change for an item with expiration calculation.
        Initialize();

        // [GIVEN] Eligible item "I" with expiration calculation.
        CreateEligibleItemWithHistory(Item);
        Evaluate(Item."Expiration Calculation", '<1M>');
        Item.Modify();
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The expiration-calculation error is collected.
        Assert.ExpectedMessage(Item.FieldCaption("Expiration Calculation"), ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedByReservationEntry()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ReservationEntry: Record "Reservation Entry";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change while tracked reservation entries exist.
        Initialize();

        // [GIVEN] Eligible item "I" with lot-tracked reservation entry "R".
        CreateEligibleItemWithHistory(Item);
        CreateReservationEntry(ReservationEntry, Item."No.", "Item Tracking Entry Type"::"Lot No.");
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The reservation-entry error is collected.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", ReservationEntry.TableCaption()),
            ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedByOutstandingPurchaseDocument()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PurchaseLine: Record "Purchase Line";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change while an outstanding purchase document exists.
        Initialize();

        // [GIVEN] Eligible item "I" with received quantity not invoiced on purchase line "P".
        CreateEligibleItemWithHistory(Item);
        CreateOutstandingPurchaseLine(PurchaseLine, Item."No.");
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The purchase-line error is collected.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", PurchaseLine.TableCaption()),
            ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PartiallyShippedInvoicedSalesOrderBlocksTrackingChange()
    begin
        // [SCENARIO 435436] A fully invoiced shipment does not permit changing tracking while the order remains outstanding.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales order line "S" with one unit shipped and invoiced and one unit outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] The sales-line error is collected and the tracking code of item "I" remains blank.
        VerifySalesDocumentTrackingChange("Sales Document Type"::Order, 1, 1, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PartiallyReceivedInvoicedSalesReturnBlocksTrackingChange()
    begin
        // [SCENARIO 435436] A partially received and fully invoiced sales return still prevents changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales return order line "S" with one unit received and invoiced and one unit outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] The sales-line error is collected and the tracking code of item "I" remains blank.
        VerifySalesDocumentTrackingChange("Sales Document Type"::"Return Order", 1, 1, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PartiallyReceivedInvoicedPurchaseOrderBlocksTrackingChange()
    begin
        // [SCENARIO 435436] A fully invoiced receipt does not permit changing tracking while the order remains outstanding.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase order line "P" with one unit received and invoiced and one unit outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] The purchase-line error is collected and the tracking code of item "I" remains blank.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::Order, 1, 1, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PartiallyShippedInvoicedPurchaseReturnBlocksTrackingChange()
    begin
        // [SCENARIO 435436] A partially shipped and fully invoiced purchase return still prevents changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase return order line "P" with one unit shipped and invoiced and one unit outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] The purchase-line error is collected and the tracking code of item "I" remains blank.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::"Return Order", 1, 1, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure UntouchedSalesOrderAllowsTrackingChange()
    begin
        // [SCENARIO 435436] An outstanding sales order with no shipment does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales order line "S" with one unit outstanding and nothing shipped.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifySalesDocumentTrackingChange("Sales Document Type"::Order, 0, 1, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure UntouchedSalesReturnAllowsTrackingChange()
    begin
        // [SCENARIO 435436] An outstanding sales return with no receipt does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales return order line "S" with one unit outstanding and nothing received.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifySalesDocumentTrackingChange("Sales Document Type"::"Return Order", 0, 1, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure UntouchedPurchaseOrderAllowsTrackingChange()
    begin
        // [SCENARIO 435436] An outstanding purchase order with no receipt does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase order line "P" with one unit outstanding and nothing received.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::Order, 0, 1, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure UntouchedPurchaseReturnAllowsTrackingChange()
    begin
        // [SCENARIO 435436] An outstanding purchase return with no shipment does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase return order line "P" with one unit outstanding and nothing shipped.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::"Return Order", 0, 1, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CompletedInvoicedSalesOrderAllowsTrackingChange()
    begin
        // [SCENARIO 435436] A completely shipped and invoiced sales order does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales order line "S" with one unit shipped and invoiced and nothing outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifySalesDocumentTrackingChange("Sales Document Type"::Order, 1, 0, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CompletedInvoicedSalesReturnAllowsTrackingChange()
    begin
        // [SCENARIO 435436] A completely received and invoiced sales return does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales return order line "S" with one unit received and invoiced and nothing outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifySalesDocumentTrackingChange("Sales Document Type"::"Return Order", 1, 0, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CompletedInvoicedPurchaseOrderAllowsTrackingChange()
    begin
        // [SCENARIO 435436] A completely received and invoiced purchase order does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase order line "P" with one unit received and invoiced and nothing outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::Order, 1, 0, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure CompletedInvoicedPurchaseReturnAllowsTrackingChange()
    begin
        // [SCENARIO 435436] A completely shipped and invoiced purchase return does not prevent changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase return order line "P" with one unit shipped and invoiced and nothing outstanding.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] Item "I" uses lot tracking and the change is logged.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::"Return Order", 1, 0, false);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ExpirationTrackedItemWithHistoryCannotChangeTrackingCode()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        EmptyDateFormula: DateFormula;
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO 435436] Expiration-enabled tracking cannot be removed through advanced validation with an empty item formula.
        Initialize();

        // [GIVEN] Eligible historical item "I" with an expiration-enabled lot tracking code and an empty expiration calculation.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCodeWithExpirationDate(ItemTrackingCode, false, true);
        Item."Item Tracking Code" := ItemTrackingCode.Code;
        Item.Modify();
        Item.TestField("Expiration Calculation", EmptyDateFormula);
        Commit();

        // [WHEN] Tracking is removed from item "I".
        TrapTrackingChangeErrors(Item, '', ErrorMessages);

        // [THEN] The "Use Expiration Dates" error is collected and the tracking code is unchanged.
        Assert.ExpectedMessage(ItemTrackingCode.FieldCaption("Use Expiration Dates"), ErrorMessages.Description.Value);
        VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ItemWithHistoryCannotSelectExpirationEnabledTrackingCode()
    var
        Item: Record Item;
        NewItemTrackingCode: Record "Item Tracking Code";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO 435436] With posting history an expiration-enabled destination code is blocked.
        Initialize();

        // [GIVEN] Eligible historical item "I" and an expiration-enabled tracking code "N".
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCodeWithExpirationDate(NewItemTrackingCode, false, true);
        Commit();

        // [WHEN] Tracking code "N" is assigned to item "I".
        TrapTrackingChangeErrors(Item, NewItemTrackingCode.Code, ErrorMessages);

        // [THEN] The "Use Expiration Dates" error is collected and the tracking code is unchanged.
        Assert.ExpectedMessage(NewItemTrackingCode.FieldCaption("Use Expiration Dates"), ErrorMessages.Description.Value);
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure NegativePartiallyProcessedSalesOrderBlocksTrackingChange()
    begin
        // [SCENARIO 435436] Negative processed and outstanding quantities do not bypass the partial-order restriction.
        Initialize();

        // [GIVEN] Eligible historical item "I" on sales order line "S" with negative processed and negative outstanding quantities.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] The sales-line error is collected and the tracking code of item "I" remains blank.
        VerifySalesDocumentTrackingChange("Sales Document Type"::Order, -1, -1, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure NegativePartiallyProcessedPurchaseOrderBlocksTrackingChange()
    begin
        // [SCENARIO 435436] Negative processed and outstanding quantities do not bypass the partial-order restriction.
        Initialize();

        // [GIVEN] Eligible historical item "I" on purchase order line "P" with negative processed and negative outstanding quantities.
        // [WHEN] Lot tracking is enabled for item "I".
        // [THEN] The purchase-line error is collected and the tracking code of item "I" remains blank.
        VerifyPurchaseDocumentTrackingChange("Purchase Document Type"::Order, -1, -1, true);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedByItemJournalLine()
    var
        Item: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        ItemTrackingCode: Record "Item Tracking Code";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change while an item journal line exists.
        Initialize();

        // [GIVEN] Eligible item "I" with item journal line "J".
        CreateEligibleItemWithHistory(Item);
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", '', '', 1);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The item-journal-line error is collected.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", ItemJournalLine.TableCaption()),
            ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure UnmatchedPhysicalInventoryRecordingBlocksTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO 435436] An unfinished recording without a matching order line prevents changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" and an unfinished physical inventory recording line "R" without a matching order line.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUnmatchedPhysicalInventoryRecording(PhysInvtRecordLine, Item."No.");
        PhysInvtRecordLine.TestField("Use Item Tracking", false);
        PhysInvtRecordLine.TestField(Recorded, false);
        Commit();

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The recording-line error is collected and the tracking code remains blank.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", PhysInvtRecordLine.TableCaption()),
            ErrorMessages.Description.Value);
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure ZeroQuantityPhysicalInventoryRecordingBlocksTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO 435436] A recorded zero count is still unposted inventory work and prevents changing tracking.
        Initialize();

        // [GIVEN] Eligible historical item "I" and a physical inventory recording line "R" without an order line, recorded with zero quantity.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUnmatchedPhysicalInventoryRecording(PhysInvtRecordLine, Item."No.");
        PhysInvtRecordLine.Validate(Quantity, 0);
        PhysInvtRecordLine.Modify(true);
        PhysInvtRecordLine.TestField(Recorded, true);
        Commit();

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The recording-line error is collected and the tracking code remains blank.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", PhysInvtRecordLine.TableCaption()),
            ErrorMessages.Description.Value);
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure PhysicalInventoryOrderLineStillBlocksTrackingChange()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordLine: Record "Phys. Invt. Record Line";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [SCENARIO 435436] The original order-line blocker remains effective without any recording line.
        Initialize();

        // [GIVEN] Eligible historical item "I" with a physical inventory order line "L" and no recording line.
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        CreateUnmatchedPhysicalInventoryRecording(PhysInvtRecordLine, Item."No.");
        PhysInvtRecordLine.Delete(true);
        LibraryInventory.CreatePhysInvtOrderLine(PhysInvtOrderLine, PhysInvtRecordLine."Order No.", Item."No.");
        Commit();

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The order-line error is collected and the tracking code remains blank.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", PhysInvtOrderLine.TableCaption()),
            ErrorMessages.Description.Value);
        VerifyItemTrackingCode(Item."No.", '');
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedByOutstandingWarehouseQuantity()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        WarehouseEntry: Record "Warehouse Entry";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change while warehouse quantity exists.
        Initialize();

        // [GIVEN] Eligible item "I" with outstanding warehouse quantity.
        CreateEligibleItemWithHistory(Item);
        CreateWarehouseEntry(WarehouseEntry, Item."No.");
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The warehouse-entry error is collected.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", WarehouseEntry.TableCaption()),
            ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeIsBlockedByServiceItem()
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        ServiceItem: Record "Service Item";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] Tracking cannot change while a service item exists.
        Initialize();

        // [GIVEN] Eligible item "I" with service item "S".
        CreateEligibleItemWithHistory(Item);
        CreateServiceItem(ServiceItem, Item."No.");
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] The service-item error is collected.
        Assert.ExpectedMessage(
            StrSubstNo(RecordsExistErr, Item."No.", ServiceItem.TableCaption()),
            ErrorMessages.Description.Value);
    end;

    [Test]
    [HandlerFunctions('MessageHandler')]
    procedure TrackingChangeCollectsMultipleBlockingErrors()
    var
        Item: Record Item;
        ItemJournalLine: Record "Item Journal Line";
        ItemTrackingCode: Record "Item Tracking Code";
        ReservationEntry: Record "Reservation Entry";
        ErrorMessages: TestPage "Error Messages";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 435436] All tracking-code blockers are collected and shown together.
        Initialize();

        // [GIVEN] Eligible item "I" with reservation entry "R" and item journal line "J".
        CreateEligibleItemWithHistory(Item);
        CreateReservationEntry(ReservationEntry, Item."No.", "Item Tracking Entry Type"::"Lot No.");
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, Item."No.", '', '', 1);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);

        // [WHEN] Lot tracking is enabled for item "I".
        TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);

        // [THEN] Errors for both blocking record types are shown.
        ErrorMessages.First();
        Assert.ExpectedMessage(ReservationEntry.TableCaption(), ErrorMessages.Description.Value);
        ErrorMessages.Next();
        Assert.ExpectedMessage(ItemJournalLine.TableCaption(), ErrorMessages.Description.Value);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Item Tracking Code Changes UI");
        LibraryVariableStorage.Clear();
        LibraryLowerPermissions.SetOutsideO365Scope();
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Item Tracking Code Changes UI");

        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Item Tracking Code Changes UI");
    end;

    local procedure ChangeItemTrackingCode(var Item: Record Item; ItemTrackingCode: Code[10])
    begin
        Item.Get(Item."No.");
        Item.Validate("Item Tracking Code", ItemTrackingCode);
        Item.Modify(true);
    end;

    local procedure CreateEligibleItemWithHistory(var Item: Record Item)
    begin
        CreateClosedItemHistory(Item, WorkDate() - 1, true, true);
    end;

    local procedure CreateClosedItemHistory(var Item: Record Item; PostingDate: Date; AdjustCost: Boolean; PostCostToGL: Boolean)
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Unit Cost", 1);
        Item.Modify(true);
        PostItemJournalLine(Item."No.", PostingDate, 1);
        PostItemJournalLine(Item."No.", PostingDate, -1);
        if AdjustCost then
            LibraryCosting.AdjustCostItemEntries(Item."No.", '');
        if PostCostToGL then
            LibraryPostInventoryToGL.PostInvtCostToGL(Item."No.", PostingDate);
        Item.Get(Item."No.");
    end;

    local procedure CreateItemWithOpenHistory(var Item: Record Item)
    begin
        LibraryInventory.CreateItem(Item);
        Item.Validate("Unit Cost", 1);
        Item.Modify(true);
        PostItemJournalLine(Item."No.", WorkDate() - 1, 1);
        LibraryCosting.AdjustCostItemEntries(Item."No.", '');
        LibraryPostInventoryToGL.PostInvtCostToGL(Item."No.", WorkDate() - 1);
        Item.Get(Item."No.");
    end;

    local procedure PostItemJournalLine(ItemNo: Code[20]; PostingDate: Date; Quantity: Decimal)
    var
        ItemJournalLine: Record "Item Journal Line";
    begin
        LibraryInventory.CreateItemJournalLineInItemTemplate(ItemJournalLine, ItemNo, '', '', Quantity);
        ItemJournalLine.Validate("Posting Date", PostingDate);
        ItemJournalLine.Modify(true);
        LibraryInventory.PostItemJournalLine(ItemJournalLine."Journal Template Name", ItemJournalLine."Journal Batch Name");
    end;

    local procedure CreateReservationEntry(var ReservationEntry: Record "Reservation Entry"; ItemNo: Code[20]; ItemTracking: Enum "Item Tracking Entry Type")
    begin
        ReservationEntry.Init();
        ReservationEntry."Entry No." := ReservationEntry.GetLastEntryNo() + 1;
        ReservationEntry.Positive := true;
        ReservationEntry."Item No." := ItemNo;
        ReservationEntry.Quantity := 1;
        ReservationEntry."Quantity (Base)" := 1;
        ReservationEntry."Item Tracking" := ItemTracking;
        ReservationEntry.Insert();
    end;

    local procedure CreateOutstandingPurchaseLine(var PurchaseLine: Record "Purchase Line"; ItemNo: Code[20])
    begin
        PurchaseLine.Init();
        PurchaseLine."Document Type" := PurchaseLine."Document Type"::Order;
        PurchaseLine."Document No." := LibraryUtility.GenerateGUID();
        PurchaseLine."Line No." := 10000;
        PurchaseLine.Type := PurchaseLine.Type::Item;
        PurchaseLine."No." := ItemNo;
        PurchaseLine."Qty. Rcd. Not Invoiced" := 1;
        PurchaseLine.Insert();
    end;

    local procedure VerifySalesDocumentTrackingChange(DocumentType: Enum "Sales Document Type"; ProcessedQuantity: Decimal; OutstandingQuantity: Decimal; ShouldBlock: Boolean)
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        SalesLine: Record "Sales Line";
        ErrorMessages: TestPage "Error Messages";
    begin
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        SalesLine."Document Type" := DocumentType;
        SalesLine."Document No." := LibraryUtility.GenerateGUID();
        SalesLine."Line No." := 10000;
        SalesLine.Type := SalesLine.Type::Item;
        SalesLine."No." := Item."No.";
        SalesLine.Quantity := ProcessedQuantity + OutstandingQuantity;
        SalesLine."Quantity (Base)" := SalesLine.Quantity;
        SalesLine."Quantity Invoiced" := ProcessedQuantity;
        SalesLine."Qty. Invoiced (Base)" := ProcessedQuantity;
        SalesLine."Outstanding Quantity" := OutstandingQuantity;
        SalesLine."Outstanding Qty. (Base)" := OutstandingQuantity;
        if DocumentType = DocumentType::Order then begin
            SalesLine."Quantity Shipped" := ProcessedQuantity;
            SalesLine."Qty. Shipped (Base)" := ProcessedQuantity;
        end else begin
            SalesLine."Return Qty. Received" := ProcessedQuantity;
            SalesLine."Return Qty. Received (Base)" := ProcessedQuantity;
        end;
        SalesLine.Insert();
        SalesLine.TestField("Qty. Shipped Not Invoiced", 0);
        SalesLine.TestField("Return Qty. Rcd. Not Invd.", 0);

        if ShouldBlock then begin
            Commit();
            TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);
            Assert.ExpectedMessage(
                StrSubstNo(RecordsExistErr, Item."No.", SalesLine.TableCaption()),
                ErrorMessages.Description.Value);
            VerifyItemTrackingCode(Item."No.", '');
        end else begin
            ChangeItemTrackingCode(Item, ItemTrackingCode.Code);
            VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
            VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
        end;
    end;

    local procedure VerifyPurchaseDocumentTrackingChange(DocumentType: Enum "Purchase Document Type"; ProcessedQuantity: Decimal; OutstandingQuantity: Decimal; ShouldBlock: Boolean)
    var
        Item: Record Item;
        ItemTrackingCode: Record "Item Tracking Code";
        PurchaseLine: Record "Purchase Line";
        ErrorMessages: TestPage "Error Messages";
    begin
        CreateEligibleItemWithHistory(Item);
        LibraryItemTracking.CreateItemTrackingCode(ItemTrackingCode, false, true);
        PurchaseLine."Document Type" := DocumentType;
        PurchaseLine."Document No." := LibraryUtility.GenerateGUID();
        PurchaseLine."Line No." := 10000;
        PurchaseLine.Type := PurchaseLine.Type::Item;
        PurchaseLine."No." := Item."No.";
        PurchaseLine.Quantity := ProcessedQuantity + OutstandingQuantity;
        PurchaseLine."Quantity (Base)" := PurchaseLine.Quantity;
        PurchaseLine."Quantity Invoiced" := ProcessedQuantity;
        PurchaseLine."Qty. Invoiced (Base)" := ProcessedQuantity;
        PurchaseLine."Outstanding Quantity" := OutstandingQuantity;
        PurchaseLine."Outstanding Qty. (Base)" := OutstandingQuantity;
        if DocumentType = DocumentType::Order then begin
            PurchaseLine."Quantity Received" := ProcessedQuantity;
            PurchaseLine."Qty. Received (Base)" := ProcessedQuantity;
        end else begin
            PurchaseLine."Return Qty. Shipped" := ProcessedQuantity;
            PurchaseLine."Return Qty. Shipped (Base)" := ProcessedQuantity;
        end;
        PurchaseLine.Insert();
        PurchaseLine.TestField("Qty. Rcd. Not Invoiced", 0);
        PurchaseLine.TestField("Return Qty. Shipped Not Invd.", 0);

        if ShouldBlock then begin
            Commit();
            TrapTrackingChangeErrors(Item, ItemTrackingCode.Code, ErrorMessages);
            Assert.ExpectedMessage(
                StrSubstNo(RecordsExistErr, Item."No.", PurchaseLine.TableCaption()),
                ErrorMessages.Description.Value);
            VerifyItemTrackingCode(Item."No.", '');
        end else begin
            ChangeItemTrackingCode(Item, ItemTrackingCode.Code);
            VerifyItemTrackingCode(Item."No.", ItemTrackingCode.Code);
            VerifyChangeLog(Item."No.", '', ItemTrackingCode.Code);
        end;
    end;

    local procedure CreateUnmatchedPhysicalInventoryRecording(var PhysInvtRecordLine: Record "Phys. Invt. Record Line"; ItemNo: Code[20])
    var
        InventorySetup: Record "Inventory Setup";
        PhysInvtOrderHeader: Record "Phys. Invt. Order Header";
        PhysInvtOrderLine: Record "Phys. Invt. Order Line";
        PhysInvtRecordHeader: Record "Phys. Invt. Record Header";
    begin
        InventorySetup.Get();
        InventorySetup.Validate("Phys. Invt. Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        InventorySetup.Validate("Posted Phys. Invt. Order Nos.", LibraryUtility.GetGlobalNoSeriesCode());
        InventorySetup.Modify(true);
        LibraryInventory.CreatePhysInvtOrderHeader(PhysInvtOrderHeader);
        LibraryInventory.CreatePhysInvtRecordHeader(PhysInvtRecordHeader, PhysInvtOrderHeader."No.");
        PhysInvtRecordHeader.Validate("Allow Recording Without Order", true);
        PhysInvtRecordHeader.Modify(true);

        PhysInvtRecordLine.Init();
        PhysInvtRecordLine.Validate("Order No.", PhysInvtOrderHeader."No.");
        PhysInvtRecordLine.Validate("Recording No.", PhysInvtRecordHeader."Recording No.");
        PhysInvtRecordLine.Validate("Line No.", 10000);
        PhysInvtRecordLine.Validate("Item No.", ItemNo);
        PhysInvtRecordLine.Validate(Recorded, false);
        PhysInvtRecordLine.Insert(true);
        PhysInvtRecordLine.TestField("Order Line No.", 0);
        PhysInvtOrderLine.SetRange("Item No.", ItemNo);
        Assert.RecordCount(PhysInvtOrderLine, 0);
    end;

    local procedure CreateWarehouseEntry(var WarehouseEntry: Record "Warehouse Entry"; ItemNo: Code[20])
    begin
        WarehouseEntry.Init();
        WarehouseEntry."Entry No." := LibraryUtility.GetNewRecNo(WarehouseEntry, WarehouseEntry.FieldNo("Entry No."));
        WarehouseEntry."Item No." := ItemNo;
        WarehouseEntry."Qty. (Base)" := 1;
        WarehouseEntry.Insert();
    end;

    local procedure CreateServiceItem(var ServiceItem: Record "Service Item"; ItemNo: Code[20])
    begin
        ServiceItem.Init();
        ServiceItem."No." := LibraryUtility.GenerateRandomCode(ServiceItem.FieldNo("No."), Database::"Service Item");
        ServiceItem."Item No." := ItemNo;
        ServiceItem.Insert();
    end;

    local procedure TrapTrackingChangeErrors(var Item: Record Item; ItemTrackingCode: Code[10]; var ErrorMessages: TestPage "Error Messages")
    begin
        LibraryErrorMessage.TrapErrorMessages();
        asserterror Item.Validate("Item Tracking Code", ItemTrackingCode);
        LibraryErrorMessage.GetTestPage(ErrorMessages);
    end;

    local procedure VerifyItemTrackingCode(ItemNo: Code[20]; ExpectedItemTrackingCode: Code[10])
    var
        Item: Record Item;
    begin
        Item.Get(ItemNo);
        Assert.AreEqual(ExpectedItemTrackingCode, Item."Item Tracking Code", 'The item tracking code is incorrect.');
    end;

    local procedure VerifyChangeLog(ItemNo: Code[20]; PreviousItemTrackingCode: Code[10]; NewItemTrackingCode: Code[10])
    var
        ItemTrackingCodeChangeLog: Record "Item Tracking Code Change Log";
    begin
        ItemTrackingCodeChangeLog.SetRange("Item No.", ItemNo);
        ItemTrackingCodeChangeLog.FindLast();
        Assert.AreEqual(
            Today(), DT2Date(ItemTrackingCodeChangeLog."Change DateTime"),
            'The tracking change must be logged on the actual date.');
        Assert.AreEqual(
            PreviousItemTrackingCode, ItemTrackingCodeChangeLog."Previous Item Tracking Code",
            'The previous item tracking code is incorrect.');
        Assert.AreEqual(
            NewItemTrackingCode, ItemTrackingCodeChangeLog."New Item Tracking Code",
            'The new item tracking code is incorrect.');
    end;

    [ConfirmHandler]
    procedure ConfirmItemTrackingCodeChangeNo(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := false;
    end;

    [ConfirmHandler]
    procedure ConfirmItemTrackingCodeChangeYes(Question: Text[1024]; var Reply: Boolean)
    begin
        LibraryVariableStorage.Enqueue(Question);
        Reply := true;
    end;

    [MessageHandler]
    procedure MessageHandler(Message: Text[1024])
    begin
    end;
}
