// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Purchases.Document;

codeunit 149930 "Subc. WIP Ownership Test"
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
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure NativeReturnSameSourceSeparatesOrderIdentity()
    var
        Precursor: Record "Purchase Header";
        Successor: Record "Purchase Header";
        PrecursorLine: Record "Purchase Line";
        SuccessorLine: Record "Purchase Line";
        OtherPurchase: Record "Purchase Header";
        OtherLine: Record "Purchase Line";
        OtherRouting: Record "Prod. Order Routing Line";
        Forward: Record "Transfer Header";
        ItemUOM: Record "Item Unit of Measure";
    begin
        // [FEATURE] [Subcontracting] [WIP] [Return Source Identity]
        // [SCENARIO 654802] A genuine same-source return claim on another order cannot consume this order's six remaining unpromised units.
        Initialize();
        // [GIVEN] Both orders keep V1, identical native item/variant/line/reference/routing/operation and the SAME physical source.
        PrepareSameSourceSerialReturn(Precursor, Successor, PrecursorLine, SuccessorLine, ItemUOM);
        Fixture.FindVendorRoutingOperation(Fixture.GetOtherOrder(), '10', OtherRouting);
        Fixture.CreateVendorRoutingPurchase(OtherRouting, OtherPurchase, OtherLine);
        Fixture.CreateVendorRoutingForward(OtherPurchase);
        Fixture.FindVendorRoutingTransfer(OtherPurchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingReturn(OtherPurchase);
        Assert.AreNotEqual(PrecursorLine."Prod. Order No.", OtherLine."Prod. Order No.", 'Order number must be the distinguishing production identity.');
        Assert.AreEqual(PrecursorLine."Prod. Order Line No.", OtherLine."Prod. Order Line No.", 'Native production line numbers must match across orders.');
        Assert.AreEqual(PrecursorLine."Routing Reference No.", OtherLine."Routing Reference No.", 'Native routing references must match across orders.');
        VerifySameSourceClaimAxes(Precursor, PrecursorLine, OtherPurchase, OtherLine);
        Fixture.VerifyNativeReturnUOM(OtherLine, Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.VerifyVendorRoutingWIP(OtherRouting, Precursor."Subc. Location Code", false, 12);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", ItemUOM.Code, 1, 6, 6);

        // [WHEN] The selected order invokes the native return action.
        Fixture.CreateVendorRoutingReturn(Precursor);

        // [THEN] The selected source promises six, while the actual competing same-location original remains twelve.
        Fixture.VerifyNativeReturnUOM(PrecursorLine, Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 6, 6, 6);
        Fixture.VerifyNativeReturnUOM(OtherLine, Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", ItemUOM.Code, 1, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 12);
        Fixture.VerifyVendorRoutingWIP(OtherRouting, OtherPurchase."Subc. Location Code", false, 12);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure NativeReturnSameSourceSeparatesNativeLines()
    var
        ProductionLine: Record "Prod. Order Line";
        OriginalProductionLine: Record "Prod. Order Line";
        OtherRouting: Record "Prod. Order Routing Line";
        OtherSuccessor: Record "Prod. Order Routing Line";
        Precursor: Record "Purchase Header";
        Successor: Record "Purchase Header";
        PrecursorLine: Record "Purchase Line";
        SuccessorLine: Record "Purchase Line";
        OtherPurchase: Record "Purchase Header";
        OtherLine: Record "Purchase Line";
        Forward: Record "Transfer Header";
        ItemUOM: Record "Item Unit of Measure";
    begin
        // [FEATURE] [Subcontracting] [WIP] [Return Source Identity]
        // [SCENARIO 654802] Native same-order, same-item, same-variant lines at the same source retain separate return claims.
        Initialize();
        // [GIVEN] CalcLines=false preserves a genuine second blank-variant line before any purchase or posting.
        Fixture.CreateProduction(1, 12);
        LibraryManufacturing.CreateProdOrderLine(ProductionLine, Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.", Fixture.GetItem()."No.", '', Fixture.GetMainLocation().Code, 12);
        Fixture.RefreshProductionLines();
        ProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        Fixture.ReloadOperation(1);
        Fixture.ReloadOperation(4);
        OriginalProductionLine.Get(Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.", Fixture.VendorRoutingProductionLineNo(Fixture.GetRouting(1)));
        Assert.AreEqual(Fixture.GetItem()."No.", ProductionLine."Item No.", 'The library-created second line must retain the same item.');
        Assert.AreEqual('', ProductionLine."Variant Code", 'Variant must not mask this production-line/reference control.');
        Assert.AreEqual(OriginalProductionLine."Variant Code", ProductionLine."Variant Code", 'Both native lines must have the same variant.');
        Assert.AreEqual(Fixture.GetMainLocation().Code, ProductionLine."Location Code", 'Refresh must retain the real second-line production location.');
        Assert.AreEqual(12, ProductionLine.Quantity, 'Refresh must retain the real second-line document demand.');
        Assert.AreEqual(12, ProductionLine."Quantity (Base)", 'Refresh must retain twelve base on the second line.');
        Assert.AreEqual(12, OriginalProductionLine."Quantity (Base)", 'CalcLines=false must also preserve the first line.');
        Assert.AreEqual(Fixture.GetItem()."Routing No.", ProductionLine."Routing No.", 'The second line must use the same certified routing.');
        Assert.AreEqual(ProductionLine."Line No.", ProductionLine."Routing Reference No.", 'Native item validation requires the second line to have its own reference.');
        Assert.AreNotEqual(OriginalProductionLine."Routing Reference No.", ProductionLine."Routing Reference No.", 'Distinct native references are unavoidable; this is a line/reference control, not a variant control.');
        OtherRouting.Get(Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '10');
        OtherSuccessor.Get(Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.", ProductionLine."Routing Reference No.", ProductionLine."Routing No.", '40');
        Assert.AreEqual(Fixture.GetWorkCenter(1)."No.", OtherRouting."Work Center No.", 'The second predecessor must be the genuine native subcontract operation.');
        Assert.AreEqual('40', OtherRouting."Next Operation No.", 'The second predecessor must retain its native serial edge.');
        Assert.IsTrue(OtherRouting."Transfer WIP Item", 'The second predecessor must retain its native WIP flag.');
        Assert.AreEqual(Fixture.GetWorkCenter(4)."No.", OtherSuccessor."Work Center No.", 'The second successor must retain its own native work center.');
        Assert.AreEqual('10', OtherSuccessor."Previous Operation No.", 'The second successor must retain its native predecessor.');
        Assert.IsTrue(OtherSuccessor."Transfer WIP Item", 'The second successor must retain its native WIP flag.');
        PrepareSameSourceSerialReturnPurchases(Precursor, Successor, PrecursorLine, SuccessorLine, ItemUOM);
        Fixture.CreateNativeScopedPurchase(ProductionLine, OtherRouting, OtherPurchase, OtherLine);
        Fixture.CreateVendorRoutingForward(OtherPurchase);
        Fixture.FindVendorRoutingTransfer(OtherPurchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingReturn(OtherPurchase);
        Assert.AreEqual(PrecursorLine."Prod. Order No.", OtherLine."Prod. Order No.", 'Order must not mask this line/reference control.');
        Assert.AreNotEqual(PrecursorLine."Prod. Order Line No.", OtherLine."Prod. Order Line No.", 'The competing claim must belong to the genuine second line.');
        Assert.AreNotEqual(PrecursorLine."Routing Reference No.", OtherLine."Routing Reference No.", 'The competing claim must retain its unavoidable native reference.');
        VerifySameSourceClaimAxes(Precursor, PrecursorLine, OtherPurchase, OtherLine);
        Fixture.VerifyNativeReturnUOM(OtherLine, Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);

        // [WHEN] The original production line invokes its native return action.
        Fixture.CreateVendorRoutingReturn(Precursor);

        // [THEN] Same-source originals retain separate full identities, own UOM conversion and stored native zero fields.
        Fixture.VerifyNativeReturnUOM(PrecursorLine, Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 6, 6, 6);
        Fixture.VerifyNativeReturnUOM(OtherLine, Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", ItemUOM.Code, 1, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 12);
        Fixture.VerifyAuthorSourceWIP(OtherLine, '10', Precursor."Subc. Location Code", 12);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure NativeReturnSameSourceSeparatesHistoricalVariant()
    var
        ProductionLine: Record "Prod. Order Line";
        OldPurchase: Record "Purchase Header";
        Purchase: Record "Purchase Header";
        OldLine: Record "Purchase Line";
        PurchaseLine: Record "Purchase Line";
    begin
        // [FEATURE] [Subcontracting] [WIP] [Return Source Identity]
        // [SCENARIO 654802] A genuine A return at the SAME order/line/reference/item/operation/location cannot reserve matching B stock.
        Initialize();
        // [GIVEN] Native A4 and its return precede a legal committed variant edit and native matching B8 purchase/receipt.
        Fixture.PrepareSameIdentityVariantSources(true, ProductionLine, OldPurchase, OldLine, Purchase, PurchaseLine);
        Fixture.VerifyNativeReturnUOM(OldLine, Purchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 4, 4, 4);
        Assert.AreEqual(ProductionLine."Variant Code", PurchaseLine."Variant Code", 'The selected purchase must match current production B, not be stale purchase A.');
        Assert.AreNotEqual(OldLine."Variant Code", PurchaseLine."Variant Code", 'Variant must be the differing source identity.');

        // [WHEN] Matching B invokes its native return action.
        Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] B returns its full eight; A's real four-base original and both native posted histories remain untouched.
        Fixture.VerifyNativeReturnUOM(PurchaseLine, Purchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 8, 8, 8);
        Fixture.VerifyNativeReturnUOM(OldLine, Purchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 4, 4, 4);
        Fixture.VerifyAuthorSourceWIP(OldLine, '10', Purchase."Subc. Location Code", 4);
        Fixture.VerifyAuthorSourceWIP(PurchaseLine, '10', Purchase."Subc. Location Code", 8);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure NativeReturnSameSourceSeparatesCurrentOperation()
    var
        Purchase: Record "Purchase Header";
        OtherPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherLine: Record "Purchase Line";
        Forward: Record "Transfer Header";
    begin
        // [FEATURE] [Subcontracting] [WIP] [Return Source Identity]
        // [SCENARIO 654802] Parallel native operations sharing one location retain independent current-operation return promises.
        Initialize();
        // [GIVEN] Both branches lawfully receive from the non-WIP company predecessor into the same supplier location.
        Fixture.CreateProduction(2, 12);
        Fixture.ShareSubcontractingLocation();
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(3), OtherPurchase, OtherLine);
        Fixture.CreateVendorRoutingForward(OtherPurchase);
        Fixture.FindVendorRoutingTransfer(OtherPurchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingReturn(OtherPurchase);
        Assert.AreEqual(Purchase."Subc. Location Code", OtherPurchase."Subc. Location Code", 'Location must not mask operation isolation.');
        Assert.AreEqual(PurchaseLine."Prod. Order No.", OtherLine."Prod. Order No.", 'The native order must match.');
        Assert.AreEqual(PurchaseLine."Prod. Order Line No.", OtherLine."Prod. Order Line No.", 'The native production line must match.');
        Assert.AreEqual(PurchaseLine."Routing Reference No.", OtherLine."Routing Reference No.", 'The native routing reference must match.');
        Assert.AreEqual(PurchaseLine."Routing No.", OtherLine."Routing No.", 'Routing must not mask operation isolation.');
        Assert.AreEqual(PurchaseLine."No.", OtherLine."No.", 'The WIP item must match.');
        Assert.AreEqual(PurchaseLine."Variant Code", OtherLine."Variant Code", 'Variant must not mask operation isolation.');
        Assert.AreNotEqual(PurchaseLine."Operation No.", OtherLine."Operation No.", 'Only the current source operation differs.');
        Fixture.VerifyNativeReturnUOM(OtherLine, Purchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.VerifyAuthorSourceWIP(PurchaseLine, '20', Purchase."Subc. Location Code", 12);
        Fixture.VerifyAuthorSourceWIP(OtherLine, '30', Purchase."Subc. Location Code", 12);

        // [WHEN] Operation 20 invokes its native return action against that same source.
        Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] Neither original spends the other current operation; both native return previous-operation fields remain blank.
        Fixture.VerifyNativeReturnUOM(PurchaseLine, Purchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.VerifyNativeReturnUOM(OtherLine, Purchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.VerifyAuthorSourceWIP(PurchaseLine, '20', Purchase."Subc. Location Code", 12);
        Fixture.VerifyAuthorSourceWIP(OtherLine, '30', Purchase."Subc. Location Code", 12);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,AdjustVendorRoutingWIPToTenHandler')]
    procedure ManualWIPReductionAllowsRemainingOwnedReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Forward, ReturnHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A manual reduction of single-owner stock leaves the remaining WIP returnable.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The adjustment dialog reduces the twelve units received for "A" to ten.
        Fixture.CreateProduction(1, 12);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        AdjustVendorRoutingWIPToTen(Purchase."Subc. Location Code");

        // [WHEN] "A" creates a return from the adjusted stock.
        Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] Only the ten remaining units are proposed for "A".
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 10, ReturnHeader);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,AdjustVendorRoutingWIPToTenHandler')]
    procedure AmbiguousManualWIPReductionRefusesReturn()
    var
        OldPurchase, Purchase: Record "Purchase Header";
        OldLine, PurchaseLine: Record "Purchase Line";
        OldForward, Forward: Record "Transfer Header";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] The return cannot assign a manual reduction to either of two owners.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The dialog reduces the shared stock of "A" and "B" from twelve to ten.
        Fixture.CreateWorksheet(1, 12);
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetVendor(1)."Subc. Location Code");
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        PrepareVendorRoutingSplitTransfers(OldPurchase, Purchase, OldForward, Forward);
        LibraryWarehouse.PostTransferOrder(OldForward, true, true);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        AdjustVendorRoutingWIPToTen(Purchase."Subc. Location Code");
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] "B" attempts to return its stock.
        asserterror Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] The evidence error identifies the adjustment and no transfer artifacts change.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, 'WIP-ADJ');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure SharedLocationDirectReturnPreservesOtherOwner()
    var
        OldPurchase, Purchase: Record "Purchase Header";
        OldLine, PurchaseLine: Record "Purchase Line";
        OldForward, Forward, ReturnHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] A direct return of four for "A" leaves all eight units owned by "B" returnable.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Both outbound orders exist before either posts to the shared location.
        Fixture.CreateWorksheet(1, 12);
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetVendor(1)."Subc. Location Code");
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        PrepareVendorRoutingSplitTransfers(OldPurchase, Purchase, OldForward, Forward);
        Fixture.PostVendorRoutingDirect(OldForward, false);
        Fixture.PostVendorRoutingDirect(Forward, false);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 12);

        // [WHEN] "A" returns its four units by direct transfer.
        Fixture.CreateVendorRoutingReturn(OldPurchase);
        Fixture.VerifyVendorRoutingOwnedReturn(OldPurchase, OldLine, 4, ReturnHeader);
        Fixture.PostVendorRoutingOwnedReturnDirect(ReturnHeader);

        // [THEN] "B" can return the remaining eight directly and exhaust the shared stock.
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 8);
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 8, ReturnHeader);
        Fixture.PostVendorRoutingOwnedReturnDirect(ReturnHeader);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure MissingDirectReturnDebitCannotSpendAnotherOwner()
    var
        OldPurchase, Purchase: Record "Purchase Header";
        OldLine, PurchaseLine: Record "Purchase Line";
        OldForward, Forward, ReturnHeader: Record "Transfer Header";
        BeforeState: Text;
    begin
        // [SCENARIO 654802] An unregistered pickup location suppresses the WIP debit, not the posted return.
        Initialize();
        Fixture.InitializeSetup();
        Fixture.CreateWorksheet(1, 12);
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetVendor(1)."Subc. Location Code");
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        PrepareVendorRoutingSplitTransfers(OldPurchase, Purchase, OldForward, Forward);
        LibraryWarehouse.PostTransferOrder(OldForward, true, true);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingReturn(OldPurchase);
        Fixture.VerifyVendorRoutingOwnedReturn(OldPurchase, OldLine, 4, ReturnHeader);
        Fixture.MoveVendorRoutingLocation(1, '');
        Fixture.MoveVendorRoutingLocation(2, '');
        Fixture.PostVendorRoutingOwnedReturnDirect(ReturnHeader);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 12);

        // [WHEN] The first owner retries after the direct transfer has posted without a source debit.
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();
        asserterror Fixture.CreateVendorRoutingReturn(OldPurchase);

        // [THEN] The first owner is exhausted and the second can still return all eight units.
        Assert.ExpectedError('Nothing to create.');
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState(), 'The posted return must not be duplicated.');
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 8, ReturnHeader);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure HistoricalDirectDebitCannotHidePredecessorSpend()
    var
        Precursor, Successor: Record "Purchase Header";
        Forward, Transfer: Record "Transfer Header";
        Line: Record "Transfer Line";
        BeforeState: Text;
    begin
        // [SCENARIO 654802] A historical direct conversion lost the previous operation on the transfer line.
        Initialize();
        Fixture.InitializeSetup();
        Fixture.PrepareVendorRoutingSerial(12, 12, Precursor, Successor, Forward);
        Fixture.CreateVendorRoutingForward(Successor);
        Fixture.FindVendorRoutingTransfer(Successor, Precursor."Subc. Location Code", false, Transfer);
        Line.SetRange("Document No.", Transfer."No.");
        Line.SetRange("Prev. Operation No.", Fixture.GetRouting(1)."Operation No.");
        Line.FindFirst();
        Line."Prev. Operation No." := '';
        Line.Modify(true);
        Fixture.PostVendorRoutingDirect(Transfer, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 12);

        // [WHEN] The earlier operation attempts to return the units already moved to its successor.
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();
        asserterror Fixture.CreateVendorRoutingReturn(Precursor);

        // [THEN] A debit against the destination operation is not proof of the source operation.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, Precursor."Subc. Location Code");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure SplitVendorReturnUsesPostedPurchaseOwnership()
    var
        OldPurchase, Purchase: Record "Purchase Header";
        OldLine, PurchaseLine: Record "Purchase Line";
        OldForward, Forward, ReturnHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] B returns its native eight without collecting A's four for the same operation.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Recalculation creates A4 and B8, both received at their own subcontract locations.
        Fixture.CreateWorksheet(1, 12);
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        PrepareVendorRoutingSplitTransfers(OldPurchase, Purchase, OldForward, Forward);
        LibraryWarehouse.PostTransferOrder(OldForward, true, true);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);

        // [WHEN] The real purchase action returns B's stock and the return is posted.
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 8, ReturnHeader);
        LibraryWarehouse.PostTransferOrder(ReturnHeader, true, true);

        // [THEN] B is empty, while A's four remain available to A's own return action.
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), OldPurchase."Subc. Location Code", false, 4);
        Fixture.CreateVendorRoutingReturn(OldPurchase);
        Fixture.VerifyVendorRoutingOwnedReturn(OldPurchase, OldLine, 4, ReturnHeader);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure SplitVendorDirectReturnUsesPostedPurchaseOwnership()
    var
        OldPurchase, Purchase: Record "Purchase Header";
        OldLine, PurchaseLine: Record "Purchase Line";
        OldForward, Forward, ReturnHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Direct posted transfers retain each vendor's separate WIP ownership.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A4 and B8 reach distinct subcontract locations through native direct posting.
        Fixture.CreateWorksheet(1, 12);
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        PrepareVendorRoutingSplitTransfers(OldPurchase, Purchase, OldForward, Forward);
        Fixture.PostVendorRoutingDirect(OldForward, false);
        Fixture.PostVendorRoutingDirect(Forward, false);

        // [WHEN] B's native return is created and posted directly.
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 8, ReturnHeader);
        Fixture.PostVendorRoutingOwnedReturnDirect(ReturnHeader);

        // [THEN] Only B's eight were returned; A can still return its four.
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), OldPurchase."Subc. Location Code", false, 4);
        Fixture.CreateVendorRoutingReturn(OldPurchase);
        Fixture.VerifyVendorRoutingOwnedReturn(OldPurchase, OldLine, 4, ReturnHeader);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure MissingPostedReceiptOwnershipRefusesReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Forward: Record "Transfer Header";
        Receipt: Record "Transfer Receipt Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] A receipt without purchase ownership cannot authorize any WIP return.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Native WIP was received, but its posted receipt no longer identifies its purchase.
        Fixture.CreateProduction(1, 12);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Receipt.SetRange("Transfer Order No.", Forward."No.");
        Receipt.SetRange("Transfer WIP Item", true);
        Receipt.FindFirst();
        Receipt."Subc. Purch. Order No." := '';
        Receipt.Modify();
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] The actual purchase action tries to create a return.
        asserterror Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] The contextual evidence error precedes every return artifact.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, Receipt."Document No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure MissingPostedDirectOwnershipRefusesReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Forward: Record "Transfer Header";
        DirectLine: Record "Direct Trans. Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Direct WIP without posted purchase ownership must fail closed.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A native direct posting exists, but its purchase attribution has been lost.
        Fixture.CreateProduction(1, 12);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Forward);
        Fixture.PostVendorRoutingDirect(Forward, false);
        DirectLine.SetRange("Subcontr. Purch. Order No.", Purchase."No.");
        DirectLine.SetRange("Transfer WIP Item", true);
        DirectLine.FindFirst();
        DirectLine."Subcontr. Purch. Order No." := '';
        DirectLine.Modify();
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] The actual purchase action tries to create a return.
        asserterror Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] No return header, line, component write or ledger entry is created.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, DirectLine."Document No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ExhaustedMixedWIPAllowsFreshPurchaseReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SuccessorForward, Replenishment, ReturnHeader: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] Separate successor shipments exhaust the mixed stock before a new receipt for "B".
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The successor spends four then eight from the twelve units shared by "A" and "B".
        PrepareMixedWIPSuccessor(Purchase, PurchaseLine, SuccessorForward);
        Fixture.SetVendorRoutingWIPShipment(SuccessorForward, 12, 4);
        LibraryWarehouse.PostTransferOrder(SuccessorForward, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 8);
        SuccessorForward.Get(SuccessorForward."No.");
        Fixture.SetVendorRoutingWIPShipment(SuccessorForward, -1, 8);
        LibraryWarehouse.PostTransferOrder(SuccessorForward, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 0);

        // [WHEN] "B" replenishes its eight units and requests a return.
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Replenishment);
        LibraryWarehouse.PostTransferOrder(Replenishment, true, true);
        Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] The new receipt belongs entirely to "B".
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 8, ReturnHeader);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure MissingSuccessorDebitRefusesMixedWIPReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SuccessorForward: Record "Transfer Header";
        ShipmentNo: Code[20];
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] An unreceived successor shipment without a source debit leaves mixed ownership uncertain.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The entire four-unit transfer ships after both vendors unregister the shared source.
        PrepareMixedWIPSuccessor(Purchase, PurchaseLine, SuccessorForward);
        Fixture.SetVendorRoutingWIPShipment(SuccessorForward, 4, 4);
        Fixture.MoveVendorRoutingLocation(1, '');
        Fixture.MoveVendorRoutingLocation(2, '');
        LibraryWarehouse.PostTransferOrder(SuccessorForward, true, false);
        ShipmentNo := Fixture.FindVendorRoutingPostedShipment(SuccessorForward."No.");
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorForward."In-Transit Code", true, 4);
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] "B" tries to return all eight remaining units.
        asserterror Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] The error identifies the shipment and no return is created.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, ShipmentNo);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure AmbiguousSplitVendorSpendRefusesReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SuccessorForward: Record "Transfer Header";
        Shipment: Record "Transfer Shipment Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] A successor spend from mixed purchase stock cannot be assigned arbitrarily.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A4 and B8 share one location and a successor has spent two from that mixed pool.
        PrepareMixedWIPSuccessor(Purchase, PurchaseLine, SuccessorForward);
        Fixture.SetVendorRoutingWIPShipment(SuccessorForward, 2, 2);
        LibraryWarehouse.PostTransferOrder(SuccessorForward, true, true);
        Shipment.SetRange("Transfer Order No.", SuccessorForward."No.");
        Shipment.SetRange("Transfer WIP Item", true);
        Shipment.FindFirst();
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] B tries to return stock whose remaining purchase ownership is ambiguous.
        asserterror Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] Planning stops before creating any return artifacts.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, Shipment."Document No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure AmbiguousSplitVendorCommitmentRefusesReturn()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        SuccessorForward: Record "Transfer Header";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 654802] An unposted successor claim against mixed purchase stock has no unambiguous owner.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A4 and B8 share one location and a successor reserves two from that mixed pool.
        PrepareMixedWIPSuccessor(Purchase, PurchaseLine, SuccessorForward);
        Fixture.SetVendorRoutingWIPShipment(SuccessorForward, 2, 2);
        BeforeState := Fixture.VendorRoutingArtifactState();
        Commit();

        // [WHEN] B tries to return stock while the mixed-source commitment is still open.
        asserterror Fixture.CreateVendorRoutingReturn(Purchase);

        // [THEN] Planning stops before any return is inserted.
        VerifyVendorRoutingOwnershipRefusal(BeforeState, Purchase."No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ConsumedPredecessorReceiptDoesNotBlockReturn()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorTransfer: Record "Transfer Header";
        SuccessorTransfer: Record "Transfer Header";
        ReturnHeader: Record "Transfer Header";
        Receipt: Record "Transfer Receipt Header";
        ReceiptLine: Record "Transfer Receipt Line";
    begin
        // [SCENARIO 654802] Returning verified successor stock does not require the fully consumed predecessor receipt.
        Initialize();
        // [GIVEN] Native MAIN-to-A and A-to-B posting leaves zero predecessor stock and twelve at the successor.
        Fixture.PrepareVendorRoutingSerial(12, 12, PrecursorPurchase, SuccessorPurchase, PrecursorTransfer);
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, SuccessorTransfer);
        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 12);
        ReceiptLine.SetRange("Transfer Order No.", PrecursorTransfer."No.");
        Assert.AreEqual(1, ReceiptLine.Count(), 'The predecessor must have one genuine posted WIP receipt line.');
        ReceiptLine.FindFirst();
        Receipt.Get(ReceiptLine."Document No.");
        Receipt.Delete(true);

        // [WHEN] The successor purchase returns its independently verified WIP after that earlier receipt is deleted.
        Fixture.CreateVendorRoutingReturn(SuccessorPurchase);

        // [THEN] Exactly twelve WIP units return from B, without reviving consumed stock at A.
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        Fixture.VerifyNativeReturnUOM(PurchaseLine, SuccessorPurchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, SuccessorPurchase."Subc. Location Code", true, ReturnHeader);
        LibraryWarehouse.PostTransferOrder(ReturnHeader, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure LaterConsumedPredecessorReceiptDoesNotBlockReturn()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorTransfer: Record "Transfer Header";
        SuccessorTransfer: Record "Transfer Header";
        ReturnHeader: Record "Transfer Header";
        Receipt: Record "Transfer Receipt Header";
        ReceiptLine: Record "Transfer Receipt Line";
        ShipmentLine: Record "Transfer Shipment Line";
        Entry: Record "Subcontractor WIP Ledger Entry";
        FirstSuccessorEntryNo: Integer;
    begin
        // [SCENARIO 654802] A later fully consumed predecessor receipt must not block returning verified successor stock.
        Initialize();
        // [GIVEN] The first native batch moves twelve units from MAIN through A to B.
        Fixture.PrepareVendorRoutingSerial(36, 12, PrecursorPurchase, SuccessorPurchase, PrecursorTransfer);
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, SuccessorTransfer);
        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 12);
        Entry.SetProductionOrderRoutingFilter(Fixture.GetRouting(4), true);
        Entry.SetRange("Location Code", SuccessorPurchase."Subc. Location Code");
#pragma warning disable AA0210 // The routing and location restrict this check to the fixture's successor stock.
        Entry.SetRange("In Transit", false);
        Entry.SetFilter("Quantity (Base)", '>0');
#pragma warning restore AA0210
        Entry.FindFirst();
        FirstSuccessorEntryNo := Entry."Entry No.";

        // [GIVEN] A second native batch moves another twenty-four units through the same operations.
        Fixture.CreateVendorRoutingForward(PrecursorPurchase);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, Fixture.GetMainLocation().Code, false, PrecursorTransfer);
        Fixture.SetVendorRoutingWIPShipment(PrecursorTransfer, 24, 24);
        LibraryWarehouse.PostTransferOrder(PrecursorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 24);
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        PurchaseLine.Validate(Quantity, 36);
        PurchaseLine.Modify(true);
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, SuccessorTransfer);
        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 36);
        ReceiptLine.SetRange("Transfer Order No.", PrecursorTransfer."No.");
        Assert.AreEqual(1, ReceiptLine.Count(), 'Only the second MAIN-to-A receipt must be selected.');
        ReceiptLine.FindFirst();
        Entry.Reset();
        Entry.SetProductionOrderRoutingFilter(Fixture.GetRouting(1), true);
        Entry.SetRange("Document No.", ReceiptLine."Document No.");
#pragma warning disable AA0210 // Only this fixture's selected predecessor receipt is inspected.
        Entry.SetRange("In Transit", false);
        Entry.SetFilter("Quantity (Base)", '>0');
#pragma warning restore AA0210
        Entry.FindFirst();
        Assert.IsTrue(Entry."Entry No." > FirstSuccessorEntryNo, 'The consumed predecessor receipt must post after the first arrival at B.');
        Receipt.Get(ReceiptLine."Document No.");
        Receipt.Delete(true);
        ShipmentLine.SetRange("Transfer Order No.", PrecursorTransfer."No.");
        Assert.IsFalse(ShipmentLine.IsEmpty(), 'The MAIN-to-A shipment evidence must survive receipt deletion.');
        ShipmentLine.SetRange("Transfer Order No.", SuccessorTransfer."No.");
        Assert.IsFalse(ShipmentLine.IsEmpty(), 'The A-to-B shipment and its posted source debit must survive.');
        Commit();

        // [WHEN] The successor purchase returns all thirty-six independently verified WIP units from B.
        Fixture.CreateVendorRoutingReturn(SuccessorPurchase);

        // [THEN] The full return posts without reviving consumed predecessor stock.
        Fixture.VerifyNativeReturnUOM(PurchaseLine, SuccessorPurchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 36, 36, 36);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, SuccessorPurchase."Subc. Location Code", true, ReturnHeader);
        LibraryWarehouse.PostTransferOrder(ReturnHeader, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure SurvivingSiblingShipmentCannotHideMissingSpend()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorTransfer: Record "Transfer Header";
        SuccessorTransfer: Record "Transfer Header";
        Receipt: Record "Transfer Receipt Header";
        ReceiptLine: Record "Transfer Receipt Line";
        Shipment: Record "Transfer Shipment Header";
        ShipmentLine: Record "Transfer Shipment Line";
        MissingDocument: Code[20];
        BeforeState: Text;
    begin
        // [SCENARIO 654802] One intact shipment cannot establish the source of a different missing competing transfer.
        Initialize();
        // [GIVEN] A verified first A-to-B transfer leaves twenty-four units at A and twelve at B.
        Fixture.PrepareVendorRoutingSerial(36, 36, PrecursorPurchase, SuccessorPurchase, PrecursorTransfer);
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, SuccessorTransfer);
        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 24);
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        PurchaseLine.Validate(Quantity, 24);
        PurchaseLine.Modify(true);
        Fixture.MoveVendorRoutingLocation(1, Fixture.GetVendor(3)."Subc. Location Code");
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, SuccessorTransfer);
        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 24);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 24);
        ReceiptLine.SetRange("Transfer Order No.", SuccessorTransfer."No.");
        Assert.AreEqual(1, ReceiptLine.Count(), 'Only the unaccounted second transfer receipt must be removed.');
        ReceiptLine.FindFirst();
        Receipt.Get(ReceiptLine."Document No.");
        MissingDocument := Receipt."No.";
        Receipt.Delete(true);
        ShipmentLine.SetRange("Transfer Order No.", SuccessorTransfer."No.");
        Assert.AreEqual(1, ShipmentLine.Count(), 'Only the unaccounted second transfer shipment must be removed.');
        ShipmentLine.FindFirst();
        Shipment.Get(ShipmentLine."Document No.");
        Shipment.Delete(true);
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState();

        // [WHEN] The predecessor purchase attempts to return its overstated source balance.
        asserterror Fixture.CreateVendorRoutingReturn(PrecursorPurchase);

        // [THEN] Missing evidence still blocks creation even though the same route has an intact sibling shipment.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(MissingDocument);
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState(), 'An intact sibling shipment must not conceal a missing source debit.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure MissingLaterEvidenceStillBlocksReturn()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PrecursorTransfer: Record "Transfer Header";
        SuccessorTransfer: Record "Transfer Header";
        Receipt: Record "Transfer Receipt Header";
        ReceiptLine: Record "Transfer Receipt Line";
        Shipment: Record "Transfer Shipment Header";
        ShipmentLine: Record "Transfer Shipment Line";
        MissingDocument: Code[20];
        BeforeState: Text;
    begin
        // [SCENARIO 654802] Missing later documents cannot hide an outgoing transfer whose source debit was not posted.
        Initialize();
        // [GIVEN] A moved subcontractor leaves twelve outgoing WIP units unreflected in A's ledger balance.
        Fixture.PrepareVendorRoutingSerial(24, 24, PrecursorPurchase, SuccessorPurchase, PrecursorTransfer);
        Fixture.MoveVendorRoutingLocation(1, Fixture.GetVendor(3)."Subc. Location Code");
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, SuccessorTransfer);
        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 24);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 12);
        ReceiptLine.SetRange("Transfer Order No.", SuccessorTransfer."No.");
        Assert.AreEqual(1, ReceiptLine.Count(), 'The outgoing transfer must have one genuine posted WIP receipt line.');
        ReceiptLine.FindFirst();
        Receipt.Get(ReceiptLine."Document No.");
        MissingDocument := Receipt."No.";
        Receipt.Delete(true);
        ShipmentLine.SetRange("Transfer Order No.", SuccessorTransfer."No.");
        Assert.AreEqual(1, ShipmentLine.Count(), 'The outgoing transfer must have one genuine posted WIP shipment line.');
        ShipmentLine.FindFirst();
        Shipment.Get(ShipmentLine."Document No.");
        Shipment.Delete(true);
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState();

        // [WHEN] A return would otherwise trust the overstated source balance after both outgoing documents are deleted.
        asserterror Fixture.CreateVendorRoutingReturn(PrecursorPurchase);

        // [THEN] The later missing evidence still refuses the return before creating or changing any artifacts.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(PrecursorPurchase."Subc. Location Code");
        Assert.ExpectedError(MissingDocument);
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState(), 'Missing later evidence must not permit returning overstated source stock.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure OpenReturnDoesNotBlockAnotherPurchaseLine()
    var
        Purchase: Record "Purchase Header";
        FirstLine, SecondLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
        Source20, Source30: Code[10];
    begin
        // [SCENARIO 654802] An existing return covers one line, not every line for the same operation.
        Initialize();
        Fixture.PrepareParallelWIPReceipts(Purchase, FirstLine, Source20, Source30, 24, false);
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, FirstLine, 24, Transfer);
        Fixture.CreateVendorRoutingOverlapRemainder(FirstLine, true, SecondLine);
        Fixture.ReplenishParallelWIP(Purchase, Source20, Source30);

        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, FirstLine, 24, Transfer);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, SecondLine, 24, Transfer);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure NonbaseReturnRoundingOverCapCreatesNothing()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Return preflight must reject the native rounded debit before either WIP or component artifacts.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The production UOM, not the purchase UOM, converts the native return's physical 2.006.
        Fixture.PrepareNativeUOMSerial(2.006, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.SetNativeProductionUOM(1000, 0.012, ItemUOM);
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState();

        // [WHEN] The real return action would create document quantity 0.00201 and debit 2.01 base.
        asserterror Fixture.CreateVendorRoutingReturn(PrecursorPurchase);

        // [THEN] Nothing is inserted or resized to disguise the 0.004-base excess.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(PrecursorPurchase."Subc. Location Code");
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState(), 'Return rounding must be checked before every artifact.');
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 2.006);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure ReturnRespectsConfiguredUOMPrecision()
    var
        ProductionLine: Record "Prod. Order Line";
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
        Transfer: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] A return uses the production UOM's whole-case precision without spending the remainder.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Eight base units remain at the subcontractor and production uses six-unit cases.
        Fixture.PrepareNativeUOMSerial(8, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUOM, Fixture.GetItem()."No.", 6);
        ItemUOM.Validate("Qty. Rounding Precision", 1);
        ItemUOM.Modify(true);
        ProductionLine.Get(Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.", Fixture.VendorRoutingProductionLineNo(Fixture.GetRouting(1)));
        ProductionLine.Validate("Unit of Measure Code", ItemUOM.Code);
        ProductionLine.Validate(Quantity, 2);
        ProductionLine.Modify(true);
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PrecursorLine);

        // [WHEN] The native action creates and posts a whole-case return.
        Fixture.CreateVendorRoutingReturn(PrecursorPurchase);
        Fixture.VerifyNativeReturnUOM(PrecursorLine, PrecursorPurchase."Subc. Location Code", ItemUOM.Code, 1, 6, 6);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, PrecursorPurchase."Subc. Location Code", true, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);

        // [THEN] Only six base units are returned; the remaining two are not claimed or spent.
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 2);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure NonbaseForwardThenMasterClearedReturnFlow()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] A native forward commitment survives master clear and limits an ordinary native return to the remaining six.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Physical twelve belongs to accepted V2; a factor-six successor purchases six base.
        Fixture.PrepareNativeUOMSerial(12, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 6, 1, ItemUOM);
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PrecursorLine);

        // [WHEN] Round one creates a real unshipped document one/base six forward commitment.
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.SetVendorRoutingMaster('');

        // [WHEN] Round two returns existing stock despite disabled NEW-purchasing eligibility.
        Fixture.CreateVendorRoutingReturn(PrecursorPurchase);

        // [THEN] The return spends current operation 10, retaining six for the forward, without clearing the stored choice.
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '10', PrecursorPurchase."Subc. Location Code", ItemUOM.Code, 1, 6, 6);
        Fixture.VerifyNativeReturnUOM(PrecursorLine, PrecursorPurchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 6, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 12);
        Fixture.SetVendorRoutingMaster(Fixture.GetVendor(1)."No.");
        Fixture.VerifySelectedVendor(Fixture.GetVendor(2)."No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure NativeReturnIgnoresOtherOperationClaim()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
        Forward: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] A return promise against operation 40 cannot reserve operation 10's distinct remaining physical six.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Native forward posting moves six from 10 to 40; operation 40 then has its own genuine open return.
        Fixture.PrepareNativeUOMSerial(12, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 6, 1, ItemUOM);
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingReturn(SuccessorPurchase);
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PrecursorLine);
        Fixture.VerifyNativeReturnUOM(PurchaseLine, SuccessorPurchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 6, 6, 6);

        // [WHEN] The predecessor's real return action spends the current operation's remaining source.
        Fixture.CreateVendorRoutingReturn(PrecursorPurchase);

        // [THEN] Each current-operation/source tuple retains its own six; neither return invents a previous operation.
        Fixture.VerifyNativeReturnUOM(PrecursorLine, PrecursorPurchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 6, 6, 6);
        Fixture.VerifyNativeReturnUOM(PurchaseLine, SuccessorPurchase."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 6, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 6);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure WIPNativeCoverageBoundaryFlow()
    var
        Variant: Integer;
        Moved: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] Dependent coverage rounds retain native destination-net plus full-original-quantity policy.
        Initialize();
        // [GIVEN] Native precursor 24 and successor demand 12, with baseline-compatible and moved physical sources.
        // [WHEN] Originals are open, in transit, received, partially received or returned before another actual report request.
        for Moved := 0 to 1 do begin
            for Variant := 1 to 3 do
                RunVendorRoutingCoverageBoundary(Variant, Moved = 1);
            RunVendorRoutingCoverageBoundary(6, Moved = 1);
        end;
        RunVendorRoutingCoverageBoundary(4, true);
        RunVendorRoutingCoverageBoundary(5, true);
        // [THEN] K/R is 4/8, 16/0, 12/0 or 0/12 as appropriate, never a lifetime or outstanding-only substitute.
    end;

    local procedure Initialize()
    begin
        Fixture.SetTestCodeunit(Codeunit::"Subc. WIP Ownership Test");
    end;

    local procedure PrepareSameSourceSerialReturn(var Precursor: Record "Purchase Header"; var Successor: Record "Purchase Header"; var PrecursorLine: Record "Purchase Line"; var SuccessorLine: Record "Purchase Line"; var ItemUOM: Record "Item Unit of Measure")
    begin
        Fixture.CreateWithOtherOrder(1, 12);
        PrepareSameSourceSerialReturnPurchases(Precursor, Successor, PrecursorLine, SuccessorLine, ItemUOM);
    end;

    local procedure PrepareSameSourceSerialReturnPurchases(var Precursor: Record "Purchase Header"; var Successor: Record "Purchase Header"; var PrecursorLine: Record "Purchase Line"; var SuccessorLine: Record "Purchase Line"; var ItemUOM: Record "Item Unit of Measure")
    var
        Forward: Record "Transfer Header";
    begin
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Precursor, PrecursorLine);
        Assert.AreEqual(Fixture.GetVendor(1)."Subc. Location Code", Precursor."Subc. Location Code", 'The selected precursor must keep V1 so another native V1 source cannot be masked by location.');
        Fixture.CreateVendorRoutingForward(Precursor);
        Fixture.FindVendorRoutingTransfer(Precursor, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), Successor, SuccessorLine);
        Fixture.SetNativePurchaseUOM(SuccessorLine, 6, 1, ItemUOM);
        Fixture.CreateVendorRoutingForward(Successor);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", ItemUOM.Code, 1, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 12);
    end;

    local procedure VerifySameSourceClaimAxes(Purchase: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; OtherPurchase: Record "Purchase Header"; OtherLine: Record "Purchase Line")
    begin
        Assert.AreEqual(Purchase."Subc. Location Code", OtherPurchase."Subc. Location Code", 'Both genuine claims must compete at the SAME selected physical source.');
        Assert.AreEqual(PurchaseLine."No.", OtherLine."No.", 'Item must not mask the selected identity axis.');
        Assert.AreEqual(PurchaseLine."Variant Code", OtherLine."Variant Code", 'Variant must not mask the selected identity axis.');
        Assert.AreEqual(PurchaseLine."Routing No.", OtherLine."Routing No.", 'Routing must not mask the selected identity axis.');
        Assert.AreEqual(PurchaseLine."Operation No.", OtherLine."Operation No.", 'Current source operation must not mask the selected identity axis.');
    end;

    local procedure PrepareVendorRoutingSplitTransfers(OldPurchase: Record "Purchase Header"; Purchase: Record "Purchase Header"; var OldForward: Record "Transfer Header"; var Forward: Record "Transfer Header")
    begin
        Fixture.CreateVendorRoutingForward(OldPurchase);
        Fixture.FindVendorRoutingTransfer(OldPurchase, Fixture.GetMainLocation().Code, false, OldForward);
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Forward);
    end;

    local procedure PrepareMixedWIPSuccessor(var Purchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var SuccessorForward: Record "Transfer Header")
    var
        OldPurchase, Successor: Record "Purchase Header";
        OldLine, SuccessorLine: Record "Purchase Line";
        OldForward, Forward: Record "Transfer Header";
    begin
        Fixture.CreateWorksheet(1, 12);
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetVendor(1)."Subc. Location Code");
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        PrepareVendorRoutingSplitTransfers(OldPurchase, Purchase, OldForward, Forward);
        LibraryWarehouse.PostTransferOrder(OldForward, true, true);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), Successor, SuccessorLine);
        Fixture.CreateVendorRoutingForward(Successor);
        Fixture.FindVendorRoutingTransfer(Successor, Purchase."Subc. Location Code", false, SuccessorForward);
    end;

    local procedure AdjustVendorRoutingWIPToTen(LocationCode: Code[10])
    var
        Entry: Record "Subcontractor WIP Ledger Entry";
        Adjustment: Page "Subc. WIP Adjustment";
    begin
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), LocationCode, false, 12);
        Fixture.FilterVendorRoutingWIP(Entry, Fixture.GetRouting(1), LocationCode, false);
        Adjustment.SetWIPLedgerEntry(Entry);
        Adjustment.SetDocumentNo('WIP-ADJ');
        Adjustment.RunModal();
        Entry.SetRange("Document No.", 'WIP-ADJ');
        Assert.RecordCount(Entry, 1);
        Entry.FindFirst();
        Entry.TestField("Document Type", Entry."Document Type"::"Adjustment (Manual)");
        Entry.TestField("Entry Type", Entry."Entry Type"::"Negative Adjustment");
        Assert.AreEqual(-2, Entry."Quantity (Base)", 'The manual adjustment must remove exactly two units.');
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), LocationCode, false, 10);
    end;

    local procedure VerifyVendorRoutingOwnershipRefusal(BeforeState: Text; DocumentNo: Code[20])
    begin
        Assert.ExpectedErrorCode('TestWrapped:Dialog');
        Assert.ExpectedError('Cannot verify WIP availability');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(DocumentNo);
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState(), 'Unclear ownership must not create returns, rewrite components or post stock.');
    end;

    local procedure ExpectVendorRoutingNoCreation(Purchase: Record "Purchase Header")
    var
        BeforeState: Text;
    begin
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState();
        asserterror Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.VerifyVendorRoutingNoCreation(BeforeState, '', '', '');
    end;

    local procedure RunVendorRoutingCoverageBoundary(Variant: Integer; MovePhysicalSource: Boolean)
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PrecursorTransfer: Record "Transfer Header";
        TransferHeader: Record "Transfer Header";
        ReturnHeader: Record "Transfer Header";
        SourceLocation: Code[10];
        ExpectedOpen: Decimal;
    begin
        Fixture.PrepareVendorRoutingSerial(24, 24, PrecursorPurchase, SuccessorPurchase, PrecursorTransfer);
        SourceLocation := PrecursorPurchase."Subc. Location Code";
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, SourceLocation, false, TransferHeader);
        if Variant <= 3 then
            Fixture.SetVendorRoutingWIPShipment(TransferHeader, 4, 4);
        case Variant of
            2:
                LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);
            3:
                LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
            4:
                begin
                    Fixture.SetVendorRoutingWIPShipment(TransferHeader, 12, 12);
                    LibraryWarehouse.PostTransferOrder(TransferHeader, true, false);
                    Fixture.SetVendorRoutingWIPReceipt(TransferHeader, 4);
                    LibraryWarehouse.PostTransferOrder(TransferHeader, false, true);
                    Fixture.VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, 12);
                    Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), TransferHeader."In-Transit Code", true, 8);
                end;
            5, 6:
                LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
        end;
        if Variant = 6 then begin
            Fixture.CreateVendorRoutingReturn(SuccessorPurchase);
            Fixture.FindVendorRoutingTransfer(SuccessorPurchase, SuccessorPurchase."Subc. Location Code", true, ReturnHeader);
            LibraryWarehouse.PostTransferOrder(ReturnHeader, true, true);
        end;
        // A covered request leaves the originals intact for the same check after relocation.
        if Variant in [4, 5] then
            ExpectVendorRoutingNoCreation(SuccessorPurchase);
        if MovePhysicalSource then begin
            Fixture.MoveVendorRoutingLocation(2, SourceLocation);
            Fixture.MoveVendorRoutingLocation(1, Fixture.GetVendor(3)."Subc. Location Code");
        end;
        if Variant in [4, 5] then
            ExpectVendorRoutingNoCreation(SuccessorPurchase)
        else begin
            Fixture.CreateVendorRoutingForward(SuccessorPurchase);
            ExpectedOpen := 12;
            if Variant = 3 then
                ExpectedOpen := 8;
            Fixture.VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, ExpectedOpen);
        end;
        case Variant of
            3, 4:
                Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 4);
            5:
                Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 12);
            6:
                begin
                    Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
                    Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), SourceLocation, false, 12);
                end;
        end;
        Fixture.Finish();
    end;

    [ConfirmHandler]
    procedure VendorRoutingConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Fixture.ConfirmExpectedQuestion(Question, Reply);
    end;

    [ModalPageHandler]
    procedure AdjustVendorRoutingWIPToTenHandler(var Adjustment: TestPage "Subc. WIP Adjustment")
    begin
        Adjustment."New Quantity (Base)".SetValue(10);
        Adjustment.OK().Invoke();
    end;

    [PageHandler]
    procedure VendorRoutingTransferHandler(var TransferOrder: TestPage "Transfer Order")
    begin
        Fixture.CheckTransferOrder(TransferOrder);
    end;

    [PageHandler]
    procedure VendorRoutingTransfersHandler(var Transfers: TestPage "Transfer Orders")
    begin
        Fixture.CheckTransferOrders(Transfers);
    end;

    var
        Fixture: Codeunit "Subc. Vendor Routing Library";
        Assert: Codeunit Assert;
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryWarehouse: Codeunit "Library - Warehouse";
        LibraryManufacturing: Codeunit "Library - Manufacturing";
}
