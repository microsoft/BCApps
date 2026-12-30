// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Inventory.Test;

using Microsoft.Inventory.Costing;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Sales.Document;
using Microsoft.TestLibraries.Inventory;

codeunit 137918 "SCM Transfer Trace Tests"
{
    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    trigger OnRun()
    begin
        // [FEATURE] [SCM] [Average Cost] [Transfer] [Item Application Trace]
        IsInitialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        IsInitialized: Boolean;
        ChangedOnRerunErr: Label 'Unchanged adjustment rewrote %1 entry %2.', Comment = '%1 = table caption, %2 = entry number';

    [Test]
    [Scope('OnPrem')]
    procedure TransferTraceStopsBeforeLaterShipment()
    var
        Item: Record Item;
        Source, Via, Destination, Transit: Record Location;
        TransferHeader: Record "Transfer Header";
        SalesHeader: Record "Sales Header";
        Quantities: List of [Decimal];
    begin
        // [SCENARIO] The first transfer reaches its receipt but not the next day's shipment or sale.
        Initialize();

        // [GIVEN] Two fully received transfers via the same transit site, followed by a sale on day two.
        CreatePurchase(Item, Source, Via, Transit);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(Destination);
        LibraryInventory.CreateAndPostTransferOrder(TransferHeader, Item, Source, Via, Transit, '', 10, WorkDate(), WorkDate(), true, true);
        LibraryInventory.CreateAndPostTransferOrder(TransferHeader, Item, Via, Destination, Transit, '', 10, WorkDate() + 1, WorkDate() + 1, true, true);
        LibrarySales.PostSalesOrder(SalesHeader, Item, Destination.Code, '', 10, WorkDate() + 1, 20, true, true);

        // [WHEN] Adjust with the independently built traces, checking the cutoff against both standard walks.
        AdjustAndVerifyTraces(Item, true);

        // [THEN] Each movement carries 100, all sites are empty and a second adjustment has nothing to do.
        Quantities.AddRange(10, -10, 10, -10, 10, -10, 10, -10, 10, -10);
        VerifyMovements(Item, Quantities, 10, 10);
        VerifyStableRerun(Item);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure TransferTraceCarriesLateReceiptCharge()
    var
        Item: Record Item;
        Source, Destination, Transit: Record Location;
        TransferHeader: Record "Transfer Header";
        SalesHeader: Record "Sales Header";
        PurchaseEntry: Record "Item Ledger Entry";
        PurchRcptLine: Record "Purch. Rcpt. Line";
        ChargeHeader: Record "Purchase Header";
        ValueEntry: Record "Value Entry";
        Quantities: List of [Decimal];
    begin
        // [SCENARIO] A receipt charge follows both branches of a fully received partial transfer.
        Initialize();

        // [GIVEN] Sell four at source and two and four separately from the same destination receipt.
        CreatePurchase(Item, Source, Destination, Transit);
        LibraryInventory.CreateAndPostTransferOrder(TransferHeader, Item, Source, Destination, Transit, '', 6, WorkDate(), WorkDate(), true, true);
        LibrarySales.PostSalesOrder(SalesHeader, Item, Source.Code, '', 4, WorkDate(), 20, true, true);
        LibrarySales.PostSalesOrder(SalesHeader, Item, Destination.Code, '', 2, WorkDate(), 20, true, true);
        LibrarySales.PostSalesOrder(SalesHeader, Item, Destination.Code, '', 4, WorkDate(), 20, true, true);
        Quantities.AddRange(10, -6, 6, -6, 6, -4, -2, -4);
        VerifyMovements(Item, Quantities, 6, 10);

        // [WHEN] Charge the purchase after depletion and adjust for the first time.
        PurchaseEntry.SetCurrentKey("Item No.", "Entry Type");
        PurchaseEntry.SetRange("Item No.", Item."No.");
        PurchaseEntry.SetRange("Entry Type", PurchaseEntry."Entry Type"::Purchase);
        Assert.RecordCount(PurchaseEntry, 1);
        PurchaseEntry.FindFirst();
        PurchaseEntry.TestField("Document Type", PurchaseEntry."Document Type"::"Purchase Receipt");
        PurchRcptLine.Get(PurchaseEntry."Document No.", PurchaseEntry."Document Line No.");
        PurchRcptLine.TestField(Type, PurchRcptLine.Type::Item);
        PurchRcptLine.TestField("No.", Item."No.");
        PurchRcptLine.TestField("Location Code", Source.Code);
        PurchRcptLine.TestField("Item Rcpt. Entry No.", PurchaseEntry."Entry No.");
        LibraryPurchase.CreatePurchHeader(ChargeHeader, ChargeHeader."Document Type"::Invoice, PurchRcptLine."Buy-from Vendor No.");
        ChargeHeader.Validate("Posting Date", WorkDate());
        ChargeHeader.Modify(true);
        LibraryPurchase.AssignPurchChargeToPurchRcptLine(ChargeHeader, PurchRcptLine, 1, 10);
        LibraryPurchase.PostPurchaseDocument(ChargeHeader, true, true);
        ValueEntry.SetRange("Item No.", Item."No.");
        ValueEntry.SetFilter("Item Charge No.", '<>%1', '');
        Assert.RecordCount(ValueEntry, 1);
        ValueEntry.FindFirst();
        ValueEntry.TestField("Item Ledger Entry Type", ValueEntry."Item Ledger Entry Type"::Purchase);
        ValueEntry.TestField("Item Ledger Entry No.", PurchaseEntry."Entry No.");
        ValueEntry.TestField("Cost Amount (Actual)", 10);
        AdjustAndVerifyTraces(Item, false);

        // [THEN] Each transfer leg carries 66 and the sales carry 44, 22 and 44, without a residual.
        VerifyMovements(Item, Quantities, 6, 11);
        VerifyStableRerun(Item);
    end;

    local procedure Initialize()
    var
        LibraryPatterns: Codeunit "Library - Patterns";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"SCM Transfer Trace Tests");
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"SCM Transfer Trace Tests");
        LibraryPatterns.SetNoSeries();
        LibraryERMCountryData.CreateVATData();
        LibraryERMCountryData.UpdateGeneralLedgerSetup();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
        LibraryERMCountryData.UpdatePurchasesPayablesSetup();
        LibraryERMCountryData.UpdateSalesReceivablesSetup();
        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"SCM Transfer Trace Tests");
    end;

    local procedure CreatePurchase(var Item: Record Item; var Source: Record Location; var Destination: Record Location; var Transit: Record Location)
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        LibraryInventory.SetAutomaticCostAdjmtNever();
        LibraryInventory.SetAutomaticCostPosting(false);
        LibraryInventory.SetLocationMandatory(false);
        LibraryInventory.SetAverageCostSetup("Average Cost Calculation Type"::"Item & Location & Variant", "Average Cost Period Type"::Day);
        LibraryInventory.SetAverageCostSetupInAccPeriods("Average Cost Calculation Type"::"Item & Location & Variant", "Average Cost Period Type"::Day);
        LibraryWarehouse.CreateTransferLocations(Source, Destination, Transit);
        LibraryInventory.CreateItemSimple(Item, Item."Costing Method"::Average, 10);
        LibraryPurchase.PostPurchaseOrder(PurchaseHeader, Item, Source.Code, '', 10, WorkDate(), 10, true, true);
    end;

    local procedure AdjustAndVerifyTraces(Item: Record Item; ExpectCutoff: Boolean)
    var
        TempEvidence: Record "Item Application Trace";
        Root: Record "Item Ledger Entry";
        Monitor: Codeunit "Adjustment Trace Monitor";
        ConsumedRoots: List of [BigInteger];
        Retained, Excluded: Integer;
    begin
        Item.Get(Item."No.");
        Item.TestField("Cost is Adjusted", false);
        Monitor.Capture(Item."No.", TempEvidence, ConsumedRoots);
        AdjustItem(Item);
        Assert.IsTrue(ConsumedRoots.Count() > 0, 'Average cost exclusion must consume a nonempty candidate chain.');

        Root.SetRange("Item No.", Item."No.");
        Root.SetRange(Positive, false);
        Assert.RecordCount(Root, 5);
        Root.FindSet();
        repeat
            TempEvidence.Get(Root."Entry No.", Root."Entry No.");
            TempEvidence.TestField(Level, 0);
            VerifyTrace(Root, TempEvidence, ExpectCutoff, Retained, Excluded);
        until Root.Next() = 0;
        Assert.RecordCount(TempEvidence, Root.Count() + Retained);
        if ExpectCutoff then begin
            Assert.AreEqual(10, Retained, 'The later roots must retain their own same-day children, including the sale.');
            Assert.AreEqual(10, Excluded, 'Both early roots must exclude the second transfer and sale.');
        end else
            Assert.AreEqual(8, Retained, 'Both transfer roots must reach both destination sales.');
    end;

    local procedure VerifyTrace(Root: Record "Item Ledger Entry"; var TempEvidence: Record "Item Application Trace"; ExpectCutoff: Boolean; var Retained: Integer; var Excluded: Integer)
    var
        Application: Record "Item Application Entry";
        TempBounded, TempAll: Record "Item Ledger Entry" temporary;
        ValueEntry: Record "Value Entry";
        Resolver: Codeunit "Avg. Cost Entry Point Handler";
        Limit: Date;
    begin
        // These reference walks run after adjustment and cannot populate its cache.
        ValueEntry.SetCurrentKey("Item Ledger Entry No.", "Valuation Date");
        ValueEntry.SetRange("Item Ledger Entry No.", Root."Entry No.");
        ValueEntry.FindLast();
        Limit := Resolver.GetMaxValuationDate(Root, ValueEntry);
        Assert.AreEqual(Root."Posting Date", Limit, 'Expected the Day limit for this transfer or sale.');
        Application.GetVisitedEntries(Root, TempBounded, true);
        if TempBounded.FindSet() then
            repeat
                TempEvidence.Get(Root."Entry No.", TempBounded."Entry No.");
                TempEvidence.TestField(Level, 1);
                TempEvidence.TestField("Item No.", TempBounded."Item No.");
                TempEvidence.TestField("Variant Code", TempBounded."Variant Code");
                TempEvidence.TestField("Location Code", TempBounded."Location Code");
                TempEvidence.TestField(Positive, TempBounded.Positive);
                TempEvidence.TestField("Order Type", TempBounded."Order Type");
                TempEvidence.TestField("Order No.", TempBounded."Order No.");
                TempEvidence.TestField("Order Line No.", TempBounded."Order Line No.");
                Retained += 1;
            until TempBounded.Next() = 0;

        if not ExpectCutoff then
            exit;
        Application.GetVisitedEntries(Root, TempAll, false);
        if TempAll.FindSet() then
            repeat
                ValueEntry.SetRange("Item Ledger Entry No.", TempAll."Entry No.");
                ValueEntry.FindLast();
                if ValueEntry."Valuation Date" = Limit then
                    TempBounded.Get(TempAll."Entry No.")
                else begin
                    Assert.IsTrue(ValueEntry."Valuation Date" > Limit, 'Expected a later-valued descendant.');
                    Assert.IsFalse(TempBounded.Get(TempAll."Entry No."), 'A later edge must stop descent.');
                    Excluded += 1;
                end;
            until TempAll.Next() = 0;
    end;

    local procedure AdjustItem(Item: Record Item)
    var
        InventoryAdjustment: Codeunit "Inventory Adjustment";
    begin
        Item.SetRange("No.", Item."No.");
        InventoryAdjustment.SetProperties(false, false);
        InventoryAdjustment.SetFilterItem(Item);
        InventoryAdjustment.MakeMultiLevelAdjmt();
    end;

    local procedure VerifyMovements(Item: Record Item; Quantities: List of [Decimal]; FirstSale: Integer; UnitCost: Decimal)
    var
        Entry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        Locations: List of [Code[10]];
        LocationCode: Code[10];
        Position: Integer;
    begin
        Entry.SetCurrentKey("Entry No.");
        Entry.SetRange("Item No.", Item."No.");
        Assert.RecordCount(Entry, Quantities.Count());
        Entry.SetAutoCalcFields("Cost Amount (Actual)", "Cost Amount (Expected)");
        Entry.FindSet();
        repeat
            Position += 1;
            if not Locations.Contains(Entry."Location Code") then
                Locations.Add(Entry."Location Code");
            case true of
                Position = 1:
                    Entry.TestField("Entry Type", Entry."Entry Type"::Purchase);
                Position >= FirstSale:
                    Entry.TestField("Entry Type", Entry."Entry Type"::Sale);
                else
                    Entry.TestField("Entry Type", Entry."Entry Type"::Transfer);
            end;
            Entry.TestField(Quantity, Quantities.Get(Position));
            Entry.TestField(Open, false);
            Entry.TestField("Remaining Quantity", 0);
            Entry.TestField("Invoiced Quantity", Entry.Quantity);
            Entry.TestField("Cost Amount (Actual)", Entry.Quantity * UnitCost);
            Entry.TestField("Cost Amount (Expected)", 0);
        until Entry.Next() = 0;
        ValueEntry.SetRange("Item No.", Item."No.");
        foreach LocationCode in Locations do begin
            ValueEntry.SetRange("Location Code", LocationCode);
            ValueEntry.CalcSums("Item Ledger Entry Quantity", "Cost Amount (Actual)", "Cost Amount (Expected)");
            ValueEntry.TestField("Item Ledger Entry Quantity", 0);
            ValueEntry.TestField("Cost Amount (Actual)", 0);
            ValueEntry.TestField("Cost Amount (Expected)", 0);
        end;
    end;

    local procedure VerifyStableRerun(Item: Record Item)
    var
        Entry: Record "Item Ledger Entry";
        ValueEntry: Record "Value Entry";
        Point: Record "Avg. Cost Adjmt. Entry Point";
        EntryVersions, ValueVersions: Dictionary of [BigInteger, BigInteger];
    begin
        Item.Get(Item."No.");
        Item.TestField("Cost is Adjusted", true);
        Item.CalcFields(Inventory);
        Item.TestField(Inventory, 0);
        Point.SetRange("Item No.", Item."No.");
        Point.SetRange("Cost Is Adjusted", false);
        Assert.RecordIsEmpty(Point);
        Entry.SetRange("Item No.", Item."No.");
        Entry.FindSet();
        repeat
            EntryVersions.Add(Entry."Entry No.", Entry.SystemRowVersion);
        until Entry.Next() = 0;
        ValueEntry.SetRange("Item No.", Item."No.");
        ValueEntry.FindSet();
        repeat
            ValueVersions.Add(ValueEntry."Entry No.", ValueEntry.SystemRowVersion);
        until ValueEntry.Next() = 0;

        AdjustItem(Item);

        Item.Get(Item."No.");
        Item.TestField("Cost is Adjusted", true);
        Assert.RecordIsEmpty(Point);
        Assert.RecordCount(Entry, EntryVersions.Count());
        Entry.FindSet();
        repeat
            if EntryVersions.Get(Entry."Entry No.") <> Entry.SystemRowVersion then
                Error(ChangedOnRerunErr, Entry.TableCaption(), Entry."Entry No.");
        until Entry.Next() = 0;
        Assert.RecordCount(ValueEntry, ValueVersions.Count());
        ValueEntry.FindSet();
        repeat
            if ValueVersions.Get(ValueEntry."Entry No.") <> ValueEntry.SystemRowVersion then
                Error(ChangedOnRerunErr, ValueEntry.TableCaption(), ValueEntry."Entry No.");
        until ValueEntry.Next() = 0;
    end;
}
