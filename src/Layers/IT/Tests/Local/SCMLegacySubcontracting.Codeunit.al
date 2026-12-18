#if not CLEAN28
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Test;

using Microsoft.Finance.Currency;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Journal;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Planning;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Archive;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Vendor;
using System.Environment.Configuration;

codeunit 137500 "SCM Legacy Subcontracting"
{
    Subtype = Test;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;
    ObsoleteReason = 'Legacy Subcontracting will be discontinued, environments should move to the Subcontracting App.';
    ObsoleteState = Pending;
    ObsoleteTag = '28.0';

    trigger OnRun()
    begin
        // [FEATURE] [Manufacturing] [Subcontracting] [Legacy Feature Toggle]
        Initialized := false;
    end;

    var
        Assert: Codeunit Assert;
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryApplicationArea: Codeunit "Library - Application Area";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryITLocalization: Codeunit "Library - IT Localization";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryUtility: Codeunit "Library - Utility";

        Initialized: Boolean;
        SubcontractingAppNotInstalled: Boolean;
        ITMigrationAppNotInstalled: Boolean;

    [Test]
    [Scope('OnPrem')]
    procedure AppAreaSetWhenLegacySubcEnabled()
    var
        ApplicationAreaSetup: Record "Application Area Setup";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        // [SCENARIO] ApplicationAreaSetup."Legacy Subcontracting" is true when Manufacturing Setup toggle is enabled
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [WHEN] Application areas are reloaded
        RefreshApplicationAreas();

        // [THEN] ApplicationAreaSetup."Legacy Subcontracting" = true
        ApplicationAreaSetup.Get(CompanyName());
        Assert.IsTrue(ApplicationAreaSetup."Legacy Subcontracting", 'Legacy Subcontracting app area should be true when enabled.');
        Assert.IsTrue(ApplicationAreaMgmtFacade.GetApplicationAreaSetup().Contains('#LegacySubcontracting'), 'Legacy Subcontracting setting expected');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AppAreaClearedWhenLegacySubcDisabled()
    var
        ApplicationAreaSetup: Record "Application Area Setup";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        // [SCENARIO] ApplicationAreaSetup."Legacy Subcontracting" is false when Manufacturing Setup toggle is disabled
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = false
        SetLegacySubcontracting(false);

        // [WHEN] Application areas are reloaded
        RefreshApplicationAreas();

        // [THEN] ApplicationAreaSetup."Legacy Subcontracting" = false
        ApplicationAreaSetup.Get(CompanyName());
        Assert.IsFalse(ApplicationAreaSetup."Legacy Subcontracting", 'Legacy Subcontracting app area should be false when disabled.');
        Assert.IsFalse(ApplicationAreaMgmtFacade.GetApplicationAreaSetup().Contains('#LegacySubcontracting'), 'Legacy Subcontracting setting expected');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure AppAreaNotSetForEssentialExperienceTier()
    var
        ApplicationAreaSetup: Record "Application Area Setup";
    begin
        // [SCENARIO] ApplicationAreaSetup."Legacy Subcontracting" is NOT set for Essential tier even when the toggle is enabled
        // The subscriber only fires for OnGetPremiumExperienceAppAreas, not for Essential
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [WHEN] Essential experience tier is activated
        LibraryApplicationArea.EnableEssentialSetup();

        // [THEN] ApplicationAreaSetup."Legacy Subcontracting" = false (subscriber does not fire for Essential)
        ApplicationAreaSetup.Get(CompanyName());
        Assert.IsFalse(ApplicationAreaSetup."Legacy Subcontracting",
            'Legacy Subcontracting app area must not be set for Essential experience tier.');

        // Restore to Premium Setup
        LibraryApplicationArea.EnablePremiumSetup();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GuardReturnsTrueWhenEnabled()
    var
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] IsLegacySubcontractingEnabled returns true when toggle is ON
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [WHEN] Call IsLegacySubcontractingEnabled
        // [THEN] Returns true
        Assert.IsTrue(LegacySubcFeatureHandler.IsLegacySubcontractingEnabled(), 'Guard should return true when enabled.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GuardReturnsFalseWhenDisabled()
    var
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] IsLegacySubcontractingEnabled returns false when toggle is OFF
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = false
        SetLegacySubcontracting(false);

        // [WHEN] Call IsLegacySubcontractingEnabled
        // [THEN] Returns false
        Assert.IsFalse(LegacySubcFeatureHandler.IsLegacySubcontractingEnabled(), 'Guard should return false when disabled.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure GuardReturnsFalseWhenSetupNotExists()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        TempManufacturingSetupBackup: Record "Manufacturing Setup" temporary;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] IsLegacySubcontractingEnabled returns false when no ManufacturingSetup record exists
        Initialize();
        TempManufacturingSetupBackup.Copy(ManufacturingSetup);
        // [GIVEN] No ManufacturingSetup record
        ManufacturingSetup.Delete();

        // [WHEN] Call IsLegacySubcontractingEnabled
        // [THEN] Returns false
        Assert.IsFalse(LegacySubcFeatureHandler.IsLegacySubcontractingEnabled(), 'Guard should return false when setup does not exist.');

        // Restore ManufacturingSetup
        ManufacturingSetup.Init();
        ManufacturingSetup.Copy(TempManufacturingSetupBackup);
        ManufacturingSetup.Insert();
        Commit();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenOpenWIPTransferExists()
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when open WIP transfer lines exist
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] Transfer Line exists with "WIP Item" = true and outstanding quantity
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        LibraryWarehouse.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code);
        TransferLine.Init();
        TransferLine."Document No." := TransferHeader."No.";
        TransferLine."Line No." := 10000;
        TransferLine."WIP Item" := true;
        TransferLine."WIP Outstanding Qty." := 1;
        TransferLine.Insert();

        // [WHEN] Check if data exists (the underlying detection logic)
        // [THEN] DatabaseHasLegacySubcontractingData returns true
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect open WIP transfer lines as legacy subcontracting data.');

        // Cleanup
        TransferLine.Delete();
        TransferHeader.Delete();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenOpenWIPPurchaseLineExists()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        Item: Record Item;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when WIP Item purchase lines exist
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] Purchase Line exists with "WIP Item" = true
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine."WIP Item" := true;
        PurchaseLine.Modify();

        // [WHEN] Check if data exists
        // [THEN] DatabaseHasLegacySubcontractingData returns true (detects open WIP POs)
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect open WIP purchase lines as legacy subcontracting data.');

        // Cleanup
        PurchaseLine.Delete();
        PurchaseHeader.Delete();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenSubcontractingPurchaseOrderExists()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        Item: Record Item;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] Non-WIP subcontracting purchases require original legacy evidence, not just standard production links.
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] Purchase Line linked to a production order but with "WIP Item" = false
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine."WIP Item" := false;
        PurchaseLine."Prod. Order No." := 'TEST-LEGACYSUBC';
        PurchaseLine."Prod. Order Line No." := 10000;
        PurchaseLine."Operation No." := '10';
        PurchaseLine."Pricelist Cost" := 20;
        PurchaseLine.Modify();

        // [WHEN] Check if data exists
        // [THEN] DatabaseHasLegacySubcontractingData returns true (detects subcontracting POs without WIP)
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect subcontracting purchase orders linked to a production order as legacy subcontracting data.');

        // Cleanup
        PurchaseLine.Delete();
        PurchaseHeader.Delete();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenSubcontractingTransferOrderExists()
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when a subcontracting transfer order (a transfer line linked to a production order) exists, even when "WIP Item" is not set
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] Transfer Line linked to a production order but with "WIP Item" = false
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        LibraryWarehouse.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code);
        TransferLine.Init();
        TransferLine."Document No." := TransferHeader."No.";
        TransferLine."Line No." := 10000;
        TransferLine."WIP Item" := false;
        TransferLine."Prod. Order No." := 'TEST-LEGACYSUBC';
        TransferLine.Insert();

        // [WHEN] Check if data exists
        // [THEN] DatabaseHasLegacySubcontractingData returns true (detects subcontracting transfers without WIP)
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect subcontracting transfer orders linked to a production order as legacy subcontracting data.');

        // Cleanup
        TransferLine.Delete();
        TransferHeader.Delete();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenSubcontractorPricesExist()
    var
        Item: Record Item;
        SubcontractorPrices: Record "Subcontractor Prices";
        Vendor: Record Vendor;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when WIP Item purchase lines exist
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] A Subcontractor Prices record exists
        LibraryPurchase.CreateVendor(Vendor);
        LibraryInventory.CreateItem(Item);
        LibraryITLocalization.CreateSubContractingPrice(SubcontractorPrices, '', Vendor."No.", Item."No.", '', '', Today(), Item."Base Unit of Measure", 1, CreateCurrency().Code);

        // [WHEN] Check if data exists
        // [THEN] DatabaseHasLegacySubcontractingData returns true
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect Subcontractor Prices as legacy subcontracting data.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenReleasedProdOrderRoutingLineExists()
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when a released Prod. Order Routing Line with WIP Item = true exists
        Initialize();

        // [GIVEN] A Released Prod. Order Routing Line with WIP Item = true
        ProdOrderRoutingLine.Init();
        ProdOrderRoutingLine.Status := "Production Order Status"::Released;
        ProdOrderRoutingLine."Prod. Order No." := 'TEST-LEGACYSUBC';
        ProdOrderRoutingLine."Routing Reference No." := 10000;
        ProdOrderRoutingLine."Routing No." := '';
        ProdOrderRoutingLine."Operation No." := '10';
        ProdOrderRoutingLine."WIP Item" := true;
        ProdOrderRoutingLine.Insert();

        // [WHEN] Check if data exists
        // [THEN] DatabaseHasLegacySubcontractingData returns true
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect released Prod. Order Routing Lines with WIP Item as legacy subcontracting data.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure DatabaseHasDataWhenCapacityLedgerEntryExists()
    var
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when a Capacity Ledger Entry with subcontracting fields set exists
        Initialize();

        // [GIVEN] A Capacity Ledger Entry with Subcontractor No., Subcontr. Purch. Order No., and WIP Item Qty. set
        CapacityLedgerEntry.Init();
        CapacityLedgerEntry."Entry No." := CapacityLedgerEntry.GetNextEntryNo();
        CapacityLedgerEntry."Subcontractor No." := 'SUBC-TEST';
        CapacityLedgerEntry."Subcontr. Purch. Order No." := 'SUBC-PO-TEST';
        CapacityLedgerEntry."WIP Item Qty." := 1;
        CapacityLedgerEntry.Insert();

        // [WHEN] Check if data exists
        // [THEN] DatabaseHasLegacySubcontractingData returns true
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(),
            'Should detect capacity ledger entries with subcontracting fields as legacy data.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpgradeSetsFlagForCompaniesWithLegacySubcontractingData()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns true when WIP Item routing lines exist
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = false
        SetLegacySubcontracting(false);

        // [GIVEN] A Routing Line with "WIP Item" = true
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingLine."WIP Item" := true;
        RoutingLine.Modify();

        // [WHEN] Check DatabaseHasLegacySubcontractingData
        // [THEN] Returns true
        Assert.IsTrue(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(), 'Should detect legacy data when WIP Item routing lines exist.');

        // Simulate what upgrade logic does
        ManufacturingSetup.Get();
        ManufacturingSetup."Legacy Subcontracting" := LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData();
        ManufacturingSetup.Modify();

        // [THEN] Manufacturing Setup is now enabled
        ManufacturingSetup.Get();
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Upgrade should enable legacy subcontracting when data exists.');

        // Cleanup
        RoutingLine.Delete();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure UpgradeDoesNotSetFlagForCleanCompanies()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        SubcontractorPrices: Record "Subcontractor Prices";
        CapacityLedgerEntry: Record "Capacity Ledger Entry";
        RoutingLine: Record "Routing Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [SCENARIO] DatabaseHasLegacySubcontractingData returns false when no subcontracting data exists
        Initialize();

        // [GIVEN] No legacy subcontracting data
        if not SubcontractorPrices.IsEmpty() then
            SubcontractorPrices.DeleteAll();
        CapacityLedgerEntry.SetFilter("Subcontractor No.", '<>%1', '');
        if not CapacityLedgerEntry.IsEmpty() then
            CapacityLedgerEntry.DeleteAll();
        RoutingLine.SetRange("WIP Item", true);
        if not RoutingLine.IsEmpty() then
            RoutingLine.DeleteAll();
        ProdOrderRoutingLine.SetRange("WIP Item", true);
        if not ProdOrderRoutingLine.IsEmpty() then
            ProdOrderRoutingLine.DeleteAll();
        TransferLine.SetRange("WIP Item", true);
        if not TransferLine.IsEmpty() then
            TransferLine.DeleteAll();
        TransferLine.Reset();
        TransferLine.SetFilter("Prod. Order No.", '<>%1', '');
        if not TransferLine.IsEmpty() then
            TransferLine.DeleteAll();
        PurchaseLine.SetRange("WIP Item", true);
        if not PurchaseLine.IsEmpty() then
            PurchaseLine.DeleteAll();
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetFilter("Prod. Order No.", '<>%1', '');
        if not PurchaseLine.IsEmpty() then
            PurchaseLine.DeleteAll();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = false
        SetLegacySubcontracting(false);

        // [WHEN] Check DatabaseHasLegacySubcontractingData
        // [THEN] Returns false
        Assert.IsFalse(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(), 'Should not detect legacy data in a clean company.');

        // Simulate upgrade logic
        ManufacturingSetup.Get();
        ManufacturingSetup."Legacy Subcontracting" := LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData();
        ManufacturingSetup.Modify();

        // [THEN] Manufacturing Setup stays disabled
        ManufacturingSetup.Get();
        Assert.IsFalse(ManufacturingSetup."Legacy Subcontracting", 'Upgrade should not enable legacy subcontracting for clean companies.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorCardSubcFieldsVisibleWhenEnabled()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
    begin
        // [SCENARIO] Subcontracting fields on Vendor Card are visible when Legacy Subcontracting app area is active
        Initialize();

        // [GIVEN] Legacy Subcontracting is enabled and Premium experience is activated
        SetLegacySubcontracting(true);
        RefreshApplicationAreas();

        // [GIVEN] A vendor exists
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Open the Vendor Card
        VendorCard.OpenEdit();
        VendorCard.GotoRecord(Vendor);

        // [THEN] Subcontracting fields are visible
        Assert.IsTrue(VendorCard.Subcontractor.Visible(), 'Subcontractor field should be visible when Legacy Subcontracting is enabled.');
        Assert.IsTrue(VendorCard."Subcontracting Location Code".Visible(), '"Subcontracting Location Code" should be visible when Legacy Subcontracting is enabled.');
        Assert.IsTrue(VendorCard."Linked to Work Center".Visible(), '"Linked to Work Center" should be visible when Legacy Subcontracting is enabled.');

        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure VendorCardSubcFieldsNotVisibleWhenDisabled()
    var
        Vendor: Record Vendor;
        VendorCard: TestPage "Vendor Card";
    begin
        // [SCENARIO] Subcontracting fields on Vendor Card are NOT visible when Legacy Subcontracting app area is inactive
        Initialize();

        // [GIVEN] Legacy Subcontracting is disabled and Premium experience is activated
        SetLegacySubcontracting(false);
        RefreshApplicationAreas();

        // [GIVEN] A vendor exists
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] Open the Vendor Card
        VendorCard.OpenEdit();
        VendorCard.GotoRecord(Vendor);

        // [THEN] Subcontracting fields are NOT visible
        asserterror Assert.IsFalse(VendorCard.Subcontractor.Visible(), 'Subcontractor field should not be visible when Legacy Subcontracting is disabled.');
        asserterror Assert.IsFalse(VendorCard."Subcontracting Location Code".Visible(), '"Subcontracting Location Code" should not be visible when Legacy Subcontracting is disabled.');
        asserterror Assert.IsFalse(VendorCard."Linked to Work Center".Visible(), '"Linked to Work Center" should not be visible when Legacy Subcontracting is disabled.');

        VendorCard.Close();
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreCheckDisableRaisesErrorWhenOpenTransfersExist()
    var
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        LocationFrom: Record Location;
        LocationTo: Record Location;
        LocationInTransit: Record Location;
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        OpenSubcontractingTransfersExistErr: Label 'There are still open transfer orders with WIP Items. All subcontracting transfer orders must be completed before disabling Legacy Subcontracting.';
    begin
        // [SCENARIO] CheckCanDisableLegacySubcontracting raises error when open WIP transfer orders exist
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] An open WIP transfer line exists
        LibraryWarehouse.CreateLocation(LocationFrom);
        LibraryWarehouse.CreateLocation(LocationTo);
        LibraryWarehouse.CreateInTransitLocation(LocationInTransit);
        LibraryWarehouse.CreateTransferHeader(TransferHeader, LocationFrom.Code, LocationTo.Code, LocationInTransit.Code);
        TransferLine.Init();
        TransferLine."Document No." := TransferHeader."No.";
        TransferLine."Line No." := 10000;
        TransferLine."WIP Item" := true;
        TransferLine."WIP Outstanding Qty." := 1;
        TransferLine.Insert();

        // [WHEN] Call CanDisableLegacySubcontracting
        asserterror LegacySubcFeatureHandler.CanDisableLegacySubcontracting();

        // [THEN] Error: open subcontracting transfers must be completed first
        Assert.ExpectedError(OpenSubcontractingTransfersExistErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreCheckDisableRaisesErrorWhenOpenWIPPOsExist()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        Item: Record Item;
        TransferLine: Record "Transfer Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        OpenWIPPurchaseOrdersExistErr: Label 'There are still open purchase orders with WIP Items. All purchase orders with WIP Items must be completed before disabling Legacy Subcontracting.';
    begin
        // [SCENARIO] CheckCanDisableLegacySubcontracting raises error when open WIP purchase orders exist
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] No open WIP transfers (to pass the first check)
        TransferLine.SetRange("WIP Item", true);
        TransferLine.DeleteAll();

        // [GIVEN] An open WIP purchase order line exists
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine."WIP Item" := true;
        PurchaseLine.Modify();

        // [WHEN] Call CanDisableLegacySubcontracting
        asserterror LegacySubcFeatureHandler.CanDisableLegacySubcontracting();

        // [THEN] Error: open WIP purchase orders must be completed first
        Assert.ExpectedError(OpenWIPPurchaseOrdersExistErr);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreCheckDisableSucceedsWhenWIPPurchaseLineFullyReceived()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        Item: Record Item;
        TransferLine: Record "Transfer Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
    begin
        // [SCENARIO 649448] A fully received retained WIP purchase line does not block disabling Legacy Subcontracting
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] No open WIP transfers
        TransferLine.SetRange("WIP Item", true);
        TransferLine.DeleteAll();

        // [GIVEN] A retained WIP purchase order item line is fully received
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("WIP Item", true);
        PurchaseLine.DeleteAll();
        PurchaseLine.Reset();
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine."WIP Item" := true;
        PurchaseLine."Outstanding Quantity" := 0;
        PurchaseLine.Modify();

        // [GIVEN] The Subcontracting app and the IT Migration app are mocked as installed
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] Call CanDisableLegacySubcontracting
        // [THEN] No error is raised
        LegacySubcFeatureHandler.CanDisableLegacySubcontracting();

        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreCheckDisableErrorWordingMatchesWIPItemFilterForPurchaseOrders()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
        Item: Record Item;
        TransferLine: Record "Transfer Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        OpenWIPPurchaseOrdersExistErr: Label 'There are still open purchase orders with WIP Items. All purchase orders with WIP Items must be completed before disabling Legacy Subcontracting.';
    begin
        // [SCENARIO 641607] CheckCanDisableLegacySubcontracting error wording consistently refers to purchase orders with WIP Items in both sentences, instead of implying all subcontracting purchase orders
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] No open WIP transfers (to pass the first check)
        TransferLine.SetRange("WIP Item", true);
        TransferLine.DeleteAll();

        // [GIVEN] An open purchase order line with "WIP Item" = true exists
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Order, Vendor."No.");
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(PurchaseLine, PurchaseHeader, PurchaseLine.Type::Item, Item."No.", 1);
        PurchaseLine."WIP Item" := true;
        PurchaseLine.Modify();

        // [WHEN] Call CanDisableLegacySubcontracting
        asserterror LegacySubcFeatureHandler.CanDisableLegacySubcontracting();

        // [THEN] The full error message consistently refers to purchase orders "with WIP Items" in both sentences, not "all subcontracting purchase orders"
        Assert.AreEqual(OpenWIPPurchaseOrdersExistErr, GetLastErrorText(), 'Error message wording must consistently describe purchase orders with WIP Items in both sentences.');
    end;

    [Test]
    [Scope('OnPrem')]
    procedure PreCheckDisableSucceedsWhenPrerequisitesMet()
    var
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
    begin
        // [SCENARIO 647210] Disabling Legacy Subcontracting is allowed once the prerequisites are met, regardless of the environment type
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] No open WIP data
        TransferLine.SetRange("WIP Item", true);
        if not TransferLine.IsEmpty() then
            TransferLine.DeleteAll();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("WIP Item", true);
        if not PurchaseLine.IsEmpty() then
            PurchaseLine.DeleteAll();

        // [GIVEN] The Subcontracting app and the IT Migration app are mocked as installed
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] Call CanDisableLegacySubcontracting
        ClearLastError();
        LegacySubcFeatureHandler.CanDisableLegacySubcontracting();

        // [THEN] No error is raised - disabling is no longer restricted to sandbox environments
        Assert.AreEqual('', GetLastErrorText(), 'Disabling Legacy Subcontracting should be allowed when the prerequisites are met.');
        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    [HandlerFunctions('DeclineInstallConfirmHandler')]
    [Scope('OnPrem')]
    procedure DisableKeepsLegacyEnabledWhenAppInstallDeclined()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        TransferLine: Record "Transfer Line";
        PurchaseLine: Record "Purchase Line";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
    begin
        // [SCENARIO 647791] Declining the "install the Subcontracting app" prompt must keep Legacy Subcontracting enabled instead of disabling it and stranding the legacy data
        Initialize();

        // [GIVEN] ManufacturingSetup."Legacy Subcontracting" = true
        SetLegacySubcontracting(true);

        // [GIVEN] No open WIP data blocking the disable pre-checks
        TransferLine.SetRange("WIP Item", true);
        if not TransferLine.IsEmpty() then
            TransferLine.DeleteAll();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange("WIP Item", true);
        if not PurchaseLine.IsEmpty() then
            PurchaseLine.DeleteAll();

        // [GIVEN] The Subcontracting app is reported as not installed
        SCMLegacySubcontracting.SetSubcontractingAppNotInstalled(true);
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] Disabling Legacy Subcontracting and declining the prompt to install the Subcontracting app
        ManufacturingSetup.Get();
        LegacySubcFeatureHandler.SetLegacySubcontracting(ManufacturingSetup, false);

        // [THEN] Legacy Subcontracting remains enabled so the legacy price list and data stay intact and migration can still be triggered later (no install, no migration, no session restart)
        ManufacturingSetup.Get();
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Declining the app install must not disable Legacy Subcontracting.');

        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    procedure DisableAssertionRequiresSubcontractingWithoutPrompt()
    var
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] The authoritative assertion never offers installation.
        Initialize();

        // [GIVEN] The Subcontracting app is unavailable.
        SetLegacySubcontracting(true);
        SCMLegacySubcontracting.SetSubcontractingAppNotInstalled(true);
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] The noninteractive assertion checks prerequisites.
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] A conclusive installation/retry error replaces any confirmation prompt.
        Assert.ExpectedError('Install the Subcontracting app before disabling Legacy Subcontracting');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    procedure DisableAssertionRequiresMigrationWithoutPrompt()
    var
        Vendor: Record Vendor;
        Item: Record Item;
        WorkCenter: Record "Work Center";
        LegacyPrice: Record "Subcontractor Prices";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A missing migration app is a throwing prerequisite, not a false result.
        Initialize();

        // [GIVEN] Legacy data exists but the migration app is unavailable.
        SetLegacySubcontracting(true);
        LibraryPurchase.CreateVendor(Vendor);
        LibraryInventory.CreateItem(Item);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        LegacyPrice."Vendor No." := Vendor."No.";
        LegacyPrice."Item No." := Item."No.";
        LegacyPrice."Work Center No." := WorkCenter."No.";
        LegacyPrice.Insert(false);
        SCMLegacySubcontracting.SetITMigrationAppNotInstalled(true);
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] The noninteractive assertion checks prerequisites.
        asserterror LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] No installation or confirmation handler is required.
        Assert.ExpectedError('Install the IT Subcontracting Migration app before disabling Legacy Subcontracting');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    [HandlerFunctions('RestartSessionHandler')]
    procedure DisableRereadsStaleCallerAndPreservesUnrelatedSetup()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        CurrentManufacturingSetup: Record "Manufacturing Setup";
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A stale caller cannot overwrite unrelated settings on the no-data path.
        Initialize();

        // [GIVEN] A caller buffer predates an unrelated persisted setup change.
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");
        SetLegacySubcontracting(true);
        CurrentManufacturingSetup.Get();
        CurrentManufacturingSetup."Normal Starting Time" := 080000T;
        CurrentManufacturingSetup.Modify(false);
        ManufacturingSetup.Get();
        CurrentManufacturingSetup.Get();
        CurrentManufacturingSetup."Normal Starting Time" := 090000T;
        CurrentManufacturingSetup.Modify(false);
        BindSubscription(SCMLegacySubcontracting);
        Assert.IsFalse(LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData(), 'An empty migration fixture is required.');

        // [WHEN] Disable is called with the stale buffer.
        LegacySubcFeatureHandler.SetLegacySubcontracting(ManufacturingSetup, false);

        // [THEN] Only the legacy flag changes, retaining the fresh unrelated setting.
        VerifyFreshManufacturingSetup();
        UnbindSubscription(SCMLegacySubcontracting);
        LibrarySetupStorage.Restore();
    end;

    [Test]
    procedure OrdinaryProductionRoutingDoesNotRequireMigration()
    var
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
        HasLegacyData: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An ordinary linked production component does not require the migration app.
        Initialize();

        // [GIVEN] C belongs to a production order with an internal operation and no legacy source values.
        SetLegacySubcontracting(true);
        CreateInternalProductionComponent();
        SCMLegacySubcontracting.SetITMigrationAppNotInstalled(true);
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] Detection and the throwing public precheck run without the migration app.
        HasLegacyData := LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData();
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] Ordinary manufacturing is not classified as legacy subcontracting.
        VerifyOrdinaryManufacturingNotDetected(HasLegacyData);
        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    procedure OrdinaryBOMRoutingDoesNotRequireMigration()
    var
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
        HasLegacyData: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An ordinary certified BOM link does not establish legacy ownership.
        Initialize();

        // [GIVEN] B has a certified internal routing and no subcontractor evidence.
        SetLegacySubcontracting(true);
        CreateInternalBOMComponent();
        SCMLegacySubcontracting.SetITMigrationAppNotInstalled(true);
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] Detection and the throwing public precheck run without the migration app.
        HasLegacyData := LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData();
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] The BOM alone neither requires the migration app nor changes the flag.
        VerifyOrdinaryManufacturingNotDetected(HasLegacyData);
        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    procedure OrdinaryPlanningRoutingDoesNotRequireMigration()
    var
        LegacySubcFeatureHandler: Codeunit "Legacy Subc. Feature Handler";
        SCMLegacySubcontracting: Codeunit "SCM Legacy Subcontracting";
        HasLegacyData: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An ordinary own-worksheet internal operation needs no subcontracting resolution.
        Initialize();

        // [GIVEN] C has an exact own worksheet routing through an internal work center.
        SetLegacySubcontracting(true);
        CreateInternalPlanningComponent();
        SCMLegacySubcontracting.SetITMigrationAppNotInstalled(true);
        BindSubscription(SCMLegacySubcontracting);

        // [WHEN] Detection and the shared read-only public precheck run without the migration app.
        HasLegacyData := LegacySubcFeatureHandler.DatabaseHasLegacySubcontractingData();
        LegacySubcFeatureHandler.AssertCanDisableLegacySubcontracting();

        // [THEN] No legacy data or required migration semantics are inferred merely from a link.
        VerifyOrdinaryManufacturingNotDetected(HasLegacyData);
        UnbindSubscription(SCMLegacySubcontracting);
    end;

    [Test]
    procedure AssessmentOnlyReceiptRequiresMigrationAppAtPublicGate()
    var
        Receipt: Record "Purch. Rcpt. Line";
        WorkCenter: Record "Work Center";
        Handler: Codeunit "Legacy Subc. Feature Handler";
        Subscribers: Codeunit "SCM Legacy Subcontracting";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A partial assessment-only receipt reaches the actual public prerequisite path.
        Initialize();

        // [GIVEN] R has only a standard work center member and the migration app is unavailable.
        CreateAssessmentReceipt(Receipt);
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        Receipt."Work Center No." := WorkCenter."No.";
        Receipt.Modify(false);
        SetLegacySubcontracting(true);
        Subscribers.SetITMigrationAppNotInstalled(true);
        BindSubscription(Subscribers);

        // [WHEN] The real public disable assertion determines its required apps.
        asserterror Handler.AssertCanDisableLegacySubcontracting();

        // [THEN] Even assessment-only history cannot take the no-data shortcut.
        Assert.ExpectedError('Install the IT Subcontracting Migration app');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
    end;

    [Test]
    procedure OrdinaryReceiptDoesNotRequireAssessment()
    var
        Receipt: Record "Purch. Rcpt. Line";
        Handler: Codeunit "Legacy Subc. Feature Handler";
        HasCandidates: Boolean;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A receipt without any standard manufacturing tuple keeps ordinary behavior.
        Initialize();

        // [GIVEN] R is an ordinary Item receipt with none of the six candidate members.
        CreateAssessmentReceipt(Receipt);

        // [WHEN] The shared existence source examines the persisted receipts.
        HasCandidates := Handler.ReceiptAssessmentCandidatesExist();

        // [THEN] An ordinary receipt is not a new migration prerequisite.
        Assert.IsFalse(HasCandidates, 'Ordinary receipts are outside assessment.');
    end;

    [Test]
    procedure ItemPurchaseNumberAloneRequiresMigration()
    var
        Entry: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A historical PO number alone reaches migration without current documents.
        Initialize();

        // [GIVEN] I has no legacy history.
        CreateDetectorItem(Entry);

        // [WHEN] Only the old PO number is persisted.
        Entry."Subcontr. Purch. Order No." := 'DELETED-PO';
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure ItemPurchaseLineAloneRequiresMigration()
    var
        Entry: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A historical PO line alone cannot take the empty-company path.
        Initialize();

        // [GIVEN] I has no legacy history.
        CreateDetectorItem(Entry);

        // [WHEN] Only the old PO line number is persisted.
        Entry."Subcontr. Purch. Order Line" := 10000;
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure ItemProductionNumberAloneRequiresMigration()
    var
        Entry: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A historical production number alone cannot take the empty-company path.
        Initialize();

        // [GIVEN] I has no legacy history.
        CreateDetectorItem(Entry);

        // [WHEN] Only the old production number is persisted.
        Entry."Prod. Order No." := 'DELETED-PRODUCTION';
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure ItemProductionLineAloneRequiresMigration()
    var
        Entry: Record "Item Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A historical production line alone cannot take the empty-company path.
        Initialize();

        // [GIVEN] I has no legacy history.
        CreateDetectorItem(Entry);

        // [WHEN] Only the old production line number is persisted.
        Entry."Prod. Order Line No." := 10000;
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure CapacityVendorAloneWithoutWIPRequiresMigration()
    var
        Entry: Record "Capacity Ledger Entry";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Capacity history does not require WIP quantity or a PO number.
        Initialize();

        // [GIVEN] C is ordinary capacity and V exists.
        CreateDetectorCapacity(Entry);
        LibraryPurchase.CreateVendor(Vendor);

        // [WHEN] C retains only its old subcontractor.
        Entry."Subcontractor No." := Vendor."No.";
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure CapacityPurchaseNumberAloneWithoutWIPRequiresMigration()
    var
        Entry: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Capacity PO history does not require WIP quantity or vendor.
        Initialize();

        // [GIVEN] C is ordinary capacity.
        CreateDetectorCapacity(Entry);

        // [WHEN] C retains only its old PO number.
        Entry."Subcontr. Purch. Order No." := 'DELETED-PO';
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure CapacityPurchaseLineAloneWithoutWIPRequiresMigration()
    var
        Entry: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A retained capacity PO line alone is legacy evidence.
        Initialize();

        // [GIVEN] C is ordinary capacity.
        CreateDetectorCapacity(Entry);

        // [WHEN] C retains only its old PO line number.
        Entry."Subcontr. Purch. Order Line" := 10000;
        Entry.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure CapacityWIPExecutionAloneRequiresAssessment()
    var
        Entry: Record "Capacity Ledger Entry";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Old signed WIP execution requires assessment without direct reference mappings.
        Initialize();

        // [GIVEN] C is ordinary capacity.
        CreateDetectorCapacity(Entry);

        // [WHEN] C retains only its negative old WIP execution quantity.
        Entry."WIP Item Qty." := -3;
        Entry.Modify(false);

        // [THEN] The public detector requires historical assessment.
        VerifyLegacyDataDetected();
        Entry.Delete(false);
    end;

    [Test]
    procedure OrdinaryItemAndCapacityDoNotRequireMigration()
    var
        ItemEntry: Record "Item Ledger Entry";
        CapacityEntry: Record "Capacity Ledger Entry";
        Handler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Ordinary signed inventory and capacity are not legacy authority.
        Initialize();

        // [GIVEN] I and C have only standard historical identity and quantities.
        CreateDetectorItem(ItemEntry);
        CreateDetectorCapacity(CapacityEntry);
        ItemEntry."Order Type" := ItemEntry."Order Type"::Production;
        ItemEntry."Order No." := 'ORDINARY-PRODUCTION';
        ItemEntry."Order Line No." := 10000;
        ItemEntry.Modify(false);
        CapacityEntry."Order No." := ItemEntry."Order No.";
        CapacityEntry."Order Line No." := ItemEntry."Order Line No.";
        CapacityEntry.Modify(false);

        // [WHEN] The detector reads the original rows.
        // [THEN] Standard manufacturing history alone does not require migration.
        Assert.IsFalse(Handler.DatabaseHasLegacySubcontractingData(), 'Ordinary ledgers must not establish legacy authority.');
    end;

    [Test]
    procedure ShipmentReturnFlagAloneRequiresMigration()
    var
        Header: Record "Transfer Shipment Header";
        Line: Record "Transfer Shipment Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Posted return history alone is an exclusive mapping source.
        Initialize();

        // [GIVEN] S is a retained posted document, without open orders or prices.
        VerifyNoLegacyData();
        Header."No." := LibraryUtility.GenerateGUID();
        Header.Insert(false);
        Line."Document No." := Header."No.";
        Line."Line No." := 10000;
        Line.Insert(false);

        // [WHEN] Its only old reference is the persisted return flag.
        Line."Return Order" := true;
        Line.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Line.Delete(false);
    end;

    [Test]
    procedure ReceiptComponentReferenceAloneRequiresMigration()
    var
        Header: Record "Transfer Receipt Header";
        Line: Record "Transfer Receipt Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A posted transfer component reference alone requires migration.
        Initialize();

        // [GIVEN] R is a retained posted document, without live production.
        VerifyNoLegacyData();
        Header."No." := LibraryUtility.GenerateGUID();
        Header.Insert(false);
        Line."Document No." := Header."No.";
        Line."Line No." := 10000;
        Line.Insert(false);

        // [WHEN] Its only old reference is a deleted production component number.
        Line."Prod. Order Comp. Line No." := 10000;
        Line.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Line.Delete(false);
    end;

    [Test]
    procedure ArchiveHeaderLocationAloneRequiresMigration()
    var
        Header: Record "Purchase Header Archive";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An archived location snapshot does not need a live order or location.
        Initialize();

        // [GIVEN] A is a retained exact archived occurrence/version.
        VerifyNoLegacyData();
        Header."Document Type" := Header."Document Type"::Order;
        Header."No." := LibraryUtility.GenerateGUID();
        Header."Doc. No. Occurrence" := 2;
        Header."Version No." := 3;
        Header.Insert(false);

        // [WHEN] A retains an old deleted location snapshot.
        Header."Subcontracting Location Code" := 'DELETED';
        Header.Modify(false);

        // [THEN] The public detector requires migration, without current-location validation.
        VerifyLegacyDataDetected();
        Header.Delete(false);
    end;

    [Test]
    procedure ArchiveLinePriceEvidenceAloneRequiresMigration()
    var
        Line: Record "Purchase Line Archive";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Archived non-WIP pricing owns classification independently of live orders.
        Initialize();

        // [GIVEN] A retains standard operation identity but no old ownership facts.
        CreateDetectorArchiveLine(Line);
        VerifyNoLegacyData();

        // [WHEN] A has positive original legacy price evidence.
        Line."Pricelist Cost" := 20;
        Line.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Line.Delete(false);
    end;

    [Test]
    procedure NativePurchaseAndArchiveDefaultsDoNotRequireMigration()
    var
        Line: Record "Purchase Line";
        Archive: Record "Purchase Line Archive";
        Header: Record "Purchase Header";
        Vendor: Record Vendor;
        Item: Record Item;
        Handler: Codeunit "Legacy Subc. Feature Handler";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Standard purchase references and initialized ratio one are not ownership.
        Initialize();

        // [GIVEN] P and A have only standard manufacturing references and default old fields.
        VerifyNoLegacyData();
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Order, Vendor."No.");
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreatePurchaseLine(Line, Header, Line.Type::Item, Item."No.", 3);
        Line."Prod. Order No." := 'NATIVE-PRODUCTION';
        Line."Prod. Order Line No." := 10000;
        Line."Operation No." := '10';
        Line."Base UM Qty/Pricelist UM Qty" := 1;
        Line."Pricelist UM Qty/Base UM Qty" := 1;
        Line.Modify(false);
        CreateDetectorArchiveLine(Archive);

        // [WHEN] The detector reads both rows.
        // [THEN] Neither row requires a legacy classification lookup or migration.
        Assert.IsFalse(Handler.DatabaseHasLegacySubcontractingData(), 'Native purchase/defaults must not be legacy evidence.');
    end;

    [Test]
    procedure FinishedWIPRoutingAloneRequiresAssessment()
    var
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        Production: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Finished routing capability/history must not be limited to Released status.
        Initialize();

        // [GIVEN] P has an internal production routing and no legacy source.
        CreateInternalProductionComponent(Component);
        VerifyNoLegacyData();
        Production.Get(Component.Status, Component."Prod. Order No.");
        Production.Status := Production.Status::Finished;
        Production.Insert(false);
        ProductionLine.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.");
        Routing.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Routing Reference No.",
            ProductionLine."Routing No.", '10');
        ProductionLine.Status := ProductionLine.Status::Finished;
        ProductionLine.Insert(false);
        Routing.Status := Routing.Status::Finished;
        Routing.Insert(false);

        // [WHEN] The retained Finished operation has old WIP capability.
        Routing."WIP Item" := true;
        Routing.Modify(false);

        // [THEN] The public detector requires assessment.
        VerifyLegacyDataDetected();
        Routing.Delete(false);
    end;

    [Test]
    procedure ComponentOriginalLocationAloneRequiresMigration()
    var
        Component: Record "Prod. Order Component";
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An original component location is legacy evidence without external routing or prices.
        Initialize();

        // [GIVEN] C belongs to ordinary internal production.
        CreateInternalProductionComponent(Component);
        VerifyNoLegacyData();
        LibraryWarehouse.CreateLocation(Location);

        // [WHEN] C retains a legacy original location.
        Component."Original Location" := Location.Code;
        Component.Modify(false);

        // [THEN] The public detector requires its snapshot mapping.
        VerifyLegacyDataDetected();
        Component.Delete(false);
    end;

    [Test]
    procedure VendorLocationAloneRequiresMigration()
    var
        Vendor: Record Vendor;
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Vendor setup alone requires mapping without work centers or documents.
        Initialize();

        // [GIVEN] V is ordinary and L exists.
        VerifyNoLegacyData();
        LibraryPurchase.CreateVendor(Vendor);
        LibraryWarehouse.CreateLocation(Location);

        // [WHEN] V has explicit original legacy subcontracting setup.
        Vendor."Subcontracting Location Code" := Location.Code;
        Vendor.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Vendor.Delete(false);
    end;

    [Test]
    procedure PurchaseHeaderLocationAloneRequiresMigration()
    var
        Header: Record "Purchase Header";
        Vendor: Record Vendor;
        Location: Record Location;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A purchase location snapshot alone requires migration without operation lines.
        Initialize();

        // [GIVEN] P has no lines and V has no legacy setup.
        VerifyNoLegacyData();
        LibraryPurchase.CreateVendor(Vendor);
        LibraryPurchase.CreatePurchHeader(Header, Header."Document Type"::Order, Vendor."No.");
        LibraryWarehouse.CreateLocation(Location);

        // [WHEN] P retains an explicit original legacy location.
        Header."Subcontracting Location Code" := Location.Code;
        Header.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Header.Delete(false);
    end;

    [Test]
    procedure RequisitionPriceAloneRequiresMigration()
    var
        WorksheetTemplate: Record "Req. Wksh. Template";
        Batch: Record "Requisition Wksh. Name";
        Line: Record "Requisition Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A persisted old worksheet price alone requires mapping.
        Initialize();

        // [GIVEN] R has no manufacturing operation or legacy references.
        VerifyNoLegacyData();
        WorksheetTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(WorksheetTemplate.Name));
        WorksheetTemplate.Type := WorksheetTemplate.Type::Planning;
        WorksheetTemplate.Insert(false);
        LibraryPlanning.CreateRequisitionWkshName(Batch, WorksheetTemplate.Name);
        LibraryPlanning.CreateRequisitionLine(Line, WorksheetTemplate.Name, Batch.Name);

        // [WHEN] An old worksheet price is persisted.
        Line."Pricelist Cost" := 20;
        Line.Modify(false);

        // [THEN] The public detector requires migration without ordinary-default authority.
        VerifyLegacyDataDetected();
        Line.Delete(false);
    end;

    [Test]
    procedure JournalProductionLineAloneRequiresMigration()
    var
        Journal: Record "Item Journal Line";
        JournalTemplate: Record "Item Journal Template";
        Batch: Record "Item Journal Batch";
        Item: Record Item;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Partial persisted journal history requires direct mapping.
        Initialize();

        // [GIVEN] No other legacy evidence exists.
        VerifyNoLegacyData();
        LibraryInventory.CreateItem(Item);
        LibraryInventory.CreateItemJournalTemplate(JournalTemplate);
        LibraryInventory.CreateItemJournalBatch(Batch, JournalTemplate.Name);
        LibraryInventory.CreateItemJournalLine(Journal, JournalTemplate.Name, Batch.Name,
            Journal."Entry Type"::"Positive Adjmt.", Item."No.", 3);

        // [WHEN] Only the old production line reference is persisted.
        Journal."Prod. Order Line No." := 10000;
        Journal.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Journal.Delete(false);
    end;

    [Test]
    procedure NoDataRaceRejectsBeforeFlagAssignment()
    var
        Setup: Record "Manufacturing Setup";
        Handler: Codeunit "Legacy Subc. Feature Handler";
        Subscribers: Codeunit "SCM Legacy Subcontracting";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Initially empty disable cannot approve data first appearing at final read-only checks.
        Initialize();

        // [GIVEN] No migration is scheduled; the final check receives newly persisted old history.
        SetLegacySubcontracting(true);
        VerifyNoLegacyData();
        Subscribers.InsertHistoryAtFinalCheck();
        BindSubscription(Subscribers);
        Setup.Get();

        // [WHEN] The real public disable path reaches its final freshness gate.
        Commit();
        asserterror Handler.SetLegacySubcontracting(Setup, false);

        // [THEN] It rejects rather than marking unconverted data complete.
        Assert.ExpectedError('setup or data changed');
        Assert.ExpectedErrorCode('Dialog');
        UnbindSubscription(Subscribers);
        VerifyLegacyStillEnabled();
    end;

    [Test]
    [HandlerFunctions('DeclineInstallConfirmHandler')]
    procedure InteractivePrecheckDeclinedMigrationInstallDoesNotReportPassed()
    var
        Entry: Record "Item Ledger Entry";
        Subscribers: Codeunit "SCM Legacy Subcontracting";
        SetupPage: TestPage "Manufacturing Setup";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Actual Pre-Check cannot report success when migration-app installation is declined.
        Initialize();

        // [GIVEN] I has exclusive old history and the migration app is unavailable.
        SetLegacySubcontracting(true);
        RefreshApplicationAreas();
        CreateDetectorItem(Entry);
        Entry."Subcontr. Purch. Order Line" := 10000;
        Entry.Modify(false);
        Subscribers.SetITMigrationAppNotInstalled(true);
        BindSubscription(Subscribers);

        // [WHEN] The real Pre-Check action offers installation and it is declined.
        SetupPage.OpenEdit();
        SetupPage."Pre Check Disable Legacy Subcontracting".Invoke();
        SetupPage.Close();

        // [THEN] No unhandled passed message, migration confirmation or disable occurs.
        UnbindSubscription(Subscribers);
        VerifyLegacyStillEnabled();
        Entry.Get(Entry."Entry No.");
        Assert.AreEqual(10000, Entry."Subcontr. Purch. Order Line", 'Declined installation must preserve old history.');
        Entry.Delete(false);
    end;

    [Test]
    procedure BOMRoutingWIPAloneRequiresMigration()
    var
        Routing: Record "Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] A routing master WIP source is detected without live production or other legacy facts.
        Initialize();

        // [GIVEN] R is an ordinary internal routing master.
        CreateInternalRouting(Routing);
        VerifyNoLegacyData();

        // [WHEN] R retains only its old WIP capability.
        Routing."WIP Item" := true;
        Routing.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Routing.Delete(false);
    end;

    [Test]
    procedure PlanningRoutingWIPAloneRequiresMigration()
    var
        Routing: Record "Planning Routing Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] An exact worksheet routing WIP source requires migration independently of production.
        Initialize();

        // [GIVEN] P has an ordinary internal worksheet component and its own routing.
        CreateInternalPlanningComponent(Routing);
        VerifyNoLegacyData();

        // [WHEN] P's routing retains only its old WIP capability.
        Routing."WIP Item" := true;
        Routing.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        Routing.Delete(false);
    end;

    [Test]
    procedure WorkCenterSubcontractorAloneRequiresMigration()
    var
        WorkCenter: Record "Work Center";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 658782] Old work center subcontractor setup is an exclusive mapping source.
        Initialize();

        // [GIVEN] W and V have no original legacy source facts.
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        LibraryPurchase.CreateVendor(Vendor);
        VerifyNoLegacyData();

        // [WHEN] W retains its original subcontractor only.
        WorkCenter."Subcontractor No." := Vendor."No.";
        WorkCenter.Modify(false);

        // [THEN] The public detector requires migration.
        VerifyLegacyDataDetected();
        WorkCenter.Delete(false);
    end;

    local procedure Initialize()
    var
        Vendor: Record Vendor;
        WorkCenter: Record "Work Center";
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"SCM Legacy Subcontracting");
        LibraryApplicationArea.EnablePremiumSetup();
        // Earlier toggle fixtures leave work centers that now correctly count as legacy evidence.
        WorkCenter.ModifyAll("Subcontractor No.", '');

        if Initialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"SCM Legacy Subcontracting");
        // Italian demo data seeds a vendor location that alone requires migration.
        Vendor.SetFilter("Subcontracting Location Code", '<>%1', '');
        Vendor.ModifyAll("Subcontracting Location Code", '');
        Initialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"SCM Legacy Subcontracting");
    end;

    local procedure CreateAssessmentReceipt(var Receipt: Record "Purch. Rcpt. Line")
    var
        Item: Record Item;
        Vendor: Record Vendor;
        Header: Record "Purch. Rcpt. Header";
    begin
        LibraryInventory.CreateItem(Item);
        LibraryPurchase.CreateVendor(Vendor);
        Header."No." := LibraryUtility.GenerateGUID();
        Header."Buy-from Vendor No." := Vendor."No.";
        Header.Insert(false);
        Receipt."Document No." := Header."No.";
        Receipt."Line No." := 10000;
        Receipt.Type := Receipt.Type::Item;
        Receipt."No." := Item."No.";
        Receipt."Buy-from Vendor No." := Vendor."No.";
        Receipt.Quantity := 3;
        Receipt.Insert(false);
    end;

    local procedure CreateDetectorArchiveLine(var Line: Record "Purchase Line Archive")
    begin
        Line."Document Type" := Line."Document Type"::Order;
        Line."Document No." := LibraryUtility.GenerateGUID();
        Line."Doc. No. Occurrence" := 2;
        Line."Version No." := 3;
        Line."Line No." := 10000;
        Line."Prod. Order No." := 'RETAINED-PRODUCTION';
        Line."Prod. Order Line No." := 10000;
        Line."Operation No." := '10';
        Line."Base UM Qty/Pricelist UM Qty" := 1;
        Line."Pricelist UM Qty/Base UM Qty" := 1;
        Line.Insert(false);
    end;

    local procedure CreateDetectorCapacity(var Entry: Record "Capacity Ledger Entry")
    begin
        VerifyNoLegacyData();
        Entry."Entry No." := Entry.GetLastEntryNo() + 1;
        Entry.Quantity := -3;
        Entry."Posting Date" := DMY2Date(10, 3, 2020);
        Entry.Insert(false);
    end;

    local procedure CreateDetectorItem(var Entry: Record "Item Ledger Entry")
    var
        Item: Record Item;
    begin
        VerifyNoLegacyData();
        LibraryInventory.CreateItem(Item);
        Entry."Entry No." := Entry.GetLastEntryNo() + 1;
        Entry."Item No." := Item."No.";
        Entry.Quantity := -3;
        Entry."Remaining Quantity" := -2;
        Entry."Posting Date" := DMY2Date(10, 3, 2020);
        Entry.Insert(false);
    end;

    local procedure VerifyLegacyDataDetected()
    var
        Handler: Codeunit "Legacy Subc. Feature Handler";
    begin
        Assert.IsTrue(Handler.DatabaseHasLegacySubcontractingData(), 'The exclusive original source must reach migration.');
    end;

    local procedure VerifyLegacyStillEnabled()
    var
        Setup: Record "Manufacturing Setup";
    begin
        Setup.Get();
        Assert.IsTrue(Setup."Legacy Subcontracting", 'Failed disable must retain legacy mode.');
    end;

    local procedure VerifyNoLegacyData()
    var
        Handler: Codeunit "Legacy Subc. Feature Handler";
    begin
        Assert.IsFalse(Handler.DatabaseHasLegacySubcontractingData(), 'The detector fixture must not have unrelated legacy evidence.');
    end;

    internal procedure InsertHistoryAtFinalCheck()
    begin
        InsertFinalCheckHistory := true;
        ReadOnlyCheckCount := 0;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnAfterCanDisableLegacySubcontracting', '', false, false)]
    local procedure IntroduceHistoryAfterAdvisoryCheck()
    begin
        IntroduceHistoryAtFinalCheck();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnAfterAssertCanDisableLegacySubcontracting', '', false, false)]
    local procedure IntroduceHistoryAfterAuthoritativeCheck()
    begin
        IntroduceHistoryAtFinalCheck();
    end;

    local procedure IntroduceHistoryAtFinalCheck()
    var
        Entry: Record "Item Ledger Entry";
    begin
        if not InsertFinalCheckHistory then
            exit;
        ReadOnlyCheckCount += 1;
        if ReadOnlyCheckCount <> 2 then
            exit;
        Entry."Entry No." := Entry.GetLastEntryNo() + 1;
        Entry."Subcontr. Purch. Order Line" := 10000;
        Entry.Insert(false);
    end;

    local procedure SetLegacySubcontracting(Enabled: Boolean)
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        if not ManufacturingSetup.Get() then begin
            ManufacturingSetup.Init();
            ManufacturingSetup.Insert();
        end;
        ManufacturingSetup."Legacy Subcontracting" := Enabled;
        ManufacturingSetup.Modify();
    end;

    local procedure CreateInternalRouting(var RoutingLine: Record "Routing Line")
    var
        WorkCenter: Record "Work Center";
        RoutingHeader: Record "Routing Header";
        RoutingLink: Record "Routing Link";
    begin
        LibraryManufacturing.CreateWorkCenter(WorkCenter);
        LibraryManufacturing.CreateRoutingLink(RoutingLink);
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(
            RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", WorkCenter."No.");
        RoutingLine."Routing Link Code" := RoutingLink.Code;
        RoutingLine.Modify(false);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure CreateInternalProductionComponent()
    var
        Component: Record "Prod. Order Component";
    begin
        CreateInternalProductionComponent(Component);
    end;

    local procedure CreateInternalProductionComponent(var ProdOrderComponent: Record "Prod. Order Component")
    var
        Item: Record Item;
        RoutingLine: Record "Routing Line";
        ProductionOrder: Record "Production Order";
        ProdOrderLine: Record "Prod. Order Line";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        CreateInternalRouting(RoutingLine);
        LibraryInventory.CreateItem(Item);
        ProductionOrder.Status := ProductionOrder.Status::Released;
        ProductionOrder."No." := LibraryUtility.GenerateGUID();
        ProductionOrder."Source Type" := ProductionOrder."Source Type"::Item;
        ProductionOrder."Source No." := Item."No.";
        ProductionOrder.Insert(false);
        ProdOrderLine.Status := ProductionOrder.Status;
        ProdOrderLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderLine."Line No." := 10000;
        ProdOrderLine."Item No." := Item."No.";
        ProdOrderLine."Routing No." := RoutingLine."Routing No.";
        ProdOrderLine."Routing Reference No." := 70000;
        ProdOrderLine.Insert(false);
        ProdOrderRoutingLine.Status := ProductionOrder.Status;
        ProdOrderRoutingLine."Prod. Order No." := ProductionOrder."No.";
        ProdOrderRoutingLine."Routing No." := RoutingLine."Routing No.";
        ProdOrderRoutingLine."Routing Reference No." := ProdOrderLine."Routing Reference No.";
        ProdOrderRoutingLine."Operation No." := RoutingLine."Operation No.";
        ProdOrderRoutingLine.Type := ProdOrderRoutingLine.Type::"Work Center";
        ProdOrderRoutingLine."No." := RoutingLine."No.";
        ProdOrderRoutingLine."Routing Link Code" := RoutingLine."Routing Link Code";
        ProdOrderRoutingLine.Insert(false);
        ProdOrderComponent.Status := ProductionOrder.Status;
        ProdOrderComponent."Prod. Order No." := ProductionOrder."No.";
        ProdOrderComponent."Prod. Order Line No." := ProdOrderLine."Line No.";
        ProdOrderComponent."Line No." := 10000;
        ProdOrderComponent."Item No." := Item."No.";
        ProdOrderComponent."Routing Link Code" := RoutingLine."Routing Link Code";
        ProdOrderComponent.Insert(false);
    end;

    local procedure CreateInternalBOMComponent()
    var
        ComponentItem: Record Item;
        OutputItem: Record Item;
        RoutingLine: Record "Routing Line";
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionBOMLine: Record "Production BOM Line";
    begin
        CreateInternalRouting(RoutingLine);
        LibraryInventory.CreateItem(ComponentItem);
        LibraryInventory.CreateItem(OutputItem);
        LibraryManufacturing.CreateProductionBOMHeader(ProductionBOMHeader, OutputItem."Base Unit of Measure");
        LibraryManufacturing.CreateProductionBOMLine(
            ProductionBOMHeader, ProductionBOMLine, '', ProductionBOMLine.Type::Item, ComponentItem."No.", 1);
        ProductionBOMLine."Routing Link Code" := RoutingLine."Routing Link Code";
        ProductionBOMLine.Modify(false);
        ProductionBOMHeader.Validate(Status, ProductionBOMHeader.Status::Certified);
        ProductionBOMHeader.Modify(true);
        OutputItem.Validate("Production BOM No.", ProductionBOMHeader."No.");
        OutputItem.Validate("Routing No.", RoutingLine."Routing No.");
        OutputItem.Modify(true);
    end;

    local procedure CreateInternalPlanningComponent()
    var
        PlanningRoutingLine: Record "Planning Routing Line";
    begin
        CreateInternalPlanningComponent(PlanningRoutingLine);
    end;

    local procedure CreateInternalPlanningComponent(var PlanningRoutingLine: Record "Planning Routing Line")
    var
        Item: Record Item;
        RoutingLine: Record "Routing Line";
        WorksheetTemplate: Record "Req. Wksh. Template";
        WorksheetBatch: Record "Requisition Wksh. Name";
        RequisitionLine: Record "Requisition Line";
        PlanningComponent: Record "Planning Component";
    begin
        CreateInternalRouting(RoutingLine);
        LibraryInventory.CreateItem(Item);
        WorksheetTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(WorksheetTemplate.Name));
        WorksheetTemplate.Type := WorksheetTemplate.Type::Planning;
        WorksheetTemplate.Insert(false);
        LibraryPlanning.CreateRequisitionWkshName(WorksheetBatch, WorksheetTemplate.Name);
        LibraryPlanning.CreateRequisitionLine(RequisitionLine, WorksheetTemplate.Name, WorksheetBatch.Name);
        PlanningComponent."Worksheet Template Name" := WorksheetTemplate.Name;
        PlanningComponent."Worksheet Batch Name" := WorksheetBatch.Name;
        PlanningComponent."Worksheet Line No." := RequisitionLine."Line No.";
        PlanningComponent."Line No." := 10000;
        PlanningComponent."Item No." := Item."No.";
        PlanningComponent."Routing Link Code" := RoutingLine."Routing Link Code";
        PlanningComponent.Insert(false);
        PlanningRoutingLine."Worksheet Template Name" := WorksheetTemplate.Name;
        PlanningRoutingLine."Worksheet Batch Name" := WorksheetBatch.Name;
        PlanningRoutingLine."Worksheet Line No." := RequisitionLine."Line No.";
        PlanningRoutingLine."Operation No." := RoutingLine."Operation No.";
        PlanningRoutingLine.Type := PlanningRoutingLine.Type::"Work Center";
        PlanningRoutingLine."No." := RoutingLine."No.";
        PlanningRoutingLine."Routing Link Code" := RoutingLine."Routing Link Code";
        PlanningRoutingLine.Insert(false);
    end;

    local procedure VerifyOrdinaryManufacturingNotDetected(HasLegacyData: Boolean)
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        Assert.IsFalse(HasLegacyData, 'An ordinary internal routing link is not legacy subcontracting data.');
        Assert.IsTrue(ManufacturingSetup."Legacy Subcontracting", 'Read-only precheck must retain the legacy flag.');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnCheckIsITMigrationAppInstalled', '', false, false)]
    local procedure MockITMigrationAppInstalled(var Result: Boolean)
    begin
        Result := not ITMigrationAppNotInstalled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Legacy Subc. Feature Handler", 'OnCheckIsSubcontractingAppInstalled', '', false, false)]
    local procedure MockSubcontractingAppInstalled(var Result: Boolean)
    begin
        Result := not SubcontractingAppNotInstalled;
    end;

    internal procedure SetSubcontractingAppNotInstalled(NotInstalled: Boolean)
    begin
        SubcontractingAppNotInstalled := NotInstalled;
    end;

    internal procedure SetITMigrationAppNotInstalled(NotInstalled: Boolean)
    begin
        ITMigrationAppNotInstalled := NotInstalled;
    end;

    local procedure VerifyFreshManufacturingSetup()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        Assert.IsFalse(ManufacturingSetup."Legacy Subcontracting", 'The no-data disable should complete.');
        Assert.AreEqual(090000T, ManufacturingSetup."Normal Starting Time", 'The fresh unrelated setting must survive.');
    end;

    [SessionSettingsHandler]
    procedure RestartSessionHandler(var SessionSettings: SessionSettings): Boolean
    begin
        exit(false);
    end;

    [ConfirmHandler]
    [Scope('OnPrem')]
    procedure DeclineInstallConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Reply := false;
    end;

    local procedure RefreshApplicationAreas()
    var
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
    begin
        ApplicationAreaMgmtFacade.RefreshExperienceTierCurrentCompany();
    end;

    local procedure CreateCurrency(): Record Currency
    var
        Currency: Record Currency;
        LibraryERM: Codeunit "Library - ERM";
    begin
        LibraryERM.CreateCurrency(Currency);
        LibraryERM.CreateRandomExchangeRate(Currency.Code);
        exit(Currency);
    end;

    var
        InsertFinalCheckHistory: Boolean;
        ReadOnlyCheckCount: Integer;
}
#endif
