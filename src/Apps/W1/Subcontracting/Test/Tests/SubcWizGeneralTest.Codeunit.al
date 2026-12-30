// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Inventory.Item;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Manufacturing.Capacity;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.MachineCenter;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.Wizard;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using Microsoft.Sales.Document;
using System.TestLibraries.Utilities;

// [FEATURE] Subcontracting Management - Production Order Creation Wizard
codeunit 140003 "Subc. Wiz. General Test"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        IsInitialized := false;
    end;

    var
        SourcePurchaseLine: Record "Purchase Line";
        ExistingProductionOrder: Record "Production Order";
        ExistingProdOrderLine: Record "Prod. Order Line";
        ChangedLocation: Record Location;
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryERM: Codeunit "Library - ERM";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        SubCreateProdOrdWizLibrary: Codeunit "Subc. CreateProdOrdWizLibrary";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        ProdOrderCheckLib: Codeunit "Subc. ProdOrderCheckLib";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibrarySales: Codeunit "Library - Sales";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        IsInitialized: Boolean;
        WizardFinishedSuccessfully: Boolean;
        WholeBoxIncrementErr: Label 'increments of 1 %1', Comment = '%1 = purchase unit of measure code';

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestOpenAndFinishingWizard()
    var
        PurchLine: Record "Purchase Line";
        ItemNo: Code[20];
    begin
        // [SCENARIO] Test Open wizard functionality
        // [GIVEN] proper setup configuration
        Initialize();

        // Create item without BOM and Routing
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithoutBOMAndRouting('', '');

        // Create purchase line with subcontracting vendor
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);

        // [WHEN] Run the Production Order Creation Wizard
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Verify wizard completed successfully
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');
    end;

    [Test]
    procedure TestWizardRejectsFullyBlockedVendor()
    var
        PurchLine: Record "Purchase Line";
        Vendor: Record Vendor;
        ItemNo: Code[20];
        VendorBlockedErr: Label 'Vendor %1 is blocked with type %2', Comment = '%1 = vendor number, %2 = blocked type';
    begin
        // [SCENARIO] A vendor blocked after purchase order creation cannot be used by the wizard.
        Initialize();

        // [GIVEN] A purchase line whose subcontracting vendor was subsequently blocked for all transactions.
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithoutBOMAndRouting('', '');
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);
        Vendor.Get(PurchLine."Buy-from Vendor No.");
        Vendor.Validate(Blocked, Vendor.Blocked::All);
        Vendor.Modify(true);
        Commit();

        // [WHEN] Run the Production Order Creation Wizard.
        asserterror PurchLine.CreateSubcontractingProductionOrder();

        // [THEN] The wizard reports the vendor block.
        Assert.ExpectedError(StrSubstNo(VendorBlockedErr, Vendor."No.", Vendor.Blocked));
        Assert.ExpectedErrorCode('Dialog');
        VerifyNoConversion(PurchLine);
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestWizardAllowsPaymentBlockedVendor()
    var
        ProdOrder: Record "Production Order";
        PurchLine: Record "Purchase Line";
        Vendor: Record Vendor;
        ItemNo: Code[20];
    begin
        // [SCENARIO] A payment-only block does not prevent production order creation.
        Initialize();

        // [GIVEN] A purchase line whose subcontracting vendor was subsequently blocked for payments only.
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithoutBOMAndRouting('', '');
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);
        Vendor.Get(PurchLine."Buy-from Vendor No.");
        Vendor.Validate(Blocked, Vendor.Blocked::Payment);
        Vendor.Modify(true);

        // [WHEN] Run the Production Order Creation Wizard.
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] The wizard finishes and creates the linked production order.
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');
        ProdOrderCheckLib.VerifyProdOrder(PurchLine, ProdOrder);
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestCreateProdOrderWizardNothingPresentScenario()
    var
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
        TempProdOrderRoutingLine: Record "Prod. Order Routing Line" temporary;
        ProdOrder: Record "Production Order";
        PurchLine: Record "Purchase Line";
        ItemNo: Code[20];
    begin
        // [SCENARIO] Test Production Order Creation Wizard for NothingPresent scenario
        // [GIVEN] Item without BOM and Routing, proper setup configuration
        Initialize();

        // Create item without BOM and Routing
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithoutBOMAndRouting('', '');

        // Create purchase line with subcontracting vendor
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);

        // [WHEN] Run the Production Order Creation Wizard
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Verify wizard completed successfully
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');

        ProdOrderCheckLib.CreateTempProdOrderComponentFromSetup(TempProdOrderComponent, PurchLine);
        ProdOrderCheckLib.CreateTempProdOrderRoutingFromSetup(TempProdOrderRoutingLine, '10');

        ProdOrderCheckLib.VerifyProdOrder(PurchLine, ProdOrder);
        ProdOrderCheckLib.VerifyProdOrderComponentsMatchTempRecords(ProdOrder, TempProdOrderComponent);
        ProdOrderCheckLib.VerifyProdOrderRoutingLinesMatchTempRecords(ProdOrder, TempProdOrderRoutingLine);
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestCreateProdOrderWizardBothPresentScenario()
    var
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
        TempProdOrderRoutingLine: Record "Prod. Order Routing Line" temporary;
        ProdOrder: Record "Production Order";
        PurchLine: Record "Purchase Line";
        BOMNo: Code[20];
        ItemNo: Code[20];
        RoutingNo: Code[20];
    begin
        // [SCENARIO] Test Production Order Creation Wizard for BothPresent scenario
        // [GIVEN] Item with both BOM (2 lines) and Routing (2 lines), proper setup configuration
        Initialize();

        // Create BOM with 2 lines
        BOMNo := SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines();

        // Create Routing with 2 lines
        RoutingNo := SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines();

        // Create item with BOM and Routing
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(BOMNo, RoutingNo);

        // Create purchase line with subcontracting vendor
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);

        // [WHEN] Run the Production Order Creation Wizard
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Verify wizard completed successfully
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');

        // Create expected temporary records based on BOM and Routing
        ProdOrderCheckLib.CreateTempProdOrderComponentFromBOM(TempProdOrderComponent, BOMNo, PurchLine);
        ProdOrderCheckLib.CreateTempProdOrderRoutingFromRouting(TempProdOrderRoutingLine, RoutingNo);

        ProdOrderCheckLib.VerifyProdOrder(PurchLine, ProdOrder);
        ProdOrderCheckLib.VerifyProdOrderComponentsMatchTempRecords(ProdOrder, TempProdOrderComponent);
        ProdOrderCheckLib.VerifyProdOrderRoutingLinesMatchTempRecords(ProdOrder, TempProdOrderRoutingLine);
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestWizardPrefersWorkCenterForPurchaseVendor()
    var
        RoutingLine: Record "Routing Line";
        MatchingWorkCenter: Record "Work Center";
        OtherWorkCenter: Record "Work Center";
        PurchLine: Record "Purchase Line";
        ItemNo: Code[20];
        RoutingNo: Code[20];
    begin
        // [SCENARIO] The wizard links the purchase line to the operation for its vendor instead of the first subcontracting operation.
        // [GIVEN] A routing whose first operation belongs to another vendor and whose second belongs to the purchase vendor.
        Initialize();
        RoutingNo := SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines();
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines(), RoutingNo);
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);
        RoutingLine.Get(RoutingNo, '', '20');
        MatchingWorkCenter.Get(RoutingLine."No.");
        RoutingLine.Get(RoutingNo, '', '10');
        OtherWorkCenter.Get(RoutingLine."No.");
        OtherWorkCenter.Validate("Subcontractor No.", LibraryPurchase.CreateVendorNo());
        OtherWorkCenter.Modify(true);
        MatchingWorkCenter.Validate("Subcontractor No.", PurchLine."Buy-from Vendor No.");
        MatchingWorkCenter.Modify(true);

        // [WHEN] The wizard creates the production order.
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] The purchase line uses the operation for its own vendor.
        PurchLine.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.");
        Assert.AreEqual(MatchingWorkCenter."No.", PurchLine."Work Center No.", 'The work center for the purchase vendor must take precedence.');
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestCreateProdOrderWizardRoutingPresentBOMFromSetupScenario()
    var
        ProdOrderComponent: Record "Prod. Order Component";
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
        TempProdOrderRoutingLine: Record "Prod. Order Routing Line" temporary;
        ProdOrder: Record "Production Order";
        PurchLine: Record "Purchase Line";
        ItemNo: Code[20];
        RoutingNo: Code[20];
    begin
        // [SCENARIO] Test Production Order Creation Wizard for RoutingPresent scenario
        // [GIVEN] Item with Routing (2 lines) but no BOM, BOM components from setup configuration
        Initialize();

        // Create Routing with 2 lines
        RoutingNo := SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines();

        // Create item with Routing but no BOM
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting('', RoutingNo);

        // Create purchase line with subcontracting vendor
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);

        // [WHEN] Run the Production Order Creation Wizard
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Verify wizard completed successfully
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');

        // Create expected temporary records: BOM from setup, Routing from item
        ProdOrderCheckLib.CreateTempProdOrderComponentFromSetup(TempProdOrderComponent, PurchLine);
        ProdOrderCheckLib.CreateTempProdOrderRoutingFromRouting(TempProdOrderRoutingLine, RoutingNo);

        ProdOrderCheckLib.VerifyProdOrder(PurchLine, ProdOrder);
        ProdOrderCheckLib.VerifyProdOrderComponentsMatchTempRecords(ProdOrder, TempProdOrderComponent);
        ProdOrderCheckLib.VerifyProdOrderRoutingLinesMatchTempRecords(ProdOrder, TempProdOrderRoutingLine);

        // [WHEN] Consignment is removed after the wizard closes, despite the missing routing link.
        PurchLine.Get(PurchLine.RecordId());
        TempProdOrderComponent.FindFirst();
        FindReleasedComponent(ProdOrderComponent, PurchLine, TempProdOrderComponent."Item No.");
        ProdOrderComponent.Validate("Component Supply Method", "Component Supply Method"::Empty);
        ProdOrderComponent.Modify(true);

        // [THEN] The component returns to the purchase location.
        VerifyComponentLocation(PurchLine, TempProdOrderComponent."Item No.", PurchLine."Location Code");
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestCreateProdOrderWizardBOMPresentRoutingFromSetupScenario()
    var
        TempProdOrderComponent: Record "Prod. Order Component" temporary;
        TempProdOrderRoutingLine: Record "Prod. Order Routing Line" temporary;
        ProdOrder: Record "Production Order";
        PurchLine: Record "Purchase Line";
        BOMNo: Code[20];
        ItemNo: Code[20];
    begin
        // [SCENARIO] Test Production Order Creation Wizard for BOMPresent scenario
        // [GIVEN] Item with BOM (2 lines) but no Routing, Routing from setup configuration
        Initialize();

        // Create BOM with 2 lines
        BOMNo := SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines();

        // Create item with BOM but no Routing
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(BOMNo, '');

        // Create purchase line with subcontracting vendor
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);

        // [WHEN] Run the Production Order Creation Wizard
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Verify wizard completed successfully
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');

        // Create expected temporary records: BOM from item, Routing from setup
        ProdOrderCheckLib.CreateTempProdOrderComponentFromBOM(TempProdOrderComponent, BOMNo, PurchLine);
        ProdOrderCheckLib.CreateTempProdOrderRoutingFromSetup(TempProdOrderRoutingLine, '10');

        ProdOrderCheckLib.VerifyProdOrder(PurchLine, ProdOrder);
        ProdOrderCheckLib.VerifyProdOrderComponentsMatchTempRecords(ProdOrder, TempProdOrderComponent);
        ProdOrderCheckLib.VerifyProdOrderRoutingLinesMatchTempRecords(ProdOrder, TempProdOrderRoutingLine);
    end;

    [Test]
    [HandlerFunctions('HandleProductionDefinitionWizard')]
    procedure TestWizardPreservesDescription2ThroughBOMAndRoutingLines()
    var
        ProdOrder: Record "Production Order";
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchLine: Record "Purchase Line";
        BOMNo: Code[20];
        ItemNo: Code[20];
        RoutingNo: Code[20];
        SubcWorkCenterNo: Code[20];
        BOMLineDescription2: Text[50];
        RoutingLineDescription2: Text[50];
    begin
        // [SCENARIO 620556] Description 2 from BOM line and Routing line is preserved end-to-end through
        // the Production Order Creation Wizard to Prod. Order Components and Routing Lines

        // [GIVEN] Proper setup configuration
        Initialize();

        // [GIVEN] A BOM with a line that has Description 2 set
        BOMNo := SubCreateProdOrdWizLibrary.CreateBOMWithDescription2(BOMLineDescription2);

        // [GIVEN] A Routing with a subcontracting work center line that has Description 2 set
        RoutingNo := SubCreateProdOrdWizLibrary.CreateRoutingWithSubcWorkCenterAndDescription2(SubcWorkCenterNo, RoutingLineDescription2);

        // [GIVEN] An item with the BOM and Routing above
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(BOMNo, RoutingNo);

        // [GIVEN] A purchase line with a subcontracting vendor
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchLine, ItemNo);

        // [WHEN] Run the Production Order Creation Wizard
        WizardFinishedSuccessfully := false;
        Commit();
        PurchLine.CreateSubcontractingProductionOrder();
        LibraryVariableStorage.AssertEmpty();

        // [THEN] Wizard completed successfully
        Assert.IsTrue(WizardFinishedSuccessfully, 'Wizard should have finished successfully');

        // [THEN] Production Order was created
        PurchLine.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.");
        Assert.AreNotEqual('', PurchLine."Prod. Order No.", 'Production Order No. should be set on Purchase Line');
        ProdOrder.Get("Production Order Status"::Released, PurchLine."Prod. Order No.");

        // [THEN] Description 2 from the BOM line is preserved on the Prod. Order Component
        ProdOrderComponent.SetRange(Status, ProdOrder.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProdOrder."No.");
        Assert.IsTrue(ProdOrderComponent.FindFirst(), 'Prod. Order Component must exist');
        Assert.AreEqual(
            BOMLineDescription2, ProdOrderComponent."Description 2",
            'Description 2 from the Production BOM Line must be preserved on the Prod. Order Component');

        // [THEN] Description 2 from the Routing line is preserved on the Prod. Order Routing Line
        ProdOrderRoutingLine.SetRange(Status, ProdOrder.Status);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", ProdOrder."No.");
        ProdOrderRoutingLine.SetRange("Work Center No.", SubcWorkCenterNo);
        Assert.IsTrue(ProdOrderRoutingLine.FindFirst(), 'Prod. Order Routing Line must exist for subcontracting work center');
        Assert.AreEqual(
            RoutingLineDescription2, ProdOrderRoutingLine."Description 2",
            'Description 2 from the Routing Line must be preserved on the Prod. Order Routing Line');
    end;

    [Test]
    [HandlerFunctions('LinkPurchaseLineDuringWizard')]
    procedure WizardRejectsPurchaseLineLinkedWhileOpen()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Linking P while the wizard is open cannot create a second production order.
        Initialize();

        // [GIVEN] Purchase line P and an existing production order O.
        PrepareWizardRegression();
        CreateWizardPurchaseLine(SourcePurchaseLine);
        LibraryManufacturing.CreateProductionOrder(
            ExistingProductionOrder, ExistingProductionOrder.Status::Released,
            ExistingProductionOrder."Source Type"::Item, SourcePurchaseLine."No.", SourcePurchaseLine.Quantity);
        LibraryManufacturing.CreateProdOrderLine(
            ExistingProdOrderLine, ExistingProductionOrder.Status, ExistingProductionOrder."No.",
            SourcePurchaseLine."No.", '', SourcePurchaseLine."Location Code", SourcePurchaseLine.Quantity);
        Commit();

        // [WHEN] P is linked to O after opening the wizard and the user finishes.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Completion specifically rejects the existing production link.
        Assert.ExpectedError(SourcePurchaseLine.FieldCaption("Prod. Order No."));
        Assert.ExpectedErrorCode('TestField');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ChangePurchaseQuantityDuringWizard')]
    procedure WizardRejectsQuantityChangedWhileOpen()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A changed quantity on P invalidates the open wizard.
        Initialize();

        // [GIVEN] An ordinary purchase line P.
        PrepareWizardRegression();
        CreateWizardPurchaseLine(SourcePurchaseLine);
        Commit();

        // [WHEN] P's quantity changes while the wizard is open.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Stale quantities cannot be used to create an order.
        VerifyChangedSourceRejected();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ChangePurchaseLocationDuringWizard')]
    procedure WizardRejectsSourceLocationChangedWhileOpen()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A changed source location on P invalidates the open wizard.
        Initialize();

        // [GIVEN] Purchase line P and a different location L.
        PrepareWizardRegression();
        CreateWizardPurchaseLine(SourcePurchaseLine);
        LibraryWarehouse.CreateLocation(ChangedLocation);
        Commit();

        // [WHEN] P's location changes while the wizard is open.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The stale source cannot be used to create an order.
        VerifyChangedSourceRejected();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardRejectsReceivedAndInvoicedPurchaseLineAtEntry()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A genuinely received and invoiced ordinary line P is not a new subcontracting source.
        Initialize();

        // [GIVEN] P is fully received and invoiced; a second open line retains the purchase order.
        PrepareWizardRegression();
        CreatePurchaseLineForPosting(SourcePurchaseLine);
        PostOrdinaryPurchaseLine(SourcePurchaseLine);
        VerifyOrdinaryLineReceivedAndInvoiced(SourcePurchaseLine);
        Commit();

        // [WHEN] The wizard is requested for P.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The historical receipt is rejected even though nothing remains uninvoiced.
        Assert.ExpectedError(SourcePurchaseLine.FieldCaption("Quantity Received"));
        Assert.ExpectedErrorCode('TestField');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('PostPurchaseLineDuringWizard')]
    procedure WizardRejectsLineReceivedAndInvoicedWhileOpen()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Receiving and invoicing P while the wizard is open prevents completion.
        Initialize();

        // [GIVEN] An ordinary purchase line P ready to receive and invoice.
        PrepareWizardRegression();
        CreatePurchaseLineForPosting(SourcePurchaseLine);
        Commit();

        // [WHEN] P is posted after opening the wizard, before finishing.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Completion rejects the posted source rather than linking it to a new order.
        Assert.ExpectedError(SourcePurchaseLine.FieldCaption("Quantity Received"));
        Assert.ExpectedErrorCode('TestField');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardTransferComponentUsesManufacturingLocation()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        ComponentLocation: Record Location;
        PurchaseLine: Record "Purchase Line";
        RoutingLine: array[2] of Record "Routing Line";
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Transfer component C uses manufacturing location M, not purchase location P.
        Initialize();

        // [GIVEN] A transfer component linked to the purchase operation and a distinct manufacturing location M.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::"Transfer to Vendor");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        SetRoutingWorkCenterVendor(RoutingLine[1], PurchaseLine."Buy-from Vendor No.");
        LibraryWarehouse.CreateLocation(ComponentLocation);
        ManufacturingSetup.Get();
        ManufacturingSetup.Validate("Components at Location", ComponentLocation.Code);
        ManufacturingSetup."Subc. Default Comp. Location" := "Components at Location"::Manufacturing;
        ManufacturingSetup.Modify(true);
        Commit();

        // [WHEN] The wizard creates the order.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] C is supplied from M rather than P.
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual(RoutingLine[1]."Operation No.", PurchaseLine."Operation No.", 'The purchase line must select the transfer operation.');
        VerifyReleasedComponentLocation(PurchaseLine."Prod. Order No.", ComponentItemNo[1], ComponentLocation.Code);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardKeepsOtherOperationConsignmentLocation()
    var
        PurchaseLine: Record "Purchase Line";
        RoutingLine: array[2] of Record "Routing Line";
        Vendor: array[2] of Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Components for two subcontractor operations keep their respective vendor locations.
        Initialize();

        // [GIVEN] Operations O1 and O2 use different vendors; P purchases O1.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::"Consignment at Vendor");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        Vendor[1].Get(PurchaseLine."Buy-from Vendor No.");
        SubcontractingMgmtLibrary.CreateSubcontractor(Vendor[2]);
        SetRoutingWorkCenterVendor(RoutingLine[1], Vendor[1]."No.");
        SetRoutingWorkCenterVendor(RoutingLine[2], Vendor[2]."No.");
        Commit();

        // [WHEN] The wizard creates the order.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Each component uses its own operation's vendor, not the purchase vendor globally.
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[1], Vendor[1]."Subc. Location Code");
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[2], Vendor[2]."Subc. Location Code");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('RebuildWizardRouting')]
    procedure WizardReselectsPurchaseOperationAfterBack()
    var
        PurchaseLine: Record "Purchase Line";
        RoutingLine: array[2] of Record "Routing Line";
        PurchaseVendor: Record Vendor;
        WorkCenterVendor: Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Rebuilding the same operation numbers discards the previous exact vendor match.
        Initialize();

        // [GIVEN] Only operation 20 matches the vendor on P.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::"Consignment at Vendor");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        PurchaseVendor.Get(PurchaseLine."Buy-from Vendor No.");
        SubcontractingMgmtLibrary.CreateSubcontractor(WorkCenterVendor);
        SetRoutingWorkCenterVendor(RoutingLine[1], WorkCenterVendor."No.");
        SetRoutingWorkCenterVendor(RoutingLine[2], PurchaseVendor."No.");
        LibraryVariableStorage.Enqueue(RoutingLine[1]."No.");
        Commit();

        // [WHEN] Going back and reusing the first work center on 20 removes the exact match.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The preview switches the purchase vendor to 10 before Finish reselects the operation.
        VerifyPreviewLocations(WorkCenterVendor."Subc. Location Code", PurchaseVendor."Subc. Location Code");
        VerifyPreviewLocations(PurchaseVendor."Subc. Location Code", WorkCenterVendor."Subc. Location Code");
        VerifyRebuiltRouting(PurchaseLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardScopesVendorOverrideWhenWorkCenterIsReused()
    var
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: array[2] of Record "Routing Line";
        PurchaseVendor: Record Vendor;
        WorkCenterVendor: Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reusing a work center for different routing links does not override both vendors.
        Initialize();

        // [GIVEN] O1 and O2 reuse W with different routing links; P's vendor differs from W's vendor.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::"Consignment at Vendor");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        PurchaseVendor.Get(PurchaseLine."Buy-from Vendor No.");
        SubcontractingMgmtLibrary.CreateSubcontractor(WorkCenterVendor);
        SetRoutingWorkCenterVendor(RoutingLine[1], WorkCenterVendor."No.");
        RoutingHeader.Get(RoutingLine[1]."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
        RoutingHeader.Modify(true);
        RoutingLine[2].Get(RoutingLine[2]."Routing No.", RoutingLine[2]."Version Code", RoutingLine[2]."Operation No.");
        RoutingLine[2].Validate("No.", RoutingLine[1]."No.");
        RoutingLine[2].Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        Commit();

        // [WHEN] P selects the first subcontracting operation O1.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Only O1 uses P's vendor; O2 retains W's vendor despite sharing W.
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[1], PurchaseVendor."Subc. Location Code");
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[2], WorkCenterVendor."Subc. Location Code");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure PostWizardComponentChangeUsesPurchaseVendor()
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseVendor: Record Vendor;
        RoutingLine: array[2] of Record "Routing Line";
        WorkCenterVendor: Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Changing supply method after the wizard closes uses the linked purchase vendor.
        Initialize();

        // [GIVEN] P buys from B while both operations use work centers for A.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::Empty);
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        PurchaseVendor.Get(PurchaseLine."Buy-from Vendor No.");
        SubcontractingMgmtLibrary.CreateSubcontractor(WorkCenterVendor);
        SetRoutingWorkCenterVendor(RoutingLine[1], WorkCenterVendor."No.");
        SetRoutingWorkCenterVendor(RoutingLine[2], WorkCenterVendor."No.");
        Commit();
        PurchaseLine.CreateSubcontractingProductionOrder();
        PurchaseLine.Get(PurchaseLine.RecordId());
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[1], PurchaseLine."Location Code");

        // [WHEN] C1 changes from Empty to Consignment after the wizard subscriber has been unbound.
        SetComponentSupplyMethod(PurchaseLine, ComponentItemNo[1], "Component Supply Method"::"Consignment at Vendor");

        // [THEN] C1 uses B's location, not A's location.
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[1], PurchaseVendor."Subc. Location Code");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure PostWizardVendorLookupScopesReusedWorkCenter()
    var
        PurchaseLine: Record "Purchase Line";
        PurchaseVendor: Record Vendor;
        RoutingHeader: Record "Routing Header";
        RoutingLine: array[2] of Record "Routing Line";
        WorkCenterVendor: Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Post-wizard component changes keep the purchase vendor scoped to its exact operation.
        Initialize();

        // [GIVEN] O1 and O2 share W for A, but only O1 is linked to P from B.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::Empty);
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        PurchaseVendor.Get(PurchaseLine."Buy-from Vendor No.");
        SubcontractingMgmtLibrary.CreateSubcontractor(WorkCenterVendor);
        SetRoutingWorkCenterVendor(RoutingLine[1], WorkCenterVendor."No.");
        RoutingHeader.Get(RoutingLine[1]."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
        RoutingHeader.Modify(true);
        RoutingLine[2].Get(RoutingLine[2]."Routing No.", RoutingLine[2]."Version Code", RoutingLine[2]."Operation No.");
        RoutingLine[2].Validate("No.", RoutingLine[1]."No.");
        RoutingLine[2].Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        Commit();
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [WHEN] Both components change from Empty to Consignment after the wizard closes.
        PurchaseLine.Get(PurchaseLine.RecordId());
        SetComponentSupplyMethod(PurchaseLine, ComponentItemNo[1], "Component Supply Method"::"Consignment at Vendor");
        SetComponentSupplyMethod(PurchaseLine, ComponentItemNo[2], "Component Supply Method"::"Consignment at Vendor");

        // [THEN] C1 uses B, while C2 still uses W's vendor A despite sharing W.
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[1], PurchaseVendor."Subc. Location Code");
        VerifyComponentLocation(PurchaseLine, ComponentItemNo[2], WorkCenterVendor."Subc. Location Code");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure InvoicedOperationKeepsPurchaseVendorForConsignment()
    var
        Location: Record Location;
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseVendor: Record Vendor;
        RoutingLine: array[2] of Record "Routing Line";
        WorkCenterVendor: Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The selected operation retains its purchase vendor after full invoicing deletes the order.
        Initialize();

        // [GIVEN] P buys intermediate operation O1 from B; both work centers use A.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::Empty);
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        PurchaseVendor.Get(PurchaseLine."Buy-from Vendor No.");
        SubcontractingMgmtLibrary.CreateSubcontractor(WorkCenterVendor);
        SetRoutingWorkCenterVendor(RoutingLine[1], WorkCenterVendor."No.");
        SetRoutingWorkCenterVendor(RoutingLine[2], WorkCenterVendor."No.");
        Location.Get(PurchaseLine."Location Code");
        LibraryInventory.UpdateInventoryPostingSetup(Location);
        Location.Get(PurchaseVendor."Subc. Location Code");
        LibraryInventory.UpdateInventoryPostingSetup(Location);
        Commit();
        PurchaseLine.CreateSubcontractingProductionOrder();
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual(RoutingLine[1]."Operation No.", PurchaseLine."Operation No.", 'The purchase must be for the intermediate operation.');
        SetManualComponentFlushing(PurchaseLine, ComponentItemNo[1]);
        SetManualComponentFlushing(PurchaseLine, ComponentItemNo[2]);

        // [GIVEN] P has been received and fully invoiced, leaving the production order released.
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeader.Validate("Vendor Invoice No.", PurchaseHeader."No.");
        PurchaseHeader.Modify(true);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        VerifyPurchaseOrderDeleted(PurchaseLine);

        // [WHEN] Both unconsumed components change to consignment without a live purchase line.
        SetComponentSupplyMethod(PurchaseLine, ComponentItemNo[1], "Component Supply Method"::"Consignment at Vendor");
        SetComponentSupplyMethod(PurchaseLine, ComponentItemNo[2], "Component Supply Method"::"Consignment at Vendor");

        // [THEN] Only O1 uses B's location. O2 still uses A's location.
        VerifyReleasedComponentLocation(PurchaseLine."Prod. Order No.", ComponentItemNo[1], PurchaseVendor."Subc. Location Code");
        VerifyReleasedComponentLocation(PurchaseLine."Prod. Order No.", ComponentItemNo[2], WorkCenterVendor."Subc. Location Code");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardPricesRoutingWithPurchaseVendor()
    var
        PurchaseLine: Record "Purchase Line";
        RoutingLine: array[2] of Record "Routing Line";
        StandardTask: Record "Standard Task";
        Vendor: array[2] of Record Vendor;
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The purchase vendor prices both operations but supplies only the selected one.
        Initialize();

        // [GIVEN] Neither work center vendor matches P; O1 is the fallback with different vendor-specific prices.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::"Consignment at Vendor");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        SubcontractingMgmtLibrary.CreateSubcontractor(Vendor[1]);
        SubcontractingMgmtLibrary.CreateSubcontractor(Vendor[2]);
        SetRoutingWorkCenterVendor(RoutingLine[1], Vendor[1]."No.");
        SetRoutingWorkCenterVendor(RoutingLine[2], Vendor[2]."No.");
        LibraryManufacturing.CreateStandardTask(StandardTask);
        SetRoutingStandardTask(RoutingLine[2], StandardTask.Code);
        CreateOperationPrice(ItemNo, RoutingLine[1]."No.", Vendor[1]."No.", '', 11);
        CreateOperationPrice(ItemNo, RoutingLine[1]."No.", PurchaseLine."Buy-from Vendor No.", '', 37);
        CreateOperationPrice(ItemNo, RoutingLine[2]."No.", Vendor[2]."No.", '', 23);
        CreateOperationPrice(ItemNo, RoutingLine[2]."No.", Vendor[2]."No.", StandardTask.Code, 47);
        CreateOperationPrice(ItemNo, RoutingLine[2]."No.", PurchaseLine."Buy-from Vendor No.", StandardTask.Code, 89);
        Commit();

        // [WHEN] The wizard creates the production order.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] O1 uses P's price and O2 uses P's task-specific price without changing its subcontractor.
        VerifyOperationPrice(PurchaseLine, '10', PurchaseLine."Buy-from Vendor No.", Vendor[1]."No.", '', 37);
        VerifyOperationPrice(PurchaseLine, '20', '', Vendor[2]."No.", StandardTask.Code, 89);
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual('10', PurchaseLine."Operation No.", 'The first subcontractor is the fallback purchase operation.');
        Assert.AreEqual(37, PurchaseLine."Direct Unit Cost", 'The purchase line must use its vendor price.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardPreservesRoutingTransferFields()
    var
        PurchaseLine: Record "Purchase Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: array[2] of Record "Routing Line";
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The selected routing's WIP flag and transfer descriptions survive wizard completion.
        Initialize();

        // [GIVEN] O1 transfers WIP and has distinct transfer descriptions.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::Empty);
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        SetRoutingWorkCenterVendor(RoutingLine[1], PurchaseLine."Buy-from Vendor No.");
        RoutingHeader.Get(RoutingLine[1]."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
        RoutingHeader.Modify(true);
        RoutingLine[1].Get(RoutingLine[1]."Routing No.", RoutingLine[1]."Version Code", RoutingLine[1]."Operation No.");
        RoutingLine[1].Validate("Transfer WIP Item", true);
        RoutingLine[1]."Transfer Description" := 'WIP for first operation';
        RoutingLine[1]."Transfer Description 2" := 'Additional transfer detail';
        RoutingLine[1].Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        Commit();

        // [WHEN] The wizard creates the production order.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The production routing retains all three transfer fields.
        VerifyRoutingTransferFields(PurchaseLine, RoutingLine[1]);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardVendorSuppliedLinesDoNotOverwriteExistingLines()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ExistingLine: array[2] of Record "Purchase Line";
        RoutingLine: array[2] of Record "Routing Line";
        ComponentItemNo: array[2] of Code[20];
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Vendor-supplied component insertion preserves purchase lines 10000, 20000 and 30000.
        Initialize();

        // [GIVEN] P has two existing following lines and a vendor-supplied component on its operation.
        PrepareWizardRegression();
        CreateLinkedWizardItem(ItemNo, RoutingLine, ComponentItemNo, "Component Supply Method"::"Vendor-Supplied");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        SetRoutingWorkCenterVendor(RoutingLine[1], PurchaseLine."Buy-from Vendor No.");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        LibraryPurchase.CreatePurchaseLine(
            ExistingLine[1], PurchaseHeader, ExistingLine[1].Type::Item, LibraryInventory.CreateItemNo(), 2);
        LibraryPurchase.CreatePurchaseLine(
            ExistingLine[2], PurchaseHeader, ExistingLine[2].Type::Item, LibraryInventory.CreateItemNo(), 3);
        VerifyExistingLineNumbers(PurchaseLine, ExistingLine);
        Commit();

        // [WHEN] Completing the wizard inserts the vendor-supplied component purchase line.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Existing lines remain unchanged and the new component gets an unused number.
        VerifyExistingPurchaseLine(ExistingLine[1]);
        VerifyExistingPurchaseLine(ExistingLine[2]);
        VerifyVendorSuppliedPurchaseLine(PurchaseLine, ComponentItemNo[1]);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardRejectsMachineCenterOnlyRouting()
    var
        MachineCenter: Record "Machine Center";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A machine operation cannot be used for a subcontracting receipt.
        Initialize();

        // [GIVEN] The only operation is on machine center M.
        PrepareWizardRegression();
        SubCreateProdOrdWizLibrary.CreateAndCalculateNeededWorkCenter(WorkCenter, false);
        LibraryManufacturing.CreateMachineCenterWithCalendar(MachineCenter, WorkCenter."No.", 1);
        CreateSingleOperationPurchaseLine(PurchaseLine, "Capacity Type Routing"::"Machine Center", MachineCenter."No.");
        Commit();

        // [WHEN] The wizard finishes without a subcontracting operation.
        asserterror PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Neither the link nor a released order is saved.
        VerifyInvalidRoutingRejected(PurchaseLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishRegressionWizard')]
    procedure WizardRejectsInternalWorkCenterOnlyRouting()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An internal operation is not a fallback for a subcontracting receipt.
        Initialize();

        // [GIVEN] The only work center W has no subcontractor.
        PrepareWizardRegression();
        SubCreateProdOrdWizLibrary.CreateAndCalculateNeededWorkCenter(WorkCenter, false);
        CreateSingleOperationPurchaseLine(PurchaseLine, "Capacity Type Routing"::"Work Center", WorkCenter."No.");
        Commit();

        // [WHEN] The wizard finishes without a subcontracting operation.
        asserterror PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Neither the link nor a released order is saved.
        VerifyInvalidRoutingRejected(PurchaseLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardDefaultConsignmentWithoutPurchaseLink()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        ProdOrderComponent: Record "Prod. Order Component";
        PurchaseLine: Record "Purchase Line";
        Vendor: Record Vendor;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A default consignment uses the purchase vendor without requiring a routing link.
        Initialize();

        // [GIVEN] Item I has no BOM and the setup has no purchase provision link.
        LibraryVariableStorage.Clear();
        SubSetupLibrary.ConfigureSubManagementForNothingPresentScenario("Prod. Definition Display"::Hide, "Prod. Definition Display"::Hide);
        CreateWizardPurchaseLine(PurchaseLine);
        ManufacturingSetup.Get();
        ManufacturingSetup."Subc. Rtng. Link Purch Prov" := '';
        ManufacturingSetup.Modify(true);
        Commit();

        // [WHEN] The wizard builds the default component.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The component remains unlinked at the purchase vendor's location.
        PurchaseLine.Get(PurchaseLine.RecordId());
        Vendor.Get(PurchaseLine."Buy-from Vendor No.");
        ProdOrderComponent.SetRange(Status, ProdOrderComponent.Status::Released);
        ProdOrderComponent.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        Assert.RecordCount(ProdOrderComponent, 1);
        ProdOrderComponent.FindFirst();
        Assert.AreEqual('', ProdOrderComponent."Routing Link Code", 'The wizard must not invent a routing link.');
        Assert.AreEqual(Vendor."Subc. Location Code", ProdOrderComponent."Location Code", 'Consignment must use the purchase vendor location.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardRejectsReservedPurchaseLineAtEntry()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reserved purchase supply cannot be converted into a subcontracting line.
        Initialize();

        // [GIVEN] Sales order S reserves the entire quantity of purchase line P.
        PrepareWizardRegression();
        CreateWizardPurchaseLine(SourcePurchaseLine);
        ReservePurchaseSupply(SourcePurchaseLine);
        Commit();

        // [WHEN] Conversion is requested.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] P retains its base supply and reservation.
        VerifyReservationRejected();
        SourcePurchaseLine.CalcFields("Reserved Qty. (Base)");
        Assert.AreEqual(SourcePurchaseLine."Quantity (Base)", SourcePurchaseLine."Reserved Qty. (Base)", 'The reservation must remain intact.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('ReservePurchaseLineDuringWizard')]
    procedure WizardRejectsPurchaseReservationAddedWhileOpen()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A new reservation must be detected even if the purchase line version is unchanged.
        Initialize();

        // [GIVEN] Purchase line P is unreserved when the wizard opens.
        PrepareWizardRegression();
        CreateWizardPurchaseLine(SourcePurchaseLine);
        Commit();

        // [WHEN] Sales order S reserves P before Finish.
        asserterror SourcePurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The locked recheck rejects the conversion.
        VerifyReservationRejected();
        LibraryVariableStorage.AssertEmpty();
    end;

#if not CLEAN28
    [Test]
    procedure LegacySubcontractingPreventsWizardConversion()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Direct calls cannot bypass the action's application area in legacy mode.
        Initialize();

        // [GIVEN] An eligible purchase line P and legacy subcontracting enabled.
        PrepareWizardRegression();
        CreateWizardPurchaseLine(PurchaseLine);
        ManufacturingSetup.Get();
#pragma warning disable AL0432
        ManufacturingSetup."Legacy Subcontracting" := true;
#pragma warning restore AL0432
        ManufacturingSetup.Modify();

        // [WHEN] The table procedure is called directly.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The wizard never opens and P remains unlinked.
        VerifyNoConversion(PurchaseLine);
        LibraryVariableStorage.AssertEmpty();
    end;
#endif

    [Test]
    procedure WizardCreatesOrderWithSubcontractingEditPermissions()
    var
        ProductionOrder: Record "Production Order";
        PurchaseLine: Record "Purchase Line";
        ItemNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A subcontracting editor can run the purchase wizard without All Objects.
        Initialize();

        // [GIVEN] Item I has an internal operation followed by a subcontracting operation.
        LibraryVariableStorage.Clear();
        SubSetupLibrary.ConfigureSubManagementForBothPresentScenario("Prod. Definition Display"::Hide, "Prod. Definition Display"::Hide);
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(
            SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines(), SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines());
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        Commit();
        LibraryLowerPermissions.StartLoggingNAVPermissions();
        LibraryLowerPermissions.SetExactPermissionSet('Subcontract. - Edit');
        LibraryLowerPermissions.AddO365Basic();
        LibraryLowerPermissions.AddeRead();
        LibraryLowerPermissions.AddPurchDocsCreate();
        LibraryLowerPermissions.AddPermissionSet('D365PREM MFG, EDIT');

        // [WHEN] The purchase wizard creates a released order under the lowered permissions.
        PurchaseLine.CreateSubcontractingProductionOrder();
        LibraryLowerPermissions.StopLoggingNAVPermissions();

        // [THEN] The purchase line links to the subcontracting operation, not the internal one.
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProductionOrder.Get(ProductionOrder.Status::Released, PurchaseLine."Prod. Order No.");
        Assert.AreEqual(ItemNo, ProductionOrder."Source No.", 'The released order must be for the purchased item.');
        Assert.AreEqual('20', PurchaseLine."Operation No.", 'The wizard must select the subcontracting operation.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardTimeOverheadExcludesSetup()
    var
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Time overhead without setup charges only the run time of the subcontracted operation.
        Initialize();

        // [GIVEN] Operation 20 has run time 8 and overhead 5 per time unit.
        CreateTimeCostPurchaseLine(PurchaseLine, false, 1);

        // [WHEN] The wizard links the purchase to operation 20.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Each unit carries 8 * 5 overhead.
        VerifyWizardOverhead(PurchaseLine, 40, 56);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardTimeOverheadIncludesSetupOnce()
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Setup overhead is spread over the entire purchase quantity.
        Initialize();

        // [GIVEN] Three packs of five pieces. Operation 20 has setup time 15 and run time 8 per lot of two.
        CreateTimeCostPurchaseLine(PurchaseLine, true, 2);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, PurchaseLine."No.", 5);
        PurchaseLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        PurchaseLine.Validate(Quantity, 3);
        PurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine.RecordId());

        // [WHEN] The wizard links the purchase to operation 20.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Each piece takes 15 / 15 + 8 / 2 = 5 time units. A pack costs 5 * 5 * (2 + 5).
        VerifyWizardOverhead(PurchaseLine, 25, 175);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardConvertsFallbackCostToPurchaseUnit()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A cost per piece is converted to the retained purchase unit without a price list.
        Initialize();

        // [GIVEN] Two boxes of ten pieces at a work center cost of 5 per piece.
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);

        // [WHEN] The wizard creates production for twenty pieces.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Each box costs 50 and the purchase amount is 100.
        VerifyBoxPurchaseCost(PurchaseLine, 50, 100);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardKeepsMatchingPurchaseUnitPrice()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] An exact purchase-unit price must not be converted a second time.
        Initialize();

        // [GIVEN] The vendor offers a price of 37 per box of ten pieces.
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);
        CreateBoxPrice(PurchaseLine, WorkCenter, 37);

        // [WHEN] The wizard creates production for two boxes.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The purchase amount uses the box price exactly once.
        VerifyBoxPurchaseCost(PurchaseLine, 37, 74);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardRejectsPriceStartingAfterPurchaseOrderDate()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A price effective today applies to the routing but not to yesterday's purchase.
        Initialize();

        // [GIVEN] Two boxes ordered yesterday at a cost of 5 per piece and a new price of 7 today.
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);
        PurchaseLine."Order Date" := WorkDate() - 1;
        PurchaseLine.Modify(true);
        CreatePurchasePrice(PurchaseLine, WorkCenter, '', WorkDate(), 0, 7);

        // [WHEN] The wizard prices the routing and links the purchase.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The routing uses 7 per piece, but the purchase falls back to 50 per box.
        VerifyOperationPrice(PurchaseLine, '10', PurchaseLine."Buy-from Vendor No.", PurchaseLine."Buy-from Vendor No.", '', 7);
        VerifyBoxPurchaseCost(PurchaseLine, 50, 100);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardDropsPriceBelowMinimumQuantity()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Reducing a linked purchase below the price minimum restores the original operation cost.
        Initialize();

        // [GIVEN] Two boxes qualify for a price of 3 per piece at a minimum of twenty pieces.
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);
        CreatePurchasePrice(PurchaseLine, WorkCenter, '', 0D, 20, 3);
        PurchaseLine.CreateSubcontractingProductionOrder();
        VerifyBoxPurchaseCost(PurchaseLine, 30, 60);
        PurchaseLine.Get(PurchaseLine.RecordId());

        // [WHEN] The buyer reduces the purchase to one box of ten pieces.
        PurchaseLine.Validate(Quantity, 1);

        // [THEN] The old routing price no longer qualifies, so the box costs 10 times 5.
        Assert.AreEqual(50, PurchaseLine."Direct Unit Cost", 'The quantity discount must not survive below the minimum.');
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardConvertsFallbackCostAtPurchaseCurrencyFactor()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Fallback cost uses the purchase currency factor rather than the current exchange rate.
        Initialize();

        // [GIVEN] Two boxes costing 50 LCY each, with a document factor of 2 and a market rate of 3.
        CreateForeignCurrencyBoxPurchase(PurchaseLine, WorkCenter);

        // [WHEN] The wizard links the purchase to production.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] Each box costs 100 in document currency and 50 in LCY.
        VerifyBoxDocumentPrice(PurchaseLine, 100, 200, 50);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardKeepsMatchingForeignCurrencyPrice()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A price already in the document currency is not converted again.
        Initialize();

        // [GIVEN] Vendor V offers 40 per box in the purchase currency.
        CreateForeignCurrencyBoxPurchase(PurchaseLine, WorkCenter);
        CreateBoxPrice(PurchaseLine, WorkCenter, 40);

        // [WHEN] The wizard links the purchase to production.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The price remains 40 per box, equivalent to 20 LCY.
        VerifyBoxDocumentPrice(PurchaseLine, 40, 80, 20);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardIncludesVATInFallbackCost()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] VAT-inclusive purchases include VAT in the fallback price but not in unit cost.
        Initialize();

        // [GIVEN] Two boxes costing 50 each before 20% VAT.
        CreateVATInclusiveBoxPurchase(PurchaseLine, WorkCenter);

        // [WHEN] The wizard links the purchase to production.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The gross box price is 60 and the net cost is 50.
        VerifyBoxDocumentPrice(PurchaseLine, 60, 120, 50);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardIncludesVATInMatchingPrice()
    var
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The wizard adds VAT exactly once to a matching subcontractor price.
        Initialize();

        // [GIVEN] Vendor V offers 40 per box before 20% VAT.
        CreateVATInclusiveBoxPurchase(PurchaseLine, WorkCenter);
        CreateBoxPrice(PurchaseLine, WorkCenter, 40);

        // [WHEN] The wizard links the purchase to production.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The gross box price is 48 and the net cost is 40.
        VerifyBoxDocumentPrice(PurchaseLine, 48, 96, 40);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WizardRejectsPurchaseUnitChange()
    var
        Item: Record Item;
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
        PurchaseUnit: Code[10];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The purchase unit cannot change after conversion to a production operation.
        Initialize();

        // [GIVEN] A purchase for two boxes linked to production of twenty pieces.
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);
        PurchaseUnit := PurchaseLine."Unit of Measure Code";
        PurchaseLine.CreateSubcontractingProductionOrder();
        PurchaseLine.Get(PurchaseLine.RecordId());
        Item.Get(PurchaseLine."No.");
        Commit();

        // [WHEN] The user tries to switch the purchase to pieces.
        asserterror PurchaseLine.Validate("Unit of Measure Code", Item."Base Unit of Measure");

        // [THEN] The original purchase unit and quantities remain unchanged.
        Assert.ExpectedError('You cannot change the purchase unit of measure');
        Assert.ExpectedErrorCode('Dialog');
        VerifyBoxQuantity(PurchaseLine, PurchaseUnit, 2, 20);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WorksheetCalculateAndCarryOutWizardPurchaseInBoxesFlow()
    var
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionLine: Record "Requisition Line";
        RequisitionWkshName: Record "Requisition Wksh. Name";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Worksheet calculation and carry-out both express the additional two pieces as a fifth of a box.
        Initialize();

        // [GIVEN] Production needs 22 pieces and the purchase permits tenths of a box.
        CreateAdditionalBoxDemand(PurchaseLine, 0.1);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);

        // [WHEN] The worksheet calculates the additional demand.
        SubcontractingMgmtLibrary.CalculateSubcontracts(RequisitionWkshName, PurchaseLine."Work Center No.");
        SubcontractingMgmtLibrary.FindRequisitionLineForProdOrder(RequisitionWkshName, PurchaseLine."Prod. Order No.", RequisitionLine);

        // [THEN] The proposed change is for 2.2 boxes on the original line.
        VerifyBoxSuggestion(RequisitionLine, PurchaseLine);

        // [WHEN] The planner carries out the change.
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(RequisitionLine);

        // [THEN] The purchase remains in boxes and does not supply inventory.
        VerifyBoxQuantity(PurchaseLine, PurchaseLine."Unit of Measure Code", 2.2, 22);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure WorksheetRejectsFractionalWholeBoxPurchase()
    var
        PurchaseLine: Record "Purchase Line";
        ReqWkshTemplate: Record "Req. Wksh. Template";
        RequisitionWkshName: Record "Requisition Wksh. Name";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The worksheet cannot silently round demand to whole boxes.
        Initialize();

        // [GIVEN] Production needs 22 pieces but the purchase requires whole boxes of ten.
        CreateAdditionalBoxDemand(PurchaseLine, 1);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, RequisitionWkshName);
        Commit();

        // [WHEN] The worksheet calculates the additional demand.
        asserterror SubcontractingMgmtLibrary.CalculateSubcontracts(RequisitionWkshName, PurchaseLine."Work Center No.");

        // [THEN] The error explains the required increment and the order stays at two boxes.
        Assert.ExpectedError(StrSubstNo(WholeBoxIncrementErr, PurchaseLine."Unit of Measure Code"));
        Assert.ExpectedErrorCode('Dialog');
        VerifyBoxQuantity(PurchaseLine, PurchaseLine."Unit of Measure Code", 2, 22);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure RoutingChangesWizardPurchaseInBoxes()
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Direct creation from a routing updates the existing order in purchase units.
        Initialize();

        // [GIVEN] Production needs 22 pieces and the purchase permits tenths of a box.
        CreateBoxRoutingDemand(PurchaseLine, ProdOrderRoutingLine, 0.1);

        // [WHEN] The user creates the subcontract from the operation.
        SubcPurchaseOrderCreator.CreateSubcontractingPurchaseOrderFromRoutingLine(ProdOrderRoutingLine);

        // [THEN] The original purchase becomes 2.2 boxes without creating inventory supply.
        VerifyBoxQuantity(PurchaseLine, PurchaseLine."Unit of Measure Code", 2.2, 22);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    procedure RoutingRejectsFractionalWholeBoxPurchase()
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        PurchaseLine: Record "Purchase Line";
        SubcPurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Direct creation cannot silently round demand to whole boxes.
        Initialize();

        // [GIVEN] Production needs 22 pieces but the purchase requires whole boxes of ten.
        CreateBoxRoutingDemand(PurchaseLine, ProdOrderRoutingLine, 1);
        Commit();

        // [WHEN] The user creates the subcontract from the operation.
        asserterror SubcPurchaseOrderCreator.CreateSubcontractingPurchaseOrderFromRoutingLine(ProdOrderRoutingLine);

        // [THEN] The error explains the required increment and the order stays at two boxes.
        Assert.ExpectedError(StrSubstNo(WholeBoxIncrementErr, PurchaseLine."Unit of Measure Code"));
        Assert.ExpectedErrorCode('Dialog');
        VerifyBoxQuantity(PurchaseLine, PurchaseLine."Unit of Measure Code", 2, 22);
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishWizardCheckingSubcontractingControls')]
    procedure WizardReplacesCommonDefaultWithVendorCenter()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The vendor work center replaces the common default operation's work center.
        Initialize();

        // [GIVEN] Vendor V has a different work center from the common default and the item has no routing.
        CreatePurchaseWithVendorCenter(PurchaseLine, WorkCenter);
        ManufacturingSetup.Get();
        ManufacturingSetup.TestField("Def. Wiz. Work Center No.");
        Commit();

        // [WHEN] The user finishes without adding an operation.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The purchase links to one generated operation at V's center.
        VerifySubcontractingControls(true);
        VerifyVendorDefaultOperation(PurchaseLine, WorkCenter."No.", ManufacturingSetup."Subc. Rtng. Link Purch Prov");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('FinishWizardCheckingSubcontractingControls')]
    procedure WizardUsesVendorCenterWithoutCommonDefault()
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        PurchaseLine: Record "Purchase Line";
        WorkCenter: Record "Work Center";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A vendor work center is sufficient to generate the purchase operation.
        Initialize();

        // [GIVEN] Vendor V has a work center, but there is no common center or item routing.
        CreatePurchaseWithVendorCenter(PurchaseLine, WorkCenter);
        ManufacturingSetup.Get();
        ManufacturingSetup.Validate("Def. Wiz. Work Center No.", '');
        ManufacturingSetup.Modify(true);
        Commit();

        // [WHEN] The user finishes without adding an operation.
        PurchaseLine.CreateSubcontractingProductionOrder();

        // [THEN] The purchase links to one generated operation at V's center.
        VerifySubcontractingControls(true);
        VerifyVendorDefaultOperation(PurchaseLine, WorkCenter."No.", ManufacturingSetup."Subc. Rtng. Link Purch Prov");
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OpenSalesProductionWizard,SelectSalesProductionWizard,FinishWizardCheckingSubcontractingControls')]
    procedure SalesPlanningWizardExcludesPurchaseEditors()
    var
        Item: Record Item;
        ManufacturingSetup: Record "Manufacturing Setup";
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
        SalesOrderPlanning: Page "Sales Order Planning";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] Sales planning uses the shared wizard without the purchase-only subcontracting controls.
        Initialize();

        // [GIVEN] A sales order for manufactured item I with an existing BOM and routing.
        PrepareWizardRegression();
        ManufacturingSetup.Get();
        ManufacturingSetup.Validate("Always Save Modified Versions", false);
        ManufacturingSetup.Modify(true);
        Item.Get(SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(
            SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines(), SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines()));
        Item.Validate("Replenishment System", Item."Replenishment System"::"Prod. Order");
        Item.Modify(true);
        LibrarySales.CreateSalesOrderWithLocation(SalesHeader, LibrarySales.CreateCustomerNo(), SubCreateProdOrdWizLibrary.CreateLocationCode());
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, Item."No.", 2);
        SalesLine.Validate("Shipment Date", WorkDate());
        SalesLine.Modify(true);
        Commit();

        // [WHEN] Sales Order Planning creates production through the wizard without saving definitions.
        SalesOrderPlanning.SetSalesOrder(SalesHeader."No.");
        SalesOrderPlanning.Run();

        // [THEN] No purchase editors are offered and the released components retain the sales location.
        VerifySubcontractingControls(false);
        VerifySalesWizardComponents(SalesLine);
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Subc. Wiz. General Test");
        LibraryVariableStorage.Clear();
        LibrarySetupStorage.Restore();
        EnqueueWizardNavigation(4);
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Subc. Wiz. General Test");

        SubcontractingMgmtLibrary.Initialize();
        LibraryMfgManagement.Initialize();
        SubSetupLibrary.InitSetupFields();
        LibraryERMCountryData.CreateVATData();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();
        LibrarySetupStorage.Save(Database::"Manufacturing Setup");

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Wiz. General Test");
    end;

    local procedure PrepareWizardRegression()
    begin
        LibraryVariableStorage.Clear();
        SubSetupLibrary.ConfigureSubManagementForNothingPresentScenario("Prod. Definition Display"::Edit, "Prod. Definition Display"::Edit);
        SubSetupLibrary.ConfigureSubManagementForPartiallyPresentScenario("Prod. Definition Display"::Edit, "Prod. Definition Display"::Edit);
        SubSetupLibrary.ConfigureSubManagementForBothPresentScenario("Prod. Definition Display"::Edit, "Prod. Definition Display"::Edit);
    end;

    local procedure CreateAdditionalBoxDemand(var PurchaseLine: Record "Purchase Line"; RoundingPrecision: Decimal)
    var
        ProdOrderLine: Record "Prod. Order Line";
        WorkCenter: Record "Work Center";
    begin
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter, RoundingPrecision);
        PurchaseLine.CreateSubcontractingProductionOrder();
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProdOrderLine.Get(ProdOrderLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.");
        ProdOrderLine.Validate(Quantity, 22);
        ProdOrderLine.Modify(true);
    end;

    local procedure CreateBoxPrice(PurchaseLine: Record "Purchase Line"; WorkCenter: Record "Work Center"; DirectUnitCost: Decimal)
    begin
        CreatePurchasePrice(PurchaseLine, WorkCenter, PurchaseLine."Unit of Measure Code", 0D, 0, DirectUnitCost);
    end;

    local procedure CreatePurchasePrice(PurchaseLine: Record "Purchase Line"; WorkCenter: Record "Work Center"; UnitOfMeasureCode: Code[10]; StartingDate: Date; MinimumQuantity: Decimal; DirectUnitCost: Decimal)
    var
        SubcontractorPrice: Record "Subcontractor Price";
    begin
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenter."No.", PurchaseLine."Buy-from Vendor No.", PurchaseLine."No.", '', '', StartingDate,
            UnitOfMeasureCode, MinimumQuantity, PurchaseLine."Currency Code");
        SubcontractorPrice.Validate("Direct Unit Cost", DirectUnitCost);
        SubcontractorPrice.Modify(true);
    end;

    local procedure CreateBoxPurchaseLine(var PurchaseLine: Record "Purchase Line"; var WorkCenter: Record "Work Center")
    begin
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter, 0);
    end;

    local procedure CreateBoxPurchaseLine(var PurchaseLine: Record "Purchase Line"; var WorkCenter: Record "Work Center"; RoundingPrecision: Decimal)
    var
        ItemUnitOfMeasure: Record "Item Unit of Measure";
    begin
        LibraryVariableStorage.Clear();
        SubSetupLibrary.ConfigureSubManagementForBothPresentScenario("Prod. Definition Display"::Hide, "Prod. Definition Display"::Hide);
        SubCreateProdOrdWizLibrary.CreateAndCalculateNeededWorkCenter(WorkCenter, true);
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Units);
        WorkCenter.Validate("Specific Unit Cost", false);
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Validate("Direct Unit Cost", 5);
        WorkCenter.Modify(true);
        CreateSingleOperationPurchaseLine(PurchaseLine, "Capacity Type Routing"::"Work Center", WorkCenter."No.");
        WorkCenter.Validate("Subcontractor No.", PurchaseLine."Buy-from Vendor No.");
        WorkCenter.Modify(true);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUnitOfMeasure, PurchaseLine."No.", 10);
        ItemUnitOfMeasure.Validate("Qty. Rounding Precision", RoundingPrecision);
        ItemUnitOfMeasure.Modify(true);
        PurchaseLine.Validate("Unit of Measure Code", ItemUnitOfMeasure.Code);
        PurchaseLine.Validate(Quantity, 2);
        PurchaseLine.Validate("Line Discount %", 0);
        PurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine.RecordId());
    end;

    local procedure CreateBoxRoutingDemand(var PurchaseLine: Record "Purchase Line"; var ProdOrderRoutingLine: Record "Prod. Order Routing Line"; RoundingPrecision: Decimal)
    begin
        LibraryMfgManagement.CreateSubcontractingReqWkshNameAndUpdateSetup();
        CreateAdditionalBoxDemand(PurchaseLine, RoundingPrecision);
        ProdOrderRoutingLine.Get(
            ProdOrderRoutingLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Routing Reference No.",
            PurchaseLine."Routing No.", PurchaseLine."Operation No.");
    end;

    local procedure CreateForeignCurrencyBoxPurchase(var PurchaseLine: Record "Purchase Line"; var WorkCenter: Record "Work Center")
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeader."Posting Date" := WorkDate();
        PurchaseHeader."Currency Code" := LibraryERM.CreateCurrencyWithExchangeRate(PurchaseHeader."Posting Date", 3, 3);
        PurchaseHeader."Currency Factor" := 2;
        PurchaseHeader.Modify(true);
        // The first exchange rate is available on the posting date, not on the order date.
        PurchaseLine."Order Date" := PurchaseHeader."Posting Date" - 1;
        PurchaseLine."Currency Code" := PurchaseHeader."Currency Code";
        PurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine.RecordId());
    end;

    local procedure CreatePurchaseWithVendorCenter(var PurchaseLine: Record "Purchase Line"; var WorkCenter: Record "Work Center")
    var
        Vendor: Record Vendor;
    begin
        PrepareWizardRegression();
        CreateWizardPurchaseLine(PurchaseLine);
        SubCreateProdOrdWizLibrary.CreateAndCalculateNeededWorkCenter(WorkCenter, true);
        Vendor.Get(PurchaseLine."Buy-from Vendor No.");
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Modify(true);
        Vendor.Validate("Subc. Work Center No.", WorkCenter."No.");
        Vendor.Modify(true);
    end;

    local procedure CreateVATInclusiveBoxPurchase(var PurchaseLine: Record "Purchase Line"; var WorkCenter: Record "Work Center")
    var
        GenProductPostingGroup: Record "Gen. Product Posting Group";
        PurchaseHeader: Record "Purchase Header";
        VATPostingSetup: Record "VAT Posting Setup";
    begin
        CreateBoxPurchaseLine(PurchaseLine, WorkCenter);
        LibraryERM.CreateVATPostingSetupWithAccounts(VATPostingSetup, VATPostingSetup."VAT Calculation Type"::"Normal VAT", 20);
        LibraryERM.CreateGenProdPostingGroup(GenProductPostingGroup);
        GenProductPostingGroup.Validate("Def. VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        GenProductPostingGroup.Modify(true);
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", GenProductPostingGroup.Code);
        WorkCenter.Validate("Gen. Prod. Posting Group", GenProductPostingGroup.Code);
        WorkCenter.Modify(true);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeader."Prices Including VAT" := true;
        PurchaseHeader."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
        PurchaseHeader.Modify(true);
        PurchaseLine."VAT Bus. Posting Group" := VATPostingSetup."VAT Bus. Posting Group";
        PurchaseLine.Validate("VAT Prod. Posting Group", VATPostingSetup."VAT Prod. Posting Group");
        PurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine.RecordId());
    end;

    local procedure CreateTimeCostPurchaseLine(var PurchaseLine: Record "Purchase Line"; IncludeSetup: Boolean; LotSize: Decimal)
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        WorkCenter: Record "Work Center";
        ItemNo: Code[20];
    begin
        LibraryVariableStorage.Clear();
        SubSetupLibrary.ConfigureSubManagementForBothPresentScenario("Prod. Definition Display"::Hide, "Prod. Definition Display"::Hide);
        ManufacturingSetup.Get();
        ManufacturingSetup.Validate("Cost Incl. Setup", IncludeSetup);
        ManufacturingSetup.Modify(true);
        RoutingHeader.Get(SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines());
        RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
        RoutingHeader.Modify(true);
        RoutingLine.Get(RoutingHeader."No.", '', '20');
        WorkCenter.Get(RoutingLine."Work Center No.");
        WorkCenter.Validate("Specific Unit Cost", false);
        WorkCenter.Validate("Direct Unit Cost", 2);
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 5);
        WorkCenter.Modify(true);
        RoutingLine.Validate("Lot Size", LotSize);
        RoutingLine.Validate("Concurrent Capacities", 1);
        RoutingLine.Validate("Setup Time Unit of Meas. Code", WorkCenter."Unit of Measure Code");
        RoutingLine.Validate("Run Time Unit of Meas. Code", WorkCenter."Unit of Measure Code");
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines(), RoutingLine."Routing No.");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
        PurchaseLine.Validate(Quantity, 3);
        PurchaseLine.Modify(true);
        PurchaseLine.Get(PurchaseLine.RecordId());
    end;

    local procedure CreateSingleOperationPurchaseLine(var PurchaseLine: Record "Purchase Line"; CapacityType: Enum "Capacity Type Routing"; CenterNo: Code[20])
    var
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        ItemNo: Code[20];
    begin
        LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
        LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', CapacityType, CenterNo);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines(), RoutingHeader."No.");
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(PurchaseLine, ItemNo);
    end;

    local procedure CreateWizardPurchaseLine(var PurchaseLine: Record "Purchase Line")
    begin
        SubCreateProdOrdWizLibrary.CreatePurchaseLineWithSubcontractingVendor(
            PurchaseLine, SubCreateProdOrdWizLibrary.CreateItemWithoutBOMAndRouting('', ''));
        PurchaseLine.Get(PurchaseLine.RecordId());
    end;

    local procedure CreatePurchaseLineForPosting(var PurchaseLine: Record "Purchase Line")
    var
        Location: Record Location;
        PurchaseHeader: Record "Purchase Header";
        RemainingLine: Record "Purchase Line";
    begin
        CreateWizardPurchaseLine(PurchaseLine);
        PurchaseLine.Validate(Quantity, 2);
        PurchaseLine.Modify(true);
        Location.Get(PurchaseLine."Location Code");
        LibraryInventory.UpdateInventoryPostingSetup(Location);
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(
            PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        PurchaseHeader.Validate("Vendor Invoice No.", PurchaseHeader."No.");
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLine(
            RemainingLine, PurchaseHeader, RemainingLine.Type::Item, PurchaseLine."No.", 1);
        RemainingLine.Validate("Qty. to Receive", 0);
        RemainingLine.Validate("Qty. to Invoice", 0);
        RemainingLine.Modify(true);
    end;

    local procedure CreateLinkedWizardItem(var ItemNo: Code[20]; var RoutingLine: array[2] of Record "Routing Line"; var ComponentItemNo: array[2] of Code[20]; SupplyMethod: Enum "Component Supply Method")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
        ProductionBOMHeader: Record "Production BOM Header";
        ProductionBOMLine: Record "Production BOM Line";
        RoutingHeader: Record "Routing Header";
        RoutingLink: Record "Routing Link";
        BOMNo: Code[20];
        RoutingNo: Code[20];
    begin
        BOMNo := SubCreateProdOrdWizLibrary.CreateBOMWithTwoLines();
        RoutingNo := SubCreateProdOrdWizLibrary.CreateRoutingWithTwoLines();
        ManufacturingSetup.Get();
        LibraryManufacturing.CreateRoutingLink(RoutingLink);
        RoutingHeader.Get(RoutingNo);
        RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
        RoutingHeader.Modify(true);
        RoutingLine[1].Get(RoutingNo, '', '10');
        RoutingLine[1].Validate("Routing Link Code", ManufacturingSetup."Subc. Rtng. Link Purch Prov");
        RoutingLine[1].Modify(true);
        RoutingLine[2].Get(RoutingNo, '', '20');
        RoutingLine[2].Validate("Routing Link Code", RoutingLink.Code);
        RoutingLine[2].Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        ProductionBOMHeader.Get(BOMNo);
        ProductionBOMHeader.Validate(Status, ProductionBOMHeader.Status::"Under Development");
        ProductionBOMHeader.Modify(true);
        ProductionBOMLine.SetRange("Production BOM No.", BOMNo);
        ProductionBOMLine.FindFirst();
        ProductionBOMLine.Validate("Routing Link Code", RoutingLine[1]."Routing Link Code");
        ProductionBOMLine."Component Supply Method" := SupplyMethod;
        ProductionBOMLine.Modify(true);
        ComponentItemNo[1] := ProductionBOMLine."No.";
        ProductionBOMLine.Next();
        ProductionBOMLine.Validate("Routing Link Code", RoutingLine[2]."Routing Link Code");
        ProductionBOMLine."Component Supply Method" := SupplyMethod;
        ProductionBOMLine.Modify(true);
        ComponentItemNo[2] := ProductionBOMLine."No.";
        ProductionBOMHeader.Validate(Status, ProductionBOMHeader.Status::Certified);
        ProductionBOMHeader.Modify(true);
        ItemNo := SubCreateProdOrdWizLibrary.CreateItemWithBOMAndRouting(BOMNo, RoutingNo);
    end;

    local procedure CreateOperationPrice(ItemNo: Code[20]; WorkCenterNo: Code[20]; VendorNo: Code[20]; StandardTaskCode: Code[10]; DirectUnitCost: Decimal)
    var
        Item: Record Item;
        SubcontractorPrice: Record "Subcontractor Price";
        WorkCenter: Record "Work Center";
    begin
        Item.Get(ItemNo);
        WorkCenter.Get(WorkCenterNo);
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Units);
        WorkCenter.Modify(true);
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            SubcontractorPrice, WorkCenterNo, VendorNo, ItemNo, StandardTaskCode, '', 0D, Item."Base Unit of Measure", 0, '');
        SubcontractorPrice.Validate("Direct Unit Cost", DirectUnitCost);
        SubcontractorPrice.Modify(true);
    end;

    local procedure PostOrdinaryPurchaseLine(var PurchaseLine: Record "Purchase Line")
    var
        PurchaseHeader: Record "Purchase Header";
    begin
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);
        PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        LibraryPurchase.ReopenPurchaseDocument(PurchaseHeader);
        PurchaseLine.Get(PurchaseLine.RecordId());
    end;

    local procedure FindReleasedComponent(var ProdOrderComponent: Record "Prod. Order Component"; PurchaseLine: Record "Purchase Line"; ComponentItemNo: Code[20])
    begin
        ProdOrderComponent.SetRange(Status, ProdOrderComponent.Status::Released);
        ProdOrderComponent.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        ProdOrderComponent.SetRange("Item No.", ComponentItemNo);
        Assert.RecordCount(ProdOrderComponent, 1);
        ProdOrderComponent.FindFirst();
    end;

    local procedure SetComponentSupplyMethod(PurchaseLine: Record "Purchase Line"; ComponentItemNo: Code[20]; SupplyMethod: Enum "Component Supply Method")
    var
        ProdOrderComponent: Record "Prod. Order Component";
    begin
        FindReleasedComponent(ProdOrderComponent, PurchaseLine, ComponentItemNo);
        Assert.AreEqual("Component Supply Method"::Empty, ProdOrderComponent."Component Supply Method", 'The regression must start from Empty.');
        ProdOrderComponent.Validate("Component Supply Method", SupplyMethod);
        ProdOrderComponent.Modify(true);
    end;

    local procedure SetManualComponentFlushing(PurchaseLine: Record "Purchase Line"; ComponentItemNo: Code[20])
    var
        ProdOrderComponent: Record "Prod. Order Component";
    begin
        FindReleasedComponent(ProdOrderComponent, PurchaseLine, ComponentItemNo);
        ProdOrderComponent.Validate("Flushing Method", "Flushing Method"::Manual);
        ProdOrderComponent.Modify(true);
    end;

    local procedure SetRoutingStandardTask(var RoutingLine: Record "Routing Line"; StandardTaskCode: Code[10])
    var
        RoutingHeader: Record "Routing Header";
    begin
        RoutingHeader.Get(RoutingLine."Routing No.");
        RoutingHeader.Validate(Status, RoutingHeader.Status::"Under Development");
        RoutingHeader.Modify(true);
        RoutingLine.Get(RoutingLine."Routing No.", RoutingLine."Version Code", RoutingLine."Operation No.");
        RoutingLine.Validate("Standard Task Code", StandardTaskCode);
        RoutingLine.Modify(true);
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
    end;

    local procedure SetRoutingWorkCenterVendor(RoutingLine: Record "Routing Line"; VendorNo: Code[20])
    var
        WorkCenter: Record "Work Center";
    begin
        WorkCenter.Get(RoutingLine."No.");
        WorkCenter.Validate("Subcontractor No.", VendorNo);
        WorkCenter.Modify(true);
    end;

    local procedure ReservePurchaseSupply(PurchaseLine: Record "Purchase Line")
    var
        SalesHeader: Record "Sales Header";
        SalesLine: Record "Sales Line";
    begin
        LibrarySales.CreateSalesOrderWithLocation(SalesHeader, LibrarySales.CreateCustomerNo(), PurchaseLine."Location Code");
        LibrarySales.CreateSalesLine(SalesLine, SalesHeader, SalesLine.Type::Item, PurchaseLine."No.", PurchaseLine.Quantity);
        SalesLine.Validate("Shipment Date", CalcDate('<1W>', PurchaseLine."Expected Receipt Date"));
        SalesLine.Modify(true);
        LibrarySales.AutoReserveSalesLine(SalesLine);
    end;

    local procedure VerifyBoxDocumentPrice(PurchaseLine: Record "Purchase Line"; ExpectedCost: Decimal; ExpectedAmount: Decimal; ExpectedCostLCY: Decimal)
    begin
        VerifyBoxPurchaseCost(PurchaseLine, ExpectedCost, ExpectedAmount);
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual(ExpectedCostLCY, PurchaseLine."Unit Cost (LCY)", 'Unit cost must exclude VAT and be in local currency.');
    end;

    local procedure VerifyBoxPurchaseCost(PurchaseLine: Record "Purchase Line"; ExpectedCost: Decimal; ExpectedAmount: Decimal)
    var
        ProductionOrder: Record "Production Order";
        PurchaseUnit: Code[10];
    begin
        PurchaseUnit := PurchaseLine."Unit of Measure Code";
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProductionOrder.Get(ProductionOrder.Status::Released, PurchaseLine."Prod. Order No.");
        Assert.AreEqual(20, ProductionOrder.Quantity, 'Production must be in pieces.');
        Assert.AreEqual(PurchaseUnit, PurchaseLine."Unit of Measure Code", 'The purchase unit must remain boxes.');
        Assert.AreEqual(2, PurchaseLine.Quantity, 'The order must retain two boxes.');
        Assert.AreEqual(0, PurchaseLine."Quantity (Base)", 'The linked line must not provide item supply.');
        Assert.AreEqual(ExpectedCost, PurchaseLine."Direct Unit Cost", 'The direct cost must be per box.');
        Assert.AreEqual(ExpectedAmount, PurchaseLine."Line Amount", 'The line amount must be for two boxes.');
    end;

    local procedure VerifyBoxQuantity(PurchaseLine: Record "Purchase Line"; PurchaseUnit: Code[10]; ExpectedBoxes: Decimal; ExpectedPieces: Decimal)
    var
        ProdOrderLine: Record "Prod. Order Line";
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProdOrderLine.Get(ProdOrderLine.Status::Released, PurchaseLine."Prod. Order No.", PurchaseLine."Prod. Order Line No.");
        Assert.AreEqual(PurchaseUnit, PurchaseLine."Unit of Measure Code", 'The purchase unit must remain boxes.');
        Assert.AreEqual(ExpectedBoxes, PurchaseLine.Quantity, 'Incorrect number of boxes on the original purchase line.');
        Assert.AreEqual(0, PurchaseLine."Quantity (Base)", 'The linked line must not supply inventory.');
        Assert.AreEqual(ExpectedPieces, ProdOrderLine."Quantity (Base)", 'Production demand must remain in pieces.');
    end;

    local procedure VerifyBoxSuggestion(RequisitionLine: Record "Requisition Line"; PurchaseLine: Record "Purchase Line")
    begin
        Assert.AreEqual(PurchaseLine."Document No.", RequisitionLine."Ref. Order No.", 'The worksheet must change the original purchase.');
        Assert.AreEqual(PurchaseLine."Line No.", RequisitionLine."Ref. Line No.", 'The worksheet must change the original line.');
        Assert.AreEqual(PurchaseLine."Unit of Measure Code", RequisitionLine."Unit of Measure Code", 'The suggestion must be in boxes.');
        Assert.AreEqual(2.2, RequisitionLine.Quantity, 'Two additional pieces require a fifth of a box.');
        Assert.AreEqual(50, RequisitionLine."Direct Unit Cost", 'The suggested cost must be per box, not per piece.');
        Assert.AreEqual(0, RequisitionLine."Quantity (Base)", 'The suggestion must not supply inventory.');
    end;

    local procedure VerifySalesWizardComponents(SalesLine: Record "Sales Line")
    var
        ProdOrderComponent: Record "Prod. Order Component";
        ProdOrderLine: Record "Prod. Order Line";
    begin
        ProdOrderLine.SetRange(Status, ProdOrderLine.Status::Released);
        ProdOrderLine.SetRange("Item No.", SalesLine."No.");
        ProdOrderLine.FindFirst();
        ProdOrderComponent.SetRange(Status, ProdOrderLine.Status);
        ProdOrderComponent.SetRange("Prod. Order No.", ProdOrderLine."Prod. Order No.");
        ProdOrderComponent.SetRange("Prod. Order Line No.", ProdOrderLine."Line No.");
        Assert.RecordCount(ProdOrderComponent, 2);
        ProdOrderComponent.FindSet();
        repeat
            Assert.AreEqual(SalesLine."Location Code", ProdOrderComponent."Location Code", 'Sales must retain its component location.');
        until ProdOrderComponent.Next() = 0;
    end;

    local procedure VerifySubcontractingControls(ExpectedVisible: Boolean)
    begin
        Assert.AreEqual(ExpectedVisible, LibraryVariableStorage.DequeueBoolean(), 'Unexpected BOM supply method visibility.');
        Assert.AreEqual(ExpectedVisible, LibraryVariableStorage.DequeueBoolean(), 'Unexpected component supply method visibility.');
        Assert.AreEqual(ExpectedVisible, LibraryVariableStorage.DequeueBoolean(), 'Unexpected operation vendor visibility.');
    end;

    local procedure VerifyVendorDefaultOperation(PurchaseLine: Record "Purchase Line"; WorkCenterNo: Code[20]; RoutingLinkCode: Code[10])
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProdOrderRoutingLine.SetRange(Status, ProdOrderRoutingLine.Status::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        Assert.RecordCount(ProdOrderRoutingLine, 1);
        ProdOrderRoutingLine.FindFirst();
        Assert.AreEqual(WorkCenterNo, PurchaseLine."Work Center No.", 'The purchase must use the vendor default.');
        Assert.AreEqual(WorkCenterNo, ProdOrderRoutingLine."Work Center No.", 'The operation must use the vendor default.');
        Assert.AreEqual(RoutingLinkCode, ProdOrderRoutingLine."Routing Link Code", 'The generated operation must use the purchase link.');
    end;

    local procedure VerifyWizardOverhead(PurchaseLine: Record "Purchase Line"; ExpectedRate: Decimal; ExpectedUnitCost: Decimal)
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual('20', PurchaseLine."Operation No.", 'The purchase must link to the subcontracted operation.');
        Assert.AreEqual(ExpectedRate, PurchaseLine."Overhead Rate", 'Overhead must be per base unit.');
        Assert.AreEqual(ExpectedUnitCost, PurchaseLine."Unit Cost (LCY)", 'Unit cost must include overhead once per purchased unit.');
    end;

    local procedure VerifyInvalidRoutingRejected(PurchaseLine: Record "Purchase Line")
    begin
        Assert.ExpectedError('The routing must include a work center with a subcontractor.');
        Assert.ExpectedErrorCode('Dialog');
        VerifyNoConversion(PurchaseLine);
    end;

    local procedure VerifyNoConversion(PurchaseLine: Record "Purchase Line")
    var
        ProductionOrder: Record "Production Order";
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual('', PurchaseLine."Prod. Order No.", 'The purchase line must remain unlinked.');
        Assert.AreEqual(PurchaseLine.Quantity, PurchaseLine."Outstanding Qty. (Base)", 'The original base supply must remain available.');
        ProductionOrder.SetRange(Status, ProductionOrder.Status::Released);
        ProductionOrder.SetRange("Source No.", PurchaseLine."No.");
        Assert.RecordIsEmpty(ProductionOrder);
    end;

    local procedure VerifyPreviewLocations(FirstLocation: Code[10]; SecondLocation: Code[10])
    begin
        Assert.AreEqual(FirstLocation, LibraryVariableStorage.DequeueText(), 'Unexpected preview location for operation 10.');
        Assert.AreEqual(SecondLocation, LibraryVariableStorage.DequeueText(), 'Unexpected preview location for operation 20.');
    end;

    local procedure VerifyRebuiltRouting(PurchaseLine: Record "Purchase Line")
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        Assert.AreEqual('10', PurchaseLine."Operation No.", 'The purchase line must select the first subcontractor.');
        ProdOrderRoutingLine.SetRange(Status, ProdOrderRoutingLine.Status::Released);
        ProdOrderRoutingLine.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        ProdOrderRoutingLine.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        ProdOrderRoutingLine.SetRange("Routing No.", PurchaseLine."Routing No.");
        Assert.RecordCount(ProdOrderRoutingLine, 2);
        ProdOrderRoutingLine.FindSet();
        Assert.AreEqual('10', ProdOrderRoutingLine."Operation No.", 'The first operation number must be reused.');
        Assert.AreEqual(PurchaseLine."Buy-from Vendor No.", ProdOrderRoutingLine."Subc. Subcontractor No.", 'The fallback must carry the purchase vendor.');
        ProdOrderRoutingLine.Next();
        Assert.AreEqual('20', ProdOrderRoutingLine."Operation No.", 'The second operation number must be reused.');
        Assert.AreEqual('', ProdOrderRoutingLine."Subc. Subcontractor No.", 'The old match must not retain the purchase vendor.');
    end;

    local procedure VerifyReservationRejected()
    begin
        Assert.ExpectedError('The purchase line has reservation or tracking entries.');
        Assert.ExpectedErrorCode('Dialog');
        VerifyNoConversion(SourcePurchaseLine);
    end;

    local procedure VerifyChangedSourceRejected()
    begin
        Assert.ExpectedError('The purchase line has changed while the production definition wizard was open.');
        Assert.ExpectedErrorCode('Dialog');
    end;

    local procedure VerifyComponentLocation(PurchaseLine: Record "Purchase Line"; ComponentItemNo: Code[20]; LocationCode: Code[10])
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        VerifyReleasedComponentLocation(PurchaseLine."Prod. Order No.", ComponentItemNo, LocationCode);
    end;

    local procedure VerifyPurchaseOrderDeleted(PurchaseLine: Record "Purchase Line")
    var
        PurchaseHeader: Record "Purchase Header";
        PostedOrderLine: Record "Purchase Line";
    begin
        Assert.IsFalse(PurchaseHeader.Get(PurchaseLine."Document Type", PurchaseLine."Document No."), 'The invoiced purchase order must be deleted.');
        Assert.IsFalse(PostedOrderLine.Get(PurchaseLine.RecordId()), 'The linked purchase line must no longer exist.');
    end;

    local procedure VerifyReleasedComponentLocation(ProdOrderNo: Code[20]; ComponentItemNo: Code[20]; LocationCode: Code[10])
    var
        ProdOrderComponent: Record "Prod. Order Component";
    begin
        ProdOrderComponent.SetRange(Status, ProdOrderComponent.Status::Released);
        ProdOrderComponent.SetRange("Prod. Order No.", ProdOrderNo);
        ProdOrderComponent.SetRange("Item No.", ComponentItemNo);
        Assert.RecordCount(ProdOrderComponent, 1);
        ProdOrderComponent.FindFirst();
        Assert.AreEqual(LocationCode, ProdOrderComponent."Location Code", 'The component must use the location for its own supply source.');
    end;

    local procedure VerifyExistingLineNumbers(PurchaseLine: Record "Purchase Line"; ExistingLine: array[2] of Record "Purchase Line")
    begin
        Assert.AreEqual(10000, PurchaseLine."Line No.", 'The source line must precede the occupied line numbers.');
        Assert.AreEqual(20000, ExistingLine[1]."Line No.", 'The first following number must be occupied.');
        Assert.AreEqual(30000, ExistingLine[2]."Line No.", 'The second following number must be occupied.');
    end;

    local procedure VerifyExistingPurchaseLine(ExpectedLine: Record "Purchase Line")
    var
        ActualLine: Record "Purchase Line";
    begin
        ActualLine.Get(ExpectedLine.RecordId());
        Assert.AreEqual(ExpectedLine.SystemId, ActualLine.SystemId, 'The existing line must not be replaced.');
        Assert.AreEqual(ExpectedLine."No.", ActualLine."No.", 'The existing item must be retained.');
        Assert.AreEqual(ExpectedLine.Quantity, ActualLine.Quantity, 'The existing quantity must be retained.');
        Assert.AreEqual(ExpectedLine."Direct Unit Cost", ActualLine."Direct Unit Cost", 'The existing cost must be retained.');
        Assert.AreEqual('', ActualLine."Prod. Order No.", 'An unrelated existing line must not be linked to production.');
    end;

    local procedure VerifyOperationPrice(PurchaseLine: Record "Purchase Line"; OperationNo: Code[10]; VendorOverride: Code[20]; WorkCenterVendorNo: Code[20]; StandardTaskCode: Code[10]; DirectUnitCost: Decimal)
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProdOrderRoutingLine.Get(
            ProdOrderRoutingLine.Status::Released, PurchaseLine."Prod. Order No.",
            PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", OperationNo);
        WorkCenter.Get(ProdOrderRoutingLine."Work Center No.");
        Assert.AreEqual(WorkCenterVendorNo, WorkCenter."Subcontractor No.", 'Wizard pricing must not change the work center vendor.');
        Assert.AreEqual(PurchaseLine."Buy-from Vendor No.", ProdOrderRoutingLine."Vendor No. Subc. Price", 'All operations must use the purchase vendor for pricing.');
        Assert.AreEqual(VendorOverride, ProdOrderRoutingLine."Subc. Subcontractor No.", 'The operation vendor must match the purchase selection.');
        Assert.AreEqual(StandardTaskCode, ProdOrderRoutingLine."Standard Task Code", 'The standard task must survive before operation repricing.');
        Assert.AreEqual(DirectUnitCost, ProdOrderRoutingLine."Direct Unit Cost", 'The operation must use the purchase vendor price.');
    end;

    local procedure VerifyOrdinaryLineReceivedAndInvoiced(PurchaseLine: Record "Purchase Line")
    begin
        Assert.AreEqual('', PurchaseLine."Prod. Order No.", 'The posted source must be an ordinary purchase line.');
        Assert.AreEqual(PurchaseLine.Quantity, PurchaseLine."Quantity Received", 'The source must actually have been received.');
        Assert.AreEqual(PurchaseLine.Quantity, PurchaseLine."Quantity Invoiced", 'The source must actually have been invoiced.');
        Assert.AreEqual(0, PurchaseLine."Qty. Rcd. Not Invoiced", 'The old uninvoiced-quantity guard must not reject the fixture.');
    end;

    local procedure VerifyRoutingTransferFields(PurchaseLine: Record "Purchase Line"; RoutingLine: Record "Routing Line")
    var
        ProdOrderRoutingLine: Record "Prod. Order Routing Line";
    begin
        PurchaseLine.Get(PurchaseLine.RecordId());
        ProdOrderRoutingLine.Get(
            ProdOrderRoutingLine.Status::Released, PurchaseLine."Prod. Order No.",
            PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", RoutingLine."Operation No.");
        Assert.IsTrue(ProdOrderRoutingLine."Transfer WIP Item", 'The enabled WIP flag must survive the wizard.');
        Assert.AreEqual(RoutingLine."Transfer Description", ProdOrderRoutingLine."Transfer Description", 'Transfer Description must survive the wizard.');
        Assert.AreEqual(RoutingLine."Transfer Description 2", ProdOrderRoutingLine."Transfer Description 2", 'Transfer Description 2 must survive the wizard.');
    end;

    local procedure VerifyVendorSuppliedPurchaseLine(PurchaseLine: Record "Purchase Line"; ComponentItemNo: Code[20])
    var
        ComponentPurchaseLine: Record "Purchase Line";
    begin
        ComponentPurchaseLine.SetRange("Document Type", PurchaseLine."Document Type");
        ComponentPurchaseLine.SetRange("Document No.", PurchaseLine."Document No.");
        ComponentPurchaseLine.SetRange(Type, ComponentPurchaseLine.Type::Item);
        ComponentPurchaseLine.SetRange("No.", ComponentItemNo);
        Assert.RecordCount(ComponentPurchaseLine, 1);
        ComponentPurchaseLine.FindFirst();
        Assert.IsTrue(ComponentPurchaseLine."Line No." > 30000, 'The inserted component must use an unused line number.');
        Assert.AreEqual(PurchaseLine."Buy-from Vendor No.", ComponentPurchaseLine."Buy-from Vendor No.", 'The component must retain the purchase vendor.');
    end;

    local procedure EnqueueWizardNavigation(NextCount: Integer)
    var
        Index: Integer;
    begin
        for Index := 1 to NextCount do
            LibraryVariableStorage.Enqueue('Next');
        LibraryVariableStorage.Enqueue('Finish');
    end;

    local procedure CapturePreviewLocations(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    begin
        ProductionDefinitionWizard.ComponentsPart.First();
        LibraryVariableStorage.Enqueue(ProductionDefinitionWizard.ComponentsPart."Location Code".Value);
        ProductionDefinitionWizard.ComponentsPart.Next();
        LibraryVariableStorage.Enqueue(ProductionDefinitionWizard.ComponentsPart."Location Code".Value);
    end;

    local procedure FinishWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    begin
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionFinish.Invoke();
    end;

    [ModalPageHandler]
    procedure FinishWizardCheckingSubcontractingControls(var Wizard: TestPage "Production Definition Wizard")
    begin
        Wizard.ActionNext.Invoke();
        LibraryVariableStorage.Enqueue(Wizard.BOMLinesPart.SubcComponentSupplyMethod.Visible());
        Wizard.ActionNext.Invoke();
        Wizard.ActionNext.Invoke();
        LibraryVariableStorage.Enqueue(Wizard.ComponentsPart.SubcComponentSupplyMethod.Visible());
        Wizard.ActionNext.Invoke();
        LibraryVariableStorage.Enqueue(Wizard.ProdOrderRoutingPart.SubcVendorNoSubcPrice.Visible());
        Wizard.ActionFinish.Invoke();
    end;

    [PageHandler]
    procedure OpenSalesProductionWizard(var SalesOrderPlanning: TestPage "Sales Order Planning")
    begin
        SalesOrderPlanning."&Create Prod. Order".Invoke();
    end;

    [ModalPageHandler]
    procedure SelectSalesProductionWizard(var CreateOrderFromSales: TestPage "Create Order From Sales")
    begin
        CreateOrderFromSales.Status.SetValue("Production Order Status"::Released);
        CreateOrderFromSales.OrderType.SetValue("Create Production Order Type"::ItemOrder);
        CreateOrderFromSales.UseProductDefinitionWizard.SetValue(true);
        CreateOrderFromSales.Yes().Invoke();
    end;

    [ModalPageHandler]
    procedure FinishRegressionWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    begin
        FinishWizard(ProductionDefinitionWizard);
    end;

    [ModalPageHandler]
    procedure RebuildWizardRouting(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    begin
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionNext.Invoke();
        CapturePreviewLocations(ProductionDefinitionWizard);
        ProductionDefinitionWizard.ActionBack.Invoke();
        ProductionDefinitionWizard.CreateRoutingVersionField.SetValue(true);
        ProductionDefinitionWizard.RoutingLinesPart.First();
        ProductionDefinitionWizard.RoutingLinesPart.Next();
        ProductionDefinitionWizard.RoutingLinesPart."No.".SetValue(LibraryVariableStorage.DequeueText());
        ProductionDefinitionWizard.ActionNext.Invoke();
        CapturePreviewLocations(ProductionDefinitionWizard);
        ProductionDefinitionWizard.ActionNext.Invoke();
        ProductionDefinitionWizard.ActionFinish.Invoke();
    end;

    [ModalPageHandler]
    procedure ReservePurchaseLineDuringWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    begin
        ReservePurchaseSupply(SourcePurchaseLine);
        FinishWizard(ProductionDefinitionWizard);
    end;

    [ModalPageHandler]
    procedure LinkPurchaseLineDuringWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Get(SourcePurchaseLine.RecordId());
        PurchaseLine."Prod. Order No." := ExistingProductionOrder."No.";
        PurchaseLine."Prod. Order Line No." := ExistingProdOrderLine."Line No.";
        PurchaseLine.Modify();
        FinishWizard(ProductionDefinitionWizard);
    end;

    [ModalPageHandler]
    procedure ChangePurchaseQuantityDuringWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Get(SourcePurchaseLine.RecordId());
        PurchaseLine.Validate(Quantity, PurchaseLine.Quantity + 1);
        PurchaseLine.Modify(true);
        FinishWizard(ProductionDefinitionWizard);
    end;

    [ModalPageHandler]
    procedure ChangePurchaseLocationDuringWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Get(SourcePurchaseLine.RecordId());
        PurchaseLine.Validate("Location Code", ChangedLocation.Code);
        PurchaseLine.Modify(true);
        FinishWizard(ProductionDefinitionWizard);
    end;

    [ModalPageHandler]
    procedure PostPurchaseLineDuringWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        PurchaseLine.Get(SourcePurchaseLine.RecordId());
        PostOrdinaryPurchaseLine(PurchaseLine);
        FinishWizard(ProductionDefinitionWizard);
    end;

    [ModalPageHandler]
    procedure HandleProductionDefinitionWizard(var ProductionDefinitionWizard: TestPage "Production Definition Wizard")
    begin
        // [SCENARIO] Handle the Production Order Creation Wizard for all scenarios
        // The wizard should navigate through all steps and finish successfully

        // Simply navigate through the wizard by clicking Next until Finish is available
        // This handler works for both NothingPresent and BothPresent scenarios

        // Click Next to proceed through the wizard steps
        while ProductionDefinitionWizard.ActionNext.Enabled() do begin
            Assert.AreEqual('Next', LibraryVariableStorage.DequeueText(), 'Unexpected wizard navigation action');
            ProductionDefinitionWizard.ActionNext.Invoke();
        end;

        // Click Finish to complete the wizard
        if ProductionDefinitionWizard.ActionFinish.Enabled() then begin
            Assert.AreEqual('Finish', LibraryVariableStorage.DequeueText(), 'Unexpected wizard finish action');
            ProductionDefinitionWizard.ActionFinish.Invoke();
            WizardFinishedSuccessfully := true;
        end;
    end;

}