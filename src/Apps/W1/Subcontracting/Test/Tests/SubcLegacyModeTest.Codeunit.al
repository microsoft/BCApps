#if not CLEAN28
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.Planning;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Warehouse.Ledger;
using Microsoft.Warehouse.Structure;

codeunit 149928 "Subc. Legacy Mode Test"
{
    // [FEATURE] Subcontracting - Legacy Subcontracting enabled while the Subcontracting app is installed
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
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryRandom: Codeunit "Library - Random";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        SubcLibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        IsInitialized: Boolean;

    [Test]
    procedure LegacySubcontractingReceiptWritesBinContentOnRequirePutAwayLocation()
    var
        Item: Record Item;
        ItemLedgerEntry: Record "Item Ledger Entry";
        Location: Record Location;
        MachineCenter: array[2] of Record "Machine Center";
        ProductionOrder: Record "Production Order";
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PutAwayBin: Record Bin;
        ReceiveBin: Record Bin;
        WarehouseEntry: Record "Warehouse Entry";
        WorkCenter: array[2] of Record "Work Center";
        Quantity: Decimal;
    begin
        // [SCENARIO] With Legacy Subcontracting enabled, receiving a subcontracting purchase order for the last
        // operation writes the output to the bin on a Bin Mandatory location that requires receive and put-away.
        Initialize();
        Quantity := LibraryRandom.RandInt(10) + 5;

        // [GIVEN] Legacy Subcontracting is enabled
        SetLegacySubcontracting(true);

        // [GIVEN] An item with a routing that ends with a subcontracted operation
        SubcWarehouseLibrary.CreateAndCalculateNeededWorkAndMachineCenter(WorkCenter, MachineCenter, true);
        SubcWarehouseLibrary.CreateItemForProductionIncludeRoutingAndProdBOM(Item, WorkCenter, MachineCenter);

        // [GIVEN] A location with Bin Mandatory, Require Receive and Require Put-away
        SubcWarehouseLibrary.CreateLocationWithWarehouseHandlingAndBins(Location, ReceiveBin, PutAwayBin);

        // [GIVEN] A released production order on that location
        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            ProductionOrder, "Production Order Status"::Released,
            ProductionOrder."Source Type"::Item, Item."No.", Quantity, Location.Code);

        // [GIVEN] A subcontracting purchase order for the last operation, created with the legacy Calculate Subcontracts report
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
        CreateLegacySubcontractingPurchaseOrder(WorkCenter[2]."No.", ProductionOrder."No.", PurchaseHeader, PurchaseLine);
        PurchaseLine.Validate("Bin Code", ReceiveBin.Code);
        PurchaseLine.Modify(true);

        // [WHEN] The purchase order is received
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);

        // [THEN] The output is posted to the item ledger
        ItemLedgerEntry.SetRange("Item No.", Item."No.");
        ItemLedgerEntry.SetRange("Location Code", Location.Code);
        ItemLedgerEntry.SetRange("Entry Type", ItemLedgerEntry."Entry Type"::Output);
        Assert.RecordCount(ItemLedgerEntry, 1);
        ItemLedgerEntry.FindFirst();
        Assert.AreEqual(Quantity, ItemLedgerEntry.Quantity, 'The output should be posted to the item ledger.');

        // [THEN] The output is recorded once in the bin of the purchase line
        WarehouseEntry.SetRange("Item No.", Item."No.");
        WarehouseEntry.SetRange("Location Code", Location.Code);
        Assert.RecordCount(WarehouseEntry, 1);
        WarehouseEntry.FindFirst();
        Assert.AreEqual(ReceiveBin.Code, WarehouseEntry."Bin Code", 'The warehouse entry should be posted to the bin of the purchase line.');
        Assert.AreEqual(Quantity, WarehouseEntry."Qty. (Base)", 'The warehouse entry should contain the received quantity.');
        SubcWarehouseLibrary.VerifyBinContents(Location.Code, ReceiveBin.Code, Item."No.", Quantity);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. Legacy Mode Test");
        LibrarySetupStorage.Restore();

        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. Legacy Mode Test");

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
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Legacy Mode Test");
    end;

    local procedure SetLegacySubcontracting(Enabled: Boolean)
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
#pragma warning disable AL0432
        ManufacturingSetup."Legacy Subcontracting" := Enabled;
#pragma warning restore AL0432
        ManufacturingSetup.Modify();
    end;

    local procedure CreateLegacySubcontractingPurchaseOrder(WorkCenterNo: Code[20]; ProdOrderNo: Code[20]; var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        RequisitionLine: Record "Requisition Line";
        WorkCenter: Record "Work Center";
#pragma warning disable AL0432
        CalculateSubcontracts: Report "Calculate Subcontracts";
#pragma warning restore AL0432
    begin
        // The Calculate Subcontracts report of the Subcontracting app does not run while Legacy Subcontracting is enabled.
        ManufacturingSetup.Get();
        RequisitionLine."Worksheet Template Name" := ManufacturingSetup."Subcontracting Template Name";
        RequisitionLine."Journal Batch Name" := ManufacturingSetup."Subcontracting Batch Name";

        WorkCenter.SetRange("No.", WorkCenterNo);
        CalculateSubcontracts.SetWkShLine(RequisitionLine);
        CalculateSubcontracts.SetTableView(WorkCenter);
        CalculateSubcontracts.UseRequestPage(false);
        CalculateSubcontracts.RunModal();

        RequisitionLine.SetRange("Worksheet Template Name", ManufacturingSetup."Subcontracting Template Name");
        RequisitionLine.SetRange("Journal Batch Name", ManufacturingSetup."Subcontracting Batch Name");
#pragma warning disable AA0210
        RequisitionLine.SetRange("Prod. Order No.", ProdOrderNo);
#pragma warning restore AA0210
        RequisitionLine.FindFirst();
        LibraryPlanning.CarryOutAMSubcontractWksh(RequisitionLine);

        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
#pragma warning disable AA0210
        PurchaseLine.SetRange("Prod. Order No.", ProdOrderNo);
#pragma warning restore AA0210
        PurchaseLine.FindFirst();
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
    end;
}
#endif
