// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Inventory.Journal.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Sales.Document;
codeunit 137276 "SCM Item Jnl. Literal Codes"
{
    Subtype = Test;
    TestPermissions = Disabled;

    trigger OnRun()
    begin
        // [FEATURE] [Item Journal] [Availability] [SCM]
        isInitialized := false;
    end;

    var
        LibraryInventory: Codeunit "Library - Inventory";
        LibrarySales: Codeunit "Library - Sales";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        Assert: Codeunit Assert;
        isInitialized: Boolean;
        ScopeQuantityErr: Label 'The inventory quantity in the exact location and variant scope is incorrect.';

    [Test]
    procedure NegativeAdjustmentPostsAtLocationWithFilterCharacter()
    var
        Item: Record Item;
        Location: Record Location;
    begin
        // [SCENARIO 653899] A negative adjustment posts at a location whose code contains a filter character
        Initialize();

        // [GIVEN] Item "I" has quantity 10 at location "L" whose code contains ">"
        LibraryInventory.CreateItem(Item);
        CreateLocationWithFilterCharacter(Location);
        LibraryInventory.PostPositiveAdjustment(Item, Location.Code, '', '', 10, WorkDate(), 0);

        // [WHEN] A negative adjustment of 1 is posted for item "I" at location "L"
        LibraryInventory.PostNegativeAdjustment(Item, Location.Code, '', '', 1, WorkDate(), 0);

        // [THEN] The exact item and location have quantity 9
        VerifyItemInventory(Item."No.", '', Location.Code, 9);
    end;

    [Test]
    procedure NegativeAdjustmentPostsForVariantWithFilterCharacter()
    var
        Item: Record Item;
        ItemVariant: Record "Item Variant";
    begin
        // [SCENARIO 653899] A negative adjustment posts for a variant whose code contains a filter character
        Initialize();

        // [GIVEN] Item "I" has quantity 10 for variant "V" whose code contains ">"
        LibraryInventory.CreateItem(Item);
        CreateItemVariantWithFilterCharacter(ItemVariant, Item."No.");
        LibraryInventory.PostPositiveAdjustment(Item, '', ItemVariant.Code, '', 10, WorkDate(), 0);

        // [WHEN] A negative adjustment of 1 is posted for item "I" and variant "V"
        LibraryInventory.PostNegativeAdjustment(Item, '', ItemVariant.Code, '', 1, WorkDate(), 0);

        // [THEN] The exact item and variant have quantity 9
        VerifyItemInventory(Item."No.", ItemVariant.Code, '', 9);
    end;

    [Test]
    [HandlerFunctions('AvailabilityConfirmHandlerNo')]
    procedure BlankLocationDoesNotBorrowUnreservedInventoryFromAnotherLocation()
    var
        Item: Record Item;
        OtherLocation: Record Location;
    begin
        // [SCENARIO 653899] Availability for a blank location excludes inventory at another location
        Initialize();

        // [GIVEN] Item "I" has 10 reserved units at the blank location and 10 free units at location "L"
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(OtherLocation);
        LibraryInventory.PostPositiveAdjustment(Item, '', '', '', 10, WorkDate(), 0);
        LibraryInventory.PostPositiveAdjustment(Item, OtherLocation.Code, '', '', 10, WorkDate(), 0);
        CreateReservedSalesDemand(Item."No.", '', '', 10);

        // [WHEN] A negative adjustment of 5 at the blank location is declined at the availability warning
        asserterror LibraryInventory.PostNegativeAdjustment(Item, '', '', '', 5, WorkDate(), 0);

        // [THEN] Posting is cancelled rather than borrowing the free inventory at location "L"
        Assert.ExpectedErrorCode('Dialog');
        VerifyItemInventory(Item."No.", '', '', 10);
    end;

    [Test]
    [HandlerFunctions('AvailabilityConfirmHandlerNo')]
    procedure BlankVariantDoesNotBorrowUnreservedInventoryFromAnotherVariant()
    var
        Item: Record Item;
        ItemVariant: Record "Item Variant";
        Location: Record Location;
    begin
        // [SCENARIO 653899] Availability for a blank variant excludes inventory of another variant
        Initialize();

        // [GIVEN] Item "I" has 10 reserved blank-variant units and 10 free units of variant "V" at location "L"
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryInventory.CreateItemVariant(ItemVariant, Item."No.");
        LibraryInventory.PostPositiveAdjustment(Item, Location.Code, '', '', 10, WorkDate(), 0);
        LibraryInventory.PostPositiveAdjustment(Item, Location.Code, ItemVariant.Code, '', 10, WorkDate(), 0);
        CreateReservedSalesDemand(Item."No.", '', Location.Code, 10);

        // [WHEN] A negative adjustment of 5 for the blank variant is declined at the availability warning
        asserterror LibraryInventory.PostNegativeAdjustment(Item, Location.Code, '', '', 5, WorkDate(), 0);

        // [THEN] Posting is cancelled rather than borrowing the free inventory of variant "V"
        Assert.ExpectedErrorCode('Dialog');
        VerifyItemInventory(Item."No.", '', Location.Code, 10);
    end;

    [Test]
    procedure MixedLocationAndVariantLinesStayInTheirExactScopes()
    var
        Item: Record Item;
        ItemVariant: array[2] of Record "Item Variant";
        Location: array[2] of Record Location;
    begin
        // [SCENARIO 653899] A batch with different locations and variants keeps each quantity in its exact scope
        Initialize();

        // [GIVEN] Item "I" has quantity 10 in each of two distinct location and variant scopes
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemVariant(ItemVariant[1], Item."No.");
        LibraryInventory.CreateItemVariant(ItemVariant[2], Item."No.");
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location[1]);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location[2]);
        LibraryInventory.PostPositiveAdjustment(Item, Location[1].Code, ItemVariant[1].Code, '', 10, WorkDate(), 0);
        LibraryInventory.PostPositiveAdjustment(Item, Location[2].Code, ItemVariant[2].Code, '', 10, WorkDate(), 0);

        // [WHEN] One negative adjustment for each exact scope is posted in the same batch
        PostMixedScopeNegativeAdjustments(Item."No.", ItemVariant, Location);

        // [THEN] Each exact item, location and variant scope has quantity 9
        VerifyItemInventory(Item."No.", ItemVariant[1].Code, Location[1].Code, 9);
        VerifyItemInventory(Item."No.", ItemVariant[2].Code, Location[2].Code, 9);
    end;

    [Test]
    procedure PositiveAdjustmentPostsAtLocationWithFilterCharacter()
    var
        Item: Record Item;
        Location: Record Location;
    begin
        // [SCENARIO 653899] A positive adjustment at a location whose code contains a filter character keeps working
        Initialize();

        // [GIVEN] Item "I" and location "L" whose code contains ">"
        LibraryInventory.CreateItem(Item);
        CreateLocationWithFilterCharacter(Location);

        // [WHEN] A positive adjustment of 10 is posted for item "I" at location "L"
        LibraryInventory.PostPositiveAdjustment(Item, Location.Code, '', '', 10, WorkDate(), 0);

        // [THEN] The exact item and location have quantity 10
        VerifyItemInventory(Item."No.", '', Location.Code, 10);
    end;

    [Test]
    procedure NegativeAdjustmentPostsAtOrdinaryLocation()
    var
        Item: Record Item;
        Location: Record Location;
    begin
        // [SCENARIO 653899] A negative adjustment at an ordinary location keeps working
        Initialize();

        // [GIVEN] Item "I" has quantity 10 at an ordinary location "L"
        LibraryInventory.CreateItem(Item);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        LibraryInventory.PostPositiveAdjustment(Item, Location.Code, '', '', 10, WorkDate(), 0);

        // [WHEN] A negative adjustment of 1 is posted for item "I" at location "L"
        LibraryInventory.PostNegativeAdjustment(Item, Location.Code, '', '', 1, WorkDate(), 0);

        // [THEN] The exact item and location have quantity 9
        VerifyItemInventory(Item."No.", '', Location.Code, 9);
    end;

    local procedure Initialize()
    var
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"SCM Item Jnl. Literal Codes");

        if isInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"SCM Item Jnl. Literal Codes");

        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralPostingSetup();

        isInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"SCM Item Jnl. Literal Codes");
    end;

    local procedure CreateLocationWithFilterCharacter(var Location: Record Location)
    var
        ExistingLocation: Record Location;
        NewLocationCode: Code[10];
    begin
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Location);
        repeat
            NewLocationCode :=
              CopyStr('L>' + LibraryUtility.GenerateRandomCode(Location.FieldNo(Code), Database::Location), 1, MaxStrLen(Location.Code));
        until not ExistingLocation.Get(NewLocationCode);
        Location.Rename(NewLocationCode);
    end;

    local procedure CreateItemVariantWithFilterCharacter(var ItemVariant: Record "Item Variant"; ItemNo: Code[20])
    var
        ExistingItemVariant: Record "Item Variant";
        NewVariantCode: Code[10];
    begin
        LibraryInventory.CreateItemVariant(ItemVariant, ItemNo);
        repeat
            NewVariantCode :=
              CopyStr('V>' + LibraryUtility.GenerateRandomCode(ItemVariant.FieldNo(Code), Database::"Item Variant"), 1, MaxStrLen(ItemVariant.Code));
        until not ExistingItemVariant.Get(ItemNo, NewVariantCode);
        ItemVariant.Rename(ItemNo, NewVariantCode);
    end;

    local procedure CreateReservedSalesDemand(ItemNo: Code[20]; VariantCode: Code[10]; LocationCode: Code[10]; Quantity: Decimal)
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        LibrarySales.CreateSalesDocumentWithItem(
          SalesHeader, SalesLine, SalesHeader."Document Type"::Order, '', ItemNo, Quantity, LocationCode, WorkDate());
        SalesLine.Validate("Variant Code", VariantCode);
        SalesLine.Modify(true);
        LibrarySales.AutoReserveSalesLine(SalesLine);
    end;

    local procedure PostMixedScopeNegativeAdjustments(ItemNo: Code[20]; ItemVariant: array[2] of Record "Item Variant"; Location: array[2] of Record Location)
    var
        ItemJournalBatch: Record "Item Journal Batch";
        ItemJournalLine: Record "Item Journal Line";
        ItemJournalTemplate: Record "Item Journal Template";
        Index: Integer;
    begin
        LibraryInventory.CreateItemJournalBatchByType(ItemJournalBatch, ItemJournalTemplate.Type::Item);
        for Index := 1 to ArrayLen(ItemVariant) do begin
            LibraryInventory.CreateItemJournalLine(
              ItemJournalLine, ItemJournalBatch."Journal Template Name", ItemJournalBatch.Name,
              ItemJournalLine."Entry Type"::"Negative Adjmt.", ItemNo, 1);
            ItemJournalLine.Validate("Variant Code", ItemVariant[Index].Code);
            ItemJournalLine.Validate("Location Code", Location[Index].Code);
            ItemJournalLine.Modify(true);
        end;
        LibraryInventory.PostItemJournalBatch(ItemJournalBatch);
    end;

    local procedure VerifyItemInventory(ItemNo: Code[20]; VariantCode: Code[10]; LocationCode: Code[10]; ExpectedQuantity: Decimal)
    var
        ItemLedgerEntry: Record "Item Ledger Entry";
    begin
        ItemLedgerEntry.SetRange("Item No.", ItemNo);
        ItemLedgerEntry.SetRange("Variant Code", VariantCode);
        ItemLedgerEntry.SetRange("Location Code", LocationCode);
        ItemLedgerEntry.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQuantity, ItemLedgerEntry.Quantity, ScopeQuantityErr);
    end;

    [ConfirmHandler]
    procedure AvailabilityConfirmHandlerNo(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;
}
