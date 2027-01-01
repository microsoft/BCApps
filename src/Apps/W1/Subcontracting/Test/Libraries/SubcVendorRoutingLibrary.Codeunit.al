// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Requisition;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Family;
using Microsoft.Manufacturing.ProductionBOM;
using Microsoft.Manufacturing.Routing;
using Microsoft.Manufacturing.Setup;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Manufacturing.Wizard;
using Microsoft.Manufacturing.WorkCenter;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Vendor;
using System.Environment.Configuration;
using System.TestLibraries.Utilities;

codeunit 140009 "Subc. Vendor Routing Library"
{
    Access = Internal;

    procedure SetTestCodeunit(CodeunitId: Integer)
    begin
        TestCodeunitId := CodeunitId;
    end;

    procedure InitializeSetup()
    begin
        Clear(SubcWarehouseLibrary);
        LibraryTestInitialize.OnTestInitialize(TestCodeunitId);
        LibraryVariableStorage.Clear();
        LibrarySetupStorage.Restore();

        SubcontractingMgmtLibrary.Initialize();
        LibraryMfgManagement.Initialize();

        InitializeSuite();
    end;

    procedure InitializeSuite()
    begin
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(TestCodeunitId);

        SubSetupLibrary.InitSetupFields();
        SubSetupLibrary.ConfigureSubManagementForNothingPresentScenario("Prod. Definition Display"::Hide, "Prod. Definition Display"::Hide);
        LibraryERMCountryData.CreateVATData();
        SubSetupLibrary.InitialSetupForGenProdPostingGroup();

        IsInitialized := true;
        Commit();

        LibraryTestInitialize.OnAfterTestSuiteInitialize(TestCodeunitId);
    end;

    local procedure InitializeSummaryPurchasing()
    begin
        InitializeSetup();
        SubcontractingMgmtLibrary.UpdateSubMgmtSetup_ComponentAtLocation("Components at Location"::Purchase);
        SubcWarehouseLibrary.UpdateSubMgmtSetupWithReqWkshTemplate();
        LibraryERMCountryData.UpdateGeneralPostingSetup();
    end;

    procedure InvalidateSuggestionOperation()
    begin
        VRReq."Operation No." := 'MISSING';
        VRReq.Modify(true);
    end;

    procedure ChangeSuggestionLocation()
    begin
        VRReq.Validate("Location Code", VRWest.Code);
        VRReq.Modify(true);
    end;

    procedure ChangeSuggestionWorkCenter()
    begin
        VRReq."Work Center No." := VRWorkCenter[2]."No.";
        VRReq.Modify(true);
    end;

    procedure ChangeSuggestionRoutingReference()
    begin
        VRReq."Routing Reference No." += 1;
        VRReq.Modify(true);
    end;

    procedure ChangeSuggestionProductionLine()
    begin
        VRReq."Prod. Order Line No." += 1;
        VRReq.Modify(true);
    end;

    procedure ValidateSuggestionVendor(ExpectedVendor: Code[20])
    begin
        VRReq.Validate("Vendor No.", ExpectedVendor);
        VRReq.Modify(true);
    end;

    procedure ChangeOrdinaryVendorLocation()
    begin
        VRVendor[1].Validate("Location Code", VRWest.Code);
        VRVendor[1].Modify(true);
    end;

    procedure ValidateRoutingIdentity(Variant: Integer)
    begin
        case Variant of
            1:
                VRRouting[1].Validate(Type, VRRouting[1].Type);
            2:
                VRRouting[1].Validate("No.", VRRouting[1]."No.");
            3:
                begin
                    LibraryVariableStorage.Enqueue(StrSubstNo(
                        ChangeWorkCenterQst, VRLink.Code));
                    LibraryVariableStorage.Enqueue(true);
                    VRRouting[1].Validate("No.", VRWorkCenter[2]."No.");
                end;
            4:
                VRRouting[1].Validate(Type, VRRouting[1].Type::"Machine Center");
        end;
        VRRouting[1].Modify(true);
    end;

    procedure BlockVendorPayments()
    begin
        VRVendor[2].Validate("Privacy Blocked", false);
        VRVendor[2].Validate(Blocked, VRVendor[2].Blocked::Payment);
        VRVendor[2].Modify(true);
        VerifyVendorBlock(VRVendor[2].Blocked::Payment, false);
    end;

    procedure BlockVendor()
    begin
        VRVendor[2].Validate(Blocked, VRVendor[2].Blocked::All);
        VRVendor[2].Modify(true);
        VerifyVendorBlock(VRVendor[2].Blocked::All, false);
    end;

    procedure PrivacyBlockVendor()
    begin
        VRVendor[2].Validate(Blocked, VRVendor[2].Blocked::" ");
        VRVendor[2].Validate("Privacy Blocked", true);
        VRVendor[2].Modify(true);
        VerifyVendorBlock(VRVendor[2].Blocked::All, true);
    end;

    local procedure VerifyVendorBlock(ExpectedBlock: Enum "Vendor Blocked"; ExpectedPrivacy: Boolean)
    begin
        VRVendor[2].Get(VRVendor[2]."No.");
        Assert.AreEqual(ExpectedBlock, VRVendor[2].Blocked, 'The persisted purchasing restriction must match the scenario.');
        Assert.AreEqual(ExpectedPrivacy, VRVendor[2]."Privacy Blocked", 'The persisted privacy restriction must match the scenario.');
    end;

    procedure AssignTargetPurchase(TargetPurchase: Record "Purchase Header")
    begin
        VRReq.Validate("Ref. Order No.", TargetPurchase."No.");
        VRReq.Modify(true);
    end;

    procedure EnableParallelWIPTransfer()
    begin
        ReloadVendorRoutingOperation(VRRouting[1]);
        ReloadVendorRoutingOperation(VRRouting[3]);
        VRRouting[1].CalcFields(Subcontracting);
        VRRouting[3].CalcFields(Subcontracting);
        Assert.IsTrue(VRRouting[1].Subcontracting and VRRouting[3].Subcontracting, 'Both predecessors remain genuine subcontracting Work Centers.');
        VRRouting[1].Validate("Transfer WIP Item", true);
        VRRouting[3].Validate("Transfer WIP Item", true);
    end;

    procedure ShareSubcontractingLocation()
    begin
        VRVendor[5].Validate("Subc. Location Code", VRVendor[1]."Subc. Location Code");
        VRVendor[5].Modify(true);
    end;

    procedure FindRebuiltOperation()
    begin
        FindVendorRoutingOperation(VRProdOrder, '10', VRRouting[1]);
    end;

    procedure RefreshProductionLines()
    begin
        LibraryManufacturing.RefreshProdOrder(VRProdOrder, false, false, true, true, false);
    end;

    procedure RebuildRouting()
    begin
        LibraryManufacturing.RefreshProdOrder(VRProdOrder, false, false, true, false, false);
    end;

    procedure SetPriceVendor(VendorNo: Code[20])
    begin
        VRRouting[1].Validate("Vendor No. Subc. Price", VendorNo);
        VRRouting[1].Modify(true);
    end;

    procedure VerifySelectedVendor(ExpectedVendor: Code[20])
    begin
        VerifyEffectiveVendor(VRRouting[1], ExpectedVendor);
    end;

    procedure VerifySelectedEligibility(ExpectedVendor: Code[20]; ExpectedEnabled: Boolean)
    begin
        VerifyVendorRoutingEligibility(VRRouting[1], ExpectedVendor, ExpectedEnabled);
    end;

    procedure ReloadOperation(OperationIndex: Integer)
    begin
        ReloadVendorRoutingOperation(VRRouting[OperationIndex]);
    end;

    procedure SelectSuggestion()
    begin
        VRReq.SetRecFilter();
    end;

    procedure RestoreSavedSuggestion(SavedSuggestion: Record "Requisition Line")
    begin
        VRReq.Reset();
        VRReq.Get(SavedSuggestion."Worksheet Template Name", SavedSuggestion."Journal Batch Name", SavedSuggestion."Line No.");
        Assert.AreEqual(SavedSuggestion.SystemId, VRReq.SystemId, 'Carryout must retain the same saved suggestion.');
    end;

    procedure CarryOutSuggestion()
    begin
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(VRReq);
    end;

    procedure VerifyNoSuggestion()
    begin
        Assert.RecordIsEmpty(VRReq);
    end;

    procedure DeleteSuggestion()
    begin
        VRReq.Delete(true);
    end;

    procedure VerifySuggestionVendorCleared()
    begin
        VRReq.TestField("Vendor No.", '');
    end;

    procedure Enqueue(Value: Variant)
    begin
        LibraryVariableStorage.Enqueue(Value);
    end;

    procedure AssertEmpty()
    begin
        LibraryVariableStorage.AssertEmpty();
    end;

    procedure ConfirmExpectedQuestion(Question: Text[1024]; var Reply: Boolean)
    var
        ExpectedQuestion: Text;
    begin
        ExpectedQuestion := LibraryVariableStorage.DequeueText();
        Assert.AreEqual(ExpectedQuestion, Question, 'Reject every unexpected or partially matched confirmation.');
        Reply := LibraryVariableStorage.DequeueBoolean();
        if StrPos(Question, 'Do you want to update the subcontractor on operation ') = 1 then
            VRVendorQuestionCount += 1;
    end;

    procedure CheckVendorCard(var VendorCard: TestPage "Vendor Card")
    begin
        VendorCard."No.".AssertEquals(LibraryVariableStorage.DequeueText());
        VendorCard.Close();
    end;

    procedure CalculateSubcontracts(var Calculate: TestRequestPage "Subc. Calculate Subcontracts")
    begin
        VRCalculateCallbackCount += 1;
        Calculate."Prod. Order Routing Line".SetFilter("Prod. Order No.", VRProdOrder."No.");
        Calculate."Work Center".SetFilter("No.", VRWorkCenter[1]."No.");
        Calculate."Only Operations Ready to Start".SetValue(false);
        Calculate.OK().Invoke();
    end;

    procedure CarryOutOrders(var CarryOut: TestRequestPage "Carry Out Action Msg. - Req.")
    begin
        VRCarryOutCallbackCount += 1;
        CarryOut.PrintOrders.SetValue(false);
        CarryOut.OK().Invoke();
    end;

    procedure GetRouting(Index: Integer): Record "Prod. Order Routing Line"
    begin
        exit(VRRouting[Index]);
    end;

    procedure GetVendor(Index: Integer): Record Vendor
    begin
        exit(VRVendor[Index]);
    end;

    procedure GetWorkCenter(Index: Integer): Record "Work Center"
    begin
        exit(VRWorkCenter[Index]);
    end;

    procedure GetProductionOrder(): Record "Production Order"
    begin
        exit(VRProdOrder);
    end;

    procedure GetOtherOrder(): Record "Production Order"
    begin
        exit(VROtherOrder);
    end;

    procedure GetItem(): Record Item
    begin
        exit(VRItem);
    end;

    procedure GetSuggestion(): Record "Requisition Line"
    begin
        exit(VRReq);
    end;

    procedure GetVendorQuestionCount(): Integer
    begin
        exit(VRVendorQuestionCount);
    end;

    procedure GetCalculateCount(): Integer
    begin
        exit(VRCalculateCallbackCount);
    end;

    procedure GetCarryOutCount(): Integer
    begin
        exit(VRCarryOutCallbackCount);
    end;

    procedure GetMainLocation(): Record Location
    begin
        exit(VRMain);
    end;

    procedure GetEastCode(): Code[10]
    begin
        exit(VREast.Code);
    end;

    procedure GetWestCode(): Code[10]
    begin
        exit(VRWest.Code);
    end;

    procedure GetLinkCode(): Code[10]
    begin
        exit(VRLink.Code);
    end;

    procedure PrepareSameIdentityVariantSources(CreateOldReturn: Boolean; var ProductionLine: Record "Prod. Order Line"; var OldPurchase: Record "Purchase Header"; var OldLine: Record "Purchase Line"; var Purchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    var
        VariantA: Record "Item Variant";
        VariantB: Record "Item Variant";
        Forward: Record "Transfer Header";
        CurrentLine: Record "Purchase Line";
    begin
        CreateWithOtherOrder(1, 12);
        ProductionLine.Get(VRProdOrder.Status, VRReq."Prod. Order No.", VRReq."Prod. Order Line No.");
        Assert.AreEqual(VRProdOrder."No.", ProductionLine."Prod. Order No.", 'The calculated native suggestion must identify the selected production order.');
        Assert.AreEqual(VRReq."No.", ProductionLine."Item No.", 'The calculated native suggestion must identify the production item.');
        Assert.AreEqual(VRReq."Variant Code", ProductionLine."Variant Code", 'The initial variant must come from the actual native suggestion.');
        Assert.AreEqual(VRRouting[1]."Routing No.", ProductionLine."Routing No.", 'The selected line must retain the native routing.');
        Assert.AreEqual(VRRouting[1]."Routing Reference No.", ProductionLine."Routing Reference No.", 'The selected line must retain the native routing reference.');
        LibraryInventory.CreateItemVariant(VariantA, VRItem."No.");
        LibraryInventory.CreateItemVariant(VariantB, VRItem."No.");
        ProductionLine.Validate("Variant Code", VariantA.Code);
        ProductionLine.Modify(true);
        CreateNativeScopedPurchase(ProductionLine, VRRouting[1], OldPurchase, OldLine);
        OldLine.Validate(Quantity, 4);
        OldLine.Modify(true);
        CreateAuthorScopedNativeForward(OldLine);
        FindVendorRoutingTransfer(OldPurchase, VRMain.Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        if CreateOldReturn then begin
            CreateVendorRoutingReturn(OldPurchase);
            VerifyNativeReturnUOM(OldLine, OldPurchase."Subc. Location Code", VRItem."Base Unit of Measure", 4, 4, 4);
        end;
        ProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        ProductionLine.CalcFields("Reserved Quantity", "Reserved Qty. (Base)", "Put-away Qty. (Base)");
        Assert.AreEqual(0, ProductionLine."Finished Quantity", 'WIP receipt must not create finished production output.');
        Assert.AreEqual(0, ProductionLine."Reserved Quantity", 'The native production variant edit must have no output reservations.');
        Assert.AreEqual(0, ProductionLine."Reserved Qty. (Base)", 'The native production output base reservation must be zero.');
        Assert.AreEqual(0, ProductionLine."Put-away Qty. (Base)", 'The fixture must have no production warehouse output.');
        ProductionLine.Validate("Variant Code", VariantB.Code);
        ProductionLine.Modify(true);
        Commit();
        ProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        Assert.AreEqual(VariantB.Code, ProductionLine."Variant Code", 'B must genuinely persist before native B purchasing.');
        Assert.AreEqual(OldLine."Routing No.", ProductionLine."Routing No.", 'Native variant validation must preserve routing.');
        Assert.AreEqual(OldLine."Routing Reference No.", ProductionLine."Routing Reference No.", 'Native variant validation must preserve reference.');
        CreateAuthorScopedNativePurchase(ProductionLine, VRRouting[1], Purchase, PurchaseLine);
        Assert.AreEqual(8, PurchaseLine.Quantity, 'Native routing purchasing must create the remaining eight after the existing A service four, without faking a B association.');
        Assert.AreNotEqual(OldPurchase."No.", Purchase."No.", 'B must use a separate native purchase selection, not include stale A.');
        Assert.AreEqual(OldLine."Prod. Order No.", PurchaseLine."Prod. Order No.", 'Order must not mask the variant control.');
        Assert.AreEqual(OldLine."Prod. Order Line No.", PurchaseLine."Prod. Order Line No.", 'Production line must not mask the variant control.');
        Assert.AreEqual(OldLine."Routing Reference No.", PurchaseLine."Routing Reference No.", 'Reference must not mask the variant control.');
        Assert.AreEqual(OldLine."Routing No.", PurchaseLine."Routing No.", 'Routing must not mask the variant control.');
        Assert.AreEqual(OldLine."Operation No.", PurchaseLine."Operation No.", 'Source operation must not mask the variant control.');
        Assert.AreEqual(OldLine."No.", PurchaseLine."No.", 'Item must not mask the variant control.');
        Assert.AreEqual(OldPurchase."Subc. Location Code", Purchase."Subc. Location Code", 'A and B must share the same actual source location.');
        Assert.AreEqual(VariantB.Code, PurchaseLine."Variant Code", 'The native B purchase must match committed production B.');
        CreateAuthorScopedNativeForward(PurchaseLine);
        FindVendorRoutingTransfer(Purchase, VRMain.Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        CurrentLine.Get(OldLine."Document Type", OldLine."Document No.", OldLine."Line No.");
        Assert.AreEqual(OldLine.SystemRowVersion, CurrentLine.SystemRowVersion, 'Native B creation/posting must not rewrite the old A purchase.');
        Assert.AreEqual(VariantA.Code, CurrentLine."Variant Code", 'Old purchasing must retain A.');
        Assert.AreEqual(4, CurrentLine.Quantity, 'The native old service four must remain unchanged.');
        VerifyAuthorSourceWIP(OldLine, '10', Purchase."Subc. Location Code", 4);
        VerifyAuthorSourceWIP(PurchaseLine, '10', Purchase."Subc. Location Code", 8);
    end;

    procedure CreateAuthorScopedNativePurchase(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; var Purchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    var
        Creator: Codeunit "Subc. Purchase Order Creator";
    begin
        // Use the existing public native creation entry point, not the UI's optional ShowExistingPurchaseOrders dialog.
        Assert.AreEqual(1, Creator.CreateSubcontractingPurchaseOrderFromRoutingLine(Routing), 'Native routing creation must carry out exactly this production-line purchase.');
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseLine."Document Type"::Order);
        PurchaseLine.SetRange(Type, PurchaseLine.Type::Item);
        PurchaseLine.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        PurchaseLine.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        PurchaseLine.SetRange("Routing No.", Routing."Routing No.");
        PurchaseLine.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        PurchaseLine.SetRange("Operation No.", Routing."Operation No.");
        PurchaseLine.SetRange("No.", ProductionLine."Item No.");
        PurchaseLine.SetRange("Variant Code", ProductionLine."Variant Code");
        Assert.AreEqual(1, PurchaseLine.Count(), 'The native creator must persist a genuine matching item/variant/full-source purchase.');
        PurchaseLine.FindFirst();
        Purchase.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
    end;

    procedure CreateAuthorScopedNativeForward(PurchaseLine: Record "Purchase Line")
    var
        ProductionLine: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Purchase: Record "Purchase Header";
        WIP: Record "Subcontractor WIP Ledger Entry";
    begin
        PurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
        Purchase.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        ProductionLine.SetRange(Status, ProductionLine.Status::Released);
        ProductionLine.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        ProductionLine.SetRange("Line No.", PurchaseLine."Prod. Order Line No.");
        ProductionLine.SetRange("Routing No.", PurchaseLine."Routing No.");
        ProductionLine.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        ProductionLine.SetRange("Item No.", PurchaseLine."No.");
        ProductionLine.SetRange("Variant Code", PurchaseLine."Variant Code");
        Assert.AreEqual(1, ProductionLine.Count(), 'The actual native purchase must resolve to one exact current item/variant/order/line/routing/reference identity.');
        ProductionLine.FindFirst();
        Routing.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        Assert.AreEqual(PurchaseLine."Work Center No.", Routing."Work Center No.", 'The native purchase must identify the selected routing operation and work center.');
        EnsureVendorRoutingRoute(ProductionLine."Location Code", Purchase."Subc. Location Code");
        WIP.SetRange("Prod. Order Status", ProductionLine.Status);
        WIP.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        WIP.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        WIP.SetRange("Routing No.", Routing."Routing No.");
        WIP.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        WIP.SetRange("Operation No.", Routing."Previous Operation No.");
        WIP.SetRange("Item No.", ProductionLine."Item No.");
        WIP.SetRange("Variant Code", ProductionLine."Variant Code");
        WIP.SetRange("In Transit", false);
        WIP.SetFilter("Quantity (Base)", '>0');
        if WIP.FindSet() then
            repeat
                EnsureVendorRoutingRoute(WIP."Location Code", Purchase."Subc. Location Code");
            until WIP.Next() = 0;
        InvokeNativeVariantForward(Purchase);
    end;

    procedure VerifyAuthorSourceWIP(PurchaseLine: Record "Purchase Line"; OperationNo: Code[10]; SourceLocation: Code[10]; ExpectedBase: Decimal)
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
    begin
        Entry.SetRange("Prod. Order Status", VRProdOrder.Status);
        Entry.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        Entry.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        Entry.SetRange("Routing No.", PurchaseLine."Routing No.");
        Entry.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        Entry.SetRange("Operation No.", OperationNo);
        Entry.SetRange("Item No.", PurchaseLine."No.");
        Entry.SetRange("Variant Code", PurchaseLine."Variant Code");
        Entry.SetRange("Location Code", SourceLocation);
        Entry.SetRange("In Transit", false);
        Assert.IsFalse(Entry.IsEmpty(), 'The fixture must have genuine native posted source evidence with the complete item/variant identity.');
        Entry.CalcSums("Quantity (Base)");
        Assert.AreEqual(ExpectedBase, Entry."Quantity (Base)", 'Only the exact persisted source identity may contribute physical WIP.');
    end;

    procedure InvokeNativeVariantForward(Purchase: Record "Purchase Header")
    var
        PurchaseOrder: TestPage "Purchase Order";
    begin
        VRDisplayedPurchase := Purchase."No.";
        VRDisplayedReturn := false;
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(Purchase);
        PurchaseOrder.CreateTransfOrdToSubcontractor.Invoke();
        PurchaseOrder.Close();
    end;

    procedure ReplenishParallelWIP(Purchase: Record "Purchase Header"; Source20: Code[10]; Source30: Code[10])
    var
        Transfer: Record "Transfer Header";
    begin
        CreateVendorRoutingForward(Purchase);
        FindVendorRoutingTransfer(Purchase, Source20, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        FindVendorRoutingTransfer(Purchase, Source30, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
    end;

    procedure PrepareParallelWIPReceipts(var Purchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var Source20: Code[10]; var Source30: Code[10]; SourceQuantity: Decimal; OmitFirstDebit: Boolean)
    var
        Component: Record "Prod. Order Component";
        UnusedLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
    begin
        PrepareVendorRoutingOverlap(SourceQuantity, SourceQuantity, false, false, Purchase, PurchaseLine, UnusedLine, Source20, Source30);
        FilterVendorRoutingComponents(Component);
        Component.DeleteAll(true);
        CreateVendorRoutingForward(Purchase);
        if OmitFirstDebit then
            MoveVendorRoutingLocation(2, '');
        FindVendorRoutingTransfer(Purchase, Source20, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        FindVendorRoutingTransfer(Purchase, Source30, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        VerifyVendorRoutingWIP(VRRouting[4], Purchase."Subc. Location Code", false, 24);
    end;

    procedure CreateNativeScopedPurchase(ProductionLine: Record "Prod. Order Line"; Routing: Record "Prod. Order Routing Line"; var Header: Record "Purchase Header"; var Line: Record "Purchase Line")
    var
        RoutingPage: TestPage "Prod. Order Routing";
    begin
        LibraryVariableStorage.Enqueue('A purchase order was created.\\Do you want to view it?');
        LibraryVariableStorage.Enqueue(false);
        RoutingPage.OpenView();
        RoutingPage.GoToRecord(Routing);
        RoutingPage.CreateSubcontracting.Invoke();
        RoutingPage.Close();
        LibraryVariableStorage.AssertEmpty();
        Line.Reset();
        Line.SetRange("Document Type", Line."Document Type"::Order);
        Line.SetRange("Prod. Order No.", ProductionLine."Prod. Order No.");
        Line.SetRange("Prod. Order Line No.", ProductionLine."Line No.");
        Line.SetRange("Routing No.", Routing."Routing No.");
        Line.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        Line.SetRange("Operation No.", Routing."Operation No.");
        Line.SetRange(Type, Line.Type::Item);
        Line.SetRange("No.", ProductionLine."Item No.");
        Line.SetRange("Variant Code", ProductionLine."Variant Code");
        Assert.AreEqual(1, Line.Count(), 'The native routing action must create exactly this second-line/variant purchase.');
        Line.FindFirst();
        Header.Get(Line."Document Type", Line."Document No.");
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(Line."Gen. Bus. Posting Group", Line."Gen. Prod. Posting Group");
    end;

    procedure GetNativeReturnOriginal(PurchaseLine: Record "Purchase Line"; SourceLocation: Code[10]; var Line: Record "Transfer Line")
    begin
        Line.Reset();
        Line.SetRange("Subc. Purch. Order No.", PurchaseLine."Document No.");
        Line.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        Line.SetRange("Subc. Prod. Order No.", PurchaseLine."Prod. Order No.");
        Line.SetRange("Subc. Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        Line.SetRange("Subc. Routing No.", PurchaseLine."Routing No.");
        Line.SetRange("Subc. Routing Reference No.", PurchaseLine."Routing Reference No.");
        Line.SetRange("Subc. Operation No.", PurchaseLine."Operation No.");
        Line.SetRange("Item No.", PurchaseLine."No.");
        Line.SetRange("Variant Code", PurchaseLine."Variant Code");
        Line.SetRange("Transfer-from Code", SourceLocation);
        Line.SetRange("Transfer-to Code", VRMain.Code);
        Line.SetRange("Transfer WIP Item", true);
        Line.SetRange("Derived From Line No.", 0);
        Line.SetRange("Subc. Return Order", true);
        Assert.AreEqual(1, Line.Count(), 'A return must have one original with its complete current-operation source identity.');
        Line.FindFirst();
        Assert.AreEqual('', Line."Prev. Operation No.", 'Native returns must not be patched into forward-shaped claims.');
    end;

    procedure PrepareNativeUOMSerial(SourceBaseQuantity: Decimal; var PrecursorPurchase: Record "Purchase Header"; var SuccessorPurchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    var
        Forward: Record "Transfer Header";
    begin
        CreateWorksheet(1, 12);
        ChangeWorksheetVendor(VRVendor[2]."No.", true, true);
        CreateVendorRoutingPurchase(VRRouting[1], PrecursorPurchase, PurchaseLine);
        CreateVendorRoutingForward(PrecursorPurchase);
        FindVendorRoutingTransfer(PrecursorPurchase, VRMain.Code, false, Forward);
        SetVendorRoutingWIPShipment(Forward, SourceBaseQuantity, SourceBaseQuantity);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        VerifyVendorRoutingWIP(VRRouting[1], PrecursorPurchase."Subc. Location Code", false, SourceBaseQuantity);
        CreateVendorRoutingPurchase(VRRouting[4], SuccessorPurchase, PurchaseLine);
    end;

    procedure SetNativeProductionUOM(Factor: Decimal; DocumentQuantity: Decimal; var ItemUOM: Record "Item Unit of Measure")
    var
        ProductionLine: Record "Prod. Order Line";
    begin
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUOM, VRItem."No.", Factor);
        ProductionLine.Get(VRProdOrder.Status, VRProdOrder."No.", VendorRoutingProductionLineNo(VRRouting[1]));
        ProductionLine.Validate("Unit of Measure Code", ItemUOM.Code);
        ProductionLine.Validate(Quantity, DocumentQuantity);
        ProductionLine.Modify(true);
        Assert.AreEqual(Factor, ProductionLine."Qty. per Unit of Measure", 'Public production validation must resolve the genuine item UOM.');
        Assert.AreEqual(12, ProductionLine."Quantity (Base)", 'Opt-in production UOM must preserve the twelve-base demand.');
    end;

    procedure SetNativePurchaseUOM(var PurchaseLine: Record "Purchase Line"; Factor: Decimal; DocumentQuantity: Decimal; var ItemUOM: Record "Item Unit of Measure")
    begin
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUOM, PurchaseLine."No.", Factor);
        PurchaseLine.Validate("Unit of Measure Code", ItemUOM.Code);
        PurchaseLine.Validate(Quantity, DocumentQuantity);
        PurchaseLine.Modify(true);
        Assert.AreEqual(ItemUOM.Code, PurchaseLine."Unit of Measure Code", 'The subcontracting purchase must retain the selected document UOM.');
        Assert.AreEqual(0, PurchaseLine."Qty. per Unit of Measure", 'Native subcontracting purchases must retain their zero stored UOM factor.');
        Assert.AreEqual(0, PurchaseLine."Quantity (Base)", 'Native subcontracting purchases must not create item base demand.');
    end;

    procedure VerifyNativeForwardUOM(PurchaseLine: Record "Purchase Line"; PreviousOperation: Code[10]; SourceLocation: Code[10]; UOMCode: Code[10]; DocumentQuantity: Decimal; FullBase: Decimal; UnshippedBase: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        FilterVendorRoutingOverlapTuple(Line, PurchaseLine, PreviousOperation, SourceLocation);
#pragma warning disable AA0210 // The full purchase/source tuple bounds this UOM assertion.
        Line.SetRange("Unit of Measure Code", UOMCode);
#pragma warning restore AA0210
        Assert.AreEqual(1, Line.Count(), 'The native original must retain its exact purchase/production/routing/item/variant/source/UOM tuple.');
        Line.FindFirst();
        Assert.IsTrue(Line."Transfer WIP Item", 'Only a native WIP original may satisfy the physical claim.');
        Assert.AreEqual(DocumentQuantity, Line.Quantity, 'The persisted document quantity must be native-rounded, not bespoke downsized.');
        Assert.AreEqual(0, Line."Qty. per Unit of Measure", 'Intentional WIP stored factor zero must remain untouched.');
        Assert.AreEqual(0, Line."Quantity (Base)", 'Intentional WIP stored base zero is not the actual debit.');
        Assert.AreEqual(FullBase, Line.CalcBaseQty(Line.Quantity), 'Each original full quantity converts in its own real item UOM.');
        Assert.AreEqual(UnshippedBase, Line.CalcBaseQty(Line.Quantity - Line."Quantity Shipped"), 'Only original unshipped quantity claims physical stock.');
    end;

    procedure VerifyNativeReturnUOM(PurchaseLine: Record "Purchase Line"; SourceLocation: Code[10]; UOMCode: Code[10]; DocumentQuantity: Decimal; FullBase: Decimal; UnshippedBase: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        GetNativeReturnOriginal(PurchaseLine, SourceLocation, Line);
        Assert.AreEqual(UOMCode, Line."Unit of Measure Code", 'Native return insertion must use the production UOM.');
        Assert.AreEqual(DocumentQuantity, Line.Quantity, 'The persisted native return quantity must be exact.');
        Assert.AreEqual(0, Line."Qty. per Unit of Measure", 'Native WIP validation retains the intentional stored zero factor.');
        Assert.AreEqual(0, Line."Quantity (Base)", 'Stored base zero must not be used as the physical return claim.');
        Assert.AreEqual(FullBase, Line.CalcBaseQty(Line.Quantity), 'The native return full original converts in its own UOM.');
        Assert.AreEqual(UnshippedBase, Line.CalcBaseQty(Line.Quantity - Line."Quantity Shipped"), 'A derived or already shipped return is not a second spend.');
    end;

    procedure AcceptVendorRoutingOtherOrder()
    var
        SelectedOrder: Record "Production Order";
        SelectedRouting: Record "Prod. Order Routing Line";
    begin
        SelectedOrder := VRProdOrder;
        SelectedRouting := VRRouting[1];
        VRProdOrder := VROtherOrder;
        FindVendorRoutingOperation(VRProdOrder, SelectedRouting."Operation No.", VRRouting[1]);
        CalculateVendorRoutingSuggestions('');
        FindVendorRoutingSuggestion();
        ChangeWorksheetVendor(VRVendor[3]."No.", true, true);
        VerifyEffectiveVendor(VRRouting[1], VRVendor[3]."No.");
        VRProdOrder := SelectedOrder;
        VRRouting[1] := SelectedRouting;
        CalculateVendorRoutingSuggestions('');
        FindVendorRoutingSuggestion();
    end;

    procedure SetVendorRoutingMaster(VendorNo: Code[20])
    begin
        VRWorkCenter[1].Get(VRWorkCenter[1]."No.");
        VRWorkCenter[1].Validate("Subcontractor No.", VendorNo);
        VRWorkCenter[1].Modify(true);
        ReloadVendorRoutingOperation(VRRouting[1]);
    end;

    procedure ResetVendorRoutingTaskPrice()
    begin
        VRRouting[1].Validate("Standard Task Code", '');
        VRRouting[1].Validate("Direct Unit Cost", 11);
        VRRouting[1].Modify(true);
    end;

    procedure ValidateVendorRoutingTaskPrice()
    begin
        ReloadVendorRoutingOperation(VRRouting[1]);
        VRRouting[1].Validate("Standard Task Code", VRTask.Code);
        VRRouting[1].Modify(true);
        ReloadVendorRoutingOperation(VRRouting[1]);
    end;

    procedure VerifyVendorRoutingEligibility(var Routing: Record "Prod. Order Routing Line"; ExpectedVendor: Code[20]; ExpectedEnabled: Boolean)
    begin
        VerifyEffectiveVendor(Routing, ExpectedVendor);
        Routing.CalcFields(Subcontracting);
        Assert.AreEqual(ExpectedEnabled, Routing.Subcontracting, 'Public identity and native master-based eligibility must agree.');
    end;

    procedure VendorRoutingRowVersions(): Text
    var
        Routing: Record "Prod. Order Routing Line";
        Component: Record "Prod. Order Component";
        Result: Text;
    begin
        Routing.SetRange(Status, VRProdOrder.Status);
        Routing.SetFilter("Prod. Order No.", '%1|%2', VRProdOrder."No.", VROtherOrder."No.");
        Routing.FindSet();
        repeat
            Result += '|' + Format(Routing.RecordId) + '|' + Format(Routing.SystemRowVersion);
        until Routing.Next() = 0;
        Component.SetRange(Status, VRProdOrder.Status);
        Component.SetFilter("Prod. Order No.", '%1|%2', VRProdOrder."No.", VROtherOrder."No.");
        Component.FindSet();
        repeat
            Result += '|' + Format(Component.RecordId) + '|' + Format(Component.SystemRowVersion);
        until Component.Next() = 0;
        exit(Result);
    end;

    procedure VendorRoutingPurchaseState(): Text
    var
        Header: Record "Purchase Header";
        Line: Record "Purchase Line";
        Result: Text;
    begin
        Result := StrSubstNo(PurchaseArtifactCountsTok, Header.Count(), Line.Count());
        Line.SetRange("Prod. Order No.", VRProdOrder."No.");
        if Line.FindSet() then
            repeat
                Header.Get(Line."Document Type", Line."Document No.");
                Result += '|' + Format(Header.RecordId) + '|' + Format(Header.SystemRowVersion) +
                    '|' + Header."Buy-from Vendor No." + '|' + Header."Location Code" + '|' + Header."Subc. Location Code" +
                    '|' + Format(Line.RecordId) + '|' + Format(Line.SystemRowVersion) + '|' + Line."No." + '|' + Line."Variant Code" +
                    '|' + Format(Line.Quantity) + '|' + Format(Line."Quantity Received") + '|' + Line."Location Code" +
                    '|' + Line."Prod. Order No." + '|' + Format(Line."Prod. Order Line No.") +
                    '|' + Line."Routing No." + '|' + Format(Line."Routing Reference No.") + '|' + Line."Operation No.";
            until Line.Next() = 0;
        exit(Result);
    end;

    procedure PrepareVendorRoutingOverlap(Quantity20: Decimal; Quantity30: Decimal; WithSecondLine: Boolean; SamePurchase: Boolean; var Purchase: Record "Purchase Header"; var FirstLine: Record "Purchase Line"; var SecondLine: Record "Purchase Line"; var Source20: Code[10]; var Source30: Code[10])
    var
        PrecursorPurchase: Record "Purchase Header";
        PrecursorLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
        Predecessor: Record "Prod. Order Routing Line";
        SourceQuantity: Decimal;
        i: Integer;
    begin
        CreateProduction(2, 24);
        Source20 := VRVendor[1]."Subc. Location Code";
        Source30 := VRVendor[5]."Subc. Location Code";
        CreateVendorRoutingPurchase(VRRouting[4], Purchase, FirstLine);
        FirstLine.Validate(Quantity, 12);
        FirstLine.Validate("Planning Flexibility", FirstLine."Planning Flexibility"::None);
        FirstLine.Modify(true);
        if WithSecondLine then
            CreateVendorRoutingOverlapRemainder(FirstLine, SamePurchase, SecondLine);
        for i := 1 to 2 do begin
            if i = 1 then begin
                Predecessor := VRRouting[1];
                SourceQuantity := Quantity20;
            end else begin
                Predecessor := VRRouting[3];
                SourceQuantity := Quantity30;
            end;
            CreateVendorRoutingPurchase(Predecessor, PrecursorPurchase, PrecursorLine);
            CreateVendorRoutingForward(PrecursorPurchase);
            FindVendorRoutingTransfer(PrecursorPurchase, VRMain.Code, false, Transfer);
            SetVendorRoutingWIPShipment(Transfer, SourceQuantity, SourceQuantity);
            LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        end;
        VerifyVendorRoutingWIP(VRRouting[1], Source20, false, Quantity20);
        VerifyVendorRoutingWIP(VRRouting[3], Source30, false, Quantity30);
        // Native posting debits only registered subcontracting locations, even while the effective predecessor vendor moves.
        MoveVendorRoutingLocation(2, Source20);
        MoveVendorRoutingLocation(3, Source30);
        MoveVendorRoutingLocation(1, VREast.Code);
        MoveVendorRoutingLocation(5, VRWest.Code);
    end;

    procedure CreateVendorRoutingOverlapRemainder(FirstLine: Record "Purchase Line"; SamePurchase: Boolean; var SecondLine: Record "Purchase Line")
    var
        ReqWkshTemplate: Record "Req. Wksh. Template";
    begin
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, VRBatch);
        CalculateVendorRoutingSuggestions('');
        VRReq.SetRange("Operation No.", VRRouting[4]."Operation No.");
        Assert.IsTrue(VRReq.FindFirst(), 'The real calculation must produce the remaining service demand.');
        VRReq.TestField(Quantity, 12);
        VRReq.TestField("Action Message", VRReq."Action Message"::New);
        VRReq.TestField("Ref. Line No.", 0);
        if SamePurchase then begin
            VRReq.Validate("Ref. Order No.", FirstLine."Document No.");
            VRReq.Modify(true);
        end;
        VRReq.SetRecFilter();
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(VRReq);
        SecondLine.SetRange("Document Type", FirstLine."Document Type");
        SecondLine.SetRange(Type, FirstLine.Type);
        SecondLine.SetRange("No.", FirstLine."No.");
        SecondLine.SetRange("Variant Code", FirstLine."Variant Code");
        SecondLine.SetRange("Prod. Order No.", FirstLine."Prod. Order No.");
        SecondLine.SetRange("Prod. Order Line No.", FirstLine."Prod. Order Line No.");
        SecondLine.SetRange("Routing No.", FirstLine."Routing No.");
        SecondLine.SetRange("Routing Reference No.", FirstLine."Routing Reference No.");
        SecondLine.SetRange("Operation No.", FirstLine."Operation No.");
        if SamePurchase then begin
            SecondLine.SetRange("Document No.", FirstLine."Document No.");
            SecondLine.SetFilter("Line No.", '>%1', FirstLine."Line No.");
        end else
            SecondLine.SetFilter("Document No.", '<>%1', FirstLine."Document No.");
        Assert.AreEqual(1, SecondLine.Count(), 'Native Carry Out must create one distinct service line, not enlarge the fixed first line.');
        SecondLine.FindFirst();
        SecondLine.TestField(Quantity, 12);
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(SecondLine."Gen. Bus. Posting Group", SecondLine."Gen. Prod. Posting Group");
        FirstLine.Get(FirstLine."Document Type", FirstLine."Document No.", FirstLine."Line No.");
        FirstLine.TestField(Quantity, 12);
        LibraryVariableStorage.AssertEmpty();
    end;

    procedure FilterVendorRoutingOverlapTuple(var Line: Record "Transfer Line"; PurchaseLine: Record "Purchase Line"; PreviousOperation: Code[10]; SourceLocation: Code[10])
    var
        Purchase: Record "Purchase Header";
    begin
        Purchase.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
        Line.Reset();
        Line.SetRange("Subc. Purch. Order No.", PurchaseLine."Document No.");
        Line.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        Line.SetRange("Subc. Prod. Order No.", PurchaseLine."Prod. Order No.");
        Line.SetRange("Subc. Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        Line.SetRange("Subc. Routing No.", PurchaseLine."Routing No.");
        Line.SetRange("Subc. Routing Reference No.", PurchaseLine."Routing Reference No.");
        Line.SetRange("Subc. Operation No.", PurchaseLine."Operation No.");
        Line.SetRange("Item No.", PurchaseLine."No.");
        Line.SetRange("Variant Code", PurchaseLine."Variant Code");
        Line.SetRange("Prev. Operation No.", PreviousOperation);
        Line.SetRange("Transfer-from Code", SourceLocation);
        Line.SetRange("Transfer-to Code", Purchase."Subc. Location Code");
        Line.SetRange("Transfer WIP Item", true);
        Line.SetRange("Derived From Line No.", 0);
        Line.SetRange("Subc. Return Order", false);
    end;

    procedure CreateWithOtherOrder(Topology: Integer; Quantity: Decimal)
    begin
        CreateWorksheet(Topology, Quantity);
        CreateVendorRoutingOrder(VROtherOrder, Quantity);
        VRBusinessBefore := VendorRoutingBusinessState();
        VRMastersBefore := VendorRoutingMasterState();
    end;

    procedure CreateWorksheet(Topology: Integer; Quantity: Decimal)
    var
        ReqWkshTemplate: Record "Req. Wksh. Template";
    begin
        CreateProduction(Topology, Quantity);
        SubcontractingMgmtLibrary.CreateReqWkshTemplateAndName(ReqWkshTemplate, VRBatch);
        RecalculateVendorRoutingSuggestion();
        Assert.AreEqual(Quantity, VRReq.Quantity, 'The calculated service demand must equal the production base quantity without scrap.');
    end;

    procedure RecalculateVendorRoutingSuggestion()
    begin
        CalculateVendorRoutingSuggestions('');
        FindVendorRoutingSuggestion();
    end;

    procedure CreateProduction(Topology: Integer; Quantity: Decimal)
    var
        BOMHeader: Record "Production BOM Header";
        BOMLine: Record "Production BOM Line";
        RoutingHeader: Record "Routing Header";
        RoutingLine: Record "Routing Line";
        InHouse: Record "Work Center";
        LibraryApplicationArea: Codeunit "Library - Application Area";
        ApplicationAreaMgmtFacade: Codeunit "Application Area Mgmt. Facade";
        i: Integer;
        ComponentOperation: Code[10];
    begin
        VRSavedWorkDate := WorkDate();
        WorkDate(DMY2Date(1, 10, 2027));
        InitializeSummaryPurchasing();
        LibraryApplicationArea.EnablePremiumSetup();
        ApplicationAreaMgmtFacade.RefreshExperienceTierCurrentCompany();
        Clear(VRVendor);
        Clear(VRWorkCenter);
        Clear(VRRouting);
        Clear(VRComponentItem);
        Clear(VROtherOrder);
        Clear(VRReq);
        Clear(VRBatch);
        VRVendorQuestionCount := 0;
        VRCalculateCallbackCount := 0;
        VRCarryOutCallbackCount := 0;
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(VRMain);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(VREast);
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(VRWest);
        for i := 1 to ArrayLen(VRVendor) do begin
            SubcontractingMgmtLibrary.CreateSubcontractor(VRVendor[i]);
            VRVendor[i].Validate("Location Code", '');
            VRVendor[i].Modify(true);
        end;
        VRVendor[2].Validate("Location Code", VREast.Code);
        VRVendor[2].Modify(true);
        CreateVendorRoutingWorkCenter(VRWorkCenter[1], VRVendor[1], 11);
        if Topology <> 0 then
            CreateVendorRoutingWorkCenter(VRWorkCenter[4], VRVendor[4], 11);
        LibraryManufacturing.CreateRoutingLink(VRLink);
        if Topology = 2 then begin
            CreateVendorRoutingWorkCenter(VRWorkCenter[3], VRVendor[5], 11);
            LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Parallel);
            LibraryMfgManagement.CreateWorkCenterWithCalendar(InHouse, 0);
            LibraryManufacturing.CalculateWorkCenterCalendar(InHouse, WorkDate(), DMY2Date(31, 10, 2027));
            LibraryManufacturing.CreateRoutingLine(RoutingHeader, RoutingLine, '', '10', RoutingLine.Type::"Work Center", InHouse."No.");
            RoutingLine.Validate("Next Operation No.", '20|30');
            RoutingLine.Modify(true);
            AddVendorRoutingMasterOperation(RoutingHeader, '20', VRWorkCenter[1]."No.", '10', '40', '');
            AddVendorRoutingMasterOperation(RoutingHeader, '30', VRWorkCenter[3]."No.", '10', '40', '');
            AddVendorRoutingMasterOperation(RoutingHeader, '40', VRWorkCenter[4]."No.", '20|30', '', VRLink.Code);
            ComponentOperation := '40';
        end else begin
            LibraryManufacturing.CreateRoutingHeader(RoutingHeader, RoutingHeader.Type::Serial);
            ComponentOperation := '10';
            if Topology = 1 then begin
                AddVendorRoutingMasterOperation(RoutingHeader, '10', VRWorkCenter[1]."No.", '', '40', '');
                AddVendorRoutingMasterOperation(RoutingHeader, '40', VRWorkCenter[4]."No.", '10', '', VRLink.Code);
                ComponentOperation := '40';
            end else
                AddVendorRoutingMasterOperation(RoutingHeader, '10', VRWorkCenter[1]."No.", '', '', VRLink.Code);
        end;
        RoutingHeader.Validate(Status, RoutingHeader.Status::Certified);
        RoutingHeader.Modify(true);
        LibraryInventory.CreateItem(VRItem);
        VerifyVendorRoutingBaseUOM(VRItem);
        VRItem.Validate("Replenishment System", VRItem."Replenishment System"::"Prod. Order");
        VRItem.Validate("Routing No.", RoutingHeader."No.");
        VRItem.Validate("Scrap %", 0);
        VRItem.Modify(true);
        LibraryManufacturing.CreateProductionBOMHeader(BOMHeader, VRItem."Base Unit of Measure");
        for i := 1 to ArrayLen(VRComponentItem) do begin
            LibraryInventory.CreateItem(VRComponentItem[i]);
            VerifyVendorRoutingBaseUOM(VRComponentItem[i]);
            VRComponentItem[i].Validate("Flushing Method", VRComponentItem[i]."Flushing Method"::"Pick + Manual");
            VRComponentItem[i].Validate("Scrap %", 0);
            VRComponentItem[i].Modify(true);
            LibraryManufacturing.CreateProductionBOMLine(BOMHeader, BOMLine, '', BOMLine.Type::Item, VRComponentItem[i]."No.", 1);
            BOMLine.Validate("Routing Link Code", VRLink.Code);
            BOMLine.Validate("Component Supply Method", BOMLine."Component Supply Method"::"Transfer to Vendor");
            BOMLine.Validate("Scrap %", 0);
            BOMLine.Modify(true);
        end;
        if Topology <> 0 then
            StockVendorRoutingComponents();
        BOMHeader.Validate(Status, BOMHeader.Status::Certified);
        BOMHeader.Modify(true);
        VRItem.Validate("Production BOM No.", BOMHeader."No.");
        VRItem.Modify(true);
        CreateVendorRoutingPrice(VRVendor[1]."No.", VRWorkCenter[1]."No.", '', 11);
        CreateVendorRoutingOrder(VRProdOrder, Quantity);
        if Topology = 2 then begin
            FindVendorRoutingOperation(VRProdOrder, '20', VRRouting[1]);
            FindVendorRoutingOperation(VRProdOrder, '30', VRRouting[3]);
        end else
            FindVendorRoutingOperation(VRProdOrder, '10', VRRouting[1]);
        FindVendorRoutingOperation(VRProdOrder, ComponentOperation, VRRouting[4]);
        VerifyVendorRoutingFixtureQuantities(Quantity);
    end;

    procedure StockVendorRoutingComponents()
    var
        i: Integer;
    begin
        for i := 1 to ArrayLen(VRComponentItem) do
            LibraryInventory.PostPositiveAdjustment(VRComponentItem[i], VRMain.Code, '', '', 100, WorkDate(), 1);
    end;

    procedure CreateAlternativeVendorRoutingWorkCenter()
    begin
        CreateVendorRoutingWorkCenter(VRWorkCenter[2], VRVendor[3], 33);
        CreateVendorRoutingPrice(VRVendor[3]."No.", VRWorkCenter[2]."No.", '', 33);
        VRMastersBefore := VendorRoutingMasterState();
    end;

    procedure CreateVendorRoutingTaskPrices()
    begin
        LibraryManufacturing.CreateStandardTask(VRTask);
        CreateVendorRoutingPrice(VRVendor[1]."No.", VRWorkCenter[1]."No.", VRTask.Code, 11);
        CreateVendorRoutingPrice(VRVendor[2]."No.", VRWorkCenter[1]."No.", VRTask.Code, 22);
        CreateVendorRoutingPrice(VRVendor[3]."No.", VRWorkCenter[1]."No.", VRTask.Code, 33);
    end;

    procedure CreateVendorRoutingFamilyFixture()
    var
        Family: Record Family;
        FamilyLine: Record "Family Line";
        OtherItem: Record Item;
    begin
        CreateWithOtherOrder(0, 12);
        LibraryManufacturing.CreateFamily(Family);
        LibraryManufacturing.CreateFamilyLine(FamilyLine, Family."No.", VRItem."No.", 12);
        LibraryInventory.CreateItem(OtherItem);
        LibraryManufacturing.CreateFamilyLine(FamilyLine, Family."No.", OtherItem."No.", 12);
        Family.Validate("Routing No.", VRItem."Routing No.");
        Family.Modify(true);
        Clear(VRProdOrder);
        SubcWarehouseLibrary.CreateAndRefreshProductionOrder(
            VRProdOrder, VRProdOrder.Status::Released, VRProdOrder."Source Type"::Family, Family."No.", 1, VRMain.Code);
        FindVendorRoutingOperation(VRProdOrder, '10', VRRouting[1]);
        VRRouting[1].TestField("Routing Reference No.", 0);
        VRRouting[4] := VRRouting[1];
        CalculateVendorRoutingSuggestions('');
        VRReq.SetRange("No.", VRItem."No.");
        FindVendorRoutingSuggestion();
        VRReq.TestField("Routing Reference No.", 0);
        VRReq.TestField("Action Message", VRReq."Action Message"::New);
    end;

    local procedure CreateVendorRoutingWorkCenter(var WorkCenter: Record "Work Center"; Vendor: Record Vendor; Price: Decimal)
    begin
        LibraryMfgManagement.CreateSubcontractingWorkCenterWithCalendar(WorkCenter);
        WorkCenter.Validate(Name, CopyStr('Routing vendor ' + Vendor."No.", 1, MaxStrLen(WorkCenter.Name)));
        WorkCenter.Validate("Name 2", CopyStr('Second name ' + Vendor."No.", 1, MaxStrLen(WorkCenter."Name 2")));
        WorkCenter.Validate("Subcontractor No.", Vendor."No.");
        WorkCenter.Validate("Unit Cost Calculation", WorkCenter."Unit Cost Calculation"::Units);
        WorkCenter.Validate("Direct Unit Cost", Price);
        WorkCenter.Validate("Indirect Cost %", 0);
        WorkCenter.Validate("Overhead Rate", 0);
        WorkCenter.Modify(true);
        LibraryManufacturing.CalculateWorkCenterCalendar(WorkCenter, WorkDate(), DMY2Date(31, 10, 2027));
    end;

    local procedure VerifyVendorRoutingBaseUOM(Item: Record Item)
    var
        ItemUOM: Record "Item Unit of Measure";
    begin
        Item.TestField("Base Unit of Measure");
        ItemUOM.Get(Item."No.", Item."Base Unit of Measure");
        Assert.AreEqual(1, ItemUOM."Qty. per Unit of Measure", 'Native item creation must give one base unit per document unit.');
    end;

    local procedure VerifyVendorRoutingFixtureQuantities(Quantity: Decimal)
    var
        ProductionLine: Record "Prod. Order Line";
        Component: Record "Prod. Order Component";
    begin
        ProductionLine.Get(VRProdOrder.Status, VRProdOrder."No.", VendorRoutingProductionLineNo(VRRouting[1]));
        Assert.AreEqual(VRItem."Base Unit of Measure", ProductionLine."Unit of Measure Code", 'Production must use the native base UOM.');
        Assert.AreEqual(1, ProductionLine."Qty. per Unit of Measure", 'Production quantity must convert one-to-one.');
        Assert.AreEqual(Quantity, ProductionLine."Quantity (Base)", 'The refreshed production base quantity must equal the intended demand.');
        FilterVendorRoutingComponents(Component);
        Assert.AreEqual(2, Component.Count(), 'Both real BOM components must survive refresh.');
        Component.FindSet();
        repeat
            Assert.AreEqual(1, Component."Quantity per", 'Both certified BOM links must retain quantity per one.');
            Assert.AreEqual(1, Component."Qty. per Unit of Measure", 'Each component must use one base unit per document unit.');
            Assert.AreEqual(Quantity, Component."Expected Qty. (Base)", 'Each refreshed component must require the complete production quantity.');
        until Component.Next() = 0;
    end;

    local procedure AddVendorRoutingMasterOperation(var Header: Record "Routing Header"; Operation: Code[10]; WorkCenterNo: Code[20]; Previous: Code[10]; NextOperation: Code[10]; LinkCode: Code[10])
    var
        Line: Record "Routing Line";
    begin
        LibraryManufacturing.CreateRoutingLine(Header, Line, '', Operation, Line.Type::"Work Center", WorkCenterNo);
        Line.Validate("Previous Operation No.", Previous);
        Line.Validate("Next Operation No.", NextOperation);
        Line.Validate("Routing Link Code", LinkCode);
        Line.Validate("Run Time", 1);
        Line.Validate("Scrap Factor %", 0);
        Line.Validate("Transfer WIP Item", true);
        Line.Modify(true);
    end;

    procedure CreateVendorRoutingOrder(var ProductionOrder: Record "Production Order"; Quantity: Decimal)
    begin
        LibraryManufacturing.CreateProductionOrder(ProductionOrder, ProductionOrder.Status::Released, ProductionOrder."Source Type"::Item, VRItem."No.", Quantity);
        ProductionOrder.Validate("Location Code", VRMain.Code);
        ProductionOrder.Validate("Due Date", DMY2Date(15, 10, 2027));
        ProductionOrder.Modify(true);
        LibraryManufacturing.RefreshProdOrder(ProductionOrder, false, true, true, true, false);
    end;

    local procedure CreateVendorRoutingPrice(VendorNo: Code[20]; WorkCenterNo: Code[20]; TaskCode: Code[10]; UnitCost: Decimal)
    var
        Price: Record "Subcontractor Price";
    begin
        SubcontractingMgmtLibrary.CreateSubContractingPrice(
            Price, WorkCenterNo, VendorNo, VRItem."No.", TaskCode, '', DMY2Date(1, 1, 2027), VRItem."Base Unit of Measure", 0, '');
        Price.Validate("Direct Unit Cost", UnitCost);
        Price.Modify(true);
    end;

    procedure CalculateVendorRoutingSuggestions(VendorFilter: Code[20])
    var
        OrderRouting: Record "Prod. Order Routing Line";
        WorkCenter: Record "Work Center";
        Calculate: Report "Subc. Calculate Subcontracts";
    begin
        Clear(VRReq);
        VRReq."Worksheet Template Name" := VRBatch."Worksheet Template Name";
        VRReq."Journal Batch Name" := VRBatch.Name;
        Calculate.SetWkShLine(VRReq);
        OrderRouting.SetRange("Prod. Order No.", VRProdOrder."No.");
        Calculate.SetTableView(OrderRouting);
        WorkCenter.SetRange("No.", VRWorkCenter[1]."No.");
        if VRWorkCenter[4]."No." <> '' then
            WorkCenter.SetFilter("No.", '%1|%2', VRWorkCenter[1]."No.", VRWorkCenter[4]."No.");
        if VRWorkCenter[3]."No." <> '' then
            WorkCenter.SetFilter("No.", '%1|%2|%3', VRWorkCenter[1]."No.", VRWorkCenter[3]."No.", VRWorkCenter[4]."No.");
        if VendorFilter <> '' then
            WorkCenter.SetRange("Subcontractor No.", VendorFilter);
        Calculate.SetTableView(WorkCenter);
        Calculate.SetOnlyOperationsReadyToStart(false);
        Calculate.UseRequestPage(false);
        Calculate.RunModal();
        VRReq.SetRange("Worksheet Template Name", VRBatch."Worksheet Template Name");
        VRReq.SetRange("Journal Batch Name", VRBatch.Name);
        VRReq.SetRange("Prod. Order No.", VRProdOrder."No.");
        VRReq.SetRange("Operation No.", VRRouting[1]."Operation No.");
    end;

    procedure FindVendorRoutingSuggestion()
    begin
        VRReq.SetRange("Worksheet Template Name", VRBatch."Worksheet Template Name");
        VRReq.SetRange("Journal Batch Name", VRBatch.Name);
        VRReq.SetRange("Prod. Order No.", VRProdOrder."No.");
        VRReq.SetRange("Operation No.", VRRouting[1]."Operation No.");
        Assert.IsTrue(VRReq.FindFirst(), 'The real calculation must produce the selected production operation.');
    end;

    procedure ReloadVendorRoutingSuggestion()
    begin
        VRReq.Get(VRReq."Worksheet Template Name", VRReq."Journal Batch Name", VRReq."Line No.");
    end;

    procedure OpenVendorRoutingWorksheet(var Worksheet: TestPage "Subc. Subcontracting Worksheet")
    var
        Batch: Record "Requisition Wksh. Name";
        ReqJnlManagement: Codeunit ReqJnlManagement;
    begin
        ReloadVendorRoutingSuggestion();
        Batch.Get(VRReq."Worksheet Template Name", VRReq."Journal Batch Name");
        Worksheet.Trap();
        ReqJnlManagement.TemplateSelectionFromBatch(Batch);
        Worksheet.CurrentJnlBatchName.AssertEquals(VRReq."Journal Batch Name");
        Worksheet.GoToRecord(VRReq);
        Worksheet.Filter.SetFilter("Line No.", Format(VRReq."Line No."));
    end;

    procedure QueueVendorRoutingChoice(NewVendor: Code[20]; Reply: Boolean)
    var
        FactboxMgmt: Codeunit "Subc. Routing Factbox Mgmt.";
    begin
        ReloadVendorRoutingOperation(VRRouting[1]);
        LibraryVariableStorage.Enqueue(StrSubstNo(
            ChangeRoutingVendorQst,
            VRRouting[1]."Operation No.", VRProdOrder."No.", FactboxMgmt.GetSubcontractorNo(VRRouting[1]), NewVendor));
        LibraryVariableStorage.Enqueue(Reply);
    end;

    procedure ChangeWorksheetVendor(NewVendor: Code[20]; Reply: Boolean; ExpectQuestion: Boolean)
    var
        BeforeCount: Integer;
    begin
        BeforeCount := VRVendorQuestionCount;
        if ExpectQuestion then
            QueueVendorRoutingChoice(NewVendor, Reply);
        SetVendorRoutingWorksheetControl(NewVendor);
        ReloadVendorRoutingOperation(VRRouting[1]);
        ReloadVendorRoutingSuggestion();
        if ExpectQuestion then
            Assert.AreEqual(BeforeCount + 1, VRVendorQuestionCount, 'Exactly one routing question must be asked.')
        else
            Assert.AreEqual(BeforeCount, VRVendorQuestionCount, 'This validation must not ask a routing question.');
        LibraryVariableStorage.AssertEmpty();
    end;

    procedure SetVendorRoutingWorksheetControl(NewVendor: Code[20])
    var
        Worksheet: TestPage "Subc. Subcontracting Worksheet";
    begin
        OpenVendorRoutingWorksheet(Worksheet);
        Worksheet."Vendor No.".SetValue(NewVendor);
        Worksheet.Close();
    end;

    procedure VerifyWorksheetVendor(ExpectedVendor: Code[20]; ExpectedLocation: Code[10])
    begin
        ReloadVendorRoutingSuggestion();
        Assert.AreEqual(ExpectedVendor, VRReq."Vendor No.", 'Persisted worksheet choice must not be reverted.');
        Assert.AreEqual(ExpectedLocation, VRReq."Location Code", 'Vendor-only validation must preserve ordinary production location.');
    end;

    procedure FindVendorRoutingOperation(ProductionOrder: Record "Production Order"; Operation: Code[10]; var Routing: Record "Prod. Order Routing Line")
    begin
        Clear(Routing);
        Routing.SetRange(Status, ProductionOrder.Status);
        Routing.SetRange("Prod. Order No.", ProductionOrder."No.");
        Routing.SetRange("Operation No.", Operation);
        Assert.IsTrue(Routing.FindFirst(), 'A native production routing operation must exist.');
    end;

    local procedure ReloadVendorRoutingOperation(var Routing: Record "Prod. Order Routing Line")
    begin
        Routing.Get(Routing.Status, Routing."Prod. Order No.", Routing."Routing Reference No.", Routing."Routing No.", Routing."Operation No.");
    end;

    procedure VendorRoutingProductionLineNo(Routing: Record "Prod. Order Routing Line"): Integer
    var
        ProductionLine: Record "Prod. Order Line";
    begin
        ProductionLine.SetRange(Status, Routing.Status);
        ProductionLine.SetRange("Prod. Order No.", Routing."Prod. Order No.");
        ProductionLine.SetRange("Routing No.", Routing."Routing No.");
        ProductionLine.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        ProductionLine.SetRange("Item No.", VRItem."No.");
        ProductionLine.SetRange("Variant Code", '');
        Assert.AreEqual(1, ProductionLine.Count(), 'The routing must resolve to one exact native production line.');
        ProductionLine.FindFirst();
        exit(ProductionLine."Line No.");
    end;

    procedure VerifyEffectiveVendor(var Routing: Record "Prod. Order Routing Line"; ExpectedVendor: Code[20])
    var
        Management: Codeunit "Subc. Routing Factbox Mgmt.";
        Factbox: TestPage "Subc. Routing Info Factbox";
    begin
        ReloadVendorRoutingOperation(Routing);
        Assert.AreEqual(ExpectedVendor, Management.GetSubcontractorNo(Routing), 'Public routing identity must reflect the effective operation vendor.');
        Factbox.OpenView();
        Factbox.GoToRecord(Routing);
        Factbox.ShowSubcontractor.AssertEquals(ExpectedVendor);
        Factbox.Close();
    end;

    procedure FilterVendorRoutingComponents(var Component: Record "Prod. Order Component")
    begin
        Component.Reset();
        Component.SetRange(Status, VRProdOrder.Status);
        Component.SetRange("Prod. Order No.", VRProdOrder."No.");
        Component.SetRange("Prod. Order Line No.", VendorRoutingProductionLineNo(VRRouting[4]));
    end;

    procedure VendorRoutingBusinessState(): Text
    var
        ProductionOrder: Record "Production Order";
        Line: Record "Prod. Order Line";
        Routing: Record "Prod. Order Routing Line";
        Result: Text;
    begin
        ProductionOrder.Get(VRProdOrder.Status, VRProdOrder."No.");
        Result := Format(ProductionOrder.RecordId) + '|' + Format(ProductionOrder.Quantity) + '|' + ProductionOrder."Location Code" +
            '|' + Format(ProductionOrder."Due Date") + '|' + Format(ProductionOrder."Starting Date") + '|' + Format(ProductionOrder."Ending Date");
        Line.SetRange(Status, VRProdOrder.Status);
        Line.SetRange("Prod. Order No.", VRProdOrder."No.");
        Line.FindSet();
        repeat
            Result += '|' + Format(Line.RecordId) + '|' + Line."Location Code" + '|' + Format(Line.Quantity) +
                '|' + Format(Line."Unit Cost") + '|' + Format(Line."Cost Amount") + '|' + Format(Line."Due Date") +
                '|' + Format(Line."Starting Date") + '|' + Format(Line."Starting Time") + '|' + Format(Line."Ending Date") + '|' + Format(Line."Ending Time");
        until Line.Next() = 0;
        Routing.SetRange(Status, VRProdOrder.Status);
        Routing.SetRange("Prod. Order No.", VRProdOrder."No.");
        Routing.FindSet();
        repeat
            Result += '|' + Format(Routing.RecordId) + '|' + Format(Routing.Type) + '|' + Routing."No." + '|' + Routing."Work Center No." +
                '|' + Routing."Routing Link Code" + '|' + Format(Routing."Starting Date") + '|' + Format(Routing."Starting Time") +
                '|' + Format(Routing."Ending Date") + '|' + Format(Routing."Ending Time") + '|' + Format(Routing."Run Time") +
                '|' + Format(Routing."Setup Time") + '|' + Format(Routing."Direct Unit Cost") + '|' + Format(Routing."Indirect Cost %") +
                '|' + Format(Routing."Overhead Rate") + '|' + Format(Routing."Expected Operation Cost Amt.") + '|' + Format(Routing."Expected Capacity Ovhd. Cost");
        until Routing.Next() = 0;
        exit(Result + VendorRoutingComponentState());
    end;

    procedure VendorRoutingComponentState(): Text
    var
        Component: Record "Prod. Order Component";
        Result: Text;
    begin
        FilterVendorRoutingComponents(Component);
        if Component.FindSet() then
            repeat
                Result += '|' + Format(Component.RecordId) + '|' + Component."Item No." + '|' + Component."Location Code" +
                    '|' + Component."Subc. Original Location Code" + '|' + Component."Bin Code" + '|' + Component."Subc. Orig. Bin Code" +
                    '|' + Format(Component."Component Supply Method") + '|' + Format(Component."Flushing Method") +
                    '|' + Component."Routing Link Code" + '|' + Format(Component."Expected Quantity") + '|' + Format(Component."Remaining Quantity") +
                    '|' + Format(Component."Due Date") + '|' + Format(Component."Due Time");
            until Component.Next() = 0;
        exit(Result);
    end;

    local procedure VendorRoutingMasterState(): Text
    var
        WorkCenter: Record "Work Center";
        Routing: Record "Routing Line";
        BOM: Record "Production BOM Line";
        OtherRouting: Record "Prod. Order Routing Line";
        OtherOrder: Record "Production Order";
        Result: Text;
        i: Integer;
    begin
        for i := 1 to ArrayLen(VRWorkCenter) do
            if VRWorkCenter[i]."No." <> '' then begin
                WorkCenter.Get(VRWorkCenter[i]."No.");
                Result += '|' + WorkCenter."No." + '|' + WorkCenter."Subcontractor No." + '|' + Format(WorkCenter."Direct Unit Cost");
            end;
        Routing.SetRange("Routing No.", VRItem."Routing No.");
        Routing.FindSet();
        repeat
            Result += '|' + Format(Routing.RecordId) + '|' + Format(Routing.Type) + '|' + Routing."No." + '|' +
                Format(Routing."Transfer WIP Item") + '|' + Routing."Routing Link Code" + '|' + Format(Routing."Run Time");
        until Routing.Next() = 0;
        BOM.SetRange("Production BOM No.", VRItem."Production BOM No.");
        BOM.FindSet();
        repeat
            Result += '|' + Format(BOM.RecordId) + '|' + BOM."No." + '|' + BOM."Routing Link Code" +
                '|' + Format(BOM."Component Supply Method") + '|' + Format(BOM."Quantity per");
        until BOM.Next() = 0;
        OtherOrder.Get(VROtherOrder.Status, VROtherOrder."No.");
        Result += '|' + Format(OtherOrder.RecordId) + '|' + OtherOrder."Location Code" + '|' + Format(OtherOrder."Due Date");
        OtherRouting.SetRange(Status, OtherOrder.Status);
        OtherRouting.SetRange("Prod. Order No.", OtherOrder."No.");
        OtherRouting.FindSet();
        repeat
            Result += '|' + Format(OtherRouting.RecordId) + '|' + OtherRouting."No." + '|' +
                Format(OtherRouting."Starting Date") + '|' + Format(OtherRouting."Ending Date") + '|' + Format(OtherRouting."Direct Unit Cost");
        until OtherRouting.Next() = 0;
        exit(Result);
    end;

    procedure VerifyVendorRoutingUnchanged()
    begin
        Assert.AreEqual(VRBusinessBefore, VendorRoutingBusinessState(), 'Vendor-only edits must preserve production dates, schedule, costs and component business state.');
        VerifyVendorRoutingMasters();
    end;

    procedure VerifyVendorRoutingMasters()
    var
        Routing: Record "Prod. Order Routing Line";
    begin
        Assert.AreEqual(VRMastersBefore, VendorRoutingMasterState(), 'Masters and the independent order must not be rewritten.');
        FindVendorRoutingOperation(VROtherOrder, VRRouting[1]."Operation No.", Routing);
        VerifyEffectiveVendor(Routing, VRVendor[1]."No.");
    end;

    procedure Finish()
    begin
        LibraryVariableStorage.AssertEmpty();
        WorkDate(VRSavedWorkDate);
    end;

    procedure CreateVendorRoutingPurchase(Routing: Record "Prod. Order Routing Line"; var Header: Record "Purchase Header"; var Line: Record "Purchase Line")
    var
        RoutingPage: TestPage "Prod. Order Routing";
    begin
        LibraryVariableStorage.Enqueue('A purchase order was created.\\Do you want to view it?');
        LibraryVariableStorage.Enqueue(false);
        RoutingPage.OpenView();
        RoutingPage.GoToRecord(Routing);
        RoutingPage.CreateSubcontracting.Invoke();
        RoutingPage.Close();
        LibraryVariableStorage.AssertEmpty();
        FindVendorRoutingPurchase(Routing, Header, Line);
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(Line."Gen. Bus. Posting Group", Line."Gen. Prod. Posting Group");
    end;

    procedure FindVendorRoutingPurchase(Routing: Record "Prod. Order Routing Line"; var Header: Record "Purchase Header"; var Line: Record "Purchase Line")
    begin
        Clear(Line);
        Line.SetRange("Document Type", Line."Document Type"::Order);
        Line.SetRange("Prod. Order No.", Routing."Prod. Order No.");
        Line.SetRange("Prod. Order Line No.", VendorRoutingProductionLineNo(Routing));
        Line.SetRange("Routing No.", Routing."Routing No.");
        Line.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        Line.SetRange("Operation No.", Routing."Operation No.");
        Line.SetRange(Type, Line.Type::Item);
        Line.SetRange("No.", VRItem."No.");
        Line.SetRange("Variant Code", '');
        Assert.IsTrue(Line.FindFirst(), 'The selected native routing action must create its purchase line.');
        Header.Get(Line."Document Type", Line."Document No.");
    end;

    procedure VerifyVendorRoutingPurchase(Header: Record "Purchase Header"; Line: Record "Purchase Line"; Routing: Record "Prod. Order Routing Line"; Vendor: Record Vendor)
    begin
        Assert.AreEqual(Vendor."No.", Header."Buy-from Vendor No.", 'The selected vendor must buy the subcontract service.');
        Assert.AreEqual(VRMain.Code, Header."Location Code", 'Purchase ordinary receiving location must remain MAIN.');
        Assert.AreEqual(Vendor."Subc. Location Code", Header."Subc. Location Code", 'Subcontracting destination is separate from ordinary location.');
        Assert.AreEqual(VRMain.Code, Line."Location Code", 'Service line must keep production location.');
        Assert.AreEqual(12, Line.Quantity, 'The complete selected demand must be purchased.');
        Assert.AreEqual(Routing."Prod. Order No.", Line."Prod. Order No.", 'Purchase must retain its exact production order.');
        Assert.AreEqual(VendorRoutingProductionLineNo(Routing), Line."Prod. Order Line No.", 'Purchase must retain its exact production line.');
        Assert.AreEqual(Routing."Routing Reference No.", Line."Routing Reference No.", 'Purchase must retain its routing reference.');
        Assert.AreEqual(Routing."Routing No.", Line."Routing No.", 'Purchase must retain its routing.');
        Assert.AreEqual(Routing."Operation No.", Line."Operation No.", 'Purchase must retain its exact operation.');
    end;

    procedure PrepareVendorRoutingResidualPurchaseFromFixture(var Header: Record "Purchase Header"; var Line: Record "Purchase Line")
    var
        ManufacturingSetup: Record "Manufacturing Setup";
    begin
        ManufacturingSetup.Get();
        Assert.AreNotEqual(ManufacturingSetup."Subcontracting Batch Name", VRBatch.Name, 'The saved suggestion must be retained in a different batch from direct routing creation.');
        Assert.AreEqual(VRReq."Action Message"::New, VRReq."Action Message", 'The retained suggestion must initially be New.');
        CreateVendorRoutingPurchase(VRRouting[1], Header, Line);
        Line.Validate(Quantity, 4);
        Line.Modify(true);
        Line.Get(Line."Document Type", Line."Document No.", Line."Line No.");
        Header.Get(Header."Document Type", Header."No.");
        ReloadVendorRoutingSuggestion();
        Assert.AreEqual(VRReq."Action Message"::New, VRReq."Action Message", 'Creating the old-vendor order must preserve the saved New suggestion.');
        Assert.AreEqual(0, Line."Quantity Received", 'The old-vendor order must remain unreceived.');
    end;

    procedure PrepareVendorRoutingSplitPurchases(var OldPurchase: Record "Purchase Header"; var OldLine: Record "Purchase Line"; var Purchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line")
    begin
        PrepareVendorRoutingResidualPurchaseFromFixture(OldPurchase, OldLine);
        ChangeWorksheetVendor(VRVendor[2]."No.", true, true);
        CalculateVendorRoutingSuggestions('');
        FindVendorRoutingSuggestion();
        VerifyVendorRoutingResidualSuggestion();
        VRReq.SetRecFilter();
        SubcontractingMgmtLibrary.CarryOutSubcontractingAction(VRReq);
        VerifyVendorRoutingResidualPurchase(OldPurchase, OldLine);
        FindVendorRoutingPurchase(VRRouting[1], Purchase, PurchaseLine);
        PurchaseLine.SetRange("Buy-from Vendor No.", VRVendor[2]."No.");
        PurchaseLine.FindFirst();
        Purchase.Get(PurchaseLine."Document Type", PurchaseLine."Document No.");
    end;

    procedure PostVendorRoutingOwnedReturnDirect(var Header: Record "Transfer Header")
    var
        DirectPost: Codeunit "TransferOrder-Post Transfer";
    begin
        Header.Validate("Direct Transfer", true);
        Header.Validate("Direct Transfer Posting", Header."Direct Transfer Posting"::"Direct Transfer");
        Header.Modify(true);
        DirectPost.SetHideValidationDialog(true);
        DirectPost.Run(Header);
    end;

    procedure PrepareVendorRoutingStaleItem()
    var
        ProductionLine: Record "Prod. Order Line";
        ReplacementItem: Record Item;
    begin
        CreateWithOtherOrder(0, 12);
        LibraryInventory.CreateItem(ReplacementItem);
        ReplacementItem.Validate("Replenishment System", ReplacementItem."Replenishment System"::"Prod. Order");
        ReplacementItem.Validate("Routing No.", VRItem."Routing No.");
        ReplacementItem.Validate("Production BOM No.", VRItem."Production BOM No.");
        ReplacementItem.Modify(true);
        ProductionLine.Get(VRProdOrder.Status, VRReq."Prod. Order No.", VRReq."Prod. Order Line No.");
        ProductionLine.Validate("Item No.", ReplacementItem."No.");
        ProductionLine.Modify(true);
        LibraryManufacturing.RefreshProdOrder(VRProdOrder, false, false, true, true, false);
        ProductionLine.Get(VRProdOrder.Status, VRReq."Prod. Order No.", VRReq."Prod. Order Line No.");
        Assert.AreEqual(VRReq."Routing No.", ProductionLine."Routing No.", 'The stale item must not be hidden by a routing mismatch.');
        Assert.AreEqual(VRReq."Routing Reference No.", ProductionLine."Routing Reference No.", 'The stale item must retain its routing reference.');
        Assert.AreNotEqual(VRReq."No.", ProductionLine."Item No.", 'The persisted item must differ from the saved suggestion.');
        VRRouting[1].Get(VRProdOrder.Status, VRReq."Prod. Order No.", VRReq."Routing Reference No.", VRReq."Routing No.", VRReq."Operation No.");
        VRRouting[4] := VRRouting[1];
        Assert.AreEqual(VRReq."Work Center No.", VRRouting[1]."Work Center No.", 'The live operation must still match the saved work center.');
    end;

    procedure VerifyVendorRoutingOwnedReturn(Purchase: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; ExpectedQuantity: Decimal; var Header: Record "Transfer Header")
    var
        Line: Record "Transfer Line";
    begin
        Line.SetRange("Subc. Purch. Order No.", Purchase."No.");
        Line.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        Line.SetRange("Transfer WIP Item", true);
        Line.SetRange("Subc. Return Order", true);
        Line.SetRange("Derived From Line No.", 0);
        Assert.AreEqual(1, Line.Count(), 'The purchase must have exactly one WIP return original, not another vendor''s source.');
        Line.FindFirst();
        Assert.AreEqual(Purchase."Subc. Location Code", Line."Transfer-from Code", 'The pickup must be at the selected purchase''s actual posted source.');
        Assert.AreEqual(ExpectedQuantity, Line.Quantity, 'The return must contain only this purchase''s unspent WIP.');
        Header.Get(Line."Document No.");
        Assert.AreEqual(Purchase."Buy-from Vendor No.", Header."Source ID", 'The pickup document must show the owner vendor.');
    end;

    procedure VerifyVendorRoutingResidualPurchase(OldHeader: Record "Purchase Header"; OldLine: Record "Purchase Line")
    var
        Header: Record "Purchase Header";
        Line: Record "Purchase Line";
    begin
        Header.Get(OldHeader."Document Type", OldHeader."No.");
        Assert.AreEqual(OldHeader.SystemRowVersion, Header.SystemRowVersion, 'Residual demand must not rewrite the old-vendor header.');
        Line.Get(OldLine."Document Type", OldLine."Document No.", OldLine."Line No.");
        Assert.AreEqual(OldLine.SystemRowVersion, Line.SystemRowVersion, 'Residual demand must not rewrite the old-vendor line.');
        Assert.AreEqual(4, Line.Quantity, 'The old vendor must retain only its original four units.');
        FindVendorRoutingPurchase(VRRouting[1], Header, Line);
        Assert.AreEqual(2, Line.Count(), 'The operation must have exactly the old and new vendor service lines.');
        Line.SetRange("Buy-from Vendor No.", VRVendor[2]."No.");
        Assert.AreEqual(1, Line.Count(), 'Exactly one service line must purchase the residual demand from B.');
        Line.FindFirst();
        Header.Get(Line."Document Type", Line."Document No.");
        Assert.AreNotEqual(OldHeader."No.", Header."No.", 'The confirmed vendor must receive a separate purchase order.');
        Assert.AreEqual(VRVendor[2]."No.", Header."Buy-from Vendor No.", 'The residual demand must go to the confirmed vendor.');
        Assert.AreEqual(8, Line.Quantity, 'Existing old-vendor coverage must still be subtracted from total demand.');
        Assert.AreEqual(VRMain.Code, Line."Location Code", 'Residual purchasing must preserve the production receiving location.');
        VerifyEffectiveVendor(VRRouting[1], VRVendor[2]."No.");
    end;

    procedure VerifyVendorRoutingResidualSuggestion()
    begin
        Assert.AreEqual(VRVendor[2]."No.", VRReq."Vendor No.", 'Recalculation must retain the confirmed vendor.');
        Assert.AreEqual(VRReq."Action Message"::New, VRReq."Action Message", 'An old-vendor order must not become a quantity-change target.');
        Assert.AreEqual('', VRReq."Ref. Order No.", 'The suggestion must not reference the old-vendor purchase header.');
        Assert.AreEqual(0, VRReq."Ref. Line No.", 'The suggestion must not reference the old-vendor purchase line.');
        Assert.AreEqual(8, VRReq.Quantity, 'The suggestion must cover only the uncovered eight units.');
    end;

    procedure EnsureVendorRoutingRoute(FromLocation: Code[10]; ToLocation: Code[10])
    var
        Route: Record "Transfer Route";
        Transit: Record Location;
    begin
        if FromLocation = ToLocation then
            exit;
        if Route.Get(FromLocation, ToLocation) then
            exit;
        LibraryWarehouse.CreateInTransitLocation(Transit);
        LibraryWarehouse.CreateAndUpdateTransferRoute(Route, FromLocation, ToLocation, Transit.Code, '', '');
    end;

    procedure CreateVendorRoutingForward(Header: Record "Purchase Header")
    var
        WIP: Record "Subcontractor WIP Ledger Entry";
        PurchaseOrder: TestPage "Purchase Order";
    begin
        EnsureVendorRoutingRoute(VRMain.Code, Header."Subc. Location Code");
        WIP.SetRange("Prod. Order No.", VRProdOrder."No.");
        WIP.SetRange("Prod. Order Status", VRProdOrder.Status);
        WIP.SetRange("Prod. Order Line No.", VendorRoutingProductionLineNo(VRRouting[4]));
        WIP.SetRange("Routing No.", VRRouting[4]."Routing No.");
        WIP.SetRange("Routing Reference No.", VRRouting[4]."Routing Reference No.");
        WIP.SetRange("Item No.", VRItem."No.");
        WIP.SetRange("Variant Code", '');
        WIP.SetRange("In Transit", false);
        WIP.SetFilter("Quantity (Base)", '>0');
        if WIP.FindSet() then
            repeat
                EnsureVendorRoutingRoute(WIP."Location Code", Header."Subc. Location Code");
            until WIP.Next() = 0;
        VRDisplayedPurchase := Header."No.";
        VRDisplayedReturn := false;
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(Header);
        PurchaseOrder.CreateTransfOrdToSubcontractor.Invoke();
        PurchaseOrder.Close();
    end;

    procedure CreateVendorRoutingReturn(Header: Record "Purchase Header")
    var
        PurchaseOrder: TestPage "Purchase Order";
    begin
        EnsureVendorRoutingRoute(Header."Subc. Location Code", VRMain.Code);
        VRDisplayedPurchase := Header."No.";
        VRDisplayedReturn := true;
        PurchaseOrder.OpenView();
        PurchaseOrder.GoToRecord(Header);
        PurchaseOrder.CreateReturnFromSubcontractor.Invoke();
        PurchaseOrder.Close();
    end;

    procedure FindVendorRoutingTransfer(Purchase: Record "Purchase Header"; FromLocation: Code[10]; ReturnOrder: Boolean; var Header: Record "Transfer Header")
    begin
        Clear(Header);
        Header.SetRange("Subcontr. Purch. Order No.", Purchase."No.");
        Header.SetRange("Subc. Return Order", ReturnOrder);
        Header.SetRange("Transfer-from Code", FromLocation);
        Assert.IsTrue(Header.FindFirst(), 'The native action must create the exact source transfer.');
    end;

    procedure VerifyVendorRoutingTransferContents(Header: Record "Transfer Header"; ComponentQuantity: Decimal; WIPQuantity: Decimal)
    var
        Line: Record "Transfer Line";
        i: Integer;
    begin
        Line.SetRange("Document No.", Header."No.");
        Line.SetRange("Derived From Line No.", 0);
        Assert.AreEqual(3, Line.Count(), 'Exactly two component originals and one WIP original are required.');
        Line.SetRange("Subc. Purch. Order No.", Header."Subcontr. Purch. Order No.");
        Line.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
        Line.SetRange("Subc. Prod. Order Line No.", VendorRoutingProductionLineNo(VRRouting[1]));
        Line.SetRange("Subc. Routing No.", VRRouting[1]."Routing No.");
        Line.SetRange("Subc. Routing Reference No.", VRRouting[1]."Routing Reference No.");
        Line.SetRange("Subc. Operation No.", VRRouting[1]."Operation No.");
        Line.SetRange("Variant Code", '');
        Line.SetRange("Transfer-from Code", Header."Transfer-from Code");
        Line.SetRange("Transfer-to Code", Header."Transfer-to Code");
        Line.SetRange("Subc. Return Order", Header."Subc. Return Order");
        Assert.AreEqual(3, Line.Count(), 'All three originals must belong to this exact operation, production line and direction.');
        for i := 1 to ArrayLen(VRComponentItem) do begin
            Line.SetRange("Item No.", VRComponentItem[i]."No.");
            Line.FindFirst();
            Assert.AreEqual(ComponentQuantity, Line.Quantity, 'Each real component must have the exact proposed quantity.');
            Assert.AreEqual(VRProdOrder."No.", Line."Subc. Prod. Order No.", 'Component transfer must retain production identity.');
        end;
        Line.SetRange("Item No.", VRItem."No.");
        Line.FindFirst();
        Assert.IsTrue(Line."Transfer WIP Item", 'Parent item must be a native WIP transfer.');
        Assert.AreEqual(WIPQuantity, Line.Quantity, 'WIP retains its independent native return policy.');
        Assert.AreEqual(0, Line."Quantity (Base)", 'Native WIP quantity-base storage remains zero; document UOM is used.');
    end;

    procedure VerifyVendorRoutingPostedTransfer(Header: Record "Transfer Header"; FromLocation: Code[10]; ToLocation: Code[10]; ComponentQuantity: Decimal; WIPQuantity: Decimal)
    var
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        i: Integer;
    begin
        FindVendorRoutingPurchase(VRRouting[1], Purchase, PurchaseLine);
        Shipment.SetRange("Transfer Order No.", Header."No.");
        Receipt.SetRange("Transfer Order No.", Header."No.");
#pragma warning disable AA0210 // Additional identity checks are bounded to this fixture's posted transfer.
        Shipment.SetRange("Subc. Purch. Order No.", Purchase."No.");
        Receipt.SetRange("Subc. Purch. Order No.", Purchase."No.");
        Shipment.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        Receipt.SetRange("Subc. Purch. Order Line No.", PurchaseLine."Line No.");
        Shipment.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
        Receipt.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
        Shipment.SetRange("Subc. Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        Receipt.SetRange("Subc. Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        Shipment.SetRange("Subc. Routing No.", PurchaseLine."Routing No.");
        Receipt.SetRange("Subc. Routing No.", PurchaseLine."Routing No.");
        Shipment.SetRange("Subc. Routing Reference No.", PurchaseLine."Routing Reference No.");
        Receipt.SetRange("Subc. Routing Reference No.", PurchaseLine."Routing Reference No.");
        Shipment.SetRange("Subc. Operation No.", PurchaseLine."Operation No.");
        Receipt.SetRange("Subc. Operation No.", PurchaseLine."Operation No.");
        Shipment.SetRange("Subc. Return Order", Header."Subc. Return Order");
        Receipt.SetRange("Subc. Return Order", Header."Subc. Return Order");
        Shipment.SetRange("Transfer-from Code", FromLocation);
        Receipt.SetRange("Transfer-from Code", FromLocation);
        Shipment.SetRange("Transfer-to Code", ToLocation);
        Receipt.SetRange("Transfer-to Code", ToLocation);
        Shipment.SetRange("In-Transit Code", Header."In-Transit Code");
        Receipt.SetRange("In-Transit Code", Header."In-Transit Code");
        Shipment.SetRange("Variant Code", '');
        Receipt.SetRange("Variant Code", '');
        Assert.AreEqual(3, Shipment.Count(), 'All three native shipment lines must retain full purchase/production/routing identity.');
        Assert.AreEqual(3, Receipt.Count(), 'All three native receipt lines must retain full purchase/production/routing identity.');
        Shipment.SetRange("Transfer WIP Item", false);
        Receipt.SetRange("Transfer WIP Item", false);
#pragma warning restore AA0210
        for i := 1 to ArrayLen(VRComponentItem) do begin
            Shipment.SetRange("Item No.", VRComponentItem[i]."No.");
            Receipt.SetRange("Item No.", VRComponentItem[i]."No.");
            Shipment.CalcSums(Quantity);
            Receipt.CalcSums(Quantity);
            Assert.AreEqual(ComponentQuantity, Shipment.Quantity, 'A native shipment must contain each component.');
            Assert.AreEqual(ComponentQuantity, Receipt.Quantity, 'A native receipt must contain each component.');
        end;
        Shipment.SetRange("Item No.", VRItem."No.");
        Receipt.SetRange("Item No.", VRItem."No.");
#pragma warning disable AA0210 // The same posted-transfer filters still bound this WIP check.
        Shipment.SetRange("Transfer WIP Item", true);
        Receipt.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.AreEqual(1, Shipment.Count(), 'Exactly one posted WIP shipment must belong to the full operation identity.');
        Assert.AreEqual(1, Receipt.Count(), 'Exactly one posted WIP receipt must belong to the full operation identity.');
        Shipment.FindFirst();
        Receipt.FindFirst();
        Assert.AreEqual(WIPQuantity, Shipment.Quantity, 'Posted WIP shipment quantity must be exact.');
        Assert.AreEqual(WIPQuantity, Receipt.Quantity, 'Posted WIP receipt quantity must be exact.');
        Assert.AreEqual(FromLocation, Shipment."Transfer-from Code", 'Posted source is physical, not ordinary vendor location.');
        Assert.AreEqual(ToLocation, Receipt."Transfer-to Code", 'Posted destination must be the selected subcontract location.');
        Assert.AreEqual(VRProdOrder."No.", Shipment."Subc. Prod. Order No.", 'Native posted lineage must retain the order.');
        Assert.AreEqual(Shipment."Trans. Order Line No.", Receipt."Line No.", 'Shipment and receipt must join the same original transfer line.');
        Assert.AreNotEqual('', Header."In-Transit Code", 'This flow must exercise genuine routed shipment and receipt.');
        VerifyVendorRoutingWIPDocument(VRRouting[1], Shipment."Document No.", Shipment."Line No.", Header."In-Transit Code", true, WIPQuantity);
        VerifyVendorRoutingWIPDocument(VRRouting[1], Receipt."Document No.", Receipt."Line No.", Header."In-Transit Code", true, -WIPQuantity);
        VerifyVendorRoutingWIP(VRRouting[1], Header."In-Transit Code", true, 0);
        if Header."Subc. Return Order" then begin
            VerifyVendorRoutingWIPDocument(VRRouting[1], Shipment."Document No.", Shipment."Line No.", FromLocation, false, -WIPQuantity);
            VerifyVendorRoutingWIPDocument(VRRouting[1], Receipt."Document No.", Receipt."Line No.", ToLocation, false, 0);
            VerifyVendorRoutingWIP(VRRouting[1], FromLocation, false, 0);
            VerifyVendorRoutingWIP(VRRouting[1], ToLocation, false, 0);
        end else begin
            VerifyVendorRoutingWIPDocument(VRRouting[1], Shipment."Document No.", Shipment."Line No.", FromLocation, false, 0);
            VerifyVendorRoutingWIPDocument(VRRouting[1], Receipt."Document No.", Receipt."Line No.", ToLocation, false, WIPQuantity);
            VerifyVendorRoutingWIP(VRRouting[1], FromLocation, false, 0);
            VerifyVendorRoutingWIP(VRRouting[1], ToLocation, false, WIPQuantity);
        end;
    end;

    procedure VerifyVendorRoutingComponentNet(LocationCode: Code[10]; Expected: Decimal)
    var
        Entry: Record "Item Ledger Entry";
        i: Integer;
    begin
        for i := 1 to ArrayLen(VRComponentItem) do begin
            Entry.Reset();
            Entry.SetRange("Item No.", VRComponentItem[i]."No.");
            Entry.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
            Entry.SetRange("Subc. Prod. Order Line No.", VendorRoutingProductionLineNo(VRRouting[1]));
            Entry.SetRange("Variant Code", '');
            Entry.SetRange("Entry Type", Entry."Entry Type"::Transfer);
            Entry.SetRange("Location Code", LocationCode);
            Entry.CalcSums(Quantity);
            Assert.AreEqual(Expected, Entry.Quantity, 'Each component must have its exact signed native transfer net.');
        end;
    end;

    procedure VerifyVendorRoutingWIP(Routing: Record "Prod. Order Routing Line"; LocationCode: Code[10]; InTransit: Boolean; Expected: Decimal)
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
    begin
        FilterVendorRoutingWIP(Entry, Routing, LocationCode, InTransit);
        Entry.CalcSums("Quantity (Base)");
        Assert.AreEqual(Expected, Entry."Quantity (Base)", 'Native WIP must retain exact production-line/operation/location/transit identity.');
    end;

    procedure FilterVendorRoutingWIP(var Entry: Record "Subcontractor WIP Ledger Entry"; Routing: Record "Prod. Order Routing Line"; LocationCode: Code[10]; InTransit: Boolean)
    begin
        Entry.Reset();
        Entry.SetRange("Prod. Order Status", Routing.Status);
        Entry.SetRange("Prod. Order No.", Routing."Prod. Order No.");
        Entry.SetRange("Prod. Order Line No.", VendorRoutingProductionLineNo(Routing));
        Entry.SetRange("Routing No.", Routing."Routing No.");
        Entry.SetRange("Routing Reference No.", Routing."Routing Reference No.");
        Entry.SetRange("Operation No.", Routing."Operation No.");
        Entry.SetRange("Item No.", VRItem."No.");
        Entry.SetRange("Variant Code", '');
        Entry.SetRange("Location Code", LocationCode);
        Entry.SetRange("In Transit", InTransit);
    end;

    local procedure VerifyVendorRoutingWIPDocument(Routing: Record "Prod. Order Routing Line"; DocumentNo: Code[20]; DocumentLineNo: Integer; LocationCode: Code[10]; InTransit: Boolean; Expected: Decimal)
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
    begin
        FilterVendorRoutingWIP(Entry, Routing, LocationCode, InTransit);
        Entry.SetRange("Document Type", Entry."Document Type"::"Transfer Order");
        Entry.SetRange("Document No.", DocumentNo);
        Entry.SetRange("Document Line No.", DocumentLineNo);
        if Expected = 0 then
            Assert.RecordIsEmpty(Entry)
        else begin
            Assert.AreEqual(1, Entry.Count(), 'The signed WIP leg must come from this exact native posted document line.');
            Entry.FindFirst();
            if Expected > 0 then
                Assert.AreEqual(Entry."Entry Type"::"Positive Adjustment", Entry."Entry Type", 'The incoming leg must be positive.')
            else
                Assert.AreEqual(Entry."Entry Type"::"Negative Adjustment", Entry."Entry Type", 'The outgoing leg must be negative.');
        end;
        Entry.CalcSums("Quantity (Base)");
        Assert.AreEqual(Expected, Entry."Quantity (Base)", 'The native posted WIP leg must have its exact signed base quantity.');
    end;

    procedure MoveVendorRoutingLocation(VendorIndex: Integer; LocationCode: Code[10])
    begin
        VRVendor[VendorIndex].Get(VRVendor[VendorIndex]."No.");
        VRVendor[VendorIndex].Validate("Subc. Location Code", LocationCode);
        VRVendor[VendorIndex].Modify(true);
    end;

    procedure VendorRoutingArtifactState(): Text
    var
        Header: Record "Transfer Header";
        Line: Record "Transfer Line";
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        DirectLine: Record "Direct Trans. Line";
        WIP: Record "Subcontractor WIP Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        Result: Text;
    begin
        Result := StrSubstNo(TransferArtifactCountsTok, Header.Count(), Line.Count(), Shipment.Count(), Receipt.Count(), DirectLine.Count(), WIP.Count(), ItemEntry.Count());
        Line.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
        if Line.FindSet() then
            repeat
                Result += '|' + Format(Line.RecordId) + '|' + Format(Line.Quantity) + '|' + Format(Line."Quantity Shipped") +
                    '|' + Format(Line."Quantity Received") + '|' + Line."Transfer-from Code" + '|' + Line."Transfer-to Code" +
                    '|' + Line."Prev. Operation No." + '|' + Format(Line."Derived From Line No.");
            until Line.Next() = 0;
        exit(Result + VendorRoutingComponentState());
    end;

    procedure VerifyVendorRoutingNoCreation(BeforeState: Text; EvidenceOperation: Code[10]; EvidenceLocation: Code[10]; EvidenceDocument: Code[20])
    begin
        Assert.ExpectedErrorCode('Dialog');
        if EvidenceOperation <> '' then begin
            Assert.ExpectedError(EvidenceOperation);
            Assert.ExpectedError(EvidenceLocation);
            if EvidenceDocument <> '' then
                Assert.ExpectedError(EvidenceDocument);
        end else
            Assert.ExpectedError('covered');
        Assert.AreEqual(BeforeState, VendorRoutingArtifactState(), 'Failure/covered demand must leave zero new or changed transfer, posted, ledger or component artifacts.');
    end;

    procedure SetVendorRoutingWIPReceipt(Header: Record "Transfer Header"; QtyToReceive: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        Header.TestField("Direct Transfer", false);
        Header.TestField("In-Transit Code");
        Line.SetRange("Document No.", Header."No.");
        Line.SetRange("Derived From Line No.", 0);
#pragma warning disable AA0210 // Only originals in this fixture's transfer document are inspected.
        Line.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Line.FindSet();
        repeat
            Assert.IsTrue(Line."Qty. in Transit" >= QtyToReceive, 'Native shipment must establish sufficient transit before partial receipt validation.');
            Line.Validate("Qty. to Receive", QtyToReceive);
            Line.Modify(true);
        until Line.Next() = 0;
    end;

    procedure VerifyVendorRoutingTuple(Purchase: Record "Purchase Header"; PreviousOperation: Code[10]; FromLocation: Code[10]; ExpectedQuantity: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        Line.SetRange("Subc. Purch. Order No.", Purchase."No.");
        Line.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
        Line.SetRange("Subc. Prod. Order Line No.", VendorRoutingProductionLineNo(VRRouting[4]));
        Line.SetRange("Subc. Routing No.", VRRouting[4]."Routing No.");
        Line.SetRange("Subc. Routing Reference No.", VRRouting[4]."Routing Reference No.");
        Line.SetRange("Subc. Operation No.", VRRouting[4]."Operation No.");
        Line.SetRange("Prev. Operation No.", PreviousOperation);
        Line.SetRange("Transfer-from Code", FromLocation);
        Line.SetRange("Transfer-to Code", Purchase."Subc. Location Code");
        Line.SetRange("Transfer WIP Item", true);
        Line.SetRange("Derived From Line No.", 0);
        Line.SetRange("Subc. Return Order", false);
        Line.SetRange("Item No.", VRItem."No.");
        Line.SetRange("Variant Code", '');
        Line.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQuantity, Line.Quantity, 'Each complete predecessor/location tuple must retain its own exact demand.');
    end;

    procedure SetVendorRoutingWIPShipment(Header: Record "Transfer Header"; Quantity: Decimal; QtyToShip: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        Line.SetRange("Document No.", Header."No.");
        Line.SetRange("Derived From Line No.", 0);
#pragma warning disable AA0210 // Only originals in this fixture's transfer document are inspected.
        Line.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Line.FindSet();
        repeat
            if Quantity >= 0 then
                Line.Validate(Quantity, Quantity);
            Line.Validate("Qty. to Ship", QtyToShip);
            Line.Modify(true);
        until Line.Next() = 0;
    end;

    procedure PostVendorRoutingDirect(var Header: Record "Transfer Header"; SourceDebitExpected: Boolean)
    var
        OriginalLine: Record "Transfer Line";
        DirectHeader: Record "Direct Trans. Header";
        DirectLine: Record "Direct Trans. Line";
        Routing: Record "Prod. Order Routing Line";
        SourceRouting: Record "Prod. Order Routing Line";
        DirectPost: Codeunit "TransferOrder-Post Transfer";
        PreviousOperation: Code[10];
    begin
        OriginalLine.SetRange("Document No.", Header."No.");
        OriginalLine.SetRange("Derived From Line No.", 0);
#pragma warning disable AA0210 // Only originals in this fixture's transfer document are inspected.
        OriginalLine.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Assert.AreEqual(1, OriginalLine.Count(), 'Each direct boundary posts one exact predecessor WIP original.');
        OriginalLine.FindFirst();
        PreviousOperation := OriginalLine."Prev. Operation No.";
        Header.Validate("Direct Transfer", true);
        Header.Validate("Direct Transfer Posting", Header."Direct Transfer Posting"::"Direct Transfer");
        Header.Modify(true);
        Header.TestField("In-Transit Code", '');
        OriginalLine.Get(Header."No.", OriginalLine."Line No.");
        Assert.AreEqual(PreviousOperation, OriginalLine."Prev. Operation No.", 'Switching to direct transfer must preserve the predecessor used for the source WIP debit.');
        Routing.Get(Routing.Status::Released, OriginalLine."Subc. Prod. Order No.", OriginalLine."Subc. Routing Reference No.", OriginalLine."Subc. Routing No.", OriginalLine."Subc. Operation No.");
        SourceRouting := Routing;
        if OriginalLine."Prev. Operation No." <> '' then
            SourceRouting.Get(Routing.Status, Routing."Prod. Order No.", Routing."Routing Reference No.", Routing."Routing No.", OriginalLine."Prev. Operation No.");
        DirectPost.SetHideValidationDialog(true);
        DirectPost.Run(Header);
#pragma warning disable AA0210 // The direct-posting fixture creates one header; there is no transfer-order key.
        DirectHeader.SetRange("Transfer Order No.", Header."No.");
#pragma warning restore AA0210
        Assert.AreEqual(1, DirectHeader.Count(), 'The native direct-posting API must create its actual direct document.');
        DirectHeader.FindFirst();
        DirectLine.Get(DirectHeader."No.", OriginalLine."Line No.");
        Assert.IsTrue(DirectLine."Transfer WIP Item", 'The native direct document must identify WIP.');
        Assert.AreEqual(OriginalLine.Quantity, DirectLine.Quantity, 'The direct line must post the full original quantity.');
        Assert.AreEqual(OriginalLine."Item No.", DirectLine."Item No.", 'Direct posting must retain the parent item.');
        Assert.AreEqual(OriginalLine."Variant Code", DirectLine."Variant Code", 'Direct posting must retain the variant.');
        Assert.AreEqual(OriginalLine."Subc. Purch. Order No.", DirectLine."Subcontr. Purch. Order No.", 'Direct posting must retain the selected purchase.');
        Assert.AreEqual(OriginalLine."Subc. Purch. Order Line No.", DirectLine."Subcontr. PO Line No.", 'Direct posting must retain the purchase line.');
        Assert.AreEqual(OriginalLine."Subc. Prod. Order No.", DirectLine."Prod. Order No.", 'Direct posting must retain the production order.');
        Assert.AreEqual(VendorRoutingProductionLineNo(Routing), DirectLine."Prod. Order Line No.", 'Direct posting must retain the exact production line.');
        Assert.AreEqual(Routing."Routing No.", DirectLine."Routing No.", 'Direct posting must retain the routing.');
        Assert.AreEqual(Routing."Routing Reference No.", DirectLine."Routing Reference No.", 'Direct posting must retain the routing reference.');
        Assert.AreEqual(Routing."Operation No.", DirectLine."Operation No.", 'Direct posting must retain the current operation.');
        Assert.AreEqual(Header."Transfer-from Code", DirectLine."Transfer-from Code", 'Direct posting must retain the physical source.');
        Assert.AreEqual(Header."Transfer-to Code", DirectLine."Transfer-to Code", 'Direct posting must retain the destination.');
        VerifyVendorRoutingWIPDocument(Routing, DirectLine."Document No.", DirectLine."Line No.", Header."Transfer-to Code", false, OriginalLine.Quantity);
        if SourceDebitExpected then
            VerifyVendorRoutingWIPDocument(SourceRouting, DirectLine."Document No.", DirectLine."Line No.", Header."Transfer-from Code", false, -OriginalLine.Quantity)
        else
            VerifyVendorRoutingWIPDocument(SourceRouting, DirectLine."Document No.", DirectLine."Line No.", Header."Transfer-from Code", false, 0);
    end;

    procedure PrepareVendorRoutingSerial(Quantity: Decimal; PrecursorQuantity: Decimal; var PrecursorPurchase: Record "Purchase Header"; var SuccessorPurchase: Record "Purchase Header"; var PrecursorTransfer: Record "Transfer Header")
    var
        PurchaseLine: Record "Purchase Line";
    begin
        CreateProduction(1, Quantity);
        CreateVendorRoutingPurchase(VRRouting[1], PrecursorPurchase, PurchaseLine);
        CreateVendorRoutingForward(PrecursorPurchase);
        FindVendorRoutingTransfer(PrecursorPurchase, VRMain.Code, false, PrecursorTransfer);
        SetVendorRoutingWIPShipment(PrecursorTransfer, PrecursorQuantity, PrecursorQuantity);
        LibraryWarehouse.PostTransferOrder(PrecursorTransfer, true, true);
        VerifyVendorRoutingWIP(VRRouting[1], PrecursorPurchase."Subc. Location Code", false, PrecursorQuantity);
        CreateVendorRoutingPurchase(VRRouting[4], SuccessorPurchase, PurchaseLine);
        if PurchaseLine.Quantity <> 12 then begin
            PurchaseLine.Validate(Quantity, 12);
            PurchaseLine.Modify(true);
        end;
    end;

    procedure FindVendorRoutingPostedShipment(TransferNo: Code[20]): Code[20]
    var
        Shipment: Record "Transfer Shipment Line";
    begin
        Shipment.SetRange("Transfer Order No.", TransferNo);
#pragma warning disable AA0210 // Full WIP identity is checked only within this fixture's posted transfer.
        Shipment.SetRange("Transfer WIP Item", true);
        Shipment.SetRange("Subc. Prod. Order No.", VRProdOrder."No.");
        Shipment.SetRange("Subc. Prod. Order Line No.", VendorRoutingProductionLineNo(VRRouting[4]));
        Shipment.SetRange("Subc. Routing No.", VRRouting[4]."Routing No.");
        Shipment.SetRange("Subc. Routing Reference No.", VRRouting[4]."Routing Reference No.");
        Shipment.SetRange("Subc. Operation No.", VRRouting[4]."Operation No.");
        Shipment.SetRange("Item No.", VRItem."No.");
        Shipment.SetRange("Variant Code", '');
#pragma warning restore AA0210
        Assert.AreEqual(1, Shipment.Count(), 'Evidence must identify the exact successor WIP shipment.');
        Shipment.FindFirst();
        exit(Shipment."Document No.");
    end;

    procedure CheckTransferOrder(var TransferOrder: TestPage "Transfer Order")
    var
        Header: Record "Transfer Header";
    begin
        Header.Get(TransferOrder."No.".Value);
        VerifyVendorRoutingDisplayedTransfer(Header);
        TransferOrder.Close();
    end;

    procedure CheckTransferOrders(var Transfers: TestPage "Transfer Orders")
    var
        Header: Record "Transfer Header";
    begin
        Assert.IsTrue(Transfers.First(), 'The native filtered transfer list must not be empty.');
        repeat
            Header.Get(Transfers."No.".Value);
            VerifyVendorRoutingDisplayedTransfer(Header);
        until not Transfers.Next();
        Transfers.Close();
    end;

    local procedure VerifyVendorRoutingDisplayedTransfer(Header: Record "Transfer Header")
    var
        Line: Record "Transfer Line";
    begin
        Assert.AreEqual(VRDisplayedReturn, Header."Subc. Return Order", 'Displayed transfer direction must be exact.');
        if not VRDisplayedReturn then begin
            Assert.AreEqual(VRDisplayedPurchase, Header."Subcontr. Purch. Order No.", 'Only the selected purchase transfer may open.');
            exit;
        end;

        // A return header can be reused by several purchases; its original lines identify the selected purchase.
        Line.SetRange("Document No.", Header."No.");
        Line.SetRange("Subc. Purch. Order No.", VRDisplayedPurchase);
        Line.SetRange("Subc. Return Order", true);
        Line.SetRange("Derived From Line No.", 0);
        Assert.IsFalse(Line.IsEmpty(), 'Every displayed return must contain an original for the selected purchase.');
    end;

    var
        VRProdOrder: Record "Production Order";
        VROtherOrder: Record "Production Order";
        VRItem: Record Item;
        VRComponentItem: array[2] of Record Item;
        VRVendor: array[5] of Record Vendor;
        VRWorkCenter: array[4] of Record "Work Center";
        VRRouting: array[4] of Record "Prod. Order Routing Line";
        VRReq: Record "Requisition Line";
        VRBatch: Record "Requisition Wksh. Name";
        VRMain: Record Location;
        VREast: Record Location;
        VRWest: Record Location;
        VRLink: Record "Routing Link";
        VRTask: Record "Standard Task";
        Assert: Codeunit Assert;
        LibraryERMCountryData: Codeunit "Library - ERM Country Data";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
        LibraryMfgManagement: Codeunit "Subc. Library Mfg. Management";
        SubcontractingMgmtLibrary: Codeunit "Subc. Management Library";
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        SubcWarehouseLibrary: Codeunit "Subc. Warehouse Library";
        VRSavedWorkDate: Date;
        VRBusinessBefore: Text;
        VRMastersBefore: Text;
        VRDisplayedPurchase: Code[20];
        VRDisplayedReturn: Boolean;
        VRVendorQuestionCount: Integer;
        VRCalculateCallbackCount: Integer;
        VRCarryOutCallbackCount: Integer;
        TestCodeunitId: Integer;
        IsInitialized: Boolean;
        ChangeWorkCenterQst: Label 'If you change the Work Center, you will also change the default location for components with Routing Link Code=%1.\Do you want to continue anyway?', Comment = '%1 = routing link code';
        PurchaseArtifactCountsTok: Label '|PH%1|PL%2', Locked = true, Comment = '%1 = purchase header count, %2 = purchase line count';
        ChangeRoutingVendorQst: Label 'Do you want to update the subcontractor on operation %1 of production order %2 from %3 to %4?', Comment = '%1 = operation number, %2 = production order number, %3 = previous vendor number, %4 = new vendor number';
        TransferArtifactCountsTok: Label '|H%1|L%2|S%3|R%4|D%5|W%6|I%7', Locked = true, Comment = '%1 = transfer header count, %2 = transfer line count, %3 = transfer shipment line count, %4 = transfer receipt line count, %5 = direct transfer line count, %6 = subcontractor WIP ledger entry count, %7 = item ledger entry count';
}
