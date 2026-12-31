// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;

codeunit 149915 "Subc. Worksheet Vendor Test"
{
    Subtype = Test;
    TestPermissions = Disabled;
    TestType = IntegrationTest;

    trigger OnRun()
    begin
        // [FEATURE] Subcontracting Management
        Clear(Fixture);
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure AcceptedVendorRejectsConflictingConsignment()
    var
        Component: Record "Prod. Order Component";
        BeforeComponent: Record "Prod. Order Component";
        OrdinaryComponent: Record "Prod. Order Component";
        BeforeOrdinaryComponent: Record "Prod. Order Component";
        OtherComponent: Record "Prod. Order Component";
        BeforeOtherComponent: Record "Prod. Order Component";
        BeforeArtifacts: Text;
        BeforeBusiness: Text;
        BeforeVersions: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Accepting V2 rejects conflicting consignment without relocating any component.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] C is already at V1, and an ordinary sibling remains at MAIN.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.StockVendorRoutingComponents();
        CreatePreconfiguredConsignmentComponent(Component);
        BeforeComponent := Component;
        Fixture.FilterVendorRoutingComponents(OrdinaryComponent);
        OrdinaryComponent.FindFirst();
        BeforeOrdinaryComponent := OrdinaryComponent;
        OtherComponent.SetRange(Status, Fixture.GetOtherOrder().Status);
        OtherComponent.SetRange("Prod. Order No.", Fixture.GetOtherOrder()."No.");
        OtherComponent.SetRange("Item No.", Component."Item No.");
        OtherComponent.FindFirst();
        OtherComponent.Validate("Component Supply Method", OtherComponent."Component Supply Method"::"Consignment at Vendor");
        OtherComponent.Modify(true);
        OtherComponent.Get(OtherComponent.Status, OtherComponent."Prod. Order No.", OtherComponent."Prod. Order Line No.", OtherComponent."Line No.");
        BeforeOtherComponent := OtherComponent;
        BeforeArtifacts := Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        BeforeBusiness := Fixture.VendorRoutingBusinessState();
        BeforeVersions := Fixture.VendorRoutingRowVersions();
        Commit();

        // [WHEN] The worksheet accepts V2 for the selected operation.
        Fixture.QueueVendorRoutingChoice(Fixture.GetVendor(2)."No.", true);
        asserterror Fixture.SetVendorRoutingWorksheetControl(Fixture.GetVendor(2)."No.");

        // [THEN] The contextual refusal rolls back the worksheet edit and preserves routing and all components.
        Assert.ExpectedErrorCode('TestValidation');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(Fixture.GetRouting(1)."Operation No.");
        Assert.ExpectedError(Component."Item No.");
        Assert.ExpectedError(Fixture.GetVendor(1)."Subc. Location Code");
        Assert.ExpectedError(Fixture.GetVendor(2)."Subc. Location Code");
        Assert.AreEqual(1, Fixture.GetVendorQuestionCount(), 'The accepted confirmation must reach the conflict guard.');
        VerifyPreconfiguredConsignmentComponent(Component, BeforeComponent, Fixture.GetVendor(1)."Subc. Location Code");
        OrdinaryComponent.Get(BeforeOrdinaryComponent.Status, BeforeOrdinaryComponent."Prod. Order No.", BeforeOrdinaryComponent."Prod. Order Line No.", BeforeOrdinaryComponent."Line No.");
        OtherComponent.Get(BeforeOtherComponent.Status, BeforeOtherComponent."Prod. Order No.", BeforeOtherComponent."Prod. Order Line No.", BeforeOtherComponent."Line No.");
        Assert.AreEqual(BeforeOrdinaryComponent.SystemRowVersion, OrdinaryComponent.SystemRowVersion, 'The ordinary sibling must not be written.');
        Assert.AreEqual(BeforeOtherComponent.SystemRowVersion, OtherComponent.SystemRowVersion, 'Another order sharing the work center and routing link must not be written.');
        Assert.AreEqual(BeforeArtifacts, Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Rejected acceptance must not create purchases, transfer documents or posted stock.');
        Assert.AreEqual(BeforeBusiness, Fixture.VendorRoutingBusinessState(), 'Rejected acceptance must preserve production and component business state.');
        Assert.AreEqual(BeforeVersions, Fixture.VendorRoutingRowVersions(), 'Rejected acceptance must not write routing or components on either order.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure AcceptedVendorKeepsSharedLocationConsignment()
    var
        Component: Record "Prod. Order Component";
        BeforeComponent: Record "Prod. Order Component";
        BeforeComponents: Text;
    begin
        // [SCENARIO 654802] A replacement using the existing consignment location is allowed without component writes.
        Initialize();
        // [GIVEN] Both vendors use the existing consignment component's location.
        Fixture.CreateWorksheet(0, 12);
        CreatePreconfiguredConsignmentComponent(Component);
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetVendor(1)."Subc. Location Code");
        BeforeComponent := Component;
        BeforeComponents := Fixture.VendorRoutingComponentState();

        // [WHEN] The worksheet vendor change is accepted.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);

        // [THEN] The operation changes vendor without rewriting its consignment component.
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        VerifyPreconfiguredConsignmentComponent(Component, BeforeComponent, Fixture.GetVendor(1)."Subc. Location Code");
        Assert.AreEqual(BeforeComponents, Fixture.VendorRoutingComponentState(), 'A shared consignment location must not cause component changes.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure OtherOrderConsignmentDoesNotBlockVendorChange()
    var
        OtherComponent: Record "Prod. Order Component";
        BeforeOtherComponent: Record "Prod. Order Component";
    begin
        // [SCENARIO 654802] Consignment linked to another order cannot block or be relocated by this operation's vendor choice.
        Initialize();
        // [GIVEN] A different production order has a consignment component at its existing vendor location.
        Fixture.CreateWithOtherOrder(0, 12);
        OtherComponent.SetRange(Status, Fixture.GetOtherOrder().Status);
        OtherComponent.SetRange("Prod. Order No.", Fixture.GetOtherOrder()."No.");
        OtherComponent.FindFirst();
        OtherComponent.Validate("Component Supply Method", OtherComponent."Component Supply Method"::"Consignment at Vendor");
        OtherComponent.Modify(true);
        OtherComponent.Get(OtherComponent.Status, OtherComponent."Prod. Order No.", OtherComponent."Prod. Order Line No.", OtherComponent."Line No.");
        BeforeOtherComponent := OtherComponent;

        // [WHEN] The worksheet vendor change is accepted for the selected operation.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);

        // [THEN] Only the selected operation changes; the other order's consignment and shared masters stay unchanged.
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        VerifyPreconfiguredConsignmentComponent(OtherComponent, BeforeOtherComponent, Fixture.GetVendor(1)."Subc. Location Code");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure DeclinedVendorPreservesPreconfiguredConsignment()
    var
        Component: Record "Prod. Order Component";
        BeforeComponent: Record "Prod. Order Component";
        BeforeBusiness: Text;
        BeforeVersions: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Declining V2 retains existing consignment at V1 without writing routing or components.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] C is configured for consignment at V1 before the vendor choice.
        Fixture.CreateWithOtherOrder(0, 12);
        CreatePreconfiguredConsignmentComponent(Component);
        BeforeComponent := Component;
        BeforeBusiness := Fixture.VendorRoutingBusinessState();
        BeforeVersions := Fixture.VendorRoutingRowVersions();

        // [WHEN] The worksheet selects V2 but declines the routing update.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);

        // [THEN] C, its siblings and routing retain their original state.
        VerifyPreconfiguredConsignmentComponent(Component, BeforeComponent, Fixture.GetVendor(1)."Subc. Location Code");
        Assert.AreEqual(BeforeBusiness, Fixture.VendorRoutingBusinessState(), 'Declining must preserve all production and component business state.');
        Assert.AreEqual(BeforeVersions, Fixture.VendorRoutingRowVersions(), 'Declining must not write routing or components on either order.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure PreconfiguredVendorSupplyRefusesReverseChoiceFlow()
    var
        Component: Record "Prod. Order Component";
        BeforeBusiness: Text;
        BeforeArtifacts: Text;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [Component Purchasing]
        // [SCENARIO 654802] A supplier-specific component configured before Yes refuses the inconsistent replacement before purchasing.
        Initialize();
        // [GIVEN] One real linked component belongs to V1; its stock-backed sibling remains Transfer-to-Vendor at MAIN.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.StockVendorRoutingComponents();
        Fixture.FilterVendorRoutingComponents(Component);
        Component.FindFirst();
        Component.Validate("Component Supply Method", Component."Component Supply Method"::"Vendor-Supplied");
        Component.Modify(true);
        Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
        Assert.AreEqual(Fixture.GetVendor(1)."Subc. Location Code", Component."Location Code", 'Supply validation under V1 must genuinely persist its supplier-specific receiving location before Yes.');
        BeforeBusiness := Fixture.VendorRoutingBusinessState();
        BeforeArtifacts := Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] The dependent replacement/carryout flow attempts to buy the preconfigured V1 component from V2.
        asserterror ChooseReplacementAndCarryOutVendorSupply();

        // [THEN] A contextual association refusal, not a generic purchase failure, leaves no purchase/transfer/component/history artifacts.
        Assert.ExpectedErrorCode('TestValidation');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(Fixture.GetRouting(1)."Operation No.");
        Assert.ExpectedError(Component."Item No.");
        Assert.AreEqual(BeforeArtifacts, Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Neither the routing-choice boundary nor native carryout may create any artifacts for an inconsistent supplier association.');
        Assert.AreEqual(BeforeBusiness, Fixture.VendorRoutingBusinessState(), 'Fail-closed must preserve MAIN, dates, cost, both component associations, bins and flushing.');
        Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
        Assert.AreEqual(Fixture.GetVendor(1)."Subc. Location Code", Component."Location Code", 'Refusal must not move existing supplier-specific stock or history.');
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure VendorBeforeSupplyCarriesOutCoherentComponentPurchase()
    var
        Component: Record "Prod. Order Component";
        OtherComponent: Record "Prod. Order Component";
        Purchase: Record "Purchase Header";
        ServiceLine: Record "Purchase Line";
        ComponentLine: Record "Purchase Line";
        BeforeBusiness: Text;
        BeforeArtifacts: Text;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [Component Purchasing]
        // [SCENARIO 654802] Choosing V2 before supply configuration still purchases that component from V2 at V2's receiving location.
        Initialize();
        // [GIVEN] The legal opposite field order resolves only one linked supplier component to the already accepted vendor.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.StockVendorRoutingComponents();
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.FilterVendorRoutingComponents(Component);
        Component.FindFirst();
        Component.Validate("Component Supply Method", Component."Component Supply Method"::"Vendor-Supplied");
        Component.Modify(true);
        Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
        Assert.AreEqual(Fixture.GetVendor(2)."Subc. Location Code", Component."Location Code", 'Vendor-before-supply must resolve the genuine component association to V2.');
        BeforeBusiness := Fixture.VendorRoutingBusinessState();
        BeforeArtifacts := Fixture.VendorRoutingArtifactState();

        // [WHEN] Native carryout consumes the edited worksheet line, without recalculating it.
        Fixture.SelectSuggestion();
        Fixture.CarryOutSuggestion();

        // [THEN] Service purchasing retains MAIN while the persisted component purchase has BOTH the correct vendor and receiving location.
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, ServiceLine);
        Fixture.VerifyVendorRoutingPurchase(Purchase, ServiceLine, Fixture.GetRouting(1), Fixture.GetVendor(2));
        ComponentLine.SetRange("Document Type", Purchase."Document Type");
        ComponentLine.SetRange("Document No.", Purchase."No.");
        ComponentLine.SetRange(Type, ComponentLine.Type::Item);
        ComponentLine.SetRange("No.", Component."Item No.");
#pragma warning disable AA0210
        ComponentLine.SetRange("Subc. Prod. Order No.", Component."Prod. Order No.");
        ComponentLine.SetRange("Subc. Prod. Order Line No.", Component."Prod. Order Line No.");
        ComponentLine.SetRange("Subc. Routing No.", Fixture.GetRouting(1)."Routing No.");
        ComponentLine.SetRange("Subc. Rtng Reference No.", Fixture.GetRouting(1)."Routing Reference No.");
        ComponentLine.SetRange("Subc. Operation No.", Fixture.GetRouting(1)."Operation No.");
#pragma warning restore AA0210
        Assert.AreEqual(1, ComponentLine.Count(), 'Native carryout must persist exactly the selected supplier component association.');
        ComponentLine.FindFirst();
        Assert.AreEqual(Fixture.GetVendor(2)."No.", ComponentLine."Buy-from Vendor No.", 'The component, not only the service/header, must buy from V2.');
        Assert.AreEqual(Fixture.GetVendor(2)."Subc. Location Code", ComponentLine."Location Code", 'V2 component purchasing must not receive at the former V1 supplier location.');
        Assert.AreEqual(12, ComponentLine.Quantity, 'The complete native component demand must remain intact.');
        Fixture.FilterVendorRoutingComponents(OtherComponent);
        OtherComponent.SetFilter("Line No.", '<>%1', Component."Line No.");
        Assert.AreEqual(1, OtherComponent.Count(), 'The real stock-backed sibling must remain independently present.');
        OtherComponent.FindFirst();
        Assert.AreEqual(OtherComponent."Component Supply Method"::"Transfer to Vendor", OtherComponent."Component Supply Method", 'Do not turn the ordinary sibling into supplier purchasing.');
        Assert.AreEqual(Fixture.GetMainLocation().Code, OtherComponent."Location Code", 'The ordinary stocked sibling must remain at MAIN.');
        Assert.AreEqual(BeforeArtifacts, Fixture.VendorRoutingArtifactState(), 'Carryout must not post, transfer or relocate component stock.');
        Assert.AreEqual(BeforeBusiness, Fixture.VendorRoutingBusinessState(), 'Component purchase creation must preserve production dates, schedule, costs and component state.');
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingCarryOutHandler')]
    procedure FamilyWorksheetVendorBoundaries()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Worksheet: TestPage "Subc. Subcontracting Worksheet";
        RoutingRowVersion: BigInteger;
        ExpectedVendor: Code[20];
        Variant: Integer;
    begin
        // [SCENARIO 654802] Family suggestions retain production location and validate the shared operation even with routing reference zero.
        Initialize();
        for Variant := 1 to 3 do begin
            // [GIVEN] A native family suggestion, with either its valid shared operation or a stale operation number.
            Fixture.CreateVendorRoutingFamilyFixture();
            RoutingRowVersion := Fixture.GetRouting(1).SystemRowVersion;
            if Variant = 3 then
                Fixture.InvalidateSuggestionOperation();

            // [WHEN] The worksheet accepts, declines, or cannot resolve the operation vendor change.
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", Variant = 1, Variant <> 3);

            // [THEN] Only acceptance changes the shared routing; every vendor-only edit preserves the production location.
            Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
            ExpectedVendor := Fixture.GetVendor(1)."No.";
            if Variant = 1 then
                ExpectedVendor := Fixture.GetVendor(2)."No.";
            Fixture.VerifySelectedVendor(ExpectedVendor);
            if Variant <> 1 then
                Assert.AreEqual(RoutingRowVersion, Fixture.GetRouting(1).SystemRowVersion, 'Declined or stale family selections must not write the shared operation.');
            if Variant <> 3 then begin
                Fixture.OpenVendorRoutingWorksheet(Worksheet);
                Commit();
                Worksheet.CarryOutActionMessage.Invoke();
                Worksheet.Close();
                Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PurchaseHeader, PurchaseLine);
                Fixture.VerifyVendorRoutingPurchase(PurchaseHeader, PurchaseLine, Fixture.GetRouting(1), Fixture.GetVendor(2));
                Assert.AreEqual(1, Fixture.GetCarryOutCount(), 'Each valid family suggestion must reach the native carry-out request page once.');
            end;
            Fixture.Finish();
        end;
    end;

    [Test]
    procedure FamilySavedSuggestionRefusesDisabledMaster()
    var
        BeforeState: Text;
    begin
        // [SCENARIO 654802] A saved family suggestion cannot bypass the live work-center subcontractor check.
        Initialize();
        // [GIVEN] A native family suggestion was calculated before subcontracting was disabled.
        Fixture.CreateVendorRoutingFamilyFixture();
        Fixture.SetVendorRoutingMaster('');
        Commit();
        BeforeState := Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        Fixture.SelectSuggestion();

        // [WHEN] Carry Out consumes the saved suggestion without recalculation.
        asserterror Fixture.CarryOutSuggestion();

        // [THEN] The master eligibility error precedes purchase creation and preserves the saved suggestion.
        Assert.ExpectedErrorCode('TestField');
        Assert.ExpectedError('Subcontractor No.');
        Assert.ExpectedError(Fixture.GetWorkCenter(1)."No.");
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Disabled family carryout must not create or change purchasing or transfer artifacts.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
        Fixture.Finish();
    end;

    [Test]
    procedure StaleWorksheetVariantRefusesEditAndCarryout()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] A stale variant cannot update the operation or create a purchase.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The production variant changes after native worksheet calculation.
        PrepareVendorRoutingStaleVariant();
        Commit();
        VerifyStaleWorksheetActions();
        Fixture.Finish();
    end;

    [Test]
    procedure StaleWorksheetItemRefusesEditAndCarryout()
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] A stale item cannot update the operation or create a purchase.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The production item changes while the routing keys remain the same.
        Fixture.PrepareVendorRoutingStaleItem();
        Commit();
        VerifyStaleWorksheetActions();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure RecalculatedDemandKeepsConfirmedVendor()
    var
        OldHeader: Record "Purchase Header";
        OldLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Recalculation after accepting vendor B must not extend vendor A's untouched open order.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A saved New suggestion and an open order for A covering four of twelve units.
        PrepareVendorRoutingResidualPurchase(OldHeader, OldLine);

        // [WHEN] The saved worksheet suggestion confirms B and the remaining demand is recalculated.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.CalculateVendorRoutingSuggestions('');
        Fixture.FindVendorRoutingSuggestion();

        // [THEN] Only the uncovered eight units become a new purchase for B, without referencing A's order.
        Fixture.VerifyVendorRoutingResidualSuggestion();
        Fixture.SelectSuggestion();
        Fixture.CarryOutSuggestion();
        Fixture.VerifyVendorRoutingResidualPurchase(OldHeader, OldLine);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure RoutingResidualDemandKeepsConfirmedVendor()
    var
        OldHeader: Record "Purchase Header";
        OldLine: Record "Purchase Line";
        Creator: Codeunit "Subc. Purchase Order Creator";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Direct routing creation after accepting B must not extend A's open order.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A saved New suggestion and an open order for A covering four of twelve units.
        PrepareVendorRoutingResidualPurchase(OldHeader, OldLine);

        // [WHEN] The saved worksheet suggestion confirms B and the routing creator purchases residual demand.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Assert.AreEqual(1, Creator.CreateSubcontractingPurchaseOrderFromRoutingLine(Fixture.GetRouting(1)), 'The routing creator must purchase the uncovered demand.');

        // [THEN] B receives eight units on a separate order and A's order remains untouched.
        Fixture.VerifyVendorRoutingResidualPurchase(OldHeader, OldLine);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure SameVendorResidualDemandReuseFlow()
    var
        Header: Record "Purchase Header";
        Line: Record "Purchase Line";
        Creator: Codeunit "Subc. Purchase Order Creator";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] A recalculation-to-direct-creation flow retains the same eligible vendor and purchase line.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] An unchanged vendor A and its open order covering four of twelve units.
        PrepareVendorRoutingResidualPurchase(Header, Line);

        // [WHEN] Recalculation carries out residual demand, then direct creation replenishes a second reduction.
        Fixture.CalculateVendorRoutingSuggestions('');
        Fixture.FindVendorRoutingSuggestion();
        VerifyVendorRoutingReuseSuggestion(Line);
        Fixture.SelectSuggestion();
        Fixture.CarryOutSuggestion();
        VerifyVendorRoutingReusedPurchase(Header, Line);
        Line.Validate(Quantity, 4);
        Line.Modify(true);
        Assert.AreEqual(1, Creator.CreateSubcontractingPurchaseOrderFromRoutingLine(Fixture.GetRouting(1)), 'The routing creator must extend the same-vendor order.');

        // [THEN] Both entry points have reused A's original line, which covers all twelve units without a duplicate.
        VerifyVendorRoutingReusedPurchase(Header, Line);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingCardHandler')]
    procedure WorksheetVendorYesKeepsProductionLocation()
    var
        Factbox: TestPage "Subc. Routing Info Factbox";
        Topology: Integer;
        BeforeSiblingVendors: Text;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Yes changes only the selected operation, preserving production location, costs and scheduling.
        Initialize();
        for Topology := 0 to 1 do begin
            // [GIVEN] A calculated twelve-unit suggestion and independently captured production, components and masters.
            Fixture.CreateWithOtherOrder(Topology, 12);
            BeforeSiblingVendors := VendorRoutingSiblingVendors();
            // [WHEN] The actual worksheet vendor control is replaced and the exact operation question is accepted.
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
            Assert.AreEqual(BeforeSiblingVendors, VendorRoutingSiblingVendors(), 'Yes must preserve the public effective vendor of every full-key nonselected operation.');
            // [THEN] A fresh public reader, factbox and vendor card identify the replacement, without other business writes.
            Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
            Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
            Factbox.OpenView();
            Factbox.GoToRecord(Fixture.GetRouting(1));
            Fixture.Enqueue(Fixture.GetVendor(2)."No.");
            Factbox.ShowSubcontractor.DrillDown();
            Factbox.Close();
            Fixture.VerifyVendorRoutingUnchanged();
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure WorksheetVendorNoKeepsChosenVendor()
    var
        RowVersion: BigInteger;
        BeforeSiblingVendors: Text;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] No preserves both the chosen worksheet vendor and the untouched routing row.
        Initialize();
        // [GIVEN] A real production-linked suggestion, with MAIN different from the new vendor's ordinary EAST.
        Fixture.CreateWithOtherOrder(0, 12);
        RowVersion := Fixture.GetRouting(1).SystemRowVersion;
        BeforeSiblingVendors := VendorRoutingSiblingVendors();
        // [WHEN] The user declines the routing update on page 20504.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);
        Assert.AreEqual(BeforeSiblingVendors, VendorRoutingSiblingVendors(), 'No must preserve the public effective vendor of every full-key nonselected operation.');
        // [THEN] Missing confirmation or EAST is a failure even though the old routing vendor itself is unchanged.
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Assert.AreEqual(RowVersion, Fixture.GetRouting(1).SystemRowVersion, 'No must not write the routing row.');
        Fixture.VerifyVendorRoutingUnchanged();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure ConsecutiveNoUsesEffectiveRoutingVendor()
    var
        Worksheet: TestPage "Subc. Subcontracting Worksheet";
        Reopen: Boolean;
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Saved and kept-open second declines name the routing vendor, not the last worksheet vendor.
        Initialize();
        for Variant := 1 to 3 do begin
            // [GIVEN] An explicitly declined first replacement; the persisted routing still belongs to the old vendor.
            Fixture.CreateWithOtherOrder(0, 12);
            Reopen := Variant <> 2;
            Fixture.OpenVendorRoutingWorksheet(Worksheet);
            Fixture.QueueVendorRoutingChoice(Fixture.GetVendor(2)."No.", false);
            Worksheet."Vendor No.".SetValue(Fixture.GetVendor(2)."No.");
            Assert.AreEqual(1, Fixture.GetVendorQuestionCount(), 'The first decline must have asked exactly once.');
            Fixture.AssertEmpty();
            if Reopen then begin
                Worksheet.Close();
                Fixture.ReloadVendorRoutingSuggestion();
                Fixture.OpenVendorRoutingWorksheet(Worksheet);
            end;
            // [WHEN] The next selection is a third vendor, or is already the actual effective routing vendor.
            if Variant = 3 then
                Worksheet."Vendor No.".SetValue(Fixture.GetVendor(1)."No.")
            else begin
                Fixture.QueueVendorRoutingChoice(Fixture.GetVendor(3)."No.", false);
                Worksheet."Vendor No.".SetValue(Fixture.GetVendor(3)."No.");
            end;
            Worksheet.Close();
            // [THEN] The full second question says old-to-third; choosing old suppresses the question altogether.
            if Variant = 3 then begin
                Assert.AreEqual(1, Fixture.GetVendorQuestionCount(), 'Matching the effective vendor must not ask.');
                Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
            end else begin
                Assert.AreEqual(2, Fixture.GetVendorQuestionCount(), 'Both real replacements must ask exactly once.');
                Fixture.VerifyWorksheetVendor(Fixture.GetVendor(3)."No.", Fixture.GetMainLocation().Code);
            end;
            Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
            Fixture.VerifyVendorRoutingUnchanged();
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure WorksheetVendorLocationBoundaries()
    var
        Worksheet: TestPage "Subc. Subcontracting Worksheet";
        Variant: Integer;
        ExpectedLocation: Code[10];
        ExpectedVendor: Code[20];
        ExpectedWorkCenter: Integer;
        RowVersion: BigInteger;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Location ordering and incomplete routing links never default EAST or update a different row.
        Initialize();
        // [GIVEN] Fresh suggestions for one operation that must never be written.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.CreateAlternativeVendorRoutingWorkCenter();
        RowVersion := Fixture.GetRouting(1).SystemRowVersion;
        for Variant := 1 to 8 do begin
            ExpectedLocation := Fixture.GetMainLocation().Code;
            ExpectedVendor := Fixture.GetVendor(2)."No.";
            ExpectedWorkCenter := 1;
            case Variant of
                1:
                    begin
                        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);
                        Fixture.ReloadVendorRoutingSuggestion();
                        Fixture.ChangeSuggestionLocation();
                        Fixture.VerifySuggestionVendorCleared();
                        ExpectedLocation := Fixture.GetWestCode();
                    end;
                3:
                    ExpectedVendor := Fixture.GetVendor(1)."No.";
                4:
                    Fixture.InvalidateSuggestionOperation();
                5:
                    begin
                        Fixture.ChangeSuggestionWorkCenter();
                        ExpectedWorkCenter := 2;
                    end;
                6:
                    Fixture.ChangeSuggestionRoutingReference();
                7:
                    Fixture.ChangeSuggestionProductionLine();
            end;
            // [WHEN] Vendor validation is invoked in its actual interactive or headless context.
            if Variant = 8 then
                Fixture.ValidateSuggestionVendor(ExpectedVendor)
            else begin
                Fixture.OpenVendorRoutingWorksheet(Worksheet);
                if Variant = 2 then begin
                    ExpectedVendor := '';
                    Worksheet."Vendor No.".SetValue('');
                end else
                    Worksheet."Vendor No.".SetValue(ExpectedVendor);
                Worksheet.Close();
            end;
            // [THEN] Only the real replacement in variant 1 asked; every boundary retains its ordinary location.
            Fixture.VerifyWorksheetVendor(ExpectedVendor, ExpectedLocation);
            Assert.AreEqual(1, Fixture.GetVendorQuestionCount(), 'Only the initial replacement may ask, exactly once.');
            if Variant in [4, 5, 6, 7] then begin
                Assert.AreEqual(Fixture.GetWorkCenter(ExpectedWorkCenter).Name, Fixture.GetSuggestion().Description, 'An unusable link uses the selected worksheet work center.');
                Assert.AreEqual(Fixture.GetWorkCenter(ExpectedWorkCenter)."Name 2", Fixture.GetSuggestion()."Description 2", 'Both fallback descriptions must identify the selected work center.');
            end;
            Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
            Assert.AreEqual(RowVersion, Fixture.GetRouting(1).SystemRowVersion, 'Boundary validations must not write any routing row.');
            Fixture.VerifyVendorRoutingUnchanged();
            Fixture.AssertEmpty();
            if Variant < 8 then begin
                Fixture.DeleteSuggestion();
                Fixture.RecalculateVendorRoutingSuggestion();
            end;
        end;
        Fixture.Finish();
    end;

    [Test]
    procedure OrdinaryReqVendorStillDefaultsLocation()
    var
        OrdinaryItem: Record Item;
        ReqWkshTemplate: Record "Req. Wksh. Template";
        Batch: Record "Requisition Wksh. Name";
        ReqLine: Record "Requisition Line";
        LibraryUtility: Codeunit "Library - Utility";
        ReqJnlManagement: Codeunit ReqJnlManagement;
        Worksheet: TestPage "Req. Worksheet";
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Ordinary page 291 keeps native EAST defaulting; untouched subcontract calculation keeps MAIN.
        Initialize();
        // [GIVEN] A genuine ordinary requisition template, not LibraryPlanning's Planning-type template.
        Fixture.CreateWorksheet(0, 12);
        ReqWkshTemplate.Init();
        ReqWkshTemplate.Name := CopyStr(LibraryUtility.GenerateGUID(), 1, MaxStrLen(ReqWkshTemplate.Name));
        ReqWkshTemplate.Insert(true);
        ReqWkshTemplate.Validate(Type, ReqWkshTemplate.Type::"Req.");
        ReqWkshTemplate.Validate("Page ID", Page::"Req. Worksheet");
        ReqWkshTemplate.Modify(true);
        LibraryPlanning.CreateRequisitionWkshName(Batch, ReqWkshTemplate.Name);
        LibraryPlanning.CreateRequisitionLine(ReqLine, ReqWkshTemplate.Name, Batch.Name);
        LibraryInventory.CreateItem(OrdinaryItem);
        ReqLine.Validate(Type, ReqLine.Type::Item);
        ReqLine.Validate("No.", OrdinaryItem."No.");
        ReqLine.Validate("Vendor No.", Fixture.GetVendor(1)."No.");
        ReqLine.Validate("Location Code", Fixture.GetMainLocation().Code);
        ReqLine.Modify(true);
        Fixture.ChangeOrdinaryVendorLocation();
        // [WHEN] An ordinary interactive vendor replacement and an untouched subcontract calculation use native entrypoints.
        Worksheet.Trap();
        ReqJnlManagement.TemplateSelectionFromBatch(Batch);
        Worksheet.CurrentJnlBatchName.AssertEquals(Batch.Name);
        Worksheet.GoToRecord(ReqLine);
        Worksheet."Vendor No.".SetValue(Fixture.GetVendor(2)."No.");
        Worksheet.Close();
        Fixture.RecalculateVendorRoutingSuggestion();
        // [THEN] Ordinary requisition defaults EAST, while programmatic subcontract defaults old/MAIN without a question.
        ReqLine.Get(ReqLine."Worksheet Template Name", ReqLine."Journal Batch Name", ReqLine."Line No.");
        Assert.AreEqual(Fixture.GetEastCode(), ReqLine."Location Code", 'Ordinary vendor defaulting must remain native.');
        Assert.AreEqual(Fixture.GetVendor(2)."No.", ReqLine."Vendor No.", 'Ordinary requisition must retain its chosen vendor.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
        Assert.AreEqual(0, Fixture.GetVendorQuestionCount(), 'No interactive subcontract replacement occurred.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure AcceptedVendorUsedByCalculationAndDirectFlow()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherRouting: Record "Prod. Order Routing Line";
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Accepted operation identity drives calculation filters and the real direct-order action.
        Initialize();
        for Variant := 1 to 2 do begin
            // [GIVEN] The user accepted the replacement, without changing a shared work center.
            Fixture.CreateWithOtherOrder(0, 12);
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
            // [WHEN] Calculate is filtered by the effective vendor, or the exact routing row creates a purchase order.
            if Variant = 1 then begin
                Fixture.CalculateVendorRoutingSuggestions(Fixture.GetVendor(1)."No.");
                Fixture.VerifyNoSuggestion();
                Fixture.CalculateVendorRoutingSuggestions(Fixture.GetVendor(2)."No.");
                Fixture.FindVendorRoutingSuggestion();
                Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
            end else begin
                Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), PurchaseHeader, PurchaseLine);
                Fixture.VerifyVendorRoutingPurchase(PurchaseHeader, PurchaseLine, Fixture.GetRouting(1), Fixture.GetVendor(2));
                Fixture.FindVendorRoutingOperation(Fixture.GetOtherOrder(), Fixture.GetRouting(1)."Operation No.", OtherRouting);
                Fixture.CreateVendorRoutingPurchase(OtherRouting, PurchaseHeader, PurchaseLine);
                Assert.AreEqual(Fixture.GetVendor(1)."No.", PurchaseHeader."Buy-from Vendor No.", 'Another order retains the master vendor.');
            end;
            // [THEN] Recalculation and direct purchasing retain the override and all untouched production/master state.
            Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
            Fixture.VerifyVendorRoutingUnchanged();
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure AcceptedVendorComponentBoundaries()
    var
        Component: Record "Prod. Order Component";
        ComponentToValidate: Record "Prod. Order Component";
        BeforeComponent: Record "Prod. Order Component";
        OtherComponent: Record "Prod. Order Component";
        BeforeOtherComponents: array[2] of Record "Prod. Order Component";
        OtherRouting: Record "Prod. Order Routing Line";
        ExpectedSupply: Enum "Component Supply Method";
        RoutingRowVersion: BigInteger;
        ComponentIndex: Integer;
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Supply and link validation follow eligibility before, during and after a master change.
        Initialize();
        Fixture.InitializeSetup();
        for Variant := 1 to 5 do begin
            // [GIVEN] Accepted vendor, two genuine Pick+Manual components and their original business state.
            Fixture.CreateWithOtherOrder(0, 12);
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
            Fixture.ReloadOperation(1);
            RoutingRowVersion := Fixture.GetRouting(1).SystemRowVersion;
            Assert.AreNotEqual(Fixture.GetVendor(1)."Subc. Location Code", Fixture.GetVendor(2)."Subc. Location Code", 'Old and accepted subcontractor locations must discriminate the consumers.');
            Fixture.FindVendorRoutingOperation(Fixture.GetOtherOrder(), '10', OtherRouting);
            OtherComponent.SetRange(Status, Fixture.GetOtherOrder().Status);
            OtherComponent.SetRange("Prod. Order No.", Fixture.GetOtherOrder()."No.");
            OtherComponent.SetRange("Prod. Order Line No.", Fixture.VendorRoutingProductionLineNo(OtherRouting));
            Assert.AreEqual(ArrayLen(BeforeOtherComponents), OtherComponent.Count(), 'The independent order must have both native components.');
            OtherComponent.FindSet();
            ComponentIndex := 0;
            repeat
                ComponentIndex += 1;
                BeforeOtherComponents[ComponentIndex] := OtherComponent;
            until OtherComponent.Next() = 0;
            case Variant of
                1, 4:
                    ExpectedSupply := ExpectedSupply::"Consignment at Vendor";
                2, 5:
                    ExpectedSupply := ExpectedSupply::"Vendor-Supplied";
                3:
                    ExpectedSupply := ExpectedSupply::"Transfer to Vendor";
            end;
            Fixture.FilterVendorRoutingComponents(ComponentToValidate);
            ComponentToValidate.FindSet();
            repeat
                Component.Get(ComponentToValidate.Status, ComponentToValidate."Prod. Order No.", ComponentToValidate."Prod. Order Line No.", ComponentToValidate."Line No.");
                if Variant >= 3 then begin
                    // Clear while still Transfer-to-Vendor, then configure non-transfer supply with no link.
                    // This keeps native MAIN/original/bin semantics and cannot pre-resolve the vendor through the supply updater.
                    Component.Validate("Routing Link Code", '');
                    Component.Modify(true);
                    Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
                    if Variant >= 4 then begin
                        BeforeComponent := Component;
                        Component.Validate("Component Supply Method", ExpectedSupply);
                        Component.Modify(true);
                        Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
                        Assert.AreEqual(Fixture.GetMainLocation().Code, Component."Location Code", 'Unlinked non-transfer supply must still be at the real production location.');
                        Assert.AreEqual(BeforeComponent."Subc. Original Location Code", Component."Subc. Original Location Code", 'Unlinked supply validation must preserve the saved original location.');
                    end;
                end;
                BeforeComponent := Component;
                // [WHEN] A supported supply-method or subsequent routing-link validation runs.
                case Variant of
                    1, 2:
                        Component.Validate("Component Supply Method", ExpectedSupply);
                    3, 4, 5:
                        Component.Validate("Routing Link Code", Fixture.GetLinkCode());
                end;
                Component.Modify(true);
                Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
                // [THEN] Consignment/vendor supply use S-new; Transfer-to-Vendor remains at MAIN with original/bin/flushing intact.
                Assert.AreEqual(ExpectedSupply, Component."Component Supply Method", 'The selected supply boundary must persist.');
                if Variant = 3 then
                    VerifyVendorRoutingMasterComponent(Component, BeforeComponent, BeforeComponent."Location Code", Variant)
                else
                    VerifyVendorRoutingMasterComponent(Component, BeforeComponent, Fixture.GetVendor(2)."Subc. Location Code", Variant);
            until ComponentToValidate.Next() = 0;
            for ComponentIndex := 1 to ArrayLen(BeforeOtherComponents) do begin
                OtherComponent.Get(
                    BeforeOtherComponents[ComponentIndex].Status, BeforeOtherComponents[ComponentIndex]."Prod. Order No.",
                    BeforeOtherComponents[ComponentIndex]."Prod. Order Line No.", BeforeOtherComponents[ComponentIndex]."Line No.");
                Assert.AreEqual(BeforeOtherComponents[ComponentIndex].SystemRowVersion, OtherComponent.SystemRowVersion, 'The independent order component must not be written.');
            end;
            Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
            Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
            Assert.AreEqual(RoutingRowVersion, Fixture.GetRouting(1).SystemRowVersion, 'Component validation must not write the accepted routing operation.');
            Fixture.VerifyVendorRoutingMasters();
            RunVendorRoutingMasterComponentFlow(Variant, ExpectedSupply);
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingUpdateMessageHandler')]
    procedure RoutingIdentityValidationBoundaries()
    var
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Same Type invalidates identity, intact same No retains it, and real work-center replacement uses third-vendor defaults.
        Initialize();
        for Variant := 1 to 4 do begin
            // [GIVEN] An accepted operation with no document/stock commitments.
            Fixture.CreateWithOtherOrder(0, 12);
            Fixture.CreateAlternativeVendorRoutingWorkCenter();
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
            // [WHEN] Native Type or No validation establishes the requested identity boundary.
            Fixture.ValidateRoutingIdentity(Variant);
            // [THEN] Persisted public identity follows native clearing/replacement, not the stale accepted vendor.
            case Variant of
                1, 4:
                    begin
                        Assert.AreEqual('', Fixture.GetRouting(1)."No.", 'Type validation clears the native identity even for the same enum.');
                        Assert.AreEqual('', Fixture.GetRouting(1)."Work Center No.", 'Type validation clears the work center.');
                        Fixture.VerifySelectedVendor('');
                    end;
                2:
                    Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
                3:
                    begin
                        Fixture.VerifySelectedVendor(Fixture.GetVendor(3)."No.");
                        Assert.AreEqual(33, Fixture.GetRouting(1)."Direct Unit Cost", 'Replacement work center must price from its own vendor.');
                    end;
            end;
            Fixture.VerifyVendorRoutingMasters();
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure AcceptedVendorStatusCopyReopenFlow()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ProductionOrder: Record "Production Order";
        FinishedOrder: Record "Production Order";
        ReopenedOrder: Record "Production Order";
        Routing: Record "Prod. Order Routing Line";
        StatusManagement: Codeunit "Prod. Order Status Management";
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Dependent flow: real purchase output, finish, then one-time reopen retain the operation vendor.
        Initialize();
        // [GIVEN] An accepted operation and native purchase receipt/output; no manufactured output or status rows.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.StockVendorRoutingComponents();
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), PurchaseHeader, PurchaseLine);
        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
        // [WHEN] Native finish and reopen copy the resulting routing identities in a single dependent lifecycle.
        Fixture.Enqueue(StrSubstNo(
            FinishWithMissingConsumptionQst, Fixture.GetProductionOrder().TableCaption(), Fixture.GetProductionOrder()."No."));
        Fixture.Enqueue(true);
        ProductionOrder := Fixture.GetProductionOrder();
        StatusManagement.ChangeProdOrderStatus(ProductionOrder, FinishedOrder, FinishedOrder.Status::Finished, WorkDate(), false);
        Fixture.AssertEmpty();
        Fixture.FindVendorRoutingOperation(FinishedOrder, '10', Routing);
        Fixture.VerifyEffectiveVendor(Routing, Fixture.GetVendor(2)."No.");
        Fixture.Enqueue(StrSubstNo(ReopenProductionOrderQst, FinishedOrder."No."));
        Fixture.Enqueue(true);
        Fixture.Enqueue(StrSubstNo(
            ProductionOrderReopenedQst, FinishedOrder."No."));
        Fixture.Enqueue(false);
        StatusManagement.ReopenFinishedProdOrder(FinishedOrder);
        // [THEN] Returned Released keys retain the vendor, output and untouched other order/master identity.
        ReopenedOrder.Get(ReopenedOrder.Status::Released, FinishedOrder."No.");
        Fixture.FindVendorRoutingOperation(ReopenedOrder, '10', Routing);
        Fixture.VerifyEffectiveVendor(Routing, Fixture.GetVendor(2)."No.");
        Assert.IsTrue(ReopenedOrder.Reopened, 'The native one-time reopen must have happened.');
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure RoutingRebuildRestoresMasterVendor()
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Deliberate native routing reconstruction starts again from master defaults.
        Initialize();
        // [GIVEN] Accepted override without stock, purchases or transfers.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        // [WHEN] Native Refresh recalculates routing from the master, rather than recalculating worksheet suggestions.
        Fixture.RebuildRouting();
        // [THEN] The rebuilt operation belongs to the old master vendor; masters/other order remain unchanged.
        Fixture.FindRebuiltOperation();
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure AcceptedVendorGuardsRollBack()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        BeforeState: Text;
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Open, posted, orphan and transit commitments reject Yes atomically but permit No.
        Initialize();
        for Variant := 1 to 4 do begin
            // [GIVEN] Native documents establish each guard after a separate calculated suggestion has been saved.
            Fixture.CreateWithOtherOrder(0, 12);
            Fixture.StockVendorRoutingComponents();
            Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), PurchaseHeader, PurchaseLine);
            Fixture.CreateVendorRoutingForward(PurchaseHeader);
            Fixture.FindVendorRoutingTransfer(PurchaseHeader, Fixture.GetMainLocation().Code, false, TransferHeader);
            case Variant of
                2, 3:
                    LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
                4:
                    LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);
            end;
            if Variant = 3 then
                Fixture.MoveVendorRoutingLocation(1, Fixture.GetVendor(3)."Subc. Location Code");
            BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingArtifactState();
            Fixture.QueueVendorRoutingChoice(Fixture.GetVendor(2)."No.", true);
            // [WHEN] The actual worksheet replacement is accepted despite the native commitment.
            asserterror Fixture.SetVendorRoutingWorksheetControl(Fixture.GetVendor(2)."No.");
            // [THEN] It is a contextual business guard, not a fixture/handler error, and all persisted state rolled back.
            Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
            Assert.ExpectedErrorCode('TestValidation');
            Assert.AreEqual(1, Fixture.GetVendorQuestionCount(), 'The accepted question must be the action that reached the guard.');
            Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
            Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
            Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingArtifactState(), 'A rejected edit must be atomic.');
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);
            Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
            Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingCalculateHandler,VendorRoutingCarryOutHandler,VendorRoutingTransferHandler')]
    procedure WorksheetVendorPurchaseReceiptReturnFlow()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        ReturnHeader: Record "Transfer Header";
        Worksheet: TestPage "Subc. Subcontracting Worksheet";
        Variant: Integer;
        ExpectedRoutingVendor: Code[20];
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Dependent Yes/No flow: selected purchase, outbound twelve, receipt eight and native component-four/WIP-twelve return.
        Initialize();
        for Variant := 1 to 2 do begin
            // [GIVEN] Two linked Pick+Manual components, base UOM one and a twelve-unit production demand.
            Fixture.CreateWithOtherOrder(0, 12);
            Fixture.StockVendorRoutingComponents();
            Fixture.OpenVendorRoutingWorksheet(Worksheet);
            // [WHEN] Round 1 uses the actual page report callbacks, replacement and carry-out of that edited line.
            Commit();
            Worksheet."Calculate Subcontracts".Invoke();
            Worksheet.Close();
            Fixture.FindVendorRoutingSuggestion();
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", Variant = 1, true);
            Fixture.OpenVendorRoutingWorksheet(Worksheet);
            Commit();
            Worksheet.CarryOutActionMessage.Invoke();
            Worksheet.Close();
            Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PurchaseHeader, PurchaseLine);
            Fixture.VerifyVendorRoutingPurchase(PurchaseHeader, PurchaseLine, Fixture.GetRouting(1), Fixture.GetVendor(2));
            Fixture.CreateVendorRoutingForward(PurchaseHeader);
            Fixture.FindVendorRoutingTransfer(PurchaseHeader, Fixture.GetMainLocation().Code, false, TransferHeader);
            Fixture.VerifyVendorRoutingTransferContents(TransferHeader, 12, 12);
            LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
            Fixture.VerifyVendorRoutingPostedTransfer(TransferHeader, Fixture.GetMainLocation().Code, Fixture.GetVendor(2)."Subc. Location Code", 12, 12);
            // [WHEN] Round 2 receives eight service units and creates/posts the resulting native return.
            PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
            PurchaseLine.Validate("Qty. to Receive", 8);
            PurchaseLine.Modify(true);
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, false);
            PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
            Assert.AreEqual(8, PurchaseLine."Quantity Received", 'Receive-only must post eight service units.');
            Assert.AreEqual(4, PurchaseLine."Qty. to Receive", 'Four service units remain.');
            Fixture.CreateVendorRoutingReturn(PurchaseHeader);
            Fixture.FindVendorRoutingTransfer(PurchaseHeader, Fixture.GetVendor(2)."Subc. Location Code", true, ReturnHeader);
            Fixture.VerifyVendorRoutingTransferContents(ReturnHeader, 4, 12);
            LibraryWarehouse.PostTransferOrder(ReturnHeader, true, true);
            // [THEN] Accumulated posted documents, item ledger and native WIP agree, while routing follows the explicit choice.
            Fixture.VerifyVendorRoutingPostedTransfer(ReturnHeader, Fixture.GetVendor(2)."Subc. Location Code", Fixture.GetMainLocation().Code, 4, 12);
            Fixture.VerifyVendorRoutingComponentNet(Fixture.GetMainLocation().Code, -8);
            Fixture.VerifyVendorRoutingComponentNet(Fixture.GetVendor(2)."Subc. Location Code", 8);
            Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Fixture.GetVendor(2)."Subc. Location Code", false, 0);
            ExpectedRoutingVendor := Fixture.GetVendor(1)."No.";
            if Variant = 1 then
                ExpectedRoutingVendor := Fixture.GetVendor(2)."No.";
            Fixture.VerifySelectedVendor(ExpectedRoutingVendor);
            Assert.AreEqual(1, Fixture.GetCalculateCount(), 'The actual Calculate request page must be handled once.');
            Assert.AreEqual(1, Fixture.GetCarryOutCount(), 'The actual Carry Out request page must be handled once.');
            Fixture.VerifyVendorRoutingMasters();
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure WorksheetAcceptsPaymentBlockedVendor()
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Payment blocking is purchasing-compatible and must not reject an accepted operation vendor.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] V2 is blocked only for payments and has a valid subcontracting location.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.BlockVendorPayments();

        // [WHEN] The real worksheet vendor replacement is accepted.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);

        // [THEN] The persisted worksheet and public operation reader agree, with production and masters untouched.
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        Fixture.VerifyVendorRoutingUnchanged();
        Fixture.Finish();
    end;

    [Test]
    procedure WorksheetRejectsAllBlockedVendor()
    var
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Native All blocking still rejects a worksheet replacement without routing or purchase side effects.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] V2 is blocked for all purchasing documents.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.BlockVendor();
        BeforeState := Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingRowVersions();
        Commit();

        // [WHEN] The actual vendor control is replaced.
        asserterror Fixture.SetVendorRoutingWorksheetControl(Fixture.GetVendor(2)."No.");

        // [THEN] Native vendor eligibility rejects before any routing question and rolls back the saved suggestion.
        Assert.ExpectedError('blocked');
        Assert.ExpectedError(Fixture.GetVendor(2)."No.");
        Assert.ExpectedErrorCode('TestValidation');
        VerifyVendorRoutingRejectedChoice(BeforeState);
        Fixture.Finish();
    end;

    [Test]
    procedure WorksheetRejectsPrivacyBlockedVendor()
    var
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] The native privacy guard must remain effective independently of Payment acceptance.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Native privacy validation blocks V2 and also sets its All flag.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.PrivacyBlockVendor();
        BeforeState := Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingRowVersions();
        Commit();

        // [WHEN] The actual worksheet vendor control is replaced.
        asserterror Fixture.SetVendorRoutingWorksheetControl(Fixture.GetVendor(2)."No.");

        // [THEN] The privacy-specific native error precedes the question and leaves all business rows unchanged.
        Assert.ExpectedError('blocked for privacy');
        Assert.ExpectedError(Fixture.GetVendor(2)."No.");
        Assert.ExpectedErrorCode('TestValidation');
        VerifyVendorRoutingRejectedChoice(BeforeState);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure WorksheetNoIsolatesParallelSiblings()
    var
        BeforeSiblingVendors: Text;
        BeforeVersions: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] No preserves every nonselected operation's full-key public vendor, including parallel and internal siblings.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A genuine four-operation parallel order and independent order.
        Fixture.CreateWithOtherOrder(2, 12);
        BeforeSiblingVendors := VendorRoutingSiblingVendors();
        BeforeVersions := Fixture.VendorRoutingRowVersions();

        // [WHEN] The worksheet replacement on operation 20 is declined.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);

        // [THEN] Override-only sibling corruption is observable through fresh public resolution, not private storage.
        Assert.AreEqual(BeforeSiblingVendors, VendorRoutingSiblingVendors(), 'Every nonselected full-key public vendor must survive No.');
        Assert.AreEqual(BeforeVersions, Fixture.VendorRoutingRowVersions(), 'No must write no production routing or component row.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.VerifyVendorRoutingUnchanged();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure MasterClearRetainsOverridesFlow()
    var
        OtherRouting: Record "Prod. Order Routing Line";
        DefaultOrder: Record "Production Order";
        DefaultRouting: Record "Prod. Order Routing Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Dependent clear/restore flow disables readers without deleting either order's accepted selection.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Independent native orders accepted V2 and V3; an untouched third order still uses the shared master V1.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.AcceptVendorRoutingOtherOrder();
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.CreateVendorRoutingOrder(DefaultOrder, 12);
        Fixture.FindVendorRoutingOperation(DefaultOrder, '10', DefaultRouting);
        Fixture.FindVendorRoutingOperation(Fixture.GetOtherOrder(), '10', OtherRouting);
        Fixture.VerifyEffectiveVendor(OtherRouting, Fixture.GetVendor(3)."No.");
        BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();

        // [WHEN] Native master validation clears the shared subcontractor; the dependent restoration uses a different valid V4.
        Fixture.SetVendorRoutingMaster('');

        // [THEN] Public readers/factboxes and the native FlowField are disabled, with no production or document write.
        Fixture.VerifySelectedEligibility('', false);
        Fixture.VerifyVendorRoutingEligibility(OtherRouting, '', false);
        Fixture.VerifyVendorRoutingEligibility(DefaultRouting, '', false);
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Master clear must not sweep production rows, components or documents.');
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(4)."No.");
        Fixture.VerifySelectedEligibility(Fixture.GetVendor(2)."No.", true);
        Fixture.VerifyVendorRoutingEligibility(OtherRouting, Fixture.GetVendor(3)."No.", true);
        Fixture.VerifyVendorRoutingEligibility(DefaultRouting, Fixture.GetVendor(4)."No.", true);
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Restoration must reveal retained selections without rewriting either order.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure MasterClearWorksheetEditFlow()
    var
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] A saved suggestion can change vendor while disabled but cannot replace the dormant accepted operation selection.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] V2 was accepted and its genuine saved New suggestion survives native master clear.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.SetVendorRoutingMaster('');
        BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions();

        // [WHEN] The saved worksheet vendor is changed to V3 while eligibility is disabled.
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(3)."No.", false, false);

        // [THEN] No second question or routing write occurs; restore reveals V2 rather than the worksheet-only V3.
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(3)."No.", Fixture.GetMainLocation().Code);
        Assert.AreEqual(1, Fixture.GetVendorQuestionCount(), 'Only the original enabled acceptance may ask.');
        Fixture.VerifySelectedEligibility('', false);
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions(), 'Disabled editing must preserve scheduling, costs, components and routing rowversions.');
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(4)."No.");
        Fixture.VerifySelectedEligibility(Fixture.GetVendor(2)."No.", true);
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(3)."No.", Fixture.GetMainLocation().Code);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure MasterClearFallbackPriceFlow()
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Pricing]
        // [SCENARIO 654802] Dependent task-price flow suppresses dormant fallback but restores the retained V2 price 22.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Accepted V2, blank explicit pricing vendor and distinguishable existing cost 11.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.CreateVendorRoutingTaskPrices();
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.SetPriceVendor('');
        Assert.AreEqual(11, Fixture.GetRouting(1)."Direct Unit Cost", 'Acceptance must not pre-price the operation.');
        VerifyEnabledTaskPrice(22);
        Fixture.SetVendorRoutingMaster('');

        // [WHEN] Native task validation requests a price while the master is disabled.
        Fixture.ValidateVendorRoutingTaskPrice();

        // [THEN] Cost stays 11, and restoration to master V3 reveals retained V2 fallback 22, not master price 33.
        Assert.AreEqual(11, Fixture.GetRouting(1)."Direct Unit Cost", 'A dormant override must not supply fallback pricing.');
        Fixture.VerifySelectedEligibility('', false);
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(3)."No.");
        Fixture.ValidateVendorRoutingTaskPrice();
        Assert.AreEqual(22, Fixture.GetRouting(1)."Direct Unit Cost", 'Restored eligibility must price from the retained accepted vendor.');
        Fixture.VerifySelectedEligibility(Fixture.GetVendor(2)."No.", true);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure MasterClearExplicitPriceFlow()
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Pricing]
        // [SCENARIO 654802] Explicit pricing remains allowed while disabled and retains precedence after restoration.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Accepted V2 and an explicit, baseline-public pricing vendor V3.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.CreateVendorRoutingTaskPrices();
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.SetPriceVendor(Fixture.GetVendor(3)."No.");
        VerifyEnabledTaskPrice(33);
        Fixture.SetVendorRoutingMaster('');

        // [WHEN] Native task validation requests the explicit price while disabled.
        Fixture.ValidateVendorRoutingTaskPrice();

        // [THEN] Explicit 33 works without granting subcontracting eligibility; restored fallback identity remains V2.
        Assert.AreEqual(33, Fixture.GetRouting(1)."Direct Unit Cost", 'Disabling subcontracting must not disable explicit pricing.');
        Fixture.VerifySelectedEligibility('', false);
        Fixture.ResetVendorRoutingTaskPrice();
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(4)."No.");
        Fixture.ValidateVendorRoutingTaskPrice();
        Assert.AreEqual(33, Fixture.GetRouting(1)."Direct Unit Cost", 'Explicit pricing must still win after master restoration.');
        Fixture.VerifySelectedEligibility(Fixture.GetVendor(2)."No.", true);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure MasterClearCalculationDirectFlow()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseOrderCreator: Codeunit "Subc. Purchase Order Creator";
        RoutingPage: TestPage "Prod. Order Routing";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Purchasing]
        // [SCENARIO 654802] Dependent disable/restore flow gates calculation and direct purchasing without erasing the selection.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] V2 was accepted, then the native master was disabled.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.SetVendorRoutingMaster('');

        // [WHEN] Calculation is requested both unfiltered and by retained V2, and direct creation is attempted.
        Fixture.CalculateVendorRoutingSuggestions('');
        Fixture.VerifyNoSuggestion();
        Fixture.CalculateVendorRoutingSuggestions(Fixture.GetVendor(2)."No.");
        Fixture.VerifyNoSuggestion();
        Commit();
        BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        RoutingPage.OpenView();
        RoutingPage.GoToRecord(Fixture.GetRouting(1));
        Assert.IsFalse(RoutingPage.CreateSubcontracting.Enabled(), 'The routing action must be disabled when the live master is ineligible.');
        RoutingPage.Close();
        asserterror PurchaseOrderCreator.CreateSubcontractingPurchaseOrderFromRoutingLine(Fixture.GetRouting(1));

        // [THEN] Direct creation rejects master eligibility before artifacts; restoration uses V2, not the new master V3.
        Assert.ExpectedError('Subcontractor No.');
        Assert.ExpectedError(Fixture.GetWorkCenter(1)."No.");
        Assert.ExpectedErrorCode('TestField');
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Disabled direct creation must create no business artifacts.');
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(3)."No.");
        Fixture.CalculateVendorRoutingSuggestions(Fixture.GetVendor(3)."No.");
        Fixture.VerifyNoSuggestion();
        Fixture.CalculateVendorRoutingSuggestions(Fixture.GetVendor(2)."No.");
        Fixture.FindVendorRoutingSuggestion();
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.VerifyVendorRoutingPurchase(Purchase, PurchaseLine, Fixture.GetRouting(1), Fixture.GetVendor(2));
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure SavedNewSuggestionRefusesDisabledMaster()
    var
        BeforeState: Text;
        BeforeQuantity: Decimal;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Purchasing]
        // [SCENARIO 654802] A coherent saved New suggestion cannot bypass master disable at native carryout.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A genuine saved suggestion predates the clear; it is not recalculated, fabricated or relinked.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.ReloadVendorRoutingSuggestion();
        Assert.AreEqual(Fixture.GetSuggestion()."Action Message"::New, Fixture.GetSuggestion()."Action Message", 'The preflight is specifically a New purchase boundary.');
        BeforeQuantity := Fixture.GetSuggestion().Quantity;
        Fixture.SetVendorRoutingMaster('');
        Commit();
        BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        Fixture.SelectSuggestion();

        // [WHEN] The native carryout report consumes that exact saved line.
        asserterror Fixture.CarryOutSuggestion();

        // [THEN] The live master eligibility error precedes any purchase, preserving the saved target and production.
        Assert.ExpectedError('Subcontractor No.');
        Assert.ExpectedError(Fixture.GetWorkCenter(1)."No.");
        Assert.ExpectedErrorCode('TestField');
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Saved New carryout must not create or append a purchase while disabled.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Assert.AreEqual(BeforeQuantity, Fixture.GetSuggestion().Quantity, 'The rejected saved suggestion must retain its quantity.');
        Assert.AreEqual(Fixture.GetSuggestion()."Action Message"::New, Fixture.GetSuggestion()."Action Message", 'The saved suggestion must remain New.');
        Fixture.VerifySelectedEligibility('', false);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure RestoredSavedSuggestionCarriesChosenVendor()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Purchasing]
        // [SCENARIO 654802] Restored eligibility still permits native saved-suggestion No semantics and purchasing.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] V2 was accepted before a native clear/restore to master V4.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.SetVendorRoutingMaster('');
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(4)."No.");
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(3)."No.", false, true);
        Fixture.SelectSuggestion();

        // [WHEN] Native carryout consumes the chosen V3 suggestion without recalculation.
        Fixture.CarryOutSuggestion();

        // [THEN] V3 buys at MAIN/S-third, but public operation identity remains retained V2.
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.VerifyVendorRoutingPurchase(Purchase, PurchaseLine, Fixture.GetRouting(1), Fixture.GetVendor(3));
        Fixture.VerifySelectedEligibility(Fixture.GetVendor(2)."No.", true);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure RestoredMasterRetainsCommitmentGuards()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Worksheet Vendor]
        // [SCENARIO 654802] Clearing and restoring a master never bypasses the existing operation commitment guard.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] V2 was accepted before native transfer commitments and master clear/restore.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.StockVendorRoutingComponents();
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(Purchase);
        BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        Fixture.SetVendorRoutingMaster('');
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(4)."No.");
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Master changes must not migrate or rewrite committed documents.');
        Fixture.QueueVendorRoutingChoice(Fixture.GetVendor(3)."No.", true);

        // [WHEN] A later worksheet replacement is accepted against the retained V2 identity.
        asserterror Fixture.SetVendorRoutingWorksheetControl(Fixture.GetVendor(3)."No.");

        // [THEN] The operation guard rejects and atomically preserves worksheet, stock, documents and public identity.
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedErrorCode('TestValidation');
        Assert.AreEqual(2, Fixture.GetVendorQuestionCount(), 'The later accepted question must actually reach the commitment guard.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(2)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'Rejected replacement after restore must be atomic.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler')]
    procedure SavedTargetGroupMasterClearRestoreFlow()
    var
        TargetPurchase: Record "Purchase Header";
        TargetLine: Record "Purchase Line";
        OtherRouting: Record "Prod. Order Routing Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [Purchasing]
        // [SCENARIO 654802] A saved target after a native completed group cannot append while disabled and retains its chosen vendor after restore.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A native other-order group already created a target; this saved New suggestion chooses that vendor and target.
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.FindVendorRoutingOperation(Fixture.GetOtherOrder(), '10', OtherRouting);
        Fixture.CreateVendorRoutingPurchase(OtherRouting, TargetPurchase, TargetLine);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(1)."No.", false, false);
        Fixture.AssignTargetPurchase(TargetPurchase);
        Fixture.ReloadVendorRoutingSuggestion();
        Assert.AreEqual(Fixture.GetSuggestion()."Action Message"::New, Fixture.GetSuggestion()."Action Message", 'The saved assigned suggestion must still be New.');
        Fixture.SetVendorRoutingMaster('');
        Commit();
        BeforeState := Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState();
        Fixture.SelectSuggestion();

        // [WHEN] Round one consumes the exact saved target without recalculation while the live master is disabled.
        asserterror Fixture.CarryOutSuggestion();
        Assert.ExpectedError('Subcontractor No.');
        Assert.ExpectedError(Fixture.GetWorkCenter(1)."No.");
        Assert.ExpectedErrorCode('TestField');
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingBusinessState() + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState(), 'The existing completed group remains; the rejected group appends no service or components.');

        // [WHEN] Round two restores eligibility and carries out the same saved target in a new native action.
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(1)."No.");
        Fixture.CarryOutSuggestion();

        // [THEN] Native target selection appends this exact production identity, preserving the first group's service.
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), TargetPurchase, TargetLine);
        Assert.AreEqual(Fixture.GetSuggestion()."Ref. Order No.", TargetPurchase."No.", 'The restored suggestion must retain its saved target.');
        Fixture.VerifyVendorRoutingPurchase(TargetPurchase, TargetLine, Fixture.GetRouting(1), Fixture.GetVendor(1));
        Fixture.FindVendorRoutingPurchase(OtherRouting, TargetPurchase, TargetLine);
        Assert.AreEqual(Fixture.GetOtherOrder()."No.", TargetLine."Prod. Order No.", 'The earlier native group must remain intact.');
        Assert.AreEqual(12, TargetLine.Quantity, 'The earlier group quantity must not be enlarged or rewritten.');
        Fixture.Finish();
    end;

    local procedure Initialize()
    begin
        Fixture.SetTestCodeunit(Codeunit::"Subc. Worksheet Vendor Test");
    end;

    local procedure ChooseReplacementAndCarryOutVendorSupply()
    begin
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", true, true);
        Fixture.SelectSuggestion();
        Fixture.CarryOutSuggestion();
    end;

    local procedure VerifyStaleWorksheetActions()
    var
        BeforeState: Text;
    begin
        BeforeState := VendorRoutingStaleState();
        // [WHEN] A vendor replacement is attempted without a confirmation handler.
        asserterror Fixture.SetVendorRoutingWorksheetControl(Fixture.GetVendor(2)."No.");

        // [THEN] Recalculation is required without changing the saved suggestion.
        VerifyVendorRoutingStaleRefusal(BeforeState, 'TestValidation');

        // [WHEN] The unchanged suggestion is carried out without the worksheet page.
        Fixture.SelectSuggestion();
        asserterror Fixture.CarryOutSuggestion();
        // [THEN] The same refusal precedes any purchase or transfer artifact.
        VerifyVendorRoutingStaleRefusal(BeforeState, 'Dialog');
    end;

    local procedure VerifyEnabledTaskPrice(ExpectedCost: Decimal)
    begin
        Fixture.ValidateVendorRoutingTaskPrice();
        Assert.AreEqual(ExpectedCost, Fixture.GetRouting(1)."Direct Unit Cost", 'The explicit price takes precedence over the effective vendor fallback.');
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.ResetVendorRoutingTaskPrice();
    end;

    local procedure VerifyVendorRoutingRejectedChoice(BeforeState: Text)
    begin
        Assert.AreEqual(0, Fixture.GetVendorQuestionCount(), 'Native ineligible vendors must be rejected before the routing question.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.VerifyVendorRoutingUnchanged();
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingRowVersions(), 'Vendor rejection must not change production, purchases, transfers or stock.');
    end;

    local procedure VendorRoutingSiblingVendors(): Text
    var
        Routing: Record "Prod. Order Routing Line";
        Management: Codeunit "Subc. Routing Factbox Mgmt.";
        Result: Text;
    begin
        Routing.SetRange(Status, Fixture.GetProductionOrder().Status);
        Routing.SetRange("Prod. Order No.", Fixture.GetProductionOrder()."No.");
        Routing.FindSet();
        repeat
            if Routing.RecordId <> Fixture.GetRouting(1).RecordId then
                Result += '|' + Format(Routing.RecordId) + '|' + Format(Fixture.VendorRoutingProductionLineNo(Routing)) + '|' + Management.GetSubcontractorNo(Routing);
        until Routing.Next() = 0;
        exit(Result);
    end;

    local procedure RunVendorRoutingMasterComponentFlow(Variant: Integer; Supply: Enum "Component Supply Method")
    var
        Component: Record "Prod. Order Component";
        BeforeComponent: Record "Prod. Order Component";
        ExpectedLocation: Code[10];
        Round: Integer;
    begin
        for Round := 1 to 2 do begin
            Fixture.SetVendorRoutingMaster('');
            case Round of
                2:
                    Fixture.SetVendorRoutingMaster(Fixture.GetVendor(3)."No.");
            end;
            Fixture.FilterVendorRoutingComponents(Component);
            Component.FindSet();
            repeat
                Component.Validate("Component Supply Method", Component."Component Supply Method"::"Transfer to Vendor");
                Component.Modify(true);
                case Variant of
                    3, 4, 5:
                        begin
                            Component.Validate("Routing Link Code", '');
                            Component.Modify(true);
                            Component.Validate("Component Supply Method", Supply);
                            Component.Modify(true);
                        end;
                end;
                Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
                BeforeComponent := Component;
                Assert.AreEqual(Fixture.GetMainLocation().Code, Component."Location Code", 'The focal validation must start with real MAIN components.');
                case Variant of
                    1, 2:
                        Component.Validate("Component Supply Method", Supply);
                    3, 4, 5:
                        Component.Validate("Routing Link Code", Fixture.GetLinkCode());
                end;
                Component.Modify(true);
                Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
                ExpectedLocation := Fixture.GetMainLocation().Code;
                case Round of
                    2:
                        case Variant of
                            1, 2, 4, 5:
                                ExpectedLocation := Fixture.GetVendor(2)."Subc. Location Code";
                        end;
                end;
                VerifyVendorRoutingMasterComponent(Component, BeforeComponent, ExpectedLocation, Variant);
            until Component.Next() = 0;
        end;
        Fixture.VerifySelectedEligibility(Fixture.GetVendor(2)."No.", true);
    end;

    local procedure VerifyVendorRoutingMasterComponent(Component: Record "Prod. Order Component"; BeforeComponent: Record "Prod. Order Component"; ExpectedLocation: Code[10]; Variant: Integer)
    begin
        Assert.AreEqual(ExpectedLocation, Component."Location Code", 'Only eligible non-transfer supply may resolve the accepted vendor destination.');
        Assert.AreEqual(BeforeComponent."Bin Code", Component."Bin Code", 'Native bin semantics must survive.');
        Assert.AreEqual(BeforeComponent."Subc. Orig. Bin Code", Component."Subc. Orig. Bin Code", 'Saved bin must survive.');
        Assert.AreEqual(BeforeComponent."Flushing Method", Component."Flushing Method", 'Pick+Manual must survive.');
        Assert.AreEqual(BeforeComponent."Expected Qty. (Base)", Component."Expected Qty. (Base)", 'Demand must not change.');
        Assert.AreEqual(BeforeComponent."Quantity per", Component."Quantity per", 'BOM quantity must not change.');
        Assert.AreEqual(Fixture.GetLinkCode(), Component."Routing Link Code", 'The focal validation must retain the real production link.');
        case ExpectedLocation of
            Fixture.GetMainLocation().Code:
                Assert.AreEqual(BeforeComponent."Subc. Original Location Code", Component."Subc. Original Location Code", 'Disabled or Transfer-to-Vendor consumers must not change the original location.');
            else
                Assert.AreEqual(Fixture.GetMainLocation().Code, Component."Subc. Original Location Code", 'Restored non-transfer supply must remember MAIN.');
        end;
        case Variant of
            4, 5:
                begin
                    Assert.AreEqual(Fixture.GetRouting(1)."Starting Date", Component."Due Date", 'Routing-link validation must keep native operation scheduling.');
                    Assert.AreEqual(Fixture.GetRouting(1)."Starting Time", Component."Due Time", 'Routing-link validation must keep native operation time.');
                end;
        end;
    end;

    local procedure CreatePreconfiguredConsignmentComponent(var Component: Record "Prod. Order Component")
    begin
        Fixture.FilterVendorRoutingComponents(Component);
        Component.FindLast();
        Component.Validate("Component Supply Method", Component."Component Supply Method"::"Consignment at Vendor");
        Component.Modify(true);
        Component.Get(Component.Status, Component."Prod. Order No.", Component."Prod. Order Line No.", Component."Line No.");
        Assert.AreEqual(Fixture.GetVendor(1)."Subc. Location Code", Component."Location Code", 'Native supply validation must put the preconfigured component at V1.');
        Assert.AreEqual(Fixture.GetMainLocation().Code, Component."Subc. Original Location Code", 'The preconfigured component must retain its genuine shop-floor origin.');
    end;

    local procedure VerifyPreconfiguredConsignmentComponent(var Component: Record "Prod. Order Component"; BeforeComponent: Record "Prod. Order Component"; ExpectedLocation: Code[10])
    begin
        Component.Get(BeforeComponent.Status, BeforeComponent."Prod. Order No.", BeforeComponent."Prod. Order Line No.", BeforeComponent."Line No.");
        Assert.AreEqual(ExpectedLocation, Component."Location Code", 'A vendor choice must not relocate existing consignment.');
        Assert.AreEqual(BeforeComponent.SystemRowVersion, Component.SystemRowVersion, 'A vendor choice must not write an existing consignment component.');
        Assert.AreEqual(BeforeComponent."Subc. Original Location Code", Component."Subc. Original Location Code", 'Changing subcontractor must retain the shop-floor origin.');
        Assert.AreEqual(BeforeComponent."Subc. Orig. Bin Code", Component."Subc. Orig. Bin Code", 'Changing subcontractor must retain the original bin.');
        Assert.AreEqual(BeforeComponent."Flushing Method", Component."Flushing Method", 'Changing subcontractor must preserve flushing.');
        Assert.AreEqual(BeforeComponent."Component Supply Method", Component."Component Supply Method", 'Changing subcontractor must preserve supply method.');
        Assert.AreEqual(BeforeComponent."Quantity per", Component."Quantity per", 'Changing subcontractor must preserve BOM demand.');
        Assert.AreEqual(BeforeComponent."Expected Qty. (Base)", Component."Expected Qty. (Base)", 'Changing subcontractor must preserve expected base quantity.');
        Assert.AreEqual(BeforeComponent."Remaining Qty. (Base)", Component."Remaining Qty. (Base)", 'Changing subcontractor must preserve remaining base quantity.');
    end;

    local procedure PrepareVendorRoutingResidualPurchase(var Header: Record "Purchase Header"; var Line: Record "Purchase Line")
    begin
        Fixture.CreateWithOtherOrder(0, 12);
        Fixture.PrepareVendorRoutingResidualPurchaseFromFixture(Header, Line);
    end;

    local procedure PrepareVendorRoutingStaleVariant()
    var
        ProductionLine: Record "Prod. Order Line";
        Variant: Record "Item Variant";
    begin
        Fixture.CreateWithOtherOrder(0, 12);
        LibraryInventory.CreateItemVariant(Variant, Fixture.GetItem()."No.");
        ProductionLine.Get(Fixture.GetProductionOrder().Status, Fixture.GetSuggestion()."Prod. Order No.", Fixture.GetSuggestion()."Prod. Order Line No.");
        ProductionLine.Validate("Variant Code", Variant.Code);
        ProductionLine.Modify(true);
        Assert.AreEqual(Fixture.GetSuggestion()."Routing No.", ProductionLine."Routing No.", 'The stale variant must not be hidden by a routing mismatch.');
        Assert.AreEqual(Fixture.GetSuggestion()."Routing Reference No.", ProductionLine."Routing Reference No.", 'The stale variant must retain its routing reference.');
        Assert.AreNotEqual(Fixture.GetSuggestion()."Variant Code", ProductionLine."Variant Code", 'The persisted variant must differ from the saved suggestion.');
    end;

    local procedure VendorRoutingStaleState(): Text
    var
        ProductionOrder: Record "Production Order";
        ProductionLine: Record "Prod. Order Line";
        Suggestion: Record "Requisition Line";
        TransferHeader: Record "Transfer Header";
        TransferLine: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        DirectLine: Record "Direct Trans. Line";
        WIP: Record "Subcontractor WIP Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
    begin
        ProductionOrder.Get(Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.");
        ProductionLine.Get(Fixture.GetProductionOrder().Status, Fixture.GetSuggestion()."Prod. Order No.", Fixture.GetSuggestion()."Prod. Order Line No.");
        Suggestion.Get(Fixture.GetSuggestion()."Worksheet Template Name", Fixture.GetSuggestion()."Journal Batch Name", Fixture.GetSuggestion()."Line No.");
        exit(Format(ProductionOrder.SystemRowVersion) + '|' + Format(ProductionLine.SystemRowVersion) +
            '|' + ProductionLine."Item No." + '|' + ProductionLine."Variant Code" +
            '|' + Format(Suggestion.SystemRowVersion) + '|' + Suggestion."Vendor No." +
            '|' + Suggestion."No." + '|' + Suggestion."Variant Code" +
            Fixture.VendorRoutingRowVersions() + Fixture.VendorRoutingPurchaseState() +
            StrSubstNo(TransferArtifactCountsTok, TransferHeader.Count(), TransferLine.Count(), Shipment.Count(),
                Receipt.Count(), DirectLine.Count(), WIP.Count(), ItemEntry.Count()));
    end;

    local procedure VerifyVendorRoutingStaleRefusal(BeforeState: Text; ExpectedErrorCode: Text)
    begin
        Assert.ExpectedErrorCode(ExpectedErrorCode);
        Assert.ExpectedError('Recalculate the subcontracting worksheet');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.AreEqual(0, Fixture.GetVendorQuestionCount(), 'A stale suggestion must be rejected before the vendor question.');
        Assert.AreEqual(BeforeState, VendorRoutingStaleState(), 'A stale suggestion must not write production, purchasing, components or transfers.');
        Fixture.VerifyWorksheetVendor(Fixture.GetVendor(1)."No.", Fixture.GetMainLocation().Code);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
    end;

    local procedure VerifyVendorRoutingReusedPurchase(Header: Record "Purchase Header"; var Line: Record "Purchase Line")
    begin
        Line.Get(Line."Document Type", Line."Document No.", Line."Line No.");
        Assert.AreEqual(Header."No.", Line."Document No.", 'Same-vendor carryout must retain the original purchase order.');
        Assert.AreEqual(Fixture.GetVendor(1)."No.", Line."Buy-from Vendor No.", 'The existing order must retain vendor A.');
        Assert.AreEqual(12, Line.Quantity, 'Same-vendor carryout must extend the existing line to total demand.');
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), Header, Line);
        Assert.AreEqual(1, Line.Count(), 'Same-vendor reuse must not create another purchase service line.');
    end;

    local procedure VerifyVendorRoutingReuseSuggestion(Line: Record "Purchase Line")
    begin
        Assert.AreEqual(Fixture.GetVendor(1)."No.", Fixture.GetSuggestion()."Vendor No.", 'Unchanged routing must still purchase from A.');
        Assert.AreEqual(Fixture.GetSuggestion()."Action Message"::"Change Qty.", Fixture.GetSuggestion()."Action Message", 'The existing same-vendor order remains eligible for quantity changes.');
        Assert.AreEqual(Line."Document No.", Fixture.GetSuggestion()."Ref. Order No.", 'The suggestion must reference the eligible same-vendor header.');
        Assert.AreEqual(Line."Line No.", Fixture.GetSuggestion()."Ref. Line No.", 'The suggestion must reference the eligible same-vendor line.');
        Assert.AreEqual(12, Fixture.GetSuggestion().Quantity, 'The quantity-change suggestion must include the existing four and uncovered eight.');
    end;

    [ConfirmHandler]
    procedure VendorRoutingConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Fixture.ConfirmExpectedQuestion(Question, Reply);
    end;

    [PageHandler]
    procedure VendorRoutingCardHandler(var VendorCard: TestPage "Vendor Card")
    begin
        Fixture.CheckVendorCard(VendorCard);
    end;

    [MessageHandler]
    procedure VendorRoutingUpdateMessageHandler(Message: Text[1024])
    begin
        Assert.AreEqual('Successfully updated.', Message, 'Only the native work-center component-update message is expected.');
    end;

    [RequestPageHandler]
    procedure VendorRoutingCalculateHandler(var Calculate: TestRequestPage "Subc. Calculate Subcontracts")
    begin
        Fixture.CalculateSubcontracts(Calculate);
    end;

    [RequestPageHandler]
    procedure VendorRoutingCarryOutHandler(var CarryOut: TestRequestPage "Carry Out Action Msg. - Req.")
    begin
        Fixture.CarryOutOrders(CarryOut);
    end;

    [PageHandler]
    procedure VendorRoutingTransferHandler(var TransferOrder: TestPage "Transfer Order")
    begin
        Fixture.CheckTransferOrder(TransferOrder);
    end;

    var
        Fixture: Codeunit "Subc. Vendor Routing Library";
        Assert: Codeunit Assert;
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryPlanning: Codeunit "Library - Planning";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        FinishWithMissingConsumptionQst: Label '%1 %2 has not been finished:\\  * Some consumption is still missing.\\ Do you still want to finish the order?', Comment = '%1 = production order table caption, %2 = production order number';
        ReopenProductionOrderQst: Label 'Do you want to reopen the production order %1 ?', Comment = '%1 = production order number';
        ProductionOrderReopenedQst: Label 'The production order is reopened and moved to the %1 Production Order with status Released.\\Do you want to open the production order?', Comment = '%1 = production order number';
        TransferArtifactCountsTok: Label '|H%1|L%2|S%3|R%4|D%5|W%6|I%7', Locked = true, Comment = '%1 = transfer header count, %2 = transfer line count, %3 = transfer shipment line count, %4 = transfer receipt line count, %5 = direct transfer line count, %6 = subcontractor WIP ledger entry count, %7 = item ledger entry count';
}
