// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting.Test;

using Microsoft.Inventory.Item;
using Microsoft.Inventory.Ledger;
using Microsoft.Inventory.Location;
using Microsoft.Inventory.Transfer;
using Microsoft.Manufacturing.Document;
using Microsoft.Manufacturing.Subcontracting;
using Microsoft.Purchases.Document;

codeunit 149929 "Subc. WIP Planning Test"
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
    procedure SerialGrowingSourceCountsOwnOriginalInOwnUOM()
    var
        Precursor: Record "Purchase Header";
        Successor: Record "Purchase Header";
        PrecursorLine: Record "Purchase Line";
        SuccessorLine: Record "Purchase Line";
        Forward: Record "Transfer Header";
        Original: Record "Transfer Line";
        OriginalUOM: Record "Item Unit of Measure";
    begin
        // [FEATURE] [Subcontracting] [WIP] [Serial Physical Availability]
        // [SCENARIO 654802] Source growth four to eight leaves only four physical units after the current serial original's own four.
        Initialize();
        // [GIVEN] A native shipment of twelve has received four; demand twelve has its own unshipped original four.
        Fixture.CreateProduction(1, 12);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Precursor, PrecursorLine);
        Fixture.CreateVendorRoutingForward(Precursor);
        Fixture.FindVendorRoutingTransfer(Precursor, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, false);
        SetVendorRoutingWIPReceipt(Forward, 4);
        LibraryWarehouse.PostTransferOrder(Forward, false, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 4);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), Successor, SuccessorLine);
        Fixture.CreateVendorRoutingForward(Successor);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 4, 4, 4);
        Fixture.FilterVendorRoutingOverlapTuple(Original, SuccessorLine, '10', Precursor."Subc. Location Code");
        Original.FindFirst();
        LibraryInventory.CreateItemUnitOfMeasureCode(OriginalUOM, Fixture.GetItem()."No.", 2);
        Original.Validate("Unit of Measure Code", OriginalUOM.Code);
        Original.Validate("Transfer WIP Item", true);
        Original.Validate(Quantity, 2);
        Original.Modify(true);
        SetVendorRoutingWIPReceipt(Forward, 4);
        LibraryWarehouse.PostTransferOrder(Forward, false, true);
        Assert.AreEqual(12, SuccessorLine.Quantity, 'The native successor demand must remain twelve, not be resized to fit stock.');
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 8);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Successor."Subc. Location Code", false, 0);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", OriginalUOM.Code, 2, 4, 4);

        // [WHEN] The serial successor requests another native forward transfer after the additional receipt.
        Fixture.CreateVendorRoutingForward(Successor);

        // [THEN] Native min(residual, available) creates four, not eight; FULL original coverage and own-UOM conversion remain intact.
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", OriginalUOM.Code, 2, 4, 4);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 4, 4, 4);
        VerifyAuthorForwardSourceTotals(SuccessorLine, '10', Precursor."Subc. Location Code", 8, 8);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Precursor."Subc. Location Code", false, 8);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Forward."In-Transit Code", true, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Successor."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure SerialExpectedExcludesHistoricalVariantStock()
    var
        ProductionLine: Record "Prod. Order Line";
        OldPurchase: Record "Purchase Header";
        Precursor: Record "Purchase Header";
        Successor: Record "Purchase Header";
        OldLine: Record "Purchase Line";
        PrecursorLine: Record "Purchase Line";
        SuccessorLine: Record "Purchase Line";
        BeforeArtifacts: Text;
    begin
        // [FEATURE] [Subcontracting] [WIP] [Serial Physical Availability]
        // [SCENARIO 654802] Compatible Expected uses B8, not old A4 plus B8, once FULL matching B original eight already covers that native source preset.
        Initialize();
        // [GIVEN] Same-source A4 history is retained; committed production B and both native purchases match B exactly.
        Fixture.PrepareSameIdentityVariantSources(false, ProductionLine, OldPurchase, OldLine, Precursor, PrecursorLine);
        Fixture.CreateAuthorScopedNativePurchase(ProductionLine, Fixture.GetRouting(4), Successor, SuccessorLine);
        Assert.AreEqual(ProductionLine."Variant Code", SuccessorLine."Variant Code", 'This is matching B purchasing, not the already-refused stale A association.');
        Assert.AreEqual(12, SuccessorLine.Quantity, 'The successor must retain native demand twelve.');
        Fixture.CreateAuthorScopedNativeForward(SuccessorLine);
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 8, 8, 8);
        Fixture.VerifyAuthorSourceWIP(OldLine, '10', Precursor."Subc. Location Code", 4);
        Fixture.VerifyAuthorSourceWIP(PrecursorLine, '10', Precursor."Subc. Location Code", 8);
        BeforeArtifacts := NativeVariantArtifactState(ProductionLine);
        Commit();

        // [WHEN] The matching B successor requests its native forward transfer again.
        asserterror Fixture.CreateAuthorScopedNativeForward(SuccessorLine);

        // [THEN] Exact native source coverage is already satisfied, not an availability error caused by treating A as additional B stock.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError('covered');
        Assert.AreEqual(BeforeArtifacts, NativeVariantArtifactState(ProductionLine), 'Exact Expected must preserve every original, component, purchase and posted artifact.');
        Fixture.VerifyNativeForwardUOM(SuccessorLine, '10', Precursor."Subc. Location Code", Fixture.GetItem()."Base Unit of Measure", 8, 8, 8);
        Fixture.VerifyAuthorSourceWIP(OldLine, '10', Precursor."Subc. Location Code", 4);
        Fixture.VerifyAuthorSourceWIP(PrecursorLine, '10', Precursor."Subc. Location Code", 8);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure StaleProductionVariantRefusesForwardBeforeArtifacts()
    var
        ProductionLine: Record "Prod. Order Line";
        BeforeEdit: Record "Prod. Order Line";
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReplacementVariant: Record "Item Variant";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] A committed legal production variant edit cannot attach new B WIP to the unchanged A purchase.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Native report creation left an unshipped FULL original A12, with no finished output or production reservation.
        PrepareNativeVariantFullOriginal(ProductionLine, Purchase, PurchaseLine, ReplacementVariant);
        BeforeEdit := ProductionLine;
        ProductionLine.Validate("Variant Code", ReplacementVariant.Code);
        ProductionLine.Modify(true);
        Commit();
        ProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        Assert.AreEqual(ReplacementVariant.Code, ProductionLine."Variant Code", 'The legal native A-to-B edit must actually persist before selection.');
        Assert.AreNotEqual(BeforeEdit.SystemRowVersion, ProductionLine.SystemRowVersion, 'Native Modify(true) must persist the production edit.');
        Assert.AreEqual(BeforeEdit."Item No.", ProductionLine."Item No.", 'Changing variant must retain the production item.');
        Assert.AreEqual(BeforeEdit."Routing No.", ProductionLine."Routing No.", 'Changing variant must retain the existing routing.');
        Assert.AreEqual(BeforeEdit."Routing Reference No.", ProductionLine."Routing Reference No.", 'Changing variant must retain the existing routing reference.');
        VerifyNativeVariantSelection(ProductionLine, PurchaseLine);
        VerifyNativeVariantFullCoverage(PurchaseLine, ReplacementVariant.Code);
        BeforeState := NativeVariantArtifactState(ProductionLine);

        // [WHEN] The real purchase action selects the stale A association only after production B was committed.
        asserterror Fixture.InvokeNativeVariantForward(Purchase);

        // [THEN] Protected preflight refuses contextually, preserving B, purchase A and every original/artifact.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(StrSubstNo(
            SelectedOperationChangedErr,
            PurchaseLine."Operation No.", PurchaseLine."Prod. Order No."));
        VerifyNativeVariantSelection(ProductionLine, PurchaseLine);
        VerifyNativeVariantFullCoverage(PurchaseLine, ReplacementVariant.Code);
        Assert.AreEqual(BeforeState, NativeVariantArtifactState(ProductionLine), 'Stale selection must create no headers, components or WIP and must not rewrite any original order.');
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure MatchingProductionVariantKeepsFullOriginalCoverage()
    var
        ProductionLine: Record "Prod. Order Line";
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReplacementVariant: Record "Item Variant";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Matching production A and purchase A retain native FULL original twelve coverage without another order.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The same genuine native original A12 has neither shipped nor produced any finished output.
        PrepareNativeVariantFullOriginal(ProductionLine, Purchase, PurchaseLine, ReplacementVariant);
        Assert.AreEqual(PurchaseLine."Variant Code", ProductionLine."Variant Code", 'The control must keep a matching nonblank native variant.');
        Commit();
        VerifyNativeVariantSelection(ProductionLine, PurchaseLine);
        BeforeState := NativeVariantArtifactState(ProductionLine);

        // [WHEN] The matching purchase requests the same native forward transfer again.
        asserterror Fixture.InvokeNativeVariantForward(Purchase);

        // [THEN] Native coverage, not an identity mismatch, refuses duplication and preserves the complete original orders.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError('covered');
        VerifyNativeVariantSelection(ProductionLine, PurchaseLine);
        VerifyNativeVariantFullCoverage(PurchaseLine, ReplacementVariant.Code);
        Assert.AreEqual(BeforeState, NativeVariantArtifactState(ProductionLine), 'Matching FULL original coverage must create no duplicates or rewrite headers, components or originals.');
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure SharedLocationPostedWIPOnlyCoversItsPurchase()
    var
        OldPurchase, Purchase: Record "Purchase Header";
        OldLine, PurchaseLine: Record "Purchase Line";
        OldForward, Forward: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO] WIP already received for "A" does not reduce demand for "B" at the same location.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] "A" has received its four units before "B" requests its eight.
        Fixture.CreateWorksheet(1, 12);
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetVendor(1)."Subc. Location Code");
        Fixture.PrepareVendorRoutingSplitPurchases(OldPurchase, OldLine, Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(OldPurchase);
        Fixture.FindVendorRoutingTransfer(OldPurchase, Fixture.GetMainLocation().Code, false, OldForward);
        LibraryWarehouse.PostTransferOrder(OldForward, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 4);

        // [WHEN] "B" creates its first outbound transfer.
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] Only the full eight units for "B" cover its demand on retry.
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '', Fixture.GetMainLocation().Code, Fixture.GetItem()."Base Unit of Measure", 8, 8, 8);
        ExpectVendorRoutingNoCreation(Purchase, '', '', '');
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Purchase."Subc. Location Code", false, 12);
        ExpectVendorRoutingNoCreation(Purchase, '', '', '');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure PhysicalPredecessorSourceBoundariesFlow()
    var
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] Dependent native posting flows distinguish physical stock, planned fallback, exhaustion and missing-debit evidence.
        Initialize();
        // [GIVEN] Fresh serial predecessor/successor fixtures; no ledger or posted-document rows are fabricated.
        // [WHEN] Actual posting, lawful vendor-location changes and the successor purchase action discover sources.
        for Variant := 1 to 8 do
            RunVendorRoutingPhysicalBoundary(Variant);
        // [THEN] Each flow checks its exact source/previous-operation/quantity or contextual evidence error and zero artifacts.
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

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure PhysicalSplitAndParallelBoundaries()
    var
        Variant: Integer;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] Split and expanded parallel discovery preserve exact tuple identity and reject ambiguous allocations before any artifacts.
        Initialize();
        // [GIVEN] Native split receipts and genuine subcontracting Work Centers at all true-WIP parallel predecessors.
        // [WHEN] The selected purchase action plans a split or parallel residual on a fresh fixture for each boundary.
        RunVendorRoutingSplitBoundary(4, 8, false);
        RunVendorRoutingSplitBoundary(8, 8, true);
        for Variant := 1 to 9 do
            RunVendorRoutingParallelBoundary(Variant);
        // [THEN] Helpers assert 4+8, guarded 8+8, native D policy, expanded 8/12, exact mixed remainder and evidence guards.
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure CompatibleSourceCountsOwnAndOtherUnshipped()
    var
        Purchase: Record "Purchase Header";
        OtherPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherLine: Record "Purchase Line";
        Source20, Source30 : Code[10];
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] Returning to compatible discovery cannot omit the current line's physical claim when another line overlaps.
        Initialize();
        // [GIVEN] Native moved-source transfers retain own 4 and another purchase line's 4 against physical 12 at predecessor 20.
        Fixture.PrepareVendorRoutingOverlap(12, 12, true, false, Purchase, PurchaseLine, OtherLine, Source20, Source30);
        Fixture.CreateVendorRoutingForward(Purchase);
        RetainVendorRoutingOverlapClaim(PurchaseLine, Source20, Source30, 4, 4);
        OtherPurchase.Get(OtherLine."Document Type", OtherLine."Document No.");
        Fixture.CreateVendorRoutingForward(OtherPurchase);
        RetainVendorRoutingOverlapClaim(OtherLine, Source20, Source30, 4, 4);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 4, 4);
        VerifyVendorRoutingOverlapTuple(OtherLine, '20', Source20, 4, 4);
        RestoreVendorRoutingOverlapSources(Source20, Source30);

        // [WHEN] The selected purchase requests transfers again through its native action with compatible source locations.
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] Only 4 more can claim predecessor 20; the distinct predecessor 30 still retains its native 12-unit preset.
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 8, 8);
        VerifyVendorRoutingOverlapTuple(OtherLine, '20', Source20, 4, 4);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '30', Source30, 12, 12);
        VerifyVendorRoutingOverlapTuple(OtherLine, '30', Source30, 0, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure CompatibleSourceDoesNotDoubleCountShipped()
    var
        Purchase: Record "Purchase Header";
        OtherPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        OtherLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
        Source20, Source30 : Code[10];
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] Physical availability deducts only unshipped claims, not a shipment already debited from source WIP.
        Initialize();
        // [GIVEN] From native physical 14, own original 6 has shipped/received 2 and another line retains an unshipped 4.
        Fixture.PrepareVendorRoutingOverlap(14, 12, true, false, Purchase, PurchaseLine, OtherLine, Source20, Source30);
        Fixture.CreateVendorRoutingForward(Purchase);
        RetainVendorRoutingOverlapClaim(PurchaseLine, Source20, Source30, 6, 2);
        OtherPurchase.Get(OtherLine."Document Type", OtherLine."Document No.");
        Fixture.CreateVendorRoutingForward(OtherPurchase);
        RetainVendorRoutingOverlapClaim(OtherLine, Source20, Source30, 4, 4);
        Fixture.FindVendorRoutingTransfer(Purchase, Source20, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, false);
        SetVendorRoutingWIPReceipt(Transfer, 2);
        LibraryWarehouse.PostTransferOrder(Transfer, false, true);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 6, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 2);
        RestoreVendorRoutingOverlapSources(Source20, Source30);

        // [WHEN] The selected purchase requests another native compatible parallel transfer.
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] New 4 plus own unshipped 4 plus other 4 uses physical 12; own full original 6 still counts for coverage.
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 10, 8);
        VerifyVendorRoutingOverlapTuple(OtherLine, '20', Source20, 4, 4);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '30', Source30, 12, 12);
        VerifyVendorRoutingOverlapTuple(OtherLine, '30', Source30, 0, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 2);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure CompatibleSourceCountsEarlierPrivatePlan()
    var
        Purchase: Record "Purchase Header";
        FirstLine: Record "Purchase Line";
        LaterLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
        Line: Record "Transfer Line";
        ReleaseTransfer: Codeunit "Release Transfer Document";
        Source20, Source30 : Code[10];
        BeforeState: Text;
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] Earlier selected-line plans and the later line's own physical claim cannot reserve the same source twice.
        Initialize();
        // [GIVEN] Two native 12-unit lines share one order; receipt 12 leaves source 20 net 12 and destination net 12.
        Fixture.PrepareVendorRoutingOverlap(24, 24, true, true, Purchase, FirstLine, LaterLine, Source20, Source30);
        Assert.IsTrue(FirstLine."Line No." < LaterLine."Line No.", 'The native append must establish deterministic report planning order.');
        Fixture.CreateVendorRoutingForward(Purchase);
        RetainVendorRoutingOverlapClaim(FirstLine, Source20, Source30, 12, 12);
        RetainVendorRoutingOverlapClaim(LaterLine, Source20, Source30, 4, 0);
        Fixture.FindVendorRoutingTransfer(Purchase, Source20, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, false);
        Fixture.FilterVendorRoutingOverlapTuple(Line, FirstLine, '20', Source20);
        Line.FindFirst();
        Line.Validate("Qty. to Receive", 12);
        Line.Modify(true);
        LibraryWarehouse.PostTransferOrder(Transfer, false, true);
        Transfer.Get(Transfer."No.");
        ReleaseTransfer.Reopen(Transfer);
        Fixture.FilterVendorRoutingOverlapTuple(Line, FirstLine, '20', Source20);
        Line.FindFirst();
        Line.TestField("Quantity Shipped", 12);
        Line.TestField("Quantity Received", 12);
        // Delete only the fully received original through its normal trigger; posted lineage and WIP remain untouched.
        Line.Delete(true);
        VerifyVendorRoutingOverlapTuple(FirstLine, '20', Source20, 0, 0);
        VerifyVendorRoutingOverlapTuple(LaterLine, '20', Source20, 4, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(3), Source30, false, 24);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 12);
        RestoreVendorRoutingOverlapSources(Source20, Source30);
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState();

        // [WHEN] Compatible preflight plans first-line 8 before considering the later line's existing 4.
        asserterror Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] No physical source remains for that later line; the contextual evidence guard rolls back every proposed artifact.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(StrSubstNo(
            WIPSourceEvidenceErr,
            '20', Fixture.GetProductionOrder()."No.", Source20, ''));
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState(), 'A later-line availability failure must leave no transfer, posted, ledger or component artifacts from earlier plans.');
        VerifyVendorRoutingOverlapTuple(FirstLine, '20', Source20, 0, 0);
        VerifyVendorRoutingOverlapTuple(LaterLine, '20', Source20, 4, 4);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure CompatibleSourceKeepsOwnOnlyParallelPreset()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        UnusedLine: Record "Purchase Line";
        Source20, Source30 : Code[10];
    begin
        // [FEATURE] [Subcontracting] [Worksheet Vendor] [WIP]
        // [SCENARIO 654802] An own-only compatible parallel request retains the native preset even after moved-source discovery.
        Initialize();
        // [GIVEN] Only this purchase line retains original 4; no other purchase-line or earlier private-plan claim exists.
        Fixture.PrepareVendorRoutingOverlap(12, 12, false, false, Purchase, PurchaseLine, UnusedLine, Source20, Source30);
        Fixture.CreateVendorRoutingForward(Purchase);
        RetainVendorRoutingOverlapClaim(PurchaseLine, Source20, Source30, 4, 4);
        RestoreVendorRoutingOverlapSources(Source20, Source30);

        // [WHEN] The native action discovers two distinct compatible predecessor locations again.
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] Native aggregate coverage 4 is below expected 24, so each predecessor retains preset 12, not residual 8.
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 16, 16);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '30', Source30, 12, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ExpandedCoverageChecksEachPredecessor()
    var
        Component: Record "Prod. Order Component";
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        UnusedLine: Record "Purchase Line";
        Source20, Source30 : Code[10];
        Variant: Integer;
    begin
        // [SCENARIO 654802] Expanded discovery cannot spend one predecessor's excess coverage on another predecessor's demand.
        Initialize();
        for Variant := 1 to 2 do begin
            // [GIVEN] WIP-only demand is 12 per predecessor, with moved physical sources and native open transfer lines.
            Fixture.PrepareVendorRoutingOverlap(24, 24, false, false, Purchase, PurchaseLine, UnusedLine, Source20, Source30);
            Fixture.FilterVendorRoutingComponents(Component);
            Component.DeleteAll(true);
            Fixture.CreateVendorRoutingForward(Purchase);
            if Variant = 1 then
                RetainVendorRoutingOverlapClaim(PurchaseLine, Source20, Source30, 24, 0);

            // [WHEN] Transfers are requested with either 24/0 or 12/12 predecessor coverage.
            if Variant = 1 then
                Fixture.CreateVendorRoutingForward(Purchase)
            else
                ExpectVendorRoutingNoCreation(Purchase, '', '', '');

            // [THEN] Only the missing predecessor receives another 12; genuinely balanced coverage creates nothing.
            if Variant = 1 then
                VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 24, 24)
            else
                VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 12, 12);
            VerifyVendorRoutingOverlapTuple(PurchaseLine, '30', Source30, 12, 12);
            Fixture.Finish();
        end;
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure OneUnresolvedPhysicalReceiptIsNotProof()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Source20, Source30: Code[10];
    begin
        // [SCENARIO 654802] One unresolved physical receipt cannot be assigned by elimination.
        Initialize();
        Fixture.PrepareParallelWIPReceipts(Purchase, PurchaseLine, Source20, Source30, 24, true);
        ExpectVendorRoutingNoCreation(Purchase, '40', Source20, '');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ReturnedParallelWIPCanBeReplenished()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ReturnHeader: Record "Transfer Header";
        Source20, Source30: Code[10];
    begin
        // [SCENARIO 654802] A complete return leaves no earlier receipt to attribute on replenishment.
        Initialize();
        Fixture.PrepareParallelWIPReceipts(Purchase, PurchaseLine, Source20, Source30, 24, false);
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 24, ReturnHeader);
        LibraryWarehouse.PostTransferOrder(ReturnHeader, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 0);

        Fixture.CreateVendorRoutingForward(Purchase);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 12, 12);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '30', Source30, 12, 12);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ReplenishedParallelWIPAfterMissingReturnDebit()
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
        Source20, Source30: Code[10];
    begin
        // [SCENARIO 654802] A posted return without a source debit exhausts only the first receipt batch.
        Initialize();
        Fixture.PrepareParallelWIPReceipts(Purchase, PurchaseLine, Source20, Source30, 36, false);
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 24, Transfer);
        Fixture.MoveVendorRoutingLocation(4, '');
        Fixture.PostVendorRoutingOwnedReturnDirect(Transfer);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 24);
        Fixture.MoveVendorRoutingLocation(4, Purchase."Subc. Location Code");

        // [WHEN] Both predecessor sources deliver a fresh batch after registration is restored.
        Fixture.ReplenishParallelWIP(Purchase, Source20, Source30);

        // [THEN] Each new batch covers demand, including after a subsequent normal return.
        ExpectVendorRoutingNoCreation(Purchase, '', '', '');
        Fixture.CreateVendorRoutingReturn(Purchase);
        Fixture.VerifyVendorRoutingOwnedReturn(Purchase, PurchaseLine, 24, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        Fixture.ReplenishParallelWIP(Purchase, Source20, Source30);
        ExpectVendorRoutingNoCreation(Purchase, '', '', '');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure CompanyReceiptRetainsItsOriginalPredecessor()
    var
        Purchase, Precursor: Record "Purchase Header";
        PurchaseLine, PrecursorLine: Record "Purchase Line";
        Component: Record "Prod. Order Component";
        Transfer: Record "Transfer Header";
        Source20: Code[10];
    begin
        // [SCENARIO 654802] Today's company fallback is not necessarily the source of yesterday's receipt.
        Initialize();
        Fixture.CreateProduction(2, 12);
        Source20 := Fixture.GetVendor(1)."Subc. Location Code";
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), Purchase, PurchaseLine);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), Precursor, PrecursorLine);
        Fixture.FilterVendorRoutingComponents(Component);
        Component.DeleteAll(true);
        Fixture.MoveVendorRoutingLocation(1, '');
        Fixture.CreateVendorRoutingForward(Purchase);
        RetainVendorRoutingOverlapClaim(PurchaseLine, Fixture.GetMainLocation().Code, Fixture.GetVendor(5)."Subc. Location Code", 4, 4);
        Fixture.FindVendorRoutingTransfer(Purchase, Fixture.GetMainLocation().Code, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);

        // [WHEN] Operation 20 acquires physical WIP and 30 becomes the sole company source.
        Fixture.MoveVendorRoutingLocation(1, Source20);
        Fixture.CreateVendorRoutingForward(Precursor);
        Fixture.FindVendorRoutingTransfer(Precursor, Fixture.GetMainLocation().Code, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        Fixture.MoveVendorRoutingLocation(2, Source20);
        Fixture.MoveVendorRoutingLocation(1, Fixture.GetEastCode());
        Fixture.MoveVendorRoutingLocation(5, '');
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] Only operation 20 receives credit for the earlier four.
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '20', Source20, 8, 8);
        VerifyVendorRoutingOverlapTuple(PurchaseLine, '30', Fixture.GetMainLocation().Code, 12, 12);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ExpandedAggregateCoverageRequiresEvidence()
    var
        Component: Record "Prod. Order Component";
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        UnusedLine: Record "Purchase Line";
        Transfer: Record "Transfer Header";
        Source20, Source30 : Code[10];
    begin
        // [SCENARIO 654802] Aggregate destination stock cannot bypass ambiguous predecessor evidence.
        Initialize();
        // [GIVEN] Native transfers deliver 12 from each moved source without source debits after those locations are unregistered.
        Fixture.PrepareVendorRoutingOverlap(24, 24, false, false, Purchase, PurchaseLine, UnusedLine, Source20, Source30);
        Fixture.FilterVendorRoutingComponents(Component);
        Component.DeleteAll(true);
        Fixture.CreateVendorRoutingForward(Purchase);
        Fixture.MoveVendorRoutingLocation(2, '');
        Fixture.MoveVendorRoutingLocation(3, '');
        Fixture.FindVendorRoutingTransfer(Purchase, Source20, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        Fixture.FindVendorRoutingTransfer(Purchase, Source30, false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 24);

        // [WHEN] Expanded discovery sees aggregate stock equal to the combined demand.
        // [THEN] Missing lineage still raises the contextual evidence error without changing any artifacts.
        ExpectVendorRoutingNoCreation(Purchase, '40', Source20, '');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure OpenPredecessorReturnBlocksSuccessor()
    var
        SuccessorPurchase: Record "Purchase Header";
        ReturnLine: Record "Transfer Line";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] An original return reserves current-operation physical stock even though its previous operation is blank.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Operation 10 has native physical 12 at S-new after No, and an unshipped native return of all 12.
        PrepareVendorRoutingPredecessorReturn(12, 0, SuccessorPurchase, ReturnLine);
        VerifyVendorRoutingReturnClaim(ReturnLine, 12, 0);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), ReturnLine."Transfer-from Code", false, 12);
        BeforeState := Fixture.VendorRoutingArtifactState();

        // [WHEN] The purchase action requests operation 40's twelve-unit forward transfer.
        asserterror Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [THEN] No components, headers or lines can be created against stock already promised to the return.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError('Cannot verify WIP availability');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(ReturnLine."Transfer-from Code");
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState(), 'An open return must be included in preflight before any component or WIP artifacts.');
        VerifyVendorRoutingReturnClaim(ReturnLine, 12, 0);
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure PartialPredecessorReturnCapsSuccessor()
    var
        SuccessorPurchase: Record "Purchase Header";
        ReturnLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Physical net eight less original-return outstanding four permits only four new WIP units.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Native return quantity eight has shipped four without receipt, debiting operation 10's physical twelve to eight.
        PrepareVendorRoutingPredecessorReturn(8, 4, SuccessorPurchase, ReturnLine);
        VerifyVendorRoutingReturnClaim(ReturnLine, 8, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), ReturnLine."Transfer-from Code", false, 8);

        // [WHEN] The actual successor purchase action discovers S-new rather than the old master location.
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [THEN] The shipped four is already debited; only the outstanding four is subtracted once more.
        VerifyVendorRoutingTuple(SuccessorPurchase, '10', ReturnLine."Transfer-from Code", 4);
        VerifyVendorRoutingReturnClaim(ReturnLine, 8, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), ReturnLine."Transfer-from Code", false, 8);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ShippedPredecessorReturnNotCountedTwice()
    var
        SuccessorPurchase: Record "Purchase Header";
        ReturnLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] A fully shipped four-unit predecessor return leaves physical eight available, not four.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The return has shipped four but is not received, preserving the original and derived native lines.
        PrepareVendorRoutingPredecessorReturn(4, 4, SuccessorPurchase, ReturnLine);
        VerifyVendorRoutingReturnClaim(ReturnLine, 4, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), ReturnLine."Transfer-from Code", false, 8);

        // [WHEN] The successor purchase requests its native forward transfer.
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [THEN] Neither the original's shipped quantity nor its derived transit line is a second physical claim.
        VerifyVendorRoutingTuple(SuccessorPurchase, '10', ReturnLine."Transfer-from Code", 8);
        VerifyVendorRoutingReturnClaim(ReturnLine, 4, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), ReturnLine."Transfer-from Code", false, 8);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure ZeroWIPPlanRetainsEarlierPositivePlan()
    var
        Component: Record "Prod. Order Component";
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        UnusedLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
        TransferLine: Record "Transfer Line";
        Source20, Source30 : Code[10];
    begin
        // [SCENARIO 654802] A later zero-rounded predecessor must not discard an earlier representable plan.
        Initialize();
        // [GIVEN] Predecessor 20 can supply twelve base; predecessor 30 has only 0.001 base.
        Fixture.PrepareVendorRoutingOverlap(12, 0.001, false, false, Purchase, PurchaseLine, UnusedLine, Source20, Source30);
        Fixture.FilterVendorRoutingComponents(Component);
        Component.DeleteAll(true);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 1000, 0.012, ItemUOM);
        Commit();

        // [WHEN] Expanded discovery encounters a positive plan followed by a zero-rounded plan.
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] The representable predecessor is transferred, without a zero-quantity original for the other.
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '20', Source20, ItemUOM.Code, 0.012, 12, 12);
        Fixture.FilterVendorRoutingOverlapTuple(TransferLine, PurchaseLine, '30', Source30);
        Assert.IsTrue(TransferLine.IsEmpty(), 'A zero-rounded predecessor must not insert a transfer line.');
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure NonbaseForwardRoundingOverCapCreatesNothing()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
        BeforeState: Text;
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Native factor-1000 rounding must refuse a 2.01-base debit against physical 2.006 before creating anything.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A native receipt supplies exactly 2.006 base; the successor purchases twelve base in a genuine nonbase UOM.
        Fixture.PrepareNativeUOMSerial(2.006, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 1000, 0.012, ItemUOM);
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState();

        // [WHEN] The purchase action would round 0.002006 document units to 0.00201, not downsize to 0.002.
        asserterror Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [THEN] The contextual refusal preserves headers, components, original lines and the exact physical stock.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError(Fixture.GetProductionOrder()."No.");
        Assert.ExpectedError(PrecursorPurchase."Subc. Location Code");
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState(), 'Over-cap rounding must refuse before any forward artifacts.');
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 2.006);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure NonbaseSelectedClaimsUseRepresentableBase()
    var
        Purchase: Record "Purchase Header";
        FirstLine: Record "Purchase Line";
        LaterLine: Record "Purchase Line";
        FirstUOM: Record "Item Unit of Measure";
        LaterUOM: Record "Item Unit of Measure";
        Source20, Source30 : Code[10];
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Two selected native six-base requests share each physical twelve without sharing raw document quantities.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] Native parallel receipts and two ordered purchase lines use distinct library-created factors six and two.
        Fixture.PrepareVendorRoutingOverlap(12, 12, true, true, Purchase, FirstLine, LaterLine, Source20, Source30);
        Assert.IsTrue(FirstLine."Line No." < LaterLine."Line No.", 'Native append must establish selected-line planning order.');
        Fixture.SetNativePurchaseUOM(FirstLine, 6, 1, FirstUOM);
        Fixture.SetNativePurchaseUOM(LaterLine, 2, 3, LaterUOM);

        // [WHEN] One native action plans both selected service lines before insertion.
        Fixture.CreateVendorRoutingForward(Purchase);

        // [THEN] Each source has first document one/base six and later document three/base six, with no posted debit yet.
        Fixture.VerifyNativeForwardUOM(FirstLine, '20', Source20, FirstUOM.Code, 1, 6, 6);
        Fixture.VerifyNativeForwardUOM(FirstLine, '30', Source30, FirstUOM.Code, 1, 6, 6);
        Fixture.VerifyNativeForwardUOM(LaterLine, '20', Source20, LaterUOM.Code, 3, 6, 6);
        Fixture.VerifyNativeForwardUOM(LaterLine, '30', Source30, LaterUOM.Code, 3, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(3), Source30, false, 12);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), Purchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure ForwardRespectsConfiguredUOMPrecision()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
        Transfer: Record "Transfer Header";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Eight available base units can supply one whole six-unit case.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] The purchase requests two cases, but only eight base units are at the predecessor.
        Fixture.PrepareNativeUOMSerial(8, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        LibraryInventory.CreateItemUnitOfMeasureCode(ItemUOM, Fixture.GetItem()."No.", 6);
        ItemUOM.Validate("Qty. Rounding Precision", 1);
        ItemUOM.Modify(true);
        PurchaseLine.Validate("Unit of Measure Code", ItemUOM.Code);
        PurchaseLine.Validate(Quantity, 2);
        PurchaseLine.Modify(true);

        // [WHEN] The native action creates and posts the representable whole-case transfer.
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '10', PrecursorPurchase."Subc. Location Code", ItemUOM.Code, 1, 6, 6);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, PrecursorPurchase."Subc. Location Code", false, Transfer);
        LibraryWarehouse.PostTransferOrder(Transfer, true, true);

        // [THEN] Six base units move and the two unrepresentable base units stay at the source.
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 2);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 6);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure MixedOriginalOwnUOMKeepsFullCoverageFlow()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchaseUOM: Record "Item Unit of Measure";
        OriginalUOM: Record "Item Unit of Measure";
        Transfer: Record "Transfer Header";
        Original: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] Received two plus full original four plus new original six covers twelve in mixed own UOMs.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A native successor original uses factor two, full quantity two/base four, and has received one/base two.
        Fixture.PrepareNativeUOMSerial(12, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 6, 2, PurchaseUOM);
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        Fixture.FilterVendorRoutingOverlapTuple(Original, PurchaseLine, '10', PrecursorPurchase."Subc. Location Code");
        Assert.AreEqual(1, Original.Count(), 'The fixture must start with one native original.');
        Original.FindFirst();
        LibraryInventory.CreateItemUnitOfMeasureCode(OriginalUOM, Fixture.GetItem()."No.", 2);
        Original.Validate("Unit of Measure Code", OriginalUOM.Code);
        Original.Validate("Transfer WIP Item", true);
        Original.Validate(Quantity, 2);
        Original.Validate("Qty. to Ship", 1);
        Original.Modify(true);
        Transfer.Get(Original."Document No.");
        LibraryWarehouse.PostTransferOrder(Transfer, true, false);
        SetVendorRoutingWIPReceipt(Transfer, 1);
        LibraryWarehouse.PostTransferOrder(Transfer, false, true);
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '10', PrecursorPurchase."Subc. Location Code", OriginalUOM.Code, 2, 4, 2);

        // [WHEN] Round one creates the six-base residual in the current purchase UOM.
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [WHEN] Round two consumes the accumulated native N plus FULL O policy, not outstanding-only coverage.
        ExpectVendorRoutingNoCreation(SuccessorPurchase, '', '', '');

        // [THEN] Full originals four and six remain, while posted destination two makes coverage twelve, not ten.
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '10', PrecursorPurchase."Subc. Location Code", OriginalUOM.Code, 2, 4, 2);
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '10', PrecursorPurchase."Subc. Location Code", PurchaseUOM.Code, 1, 6, 6);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 10);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 2);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler,VendorRoutingTransfersHandler')]
    procedure NonbasePartialReturnCapsNativeSuccessor()
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PrecursorLine: Record "Purchase Line";
        ProductionUOM: Record "Item Unit of Measure";
        PurchaseUOM: Record "Item Unit of Measure";
        ReturnHeader: Record "Transfer Header";
        ReturnLine: Record "Transfer Line";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] A factor-two return full eight/base with shipped four/base leaves only four/base for the successor.
        Initialize();
        Fixture.InitializeSetup();

        // [GIVEN] A genuine return original has document four and has shipped document two through native posting.
        Fixture.PrepareNativeUOMSerial(12, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.SetNativeProductionUOM(2, 6, ProductionUOM);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 2, 6, PurchaseUOM);
        Fixture.CreateVendorRoutingReturn(PrecursorPurchase);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, PrecursorPurchase."Subc. Location Code", true, ReturnHeader);
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PrecursorLine);
        Fixture.GetNativeReturnOriginal(PrecursorLine, PrecursorPurchase."Subc. Location Code", ReturnLine);
        ReturnLine.Validate(Quantity, 4);
        ReturnLine.Validate("Qty. to Ship", 2);
        ReturnLine.Modify(true);
        LibraryWarehouse.PostTransferOrder(ReturnHeader, true, false);
        Fixture.VerifyNativeReturnUOM(PrecursorLine, PrecursorPurchase."Subc. Location Code", ProductionUOM.Code, 4, 8, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 8);

        // [WHEN] The successor requests twelve base through its actual purchase action.
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [THEN] Source net eight less return outstanding four permits document two/base four, never a derived second spend.
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '10', PrecursorPurchase."Subc. Location Code", PurchaseUOM.Code, 2, 4, 4);
        Fixture.VerifyNativeReturnUOM(PrecursorLine, PrecursorPurchase."Subc. Location Code", ProductionUOM.Code, 4, 8, 4);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 8);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
        Fixture.Finish();
    end;

    [Test]
    [HandlerFunctions('VendorRoutingConfirmHandler,VendorRoutingTransferHandler')]
    procedure ForwardZeroRoundingCreatesNothing()
    var
        Component: Record "Prod. Order Component";
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        ItemUOM: Record "Item Unit of Measure";
    begin
        // [FEATURE] [AI test 1.0] [Subcontracting] [WIP]
        // [SCENARIO 654802] The same positive stock rounds to zero before and after source relocation.
        Initialize();
        Fixture.InitializeSetup();
        // [GIVEN] WIP-only physical stock 0.001 rounds to zero document units with factor 1000.
        Fixture.PrepareNativeUOMSerial(0.001, PrecursorPurchase, SuccessorPurchase, PurchaseLine);
        Fixture.FilterVendorRoutingComponents(Component);
        Component.DeleteAll(true);
        Fixture.SetNativePurchaseUOM(PurchaseLine, 1000, 0.012, ItemUOM);
        Commit();
        VerifyNonbaseForwardZeroRounding(PrecursorPurchase, SuccessorPurchase);

        // [WHEN] Moving the registered source forces expanded discovery of the same physical WIP.
        Fixture.MoveVendorRoutingLocation(3, PrecursorPurchase."Subc. Location Code");
        Fixture.MoveVendorRoutingLocation(2, Fixture.GetEastCode());
        Commit();
        // [THEN] Neither discovery path can create a transfer or change stock.
        VerifyNonbaseForwardZeroRounding(PrecursorPurchase, SuccessorPurchase);
        Fixture.Finish();
    end;

    local procedure Initialize()
    begin
        Fixture.SetTestCodeunit(Codeunit::"Subc. WIP Planning Test");
    end;

    local procedure VerifyAuthorForwardSourceTotals(PurchaseLine: Record "Purchase Line"; PreviousOperation: Code[10]; SourceLocation: Code[10]; ExpectedFullBase: Decimal; ExpectedUnshippedBase: Decimal)
    var
        Line: Record "Transfer Line";
        FullBase: Decimal;
        UnshippedBase: Decimal;
    begin
        Fixture.FilterVendorRoutingOverlapTuple(Line, PurchaseLine, PreviousOperation, SourceLocation);
        Assert.AreEqual(2, Line.Count(), 'The mixed-UOM source must retain both genuine originals.');
        Line.FindSet();
        repeat
            FullBase += Line.CalcBaseQty(Line.Quantity);
            UnshippedBase += Line.CalcBaseQty(Line.Quantity - Line."Quantity Shipped");
        until Line.Next() = 0;
        Assert.AreEqual(ExpectedFullBase, FullBase, 'FULL original coverage must convert each original in its own UOM before adding.');
        Assert.AreEqual(ExpectedUnshippedBase, UnshippedBase, 'Physical claims must convert each original unshipped quantity in its own UOM before adding.');
    end;

    local procedure PrepareNativeVariantFullOriginal(var ProductionLine: Record "Prod. Order Line"; var Purchase: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var ReplacementVariant: Record "Item Variant")
    var
        OriginalVariant: Record "Item Variant";
    begin
        Fixture.CreateWithOtherOrder(0, 12);
        ProductionLine.Get(Fixture.GetProductionOrder().Status, Fixture.GetProductionOrder()."No.", Fixture.VendorRoutingProductionLineNo(Fixture.GetRouting(1)));
        LibraryInventory.CreateItemVariant(OriginalVariant, Fixture.GetItem()."No.");
        LibraryInventory.CreateItemVariant(ReplacementVariant, Fixture.GetItem()."No.");
        Assert.AreNotEqual(OriginalVariant.Code, ReplacementVariant.Code, 'The two library-created variants must distinguish stale coverage.');
        ProductionLine.Validate("Variant Code", OriginalVariant.Code);
        ProductionLine.Modify(true);
        Fixture.CreateNativeScopedPurchase(ProductionLine, Fixture.GetRouting(1), Purchase, PurchaseLine);
        Assert.AreEqual(OriginalVariant.Code, PurchaseLine."Variant Code", 'Native routing purchase creation must retain production variant A.');
        Fixture.EnsureVendorRoutingRoute(Fixture.GetMainLocation().Code, Purchase."Subc. Location Code");
        Fixture.InvokeNativeVariantForward(Purchase);
        ProductionLine.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", ProductionLine."Line No.");
        VerifyNativeVariantSelection(ProductionLine, PurchaseLine);
        VerifyNativeVariantFullCoverage(PurchaseLine, ReplacementVariant.Code);
    end;

    local procedure VerifyNativeVariantSelection(ExpectedProductionLine: Record "Prod. Order Line"; ExpectedPurchaseLine: Record "Purchase Line")
    var
        ProductionLine: Record "Prod. Order Line";
        PurchaseLine: Record "Purchase Line";
        Routing: Record "Prod. Order Routing Line";
    begin
        ProductionLine.Get(ExpectedProductionLine.Status, ExpectedProductionLine."Prod. Order No.", ExpectedProductionLine."Line No.");
        ProductionLine.CalcFields("Reserved Quantity", "Reserved Qty. (Base)", "Put-away Qty. (Base)");
        Assert.AreEqual(ExpectedProductionLine.SystemRowVersion, ProductionLine.SystemRowVersion, 'Selection must not revert or write the persisted production edit.');
        Assert.AreEqual(ExpectedProductionLine."Item No.", ProductionLine."Item No.", 'Production item must remain unchanged.');
        Assert.AreEqual(ExpectedProductionLine."Variant Code", ProductionLine."Variant Code", 'Persisted production variant must survive refusal.');
        Assert.AreEqual(0, ProductionLine."Finished Quantity", 'Native variant editing must remain legal without finished output.');
        Assert.AreEqual(0, ProductionLine."Reserved Quantity", 'Component transfer reservations must not become production output reservations.');
        Assert.AreEqual(0, ProductionLine."Reserved Qty. (Base)", 'Production output must have no reserved base quantity.');
        Assert.AreEqual(0, ProductionLine."Put-away Qty. (Base)", 'The fixture must have no production output warehouse activity.');
        Assert.IsFalse(Fixture.GetMainLocation()."Require Receive" or Fixture.GetMainLocation()."Require Shipment" or Fixture.GetMainLocation()."Require Pick" or Fixture.GetMainLocation()."Require Put-away" or Fixture.GetMainLocation()."Bin Mandatory", 'The library fixture must remain a simple nonwarehouse production location.');
        Assert.AreEqual(12, ProductionLine."Quantity (Base)", 'Native variant editing must retain the complete twelve-base demand.');
        Assert.AreEqual(ExpectedProductionLine."Routing No.", ProductionLine."Routing No.", 'Production routing must remain unchanged.');
        Assert.AreEqual(ExpectedProductionLine."Routing Reference No.", ProductionLine."Routing Reference No.", 'Production routing reference must remain unchanged.');
        PurchaseLine.Get(ExpectedPurchaseLine."Document Type", ExpectedPurchaseLine."Document No.", ExpectedPurchaseLine."Line No.");
        Assert.AreEqual(ExpectedPurchaseLine.SystemRowVersion, PurchaseLine.SystemRowVersion, 'Selection and native variant editing must not rewrite the purchase association.');
        Assert.AreEqual(ExpectedPurchaseLine."No.", PurchaseLine."No.", 'The existing purchase item must remain unchanged.');
        Assert.AreEqual(ExpectedPurchaseLine."Variant Code", PurchaseLine."Variant Code", 'The existing purchase must stay on variant A.');
        Assert.AreEqual(12, PurchaseLine.Quantity, 'The existing purchase must retain its full service demand.');
        Assert.AreEqual(ProductionLine."Prod. Order No.", PurchaseLine."Prod. Order No.", 'Purchase production order must remain unchanged.');
        Assert.AreEqual(ProductionLine."Line No.", PurchaseLine."Prod. Order Line No.", 'Purchase must retain the same production line.');
        Assert.AreEqual(ProductionLine."Routing No.", PurchaseLine."Routing No.", 'Purchase and production must retain the same routing.');
        Assert.AreEqual(ProductionLine."Routing Reference No.", PurchaseLine."Routing Reference No.", 'Purchase and production must retain the same routing reference.');
        Routing.Get(ProductionLine.Status, ProductionLine."Prod. Order No.", PurchaseLine."Routing Reference No.", PurchaseLine."Routing No.", PurchaseLine."Operation No.");
        Assert.AreEqual(Fixture.GetRouting(1).SystemRowVersion, Routing.SystemRowVersion, 'Neither variant editing nor refusal may rewrite the operation.');
        Assert.AreEqual(Fixture.GetRouting(1)."Operation No.", Routing."Operation No.", 'The original operation must remain unchanged.');
    end;

    local procedure VerifyNativeVariantFullCoverage(PurchaseLine: Record "Purchase Line"; ReplacementVariant: Code[10])
    var
        Original: Record "Transfer Line";
        WIP: Record "Subcontractor WIP Ledger Entry";
    begin
        Assert.IsTrue(PurchaseLine."Variant Code" <> '', 'Variant A must be a genuine nonblank native variant.');
        Fixture.VerifyNativeForwardUOM(PurchaseLine, '', Fixture.GetMainLocation().Code, Fixture.GetItem()."Base Unit of Measure", 12, 12, 12);
        Fixture.FilterVendorRoutingOverlapTuple(Original, PurchaseLine, '', Fixture.GetMainLocation().Code);
        Original.FindFirst();
        Assert.AreEqual(0, Original."Quantity Shipped", 'FULL original A12 must be unshipped, not reduced coverage.');
        Assert.AreEqual(0, Original."Quantity Received", 'No receipt may provide destination coverage in this fixture.');
        Original.SetRange("Variant Code", ReplacementVariant);
        Assert.RecordIsEmpty(Original);
        WIP.SetRange("Prod. Order Status", Fixture.GetProductionOrder().Status);
        WIP.SetRange("Prod. Order No.", PurchaseLine."Prod. Order No.");
        WIP.SetRange("Prod. Order Line No.", PurchaseLine."Prod. Order Line No.");
        WIP.SetRange("Routing No.", PurchaseLine."Routing No.");
        WIP.SetRange("Routing Reference No.", PurchaseLine."Routing Reference No.");
        WIP.SetRange("Operation No.", PurchaseLine."Operation No.");
        WIP.SetRange("Item No.", PurchaseLine."No.");
        WIP.SetRange("Variant Code", PurchaseLine."Variant Code");
        Assert.RecordIsEmpty(WIP);
        WIP.CalcSums("Quantity (Base)");
        Assert.AreEqual(0, WIP."Quantity (Base)", 'Unshipped original A12 must have zero posted destination A coverage.');
        WIP.SetRange("Variant Code", ReplacementVariant);
        Assert.RecordIsEmpty(WIP);
    end;

    local procedure NativeVariantArtifactState(ProductionLine: Record "Prod. Order Line"): Text
    var
        Header: Record "Transfer Header";
        Line: Record "Transfer Line";
        Component: Record "Prod. Order Component";
        Shipment: Record "Transfer Shipment Line";
        Receipt: Record "Transfer Receipt Line";
        DirectLine: Record "Direct Trans. Line";
        WIP: Record "Subcontractor WIP Ledger Entry";
        ItemEntry: Record "Item Ledger Entry";
        Result: Text;
    begin
        Result := StrSubstNo(NativeVariantArtifactCountsTok, Header.Count(), Line.Count(), Component.Count(), Shipment.Count(), Receipt.Count(), DirectLine.Count(), WIP.Count(), ItemEntry.Count());
        Line.SetRange("Subc. Prod. Order No.", ProductionLine."Prod. Order No.");
        Line.SetRange("Subc. Prod. Order Line No.", ProductionLine."Line No.");
        if Line.FindSet() then
            repeat
                if Header.Get(Line."Document No.") then
                    Result += '|' + Format(Header.RecordId) + '|' + Format(Header.SystemRowVersion)
                else
                    Result += '|missing-header:' + Line."Document No.";
                Result += '|' + Format(Line.RecordId) + '|' + Format(Line.SystemRowVersion) +
                    '|' + Line."Item No." + '|' + Line."Variant Code" + '|' + Line."Unit of Measure Code" +
                    '|' + Format(Line.Quantity) + '|' + Format(Line."Quantity Shipped") + '|' + Format(Line."Quantity Received");
            until Line.Next() = 0;
        exit(Result + Fixture.VendorRoutingPurchaseState() + Fixture.VendorRoutingRowVersions());
    end;

    local procedure VerifyNonbaseForwardZeroRounding(PrecursorPurchase: Record "Purchase Header"; SuccessorPurchase: Record "Purchase Header")
    var
        BeforeState: Text;
    begin
        BeforeState := Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState();

        // [WHEN] The real purchase action cannot insert any representable WIP plan.
        asserterror Fixture.CreateVendorRoutingForward(SuccessorPurchase);

        // [THEN] It explicitly reports nothing to create and leaves stock and documents unchanged.
        Assert.ExpectedErrorCode('Dialog');
        Assert.ExpectedError('Nothing to create.');
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState() + Fixture.VendorRoutingPurchaseState(), 'Zero-rounded WIP must not create or change any artifacts.');
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 0.001);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 0);
    end;

    local procedure PrepareVendorRoutingPredecessorReturn(ReturnQuantity: Decimal; ShippedQuantity: Decimal; var SuccessorPurchase: Record "Purchase Header"; var ReturnLine: Record "Transfer Line")
    var
        PrecursorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Forward: Record "Transfer Header";
        ReturnHeader: Record "Transfer Header";
    begin
        Fixture.CreateWorksheet(1, 12);
        Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);
        Fixture.SelectSuggestion();
        Fixture.CarryOutSuggestion();
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PurchaseLine);
        Fixture.VerifyVendorRoutingPurchase(PrecursorPurchase, PurchaseLine, Fixture.GetRouting(1), Fixture.GetVendor(2));
        SubSetupLibrary.EnsureGeneralPostingSetupIsValid(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
        Fixture.CreateVendorRoutingForward(PrecursorPurchase);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, Fixture.GetMainLocation().Code, false, Forward);
        LibraryWarehouse.PostTransferOrder(Forward, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), PrecursorPurchase."Subc. Location Code", false, 12);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        Fixture.CreateVendorRoutingReturn(PrecursorPurchase);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, PrecursorPurchase."Subc. Location Code", true, ReturnHeader);
        ReturnLine.Reset();
        ReturnLine.SetRange("Document No.", ReturnHeader."No.");
        ReturnLine.SetRange("Derived From Line No.", 0);
        ReturnLine.SetRange("Transfer WIP Item", true);
        Assert.AreEqual(1, ReturnLine.Count(), 'The real return action must produce one original predecessor WIP line.');
        ReturnLine.FindFirst();
        VerifyVendorRoutingReturnClaim(ReturnLine, 12, 0);
        ReturnLine.Validate(Quantity, ReturnQuantity);
        ReturnLine.Validate("Qty. to Ship", ShippedQuantity);
        ReturnLine.Modify(true);
        case ShippedQuantity of
            4:
                LibraryWarehouse.PostTransferOrder(ReturnHeader, true, false);
        end;
        ReturnLine.Get(ReturnLine."Document No.", ReturnLine."Line No.");
    end;

    local procedure VerifyVendorRoutingReturnClaim(ReturnLine: Record "Transfer Line"; ExpectedQuantity: Decimal; ExpectedShipped: Decimal)
    var
        Purchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
    begin
        ReturnLine.Get(ReturnLine."Document No.", ReturnLine."Line No.");
        Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), Purchase, PurchaseLine);
        Assert.AreEqual(Purchase."No.", ReturnLine."Subc. Purch. Order No.", 'Return must retain its own predecessor purchase identity, not the successor purchase.');
        Assert.AreEqual(PurchaseLine."Line No.", ReturnLine."Subc. Purch. Order Line No.", 'Return purchase-line identity must be exact.');
        Assert.AreEqual(Fixture.GetProductionOrder()."No.", ReturnLine."Subc. Prod. Order No.", 'Return order identity must match the discovered source.');
        Assert.AreEqual(Fixture.VendorRoutingProductionLineNo(Fixture.GetRouting(1)), ReturnLine."Subc. Prod. Order Line No.", 'Return production line must match the physical tuple.');
        Assert.AreEqual(Fixture.GetRouting(1)."Routing No.", ReturnLine."Subc. Routing No.", 'Return routing must match.');
        Assert.AreEqual(Fixture.GetRouting(1)."Routing Reference No.", ReturnLine."Subc. Routing Reference No.", 'Return routing reference must match.');
        Assert.AreEqual('10', ReturnLine."Subc. Operation No.", 'A return spends its current operation, unlike a forward previous-operation claim.');
        Assert.AreEqual('', ReturnLine."Prev. Operation No.", 'The native return must not be rewritten into a forward-shaped fixture.');
        Assert.AreEqual(Fixture.GetItem()."No.", ReturnLine."Item No.", 'The parent WIP item must match.');
        Assert.AreEqual('', ReturnLine."Variant Code", 'The physical variant must match.');
        Assert.AreEqual(Fixture.GetVendor(2)."Subc. Location Code", ReturnLine."Transfer-from Code", 'Physical stock after No is at S-new, not the old master location.');
        Assert.AreEqual(Fixture.GetMainLocation().Code, ReturnLine."Transfer-to Code", 'The original return is bound for the production location.');
        Assert.IsTrue(ReturnLine."Subc. Return Order", 'This must be a genuine native return.');
        Assert.IsTrue(ReturnLine."Transfer WIP Item", 'This must be native WIP, not a component claim.');
        Assert.AreEqual(0, ReturnLine."Derived From Line No.", 'Only the original reserves unshipped stock.');
        Assert.AreEqual(Fixture.GetItem()."Base Unit of Measure", ReturnLine."Unit of Measure Code", 'Return quantity must use the native one-to-one UOM.');
        Assert.AreEqual(0, ReturnLine."Qty. per Unit of Measure", 'Native WIP validation stores zero; physical quantity conversion uses the item UOM, not this stored factor.');
        Assert.AreEqual(0, ReturnLine."Quantity (Base)", 'Native WIP storage remains zero; it is not the physical claim.');
        Assert.AreEqual(ExpectedQuantity, ReturnLine.Quantity, 'Native original quantity must be exact.');
        Assert.AreEqual(ExpectedShipped, ReturnLine."Quantity Shipped", 'The native posted shipment must establish the shipped quantity.');
        Assert.AreEqual(ExpectedQuantity - ExpectedShipped, ReturnLine.Quantity - ReturnLine."Quantity Shipped", 'The physical claim is quantity minus shipped once.');
    end;

    local procedure RetainVendorRoutingOverlapClaim(PurchaseLine: Record "Purchase Line"; Source20: Code[10]; Source30: Code[10]; Quantity: Decimal; QtyToShip: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        Fixture.FilterVendorRoutingOverlapTuple(Line, PurchaseLine, '20', Source20);
        Assert.AreEqual(1, Line.Count(), 'Setup must narrow exactly one native predecessor-20 original.');
        Line.FindFirst();
        Line.Validate(Quantity, Quantity);
        Line.Validate("Qty. to Ship", QtyToShip);
        Line.Validate("Qty. to Receive", 0);
        Line.Modify(true);
        Fixture.FilterVendorRoutingOverlapTuple(Line, PurchaseLine, '30', Source30);
        Assert.AreEqual(1, Line.Count(), 'Setup must remove exactly the unshipped predecessor-30 original.');
        Line.FindFirst();
        Line.Delete(true);
    end;

    local procedure RestoreVendorRoutingOverlapSources(Source20: Code[10]; Source30: Code[10])
    begin
        Fixture.MoveVendorRoutingLocation(1, Source20);
        Fixture.MoveVendorRoutingLocation(5, Source30);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Source20, false, 12);
    end;

    local procedure VerifyVendorRoutingOverlapTuple(PurchaseLine: Record "Purchase Line"; PreviousOperation: Code[10]; SourceLocation: Code[10]; ExpectedQuantity: Decimal; ExpectedUnshipped: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        Fixture.FilterVendorRoutingOverlapTuple(Line, PurchaseLine, PreviousOperation, SourceLocation);
        Line.CalcSums(Quantity, "Quantity Shipped");
        Assert.AreEqual(ExpectedQuantity, Line.Quantity, 'The exact persisted purchase-line/predecessor/source tuple must retain full-original coverage quantity.');
        Assert.AreEqual(ExpectedUnshipped, Line.Quantity - Line."Quantity Shipped", 'Only the unshipped part may claim physical source WIP again.');
    end;

    local procedure ExpectVendorRoutingNoCreation(Purchase: Record "Purchase Header"; EvidenceOperation: Code[10]; EvidenceLocation: Code[10]; EvidenceDocument: Code[20])
    var
        BeforeState: Text;
    begin
        Commit();
        BeforeState := Fixture.VendorRoutingArtifactState();
        asserterror Fixture.CreateVendorRoutingForward(Purchase);
        Assert.ExpectedErrorCode('Dialog');
        if EvidenceOperation <> '' then begin
            Assert.ExpectedError(EvidenceOperation);
            Assert.ExpectedError(EvidenceLocation);
            if EvidenceDocument <> '' then
                Assert.ExpectedError(EvidenceDocument);
        end else
            Assert.ExpectedError('covered');
        Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState(), 'Failure/covered demand must leave zero new or changed transfer, posted, ledger or component artifacts.');
    end;

    local procedure SetVendorRoutingWIPReceipt(Header: Record "Transfer Header"; QtyToReceive: Decimal)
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

    local procedure VerifyVendorRoutingTuple(Purchase: Record "Purchase Header"; PreviousOperation: Code[10]; FromLocation: Code[10]; ExpectedQuantity: Decimal)
    var
        Line: Record "Transfer Line";
    begin
        Line.SetRange("Subc. Purch. Order No.", Purchase."No.");
        Line.SetRange("Subc. Prod. Order No.", Fixture.GetProductionOrder()."No.");
        Line.SetRange("Subc. Prod. Order Line No.", Fixture.VendorRoutingProductionLineNo(Fixture.GetRouting(4)));
        Line.SetRange("Subc. Routing No.", Fixture.GetRouting(4)."Routing No.");
        Line.SetRange("Subc. Routing Reference No.", Fixture.GetRouting(4)."Routing Reference No.");
        Line.SetRange("Subc. Operation No.", Fixture.GetRouting(4)."Operation No.");
        Line.SetRange("Prev. Operation No.", PreviousOperation);
        Line.SetRange("Transfer-from Code", FromLocation);
        Line.SetRange("Transfer-to Code", Purchase."Subc. Location Code");
        Line.SetRange("Transfer WIP Item", true);
        Line.SetRange("Derived From Line No.", 0);
        Line.SetRange("Subc. Return Order", false);
        Line.SetRange("Item No.", Fixture.GetItem()."No.");
        Line.SetRange("Variant Code", '');
        Line.CalcSums(Quantity);
        Assert.AreEqual(ExpectedQuantity, Line.Quantity, 'Each complete predecessor/location tuple must retain its own exact demand.');
    end;

    local procedure RunVendorRoutingPhysicalBoundary(Variant: Integer)
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        SuccessorTransfer: Record "Transfer Header";
        SourceLocation: Code[10];
        PostedDocument: Code[20];
    begin
        Fixture.CreateWithOtherOrder(1, 12);
        SourceLocation := Fixture.GetVendor(1)."Subc. Location Code";
        if Variant = 1 then begin
            Fixture.ChangeWorksheetVendor(Fixture.GetVendor(2)."No.", false, true);
            Fixture.SelectSuggestion();
            Fixture.CarryOutSuggestion();
            Fixture.FindVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PurchaseLine);
            SourceLocation := Fixture.GetVendor(2)."Subc. Location Code";
        end else
            if Variant <> 4 then
                Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PurchaseLine);
        if Variant <> 4 then begin
            Fixture.CreateVendorRoutingForward(PrecursorPurchase);
            Fixture.FindVendorRoutingTransfer(PrecursorPurchase, Fixture.GetMainLocation().Code, false, TransferHeader);
            if Variant = 7 then
                Fixture.SetVendorRoutingWIPShipment(TransferHeader, 8, 8);
            if Variant = 3 then
                LibraryWarehouse.PostTransferOrder(TransferHeader, true, false)
            else
                LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
        end;
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        if Variant in [3, 4] then
            Fixture.EnsureVendorRoutingRoute(SourceLocation, SuccessorPurchase."Subc. Location Code");
        if Variant in [5, 6, 7, 8] then
            Fixture.MoveVendorRoutingLocation(1, Fixture.GetVendor(3)."Subc. Location Code");
        if Variant = 3 then begin
            ExpectVendorRoutingNoCreation(SuccessorPurchase, Fixture.GetRouting(1)."Operation No.", SourceLocation, '');
            Fixture.Finish();
            exit;
        end;
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        if Variant = 7 then
            VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, 8)
        else
            VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, 12);
        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, SourceLocation, false, SuccessorTransfer);
        if Variant in [2, 5, 6, 7, 8] then begin
            case Variant of
                6:
                    Fixture.SetVendorRoutingWIPShipment(SuccessorTransfer, 4, 4);
                7:
                    Fixture.SetVendorRoutingWIPShipment(SuccessorTransfer, 4, 2);
            end;
            case Variant of
                8:
                    Fixture.PostVendorRoutingDirect(SuccessorTransfer, false);
                7:
                    begin
                        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, false);
                        SetVendorRoutingWIPReceipt(SuccessorTransfer, 2);
                        LibraryWarehouse.PostTransferOrder(SuccessorTransfer, false, true);
                    end;
                else
                    LibraryWarehouse.PostTransferOrder(SuccessorTransfer, true, true);
            end;
            if Variant >= 5 then
                if Variant = 7 then
                    Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), SourceLocation, false, 8)
                else
                    Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), SourceLocation, false, 12);
            case Variant of
                2:
                    begin
                        Fixture.CreateVendorRoutingReturn(SuccessorPurchase);
                        Fixture.FindVendorRoutingTransfer(SuccessorPurchase, SuccessorPurchase."Subc. Location Code", true, TransferHeader);
                        LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
                        ExpectVendorRoutingNoCreation(SuccessorPurchase, '10', SourceLocation, '');
                    end;
                6:
                    begin
                        PostedDocument := Fixture.FindVendorRoutingPostedShipment(SuccessorTransfer."No.");
                        ExpectVendorRoutingNoCreation(SuccessorPurchase, '10', SourceLocation, PostedDocument);
                    end;
                7:
                    begin
                        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
                        VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, 8);
                    end;
                else
                    ExpectVendorRoutingNoCreation(SuccessorPurchase, '', '', '');
            end;
        end;
        Fixture.VerifySelectedVendor(Fixture.GetVendor(1)."No.");
        Fixture.VerifyVendorRoutingMasters();
        Fixture.Finish();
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
                    SetVendorRoutingWIPReceipt(TransferHeader, 4);
                    LibraryWarehouse.PostTransferOrder(TransferHeader, false, true);
                    VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, 12);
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
            ExpectVendorRoutingNoCreation(SuccessorPurchase, '', '', '');
        if MovePhysicalSource then begin
            Fixture.MoveVendorRoutingLocation(2, SourceLocation);
            Fixture.MoveVendorRoutingLocation(1, Fixture.GetVendor(3)."Subc. Location Code");
        end;
        if Variant in [4, 5] then
            ExpectVendorRoutingNoCreation(SuccessorPurchase, '', '', '')
        else begin
            Fixture.CreateVendorRoutingForward(SuccessorPurchase);
            ExpectedOpen := 12;
            if Variant = 3 then
                ExpectedOpen := 8;
            VerifyVendorRoutingTuple(SuccessorPurchase, '10', SourceLocation, ExpectedOpen);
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

    local procedure RunVendorRoutingSplitBoundary(FirstQuantity: Decimal; SecondQuantity: Decimal; Ambiguous: Boolean)
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        FirstTransfer: Record "Transfer Header";
        SecondTransfer: Record "Transfer Header";
        SecondLocation: Record Location;
        FirstLocation: Code[10];
    begin
        Fixture.CreateProduction(1, FirstQuantity + SecondQuantity);
        FirstLocation := Fixture.GetVendor(1)."Subc. Location Code";
        LibraryWarehouse.CreateLocationWithInventoryPostingSetup(SecondLocation);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(1), PrecursorPurchase, PurchaseLine);
        Fixture.CreateVendorRoutingForward(PrecursorPurchase);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, Fixture.GetMainLocation().Code, false, FirstTransfer);
        Fixture.SetVendorRoutingWIPShipment(FirstTransfer, FirstQuantity, FirstQuantity);
        LibraryWarehouse.PostTransferOrder(FirstTransfer, true, true);
        // Residual is created while the vendor still points at L1. Only this unposted residual is redirected.
        Fixture.CreateVendorRoutingForward(PrecursorPurchase);
        Fixture.FindVendorRoutingTransfer(PrecursorPurchase, Fixture.GetMainLocation().Code, false, SecondTransfer);
        Fixture.SetVendorRoutingWIPShipment(SecondTransfer, SecondQuantity, SecondQuantity);
        Fixture.EnsureVendorRoutingRoute(Fixture.GetMainLocation().Code, SecondLocation.Code);
        SecondTransfer.SetHideValidationDialog(true);
        SecondTransfer.Validate("Transfer-to Code", SecondLocation.Code);
        SecondTransfer.Modify(true);
        Fixture.MoveVendorRoutingLocation(1, SecondLocation.Code);
        LibraryWarehouse.PostTransferOrder(SecondTransfer, true, true);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), FirstLocation, false, FirstQuantity);
        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), SecondLocation.Code, false, SecondQuantity);
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        if PurchaseLine.Quantity <> 12 then begin
            PurchaseLine.Validate(Quantity, 12);
            PurchaseLine.Modify(true);
        end;
        if Ambiguous then
            ExpectVendorRoutingNoCreation(SuccessorPurchase, '10', FirstLocation, '')
        else begin
            Fixture.CreateVendorRoutingForward(SuccessorPurchase);
            VerifyVendorRoutingTuple(SuccessorPurchase, '10', FirstLocation, 4);
            VerifyVendorRoutingTuple(SuccessorPurchase, '10', SecondLocation.Code, 8);
            ExpectVendorRoutingNoCreation(SuccessorPurchase, '', '', '');
        end;
        Fixture.Finish();
    end;

    local procedure RunVendorRoutingParallelBoundary(Variant: Integer)
    var
        PrecursorPurchase: Record "Purchase Header";
        SuccessorPurchase: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TransferHeader: Record "Transfer Header";
        Line: Record "Transfer Line";
        Predecessor: Record "Prod. Order Routing Line";
        Source20: Code[10];
        Source30: Code[10];
        Company20: Boolean;
        i: Integer;
        BeforeState: Text;
    begin
        Fixture.CreateProduction(2, 12);
        Company20 := Variant in [1, 6, 7, 9];
        Source20 := Fixture.GetVendor(1)."Subc. Location Code";
        Source30 := Fixture.GetVendor(5)."Subc. Location Code";
        if Variant = 4 then begin
            Fixture.MoveVendorRoutingLocation(5, Source20);
            Source30 := Source20;
        end;
        // All strict component/supply/refresh and selected purchase creation occur before any supported blank location.
        Fixture.CreateVendorRoutingPurchase(Fixture.GetRouting(4), SuccessorPurchase, PurchaseLine);
        for i := 1 to 2 do begin
            if i = 1 then
                Predecessor := Fixture.GetRouting(1)
            else
                Predecessor := Fixture.GetRouting(3);
            if not ((i = 1) and Company20) and (Variant <> 9) then begin
                Fixture.CreateVendorRoutingPurchase(Predecessor, PrecursorPurchase, PurchaseLine);
                Fixture.CreateVendorRoutingForward(PrecursorPurchase);
                Fixture.FindVendorRoutingTransfer(PrecursorPurchase, Fixture.GetMainLocation().Code, false, TransferHeader);
                LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
            end;
        end;
        if Company20 then begin
            Fixture.MoveVendorRoutingLocation(1, '');
            Source20 := Fixture.GetMainLocation().Code;
        end;
        if Variant = 9 then begin
            Fixture.MoveVendorRoutingLocation(5, '');
            Source30 := Fixture.GetMainLocation().Code;
        end;
        Fixture.EnableParallelWIPTransfer();
        Fixture.CreateVendorRoutingForward(SuccessorPurchase);
        if Variant = 1 then begin
            VerifyVendorRoutingTuple(SuccessorPurchase, '20', Source20, 12);
            VerifyVendorRoutingTuple(SuccessorPurchase, '30', Source30, 12);
            Fixture.Finish();
            exit;
        end;
        Line.SetRange("Subc. Purch. Order No.", SuccessorPurchase."No.");
#pragma warning disable AA0210 // This fixture's selected purchase bounds the WIP originals.
        Line.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
        Line.SetRange("Derived From Line No.", 0);
        Line.FindSet();
        repeat
            if Line."Prev. Operation No." = '20' then begin
                Line.Validate(Quantity, 4);
                Line.Modify(true);
            end else
                if Variant in [5, 7] then begin
                    Line.Validate(Quantity, 12);
                    Line.Modify(true);
                end else
                    if Variant = 8 then begin
                        Line.Validate(Quantity, 4);
                        Line.Modify(true);
                    end else
                        Line.Delete(true);
        until Line.Next() = 0;
        if Variant in [3, 4, 5, 6, 7] then begin
            // Real registrations keep physical P30 (and P20 when applicable) debit-backed after divergence.
            Fixture.MoveVendorRoutingLocation(2, Source30);
            if not Company20 then
                Fixture.MoveVendorRoutingLocation(3, Source20);
            if not Company20 then
                Fixture.MoveVendorRoutingLocation(1, Fixture.GetEastCode());
            Fixture.MoveVendorRoutingLocation(5, Fixture.GetWestCode());
        end;
        if Variant = 8 then begin
            Fixture.MoveVendorRoutingLocation(1, Fixture.GetEastCode());
            Fixture.MoveVendorRoutingLocation(5, Fixture.GetWestCode());
        end;
        if Variant in [5, 7, 8, 9] then begin
            TransferHeader.Reset();
            TransferHeader.SetRange("Subcontr. Purch. Order No.", SuccessorPurchase."No.");
            TransferHeader.SetRange("Subc. Return Order", false);
            TransferHeader.FindSet();
            repeat
                Line.Reset();
                Line.SetRange("Document No.", TransferHeader."No.");
                if not Line.IsEmpty() then begin
#pragma warning disable AA0210 // The transfer document bounds this WIP check.
                    Line.SetRange("Transfer WIP Item", true);
#pragma warning restore AA0210
                    if (Variant = 5) and not Line.IsEmpty() then
                        Fixture.PostVendorRoutingDirect(TransferHeader, true)
                    else
                        LibraryWarehouse.PostTransferOrder(TransferHeader, true, true);
                end;
            until TransferHeader.Next() = 0;
        end;
        if Variant = 8 then begin
            BeforeState := Fixture.VendorRoutingArtifactState();
            ExpectVendorRoutingNoCreation(SuccessorPurchase, '40', Source20, '');
            Assert.AreEqual(BeforeState, Fixture.VendorRoutingArtifactState(), 'Two unknown expanded histories must not be allocated heuristically.');
        end else begin
            Fixture.CreateVendorRoutingForward(SuccessorPurchase);
            case Variant of
                2:
                    begin
                        VerifyVendorRoutingTuple(SuccessorPurchase, '20', Source20, 16);
                        VerifyVendorRoutingTuple(SuccessorPurchase, '30', Source30, 12);
                    end;
                3, 4, 6:
                    begin
                        VerifyVendorRoutingTuple(SuccessorPurchase, '20', Source20, 12);
                        VerifyVendorRoutingTuple(SuccessorPurchase, '30', Source30, 12);
                    end;
                5, 7:
                    begin
                        VerifyVendorRoutingTuple(SuccessorPurchase, '20', Source20, 8);
                        VerifyVendorRoutingTuple(SuccessorPurchase, '30', Source30, 0);
                        Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(4), SuccessorPurchase."Subc. Location Code", false, 16);
                        if Company20 then
                            Fixture.VerifyVendorRoutingWIP(Fixture.GetRouting(1), Fixture.GetMainLocation().Code, false, 0);
                    end;
                9:
                    VerifyVendorRoutingTuple(SuccessorPurchase, '20', Fixture.GetMainLocation().Code, 8);
            end;
        end;
        Fixture.Finish();
    end;

    [ConfirmHandler]
    procedure VendorRoutingConfirmHandler(Question: Text[1024]; var Reply: Boolean)
    begin
        Fixture.ConfirmExpectedQuestion(Question, Reply);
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
        SubSetupLibrary: Codeunit "Subc. Setup Library";
        SelectedOperationChangedErr: Label 'The selected operation %1 of production order %2 has changed. Reopen the order and try again.', Comment = '%1 = operation number, %2 = production order number';
        NativeVariantArtifactCountsTok: Label '|H%1|L%2|C%3|S%4|R%5|D%6|W%7|I%8', Locked = true, Comment = '%1 = transfer header count, %2 = transfer line count, %3 = production order component count, %4 = transfer shipment line count, %5 = transfer receipt line count, %6 = direct transfer line count, %7 = subcontractor WIP ledger entry count, %8 = item ledger entry count';
        WIPSourceEvidenceErr: Label 'Cannot verify WIP availability for operation %1 of production order %2 at location %3, document %4. Retain the source documents and reconcile the WIP evidence before creating another transfer.', Comment = '%1 = operation number, %2 = production order number, %3 = source location, %4 = evidence document number';
}
