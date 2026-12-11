// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Wizard;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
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
        Assert: Codeunit Assert;
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        SubCreateProdOrdWizLibrary: Codeunit "Subc. CreateProdOrdWizLibrary";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        ProdOrderCheckLib: Codeunit "Subc. ProdOrderCheckLib";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        IsInitialized: Boolean;
        WizardFinishedSuccessfully: Boolean;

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
        ProdOrder: Record "Production Order";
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

        // [THEN] The wizard reports the vendor block and creates no production order.
        Assert.ExpectedError(StrSubstNo(VendorBlockedErr, Vendor."No.", Vendor.Blocked));
        ProdOrder.SetRange("Source No.", ItemNo);
        Assert.IsTrue(ProdOrder.IsEmpty(), 'No production order should be created for a blocked vendor');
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
        LibraryPurchase: Codeunit "Library - Purchase";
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

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Subc. Wiz. General Test");
    end;

    local procedure EnqueueWizardNavigation(NextCount: Integer)
    var
        Index: Integer;
    begin
        for Index := 1 to NextCount do
            LibraryVariableStorage.Enqueue('Next');
        LibraryVariableStorage.Enqueue('Finish');
    end;
}