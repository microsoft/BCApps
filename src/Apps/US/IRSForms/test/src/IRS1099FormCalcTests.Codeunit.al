// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Reporting;

using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.Payables;
using System.TestLibraries.Utilities;

codeunit 148014 "IRS 1099 Form Calc. Tests"
{
    Subtype = Test;
    TestType = IntegrationTest;
    TestPermissions = Disabled;
    EventSubscriberInstance = Manual;

    var
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryIRSReportingPeriod: Codeunit "Library IRS Reporting Period";
        LibraryIRS1099FormBox: Codeunit "Library IRS 1099 Form Box";
        LibraryIRS1099Document: Codeunit "Library IRS 1099 Document";
        LibraryERM: Codeunit "Library - ERM";
        LibrarySetupStorage: Codeunit "Library - Setup Storage";
        Assert: Codeunit "Assert";
        LibraryInventory: Codeunit "Library - Inventory";
        LibraryRandom: Codeunit "Library - Random";
        LibraryUTUtility: Codeunit "Library UT Utility";
        LibraryUtility: Codeunit "Library - Utility";
        LibraryVariableStorage: Codeunit "Library - Variable Storage";
        IsInitialized: Boolean;
        OverviewVendorAdjustmentErr: Label 'Vendor filtering must exclude other vendors'' adjustment-only rows.', Locked = true;
        OverviewFormAdjustmentErr: Label 'Form filtering must exclude other forms'' adjustment-only rows.', Locked = true;
        OverviewVendorRetainedErr: Label 'The selected vendor must be retained.', Locked = true;
        OverviewFormRetainedErr: Label 'The selected form must be retained.', Locked = true;
        OverviewFormBoxRetainedErr: Label 'The selected form box must be retained.', Locked = true;
        OverviewInvoiceAmountErr: Label 'The calculated invoice amount must remain 1000.', Locked = true;
        OverviewAdjustmentAmountErr: Label 'Only the selected adjustment must affect the reporting amount.', Locked = true;
        OverviewEligibleInvoiceErr: Label 'The overview test data must contain an eligible paid invoice.', Locked = true;
        OverviewPaidAmountErr: Label 'The eligible invoice must have its expected paid amount.', Locked = true;
        OverviewDetailMissingErr: Label 'Overview drilldown must contain its invoice detail.', Locked = true;
        OverviewDetailInvoiceErr: Label 'Overview drilldown must reference the original invoice.', Locked = true;
        OverviewDetailContributionErr: Label 'The detail contribution must sum to the overview amount.', Locked = true;
        OverviewInvoiceLiabilityErr: Label 'The invoice liability must remain 15000, not its paid contribution.', Locked = true;
        OverviewPostingDateErr: Label 'The detail must retain the invoice posting date.', Locked = true;
        OverviewDocumentDateErr: Label 'The detail must retain the invoice document date.', Locked = true;
        OverviewDocumentNoErr: Label 'The detail must retain the invoice document number.', Locked = true;
        OverviewDetailCountErr: Label 'A single contributing invoice must produce exactly one detail.', Locked = true;
        OverviewStoredLiabilityErr: Label 'Drilldown must not change the stored invoice liability.', Locked = true;
        OverviewCollectDetailsErr: Label 'Overview calculation must not change the global collect-details setup.', Locked = true;
        OverviewSelectedRowErr: Label 'Automatic calculation must produce the selected overview row.', Locked = true;
        OverviewExactSelectorsErr: Label 'Automatic calculation must exclude rows outside the exact vendor and form selectors.', Locked = true;
        OverviewSelectedReportingAmountErr: Label 'The selected reporting amount must include only the selected vendor/form adjustment.', Locked = true;

    trigger OnRun()
    begin
        // [FEATURE] [1099] [UT]
    end;

    [Test]
    procedure SingleVendorSingleForm()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendNo: Code[20];
        PostingDate: Date;
    begin
        // [SCENARIO 495389] The calculation of the form boxes is correct for a single vendor and a single form

        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        // [GIVEN] IRS Reporting "X" with "Starting Date" = 01.01.2024 and "Ending Date" = 31.12.2024
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        // [GIVEN] Vendor "Y" with Form Box "MISC-01" is created
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo, FormBoxNo);
        // [GIVEN] Purchase invoice is posted for the vendor with Starting Date = 01.01.2024 and Amount = 100
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry.CalcFields(Amount);
        // [GIVEN] Payment with amount 100 is posted and applied to the invoice
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo, VendorLedgerEntry."Document No.", -VendorLedgerEntry.Amount);
        // [WHEN] Calculate form boxes
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);
        // [THEN] A single form box record is created
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 1);
        // [THEN] Period = "X", Form No = "MISC", Form Box No = "MISC-01", Vendor No = "Y", Amount = 100
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo, VendNo, -VendorLedgerEntry.Amount);
        // [THEN] Check connected entry
        LibraryIRS1099FormBox.VerifyConnectedEntryInVendFormBoxBuffer(TempVendFormBoxBuffer, VendorLedgerEntry."Entry No.");

    end;

    [Test]
    procedure SingleVendorSingleFormMultipleBoxes()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: array[2] of Code[20];
        VendNo: Code[20];
        ExpectedAmount: array[2] of Decimal;
        ExpectedEntryNo: array[2] of BigInteger;
        i: Integer;
        PostingDate: Date;
    begin
        // [SCENARIO 495389] The calculation of the form boxes is correct for a single vendor and single form with multiple form boxes

        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        // [GIVEN] MISC form with two boxes - MISC-01 and MISC-02
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        for i := 1 to ArrayLen(FormBoxNo) do
            FormBoxNo[i] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        // [GIVEN] A single vendor
        VendNo := LibraryPurchase.CreateVendorNo();
        // [GIVEN] Purchase invoice is posted for the vendor and MISC-01
        // [GIVEN] Purchase invoice is posted for the vendor and MISC-02
        for i := 1 to ArrayLen(FormBoxNo) do begin
            LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo);
            PurchaseHeader.Validate("Posting Date", PostingDate);
            PurchaseHeader.Validate("IRS 1099 Reporting Period", LibraryIRSReportingPeriod.GetReportingPeriod(PostingDate));
            PurchaseHeader.Validate("IRS 1099 Form No.", FormNo);
            PurchaseHeader.Validate("IRS 1099 Form Box No.", FormBoxNo[i]);
            PurchaseHeader.Modify(true);
            LibraryPurchase.CreatePurchaseLineWithUnitCost(
                PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
                LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));

            LibraryERM.FindVendorLedgerEntry(
                VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
                LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
            VendorLedgerEntry.CalcFields(Amount);
            // [GIVEN] Payment is applied to the invoice
            LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo, VendorLedgerEntry."Document No.", -VendorLedgerEntry.Amount);
            ExpectedAmount[i] := -VendorLedgerEntry.Amount;
            ExpectedEntryNo[i] := VendorLedgerEntry."Entry No.";
        end;
        // [WHEN] Calculate form boxes
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);
        // [THEN] Two form box records are created
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 2);
        TempVendFormBoxBuffer.FindSet();
        for i := 1 to ArrayLen(FormBoxNo) do begin
            LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
                TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo[i], VendNo, ExpectedAmount[i]);
            LibraryIRS1099FormBox.VerifyConnectedEntryInVendFormBoxBuffer(TempVendFormBoxBuffer, ExpectedEntryNo[i]);
        end;

    end;

    [Test]
    procedure SingleVendorMultipleFormsAndBoxes()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: array[2] of Code[20];
        FormBoxNo: array[2, 2] of Code[20];
        ExpectedAmount: array[2, 2] of Decimal;
        ExpectedEntryNo: array[2, 2] of BigInteger;
        VendNo: Code[20];
        i, j : Integer;
        PostingDate: Date;
    begin
        // [SCENARIO 495389] The calculation of the form boxes is correct for a single vendor and multiple forms and form boxes

        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        // [GIVEN] A single vendor
        VendNo := LibraryPurchase.CreateVendorNo();
        // [GIVEN] MISC and NEC forms with two boxes each (MISC-01, MISC-02, NEC-01, NEC-02)
        for i := 1 to ArrayLen(FormNo) do begin
            FormNo[i] := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
            for j := 1 to 2 do
                FormBoxNo[i, j] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[i]);
            for j := 1 to ArrayLen(FormNo) do begin
                // [GIVEN] Purchase invoice is posted for the vendor and MISC-01
                // [GIVEN] Purchase invoice is posted for the vendor and MISC-02
                // [GIVEN] Purchase invoice is posted for the vendor and NEC-01
                // [GIVEN] Purchase invoice is posted for the vendor and NEC-02
                LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo);
                PurchaseHeader.Validate("Posting Date", PostingDate);
                PurchaseHeader.Validate("IRS 1099 Reporting Period", LibraryIRSReportingPeriod.GetReportingPeriod(PostingDate));
                PurchaseHeader.Validate("IRS 1099 Form No.", FormNo[i]);
                PurchaseHeader.Validate("IRS 1099 Form Box No.", FormBoxNo[i, j]);
                PurchaseHeader.Modify(true);
                LibraryPurchase.CreatePurchaseLineWithUnitCost(
                    PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
                    LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));

                LibraryERM.FindVendorLedgerEntry(
                    VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
                    LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
                VendorLedgerEntry.CalcFields(Amount);
                // [GIVEN] Payment with amount 100 is posted and applied to the invoice
                LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo, VendorLedgerEntry."Document No.", -VendorLedgerEntry.Amount);
                ExpectedAmount[i, j] := -VendorLedgerEntry.Amount;
                ExpectedEntryNo[i, j] := VendorLedgerEntry."Entry No.";
            end;
        end;
        // [WHEN] Calculate form boxes
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, '', VendNo);
        // [THEN] Four form box records are created
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, ArrayLen(FormNo) * ArrayLen(FormBoxNo, 2));
        TempVendFormBoxBuffer.FindSet();
        for i := 1 to ArrayLen(FormNo) do
            for j := 1 to ArrayLen(FormNo) do begin
                LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
                    TempVendFormBoxBuffer, PeriodNo, FormNo[i], FormBoxNo[i, j], VendNo, ExpectedAmount[i, j]);
                LibraryIRS1099FormBox.VerifyConnectedEntryInVendFormBoxBuffer(TempVendFormBoxBuffer, ExpectedEntryNo[i, j]);
            end;
    end;

    [Test]
    procedure MultipleVendorsMultipleFormsAndBoxes()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: array[2] of Code[20];
        FormBoxNo: array[2, 2, 2] of Code[20];
        VendNo: array[2] of Code[20];
        ExpectedAmount: array[2, 2, 2] of Decimal;
        ExpectedEntryNo: array[2, 2, 2] of BigInteger;
        i, j, k : Integer;
        PostingDate: Date;
    begin
        // [SCENARIO 495389] The calculation of the form boxes is correct for multiple vendors and multiple forms and form boxes

        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        // [GIVEN] Forms MISC and NEC with two boxes each (MISC-01, MISC-02, NEC-01, NEC-02)
        for i := 1 to ArrayLen(FormNo) do
            FormNo[i] := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        for i := 1 to ArrayLen(VendNo) do begin
            // [GIVEN] Two vendors - "X" and "Y"
            VendNo[i] := LibraryPurchase.CreateVendorNo();
            for j := 1 to ArrayLen(FormNo, 1) do
                for k := 1 to ArrayLen(FormBoxNo, 3) do begin
                    FormBoxNo[i, j, k] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[j]);
                    // [GIVEN] Purchase invoice is posted for the vendor "X" and MISC-01
                    // [GIVEN] Purchase invoice is posted for the vendor "X" and MISC-02
                    // [GIVEN] Purchase invoice is posted for the vendor "X" and NEC-01
                    // [GIVEN] Purchase invoice is posted for the vendor "X" and NEC-02
                    // [GIVEN] Purchase invoice is posted for the vendor "Y" and MISC-01
                    // [GIVEN] Purchase invoice is posted for the vendor "Y" and MISC-02
                    // [GIVEN] Purchase invoice is posted for the vendor "Y" and NEC-01
                    // [GIVEN] Purchase invoice is posted for the vendor "Y" and NEC-02
                    LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo[i]);
                    PurchaseHeader.Validate("Posting Date", PostingDate);
                    PurchaseHeader.Validate("IRS 1099 Reporting Period", LibraryIRSReportingPeriod.GetReportingPeriod(PostingDate));
                    PurchaseHeader.Validate("IRS 1099 Form No.", FormNo[j]);
                    PurchaseHeader.Validate("IRS 1099 Form Box No.", FormBoxNo[i, j, k]);
                    PurchaseHeader.Modify(true);
                    LibraryPurchase.CreatePurchaseLineWithUnitCost(
                        PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
                        LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));

                    LibraryERM.FindVendorLedgerEntry(
                        VendorLedgerEntry, VendorLedgerEntry."Document Type"::Invoice,
                        LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
                    VendorLedgerEntry.CalcFields(Amount);
                    // [GIVEN] Payment is posted and applied to the invoice
                    LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo[i], VendorLedgerEntry."Document No.", -VendorLedgerEntry.Amount);
                    ExpectedAmount[i, j, k] := -VendorLedgerEntry.Amount;
                    ExpectedEntryNo[i, j, k] := VendorLedgerEntry."Entry No.";
                end;
        end;
        // [WHEN] Calculate form boxes
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, '', '');
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, ArrayLen(VendNo) * ArrayLen(FormNo) * ArrayLen(FormBoxNo, 3));
        // [THEN] Eight form box records are created
        for i := 1 to ArrayLen(VendNo) do
            for j := 1 to ArrayLen(FormNo, 1) do
                for k := 1 to ArrayLen(FormBoxNo, 3) do begin
                    LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
                        TempVendFormBoxBuffer, PeriodNo, FormNo[j], FormBoxNo[i, j, k], VendNo[i], ExpectedAmount[i, j, k]);
                    LibraryIRS1099FormBox.VerifyConnectedEntryInVendFormBoxBuffer(TempVendFormBoxBuffer, ExpectedEntryNo[i, j, k]);
                end;

    end;

    [Test]
    procedure SingleRefundToCrMemo()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        InvVendorLedgerEntry: Record "Vendor Ledger Entry";
        CrMemoVendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendNo: Code[20];
        PostingDate: Date;
    begin
        // [SCENARIO 495389] The calculation of the form boxes is correct for a single refund and credit memo

        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        // [GIVEN] Form box MISC-01 is created for the period "X"
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo, FormBoxNo);
        // [GIVEN] Invoice is posted for the vendor "Y" with the Amount = 100
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            1, 100);
        LibraryERM.FindVendorLedgerEntry(
            InvVendorLedgerEntry, InvVendorLedgerEntry."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        InvVendorLedgerEntry.CalcFields(Amount);
        // [GIVEN] Payment with amount 100 is posted and applied to the invoice
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo, InvVendorLedgerEntry."Document No.", -InvVendorLedgerEntry.Amount);
        // [GIVEN] Credit Memo is posted for the vendor "Y" with the Amount = 20
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::"Credit Memo", VendNo);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            1, -InvVendorLedgerEntry.Amount / 5);
        LibraryERM.FindVendorLedgerEntry(
            CrMemoVendorLedgerEntry, CrMemoVendorLedgerEntry."Document Type"::"Credit Memo",
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        CrMemoVendorLedgerEntry.CalcFields(Amount);
        // [GIVEN] Refund with amount 20 is posted and applied to the credit memo
        LibraryIRS1099Document.PostRefundAppliedToCreditMemo(PostingDate, VendNo, CrMemoVendorLedgerEntry."Document No.", -CrMemoVendorLedgerEntry.Amount);
        // [WHEN] Calculate form boxes
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);
        // [THEN] A single form box record is created
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 1);
        // [THEN] Period = "X", Form No = "MISC", Form Box No = "MISC-01", Vendor No = "Y", Amount = 80
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo, VendNo, -InvVendorLedgerEntry.Amount - CrMemoVendorLedgerEntry.Amount);
        // [THEN] Check connected entries
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Parent Entry No.", TempVendFormBoxBuffer."Entry No.");
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::"Ledger Entry");
        Assert.RecordCount(TempVendFormBoxBuffer, 2);
        TempVendFormBoxBuffer.FindSet();
        TempVendFormBoxBuffer.TestField("Vendor Ledger Entry No.", InvVendorLedgerEntry."Entry No.");
        TempVendFormBoxBuffer.Next();
        TempVendFormBoxBuffer.TestField("Vendor Ledger Entry No.", CrMemoVendorLedgerEntry."Entry No.");

    end;

    [Test]
    procedure OnlyAdjustment()
    var
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        IRSReportingPeriod: Record "IRS Reporting Period";
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendNo: Code[20];
        PostingDate: Date;
        AdjustmentAmount: Decimal;
    begin
        // [SCENARIO 495389] The calculation of the form boxes is correct when vendor has only adjustment and no vendor ledger entries

        Initialize();
        // [GIVEN] Form box MISC-01
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        // [GIVEN] Vendor with adjustment amount 100 for period "X"
        VendNo := LibraryPurchase.CreateVendorNo();
        AdjustmentAmount := LibraryRandom.RandDec(100, 2);
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(PostingDate, VendNo, FormNo, FormBoxNo, AdjustmentAmount);
        // [WHEN] Calculate form boxes for period "X"
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);
        // [THEN] A single form box record is created with amount = 100
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 1);
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBuffer(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo, VendNo, 0, AdjustmentAmount, true);
        TempVendFormBoxBuffer.TestField("Adjustment Amount", AdjustmentAmount);

        // Tear Down
        IRSReportingPeriod.SetRange("No.", PeriodNo);
        IRSReportingPeriod.DeleteAll(true);
    end;

    [Test]
    procedure TwoPaymentsPartiallyAppliedToOneInvoice()
    var
        IRSReportingPeriod: Record "IRS Reporting Period";
        InvVendorLedgerEntry: Record "Vendor Ledger Entry";
        PmtVendorLedgerEntry: array[2] of Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendNo: Code[20];
        InvAmount: Decimal;
        PmtAmount: array[2] of Decimal;
        ExpectedAmount: Decimal;
        PostingDate: Date;
        i: Integer;
    begin
        // [FEATURE] [AI test]
        // [SCENARIO 618118] The calculation of the form box is correct when two payments are partially applied to one invoice
        Initialize();

        // [GIVEN] Form box "FB" is created for the period "P"
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo, FormBoxNo);

        // [GIVEN] Posted invoice with "FB" code and amount = 1000
        InvAmount := 1000;
        CreateVendorLedgerEntry(
            InvVendorLedgerEntry, PostingDate, InvVendorLedgerEntry."Document Type"::Invoice, VendNo, FormNo, FormBoxNo, InvAmount);
        CreateDetailedVendorLedgerEntry(
            InvVendorLedgerEntry."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Initial Entry",
            InvVendorLedgerEntry."Vendor No.", -InvAmount, true);

        // [GIVEN] Two payments "P1" and "P2" each partially applied to the same invoice (400 and 600)
        PmtAmount[1] := Round(InvAmount * 0.4);
        PmtAmount[2] := InvAmount - PmtAmount[1];
        for i := 1 to ArrayLen(PmtAmount) do begin
            CreateVendorLedgerEntry(
                PmtVendorLedgerEntry[i], PostingDate, PmtVendorLedgerEntry[i]."Document Type"::Payment, VendNo, FormNo, FormBoxNo, 0);
            CreateDetailedVendorLedgerEntry(
                PmtVendorLedgerEntry[i]."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Initial Entry",
                VendNo, PmtAmount[i], true);
            // Application entries linking payment to invoice
            CreateDetailedVendorLedgerEntry(
                InvVendorLedgerEntry."Entry No.", InvVendorLedgerEntry."Entry No.", DetailedVendorLedgEntry."Entry Type"::Application,
                VendNo, PmtAmount[i], false);
            CreateDetailedVendorLedgerEntry(
                PmtVendorLedgerEntry[i]."Entry No.", InvVendorLedgerEntry."Entry No.", DetailedVendorLedgEntry."Entry Type"::Application,
                VendNo, -PmtAmount[i], false);
        end;

        // [WHEN] Calculate form boxes for period "P"
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);

        // [THEN] A single form box record is created with amount equal to sum of payments
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 1);
        ExpectedAmount := PmtAmount[1] + PmtAmount[2];
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo, VendNo, ExpectedAmount);
        // [THEN] Only one connected entry exists (invoice not double-counted)
        LibraryIRS1099FormBox.VerifyConnectedEntryInVendFormBoxBuffer(TempVendFormBoxBuffer, InvVendorLedgerEntry."Entry No.");

        // Tear Down
        IRSReportingPeriod.SetRange("No.", PeriodNo);
        IRSReportingPeriod.DeleteAll(true);
    end;

    [Test]
    procedure PaymentAppliedToMultipleInvoicesEachWithPaymentDiscount()
    var
        InvVendorLedgerEntry: array[2] of Record "Vendor Ledger Entry";
        IRSReportingPeriod: Record "IRS Reporting Period";
        PmtVendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendNo: Code[20];
        InvAmount: array[2] of Decimal;
        PmtDiscAmount, ExpectedAmount : Decimal;
        PostingDate: Date;
        i: Integer;
    begin
        // [SCENARIO 498316] The calculation of the form box is correct with a payment discount and multiple invoices applied to one payment

        Initialize();
        // [GIVEN] Form box MISC-01 is created for the period "X"
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo, FormBoxNo);
        // [GIVEN] Two posted invoices with "MISC-01" code and total amount = 1000
        InvAmount[1] := 300;
        InvAmount[2] := 700;
        for i := 1 to ArrayLen(InvAmount) do begin
            CreateVendorLedgerEntry(
                InvVendorLedgerEntry[i], PostingDate, InvVendorLedgerEntry[i]."Document Type"::Invoice, VendNo, FormNo, FormBoxNo, InvAmount[i]);
            CreateDetailedVendorLedgerEntry(
                InvVendorLedgerEntry[i]."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Initial Entry",
                InvVendorLedgerEntry[i]."Vendor No.", -InvAmount[i], true);
        end;
        // [GIVEN] A single payment applied to both invoices with payment discount = 100
        CreateVendorLedgerEntry(
          PmtVendorLedgerEntry, PostingDate, PmtVendorLedgerEntry."Document Type"::Payment, VendNo, FormNo, FormBoxNo, 0);  // Using 0 for zero amount.
        PmtVendorLedgerEntry."Closed by Entry No." := InvVendorLedgerEntry[2]."Entry No.";
        PmtVendorLedgerEntry.Modify();
        CreateDetailedVendorLedgerEntry(
          PmtVendorLedgerEntry."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Initial Entry",
          VendNo, InvAmount[1] + InvAmount[2], true);
        PmtDiscAmount := Round(InvAmount[1] / 3);
        CreateDetailedVendorLedgerEntry(
          PmtVendorLedgerEntry."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Payment Discount",
          VendNo, PmtDiscAmount, true);
        for i := 1 to ArrayLen(InvAmount) do begin
            InvVendorLedgerEntry[i]."Closed by Entry No." := PmtVendorLedgerEntry."Entry No.";
            InvVendorLedgerEntry[i].Modify();
            CreateDetailedVendorLedgerEntry(
                InvVendorLedgerEntry[i]."Entry No.", InvVendorLedgerEntry[i]."Entry No.", DetailedVendorLedgEntry."Entry Type"::Application,
                VendNo, InvAmount[i], false);
            CreateDetailedVendorLedgerEntry(
                PmtVendorLedgerEntry."Entry No.", InvVendorLedgerEntry[i]."Entry No.", DetailedVendorLedgEntry."Entry Type"::Application,
                VendNo, -InvAmount[i], false);
        end;

        // [WHEN] Calculate form boxes for period "X"
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);

        // [THEN] A single form box record is created with amount = 100
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 1);
        ExpectedAmount := InvAmount[1] + InvAmount[2] - PmtDiscAmount;
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo, VendNo, ExpectedAmount);

        // Tear Down
        IRSReportingPeriod.SetRange("No.", PeriodNo);
        IRSReportingPeriod.DeleteAll(true);
    end;

    [Test]
    procedure MultipleVendorsDifferentFormBoxes()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: array[2] of Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: array[2] of Code[20];
        FormBoxNo: array[2] of Code[20];
        VendNo: array[2] of Code[20];
        PostingDate: Date;
        i: Integer;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 597565] Multiple vendors with different form boxes are all calculated correctly
        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();

        // [GIVEN] IRS Reporting Period "X" with one day
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);

        // [GIVEN] Form DIV with box DIV-01-A
        FormNo[1] := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo[1] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[1]);

        // [GIVEN] Form MISC with box MISC-01
        FormNo[2] := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo[2] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[2]);

        // [GIVEN] Vendor "A" with DIV-01-A form box
        VendNo[1] := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo[1], FormBoxNo[1]);

        // [GIVEN] Vendor "B" with MISC-01 form box
        VendNo[2] := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo[2], FormBoxNo[2]);

        // [GIVEN] Purchase invoice is posted for Vendor "A" with DIV-01-A
        // [GIVEN] Purchase invoice is posted for Vendor "B" with MISC-01
        for i := 1 to 2 do begin
            LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo[i]);
            PurchaseHeader.Validate("Posting Date", PostingDate);
            LibraryPurchase.CreatePurchaseLineWithUnitCost(
                PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
                LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
            LibraryERM.FindVendorLedgerEntry(
                VendorLedgerEntry[i], VendorLedgerEntry[i]."Document Type"::Invoice,
                LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
            VendorLedgerEntry[i].CalcFields(Amount);

            // [GIVEN] Payment is posted and applied to the invoice
            LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo[i], VendorLedgerEntry[i]."Document No.", -VendorLedgerEntry[i].Amount);
        end;

        // [WHEN] Calculate form boxes for all vendors
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, '', '');

        // [THEN] Two form box records are created, one for each vendor
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 2);

        // [THEN] Vendor "A" has correct amount for DIV-01-A
        TempVendFormBoxBuffer.SetRange("Vendor No.", VendNo[1]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo[1], FormBoxNo[1], VendNo[1], -VendorLedgerEntry[1].Amount);

        // [THEN] Vendor "B" has correct amount for MISC-01
        TempVendFormBoxBuffer.SetRange("Vendor No.", VendNo[2]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo[2], FormBoxNo[2], VendNo[2], -VendorLedgerEntry[2].Amount);
    end;

    [Test]
    procedure VendorWithMultipleFormBoxesAndOtherVendor()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: array[3] of Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: array[2] of Code[20];
        FormBoxNo: array[3] of Code[20];
        VendNo: array[2] of Code[20];
        PostingDate: Date;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 597565] Vendor with multiple form boxes (one different from default) alongside another vendor - both are processed
        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();

        // [GIVEN] IRS Reporting Period "X"
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);

        // [GIVEN] Form DIV with boxes DIV-01-A and DIV-01-B
        FormNo[1] := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo[1] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[1]);
        FormBoxNo[2] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[1]);

        // [GIVEN] Form MISC with box MISC-01
        FormNo[2] := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo[3] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo[2]);

        // [GIVEN] Vendor "A" with default form box DIV-01-A
        VendNo[1] := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo[1], FormBoxNo[1]);

        // [GIVEN] Vendor "B" with default form box MISC-01
        VendNo[2] := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo[2], FormBoxNo[3]);

        // [GIVEN] Invoice for Vendor "A" with DIV-01-A (default)
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo[1]);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry[1], VendorLedgerEntry[1]."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry[1].CalcFields(Amount);
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo[1], VendorLedgerEntry[1]."Document No.", -VendorLedgerEntry[1].Amount);

        // [GIVEN] Invoice for Vendor "A" with DIV-01-B (different from default)
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo[1]);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        PurchaseHeader.Validate("IRS 1099 Reporting Period", LibraryIRSReportingPeriod.GetReportingPeriod(PostingDate));
        PurchaseHeader.Validate("IRS 1099 Form No.", FormNo[1]);
        PurchaseHeader.Validate("IRS 1099 Form Box No.", FormBoxNo[2]);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry[2], VendorLedgerEntry[2]."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry[2].CalcFields(Amount);
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo[1], VendorLedgerEntry[2]."Document No.", -VendorLedgerEntry[2].Amount);

        // [GIVEN] Invoice for Vendor "B" with MISC-01
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo[2]);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry[3], VendorLedgerEntry[3]."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry[3].CalcFields(Amount);
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo[2], VendorLedgerEntry[3]."Document No.", -VendorLedgerEntry[3].Amount);

        // [WHEN] Calculate form boxes for all vendors
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, '', '');

        // [THEN] Three form box records are created
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 3);

        // [THEN] Vendor "A" has two records: one for DIV-01-A, one for DIV-01-B
        TempVendFormBoxBuffer.SetRange("Vendor No.", VendNo[1]);
        Assert.RecordCount(TempVendFormBoxBuffer, 2);
        TempVendFormBoxBuffer.SetRange("Form Box No.", FormBoxNo[1]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo[1], FormBoxNo[1], VendNo[1], -VendorLedgerEntry[1].Amount);
        TempVendFormBoxBuffer.SetRange("Form Box No.", FormBoxNo[2]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo[1], FormBoxNo[2], VendNo[1], -VendorLedgerEntry[2].Amount);

        // [THEN] Vendor "B" has one record for MISC-01
        TempVendFormBoxBuffer.SetRange("Vendor No.", VendNo[2]);
        TempVendFormBoxBuffer.SetRange("Form Box No.", FormBoxNo[3]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo[2], FormBoxNo[3], VendNo[2], -VendorLedgerEntry[3].Amount);
    end;

    [Test]
    procedure SingleVendorMultipleFormBoxesDifferentFromDefault()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        VendorLedgerEntry: array[2] of Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        FormNo: Code[20];
        FormBoxNo: array[2] of Code[20];
        VendNo: Code[20];
        PostingDate: Date;
    begin
        // [FEATURE] [AI test 0.3]
        // [SCENARIO 597565] Single vendor with multiple form boxes including one different from default
        Initialize();
        PostingDate := LibraryIRSReportingPeriod.GetPostingDate();

        // [GIVEN] IRS Reporting Period "X"
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);

        // [GIVEN] Form DIV with boxes DIV-01-A and DIV-01-B
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo[1] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        FormBoxNo[2] := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);

        // [GIVEN] Vendor "A" with default form box DIV-01-A
        VendNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBox(PostingDate, FormNo, FormBoxNo[1]);

        // [GIVEN] Invoice for Vendor "A" with DIV-01-A (default)
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry[1], VendorLedgerEntry[1]."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry[1].CalcFields(Amount);
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo, VendorLedgerEntry[1]."Document No.", -VendorLedgerEntry[1].Amount);

        // [GIVEN] Invoice for Vendor "A" with DIV-01-B (different from default)
        LibraryPurchase.CreatePurchHeader(PurchaseHeader, PurchaseHeader."Document Type"::Invoice, VendNo);
        PurchaseHeader.Validate("Posting Date", PostingDate);
        PurchaseHeader.Validate("IRS 1099 Reporting Period", LibraryIRSReportingPeriod.GetReportingPeriod(PostingDate));
        PurchaseHeader.Validate("IRS 1099 Form No.", FormNo);
        PurchaseHeader.Validate("IRS 1099 Form Box No.", FormBoxNo[2]);
        PurchaseHeader.Modify(true);
        LibraryPurchase.CreatePurchaseLineWithUnitCost(
            PurchaseLine, PurchaseHeader, LibraryInventory.CreateItemNo(),
            LibraryRandom.RandInt(100), LibraryRandom.RandDec(100, 2));
        LibraryERM.FindVendorLedgerEntry(
            VendorLedgerEntry[2], VendorLedgerEntry[2]."Document Type"::Invoice,
            LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry[2].CalcFields(Amount);
        LibraryIRS1099Document.PostPaymentAppliedToInvoice(PostingDate, VendNo, VendorLedgerEntry[2]."Document No.", -VendorLedgerEntry[2].Amount);

        // [WHEN] Calculate form boxes for the vendor
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendNo);

        // [THEN] Two form box records are created for the vendor
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 2);

        // [THEN] First record is for DIV-01-A with correct amount
        TempVendFormBoxBuffer.SetRange("Form Box No.", FormBoxNo[1]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo[1], VendNo, -VendorLedgerEntry[1].Amount);

        // [THEN] Second record is for DIV-01-B with correct amount
        TempVendFormBoxBuffer.SetRange("Form Box No.", FormBoxNo[2]);
        TempVendFormBoxBuffer.FindFirst();
        LibraryIRS1099FormBox.VerifyCurrTempVendFormBoxBufferIncludedIn1099(
            TempVendFormBoxBuffer, PeriodNo, FormNo, FormBoxNo[2], VendNo, -VendorLedgerEntry[2].Amount);
    end;

    [Test]
    [HandlerFunctions('CancelOverviewFormLookupHandler')]
    procedure OverviewCalculatesOnOpenAndIgnoresCanceledLookup()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        IRS1099VendorOverview: TestPage "IRS 1099 Vendor Overview";
        PeriodNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662605] Opening the overview calculates paid invoices, but canceling a form lookup does not recalculate.
        Initialize();

        // [GIVEN] Period "P" includes the work date and a paid invoice "I" for 1000.
        MockPaidOverviewInvoice(VendorLedgerEntry, PeriodNo, WorkDate());
        VerifyOverviewInvoiceEligible(VendorLedgerEntry, PeriodNo, 1000);

        // [WHEN] The overview is opened.
        IRS1099VendorOverview.OpenView();

        // [THEN] The default period is calculated automatically.
        VerifyOverviewRow(
            IRS1099VendorOverview, VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 1000, 1000);

        // [GIVEN] The invoice liability changes after the overview was calculated.
        VendorLedgerEntry."IRS 1099 Reporting Amount" := -500;
        VendorLedgerEntry.Modify();

        // [WHEN] The form lookup is opened and canceled without selecting a form.
        IRS1099VendorOverview.FormNoFilterField.Lookup();

        // [THEN] The original amount and blank form filter are retained without recalculation.
        IRS1099VendorOverview.Amount.AssertEquals(1000);
        IRS1099VendorOverview.FormNoFilterField.AssertEquals('');
        IRS1099VendorOverview.Close();
    end;

    [Test]
    procedure OverviewPeriodChangeRecalculatesRows()
    var
        VendorLedgerEntry: array[2] of Record "Vendor Ledger Entry";
        IRS1099VendorOverview: TestPage "IRS 1099 Vendor Overview";
        PeriodNo: array[2] of Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662605] Selecting another reporting period automatically recalculates its paid invoices.
        Initialize();

        // [GIVEN] Periods "P1" and "P2" both contain eligible paid invoices.
        MockPaidOverviewInvoice(VendorLedgerEntry[1], PeriodNo[1], WorkDate());
        MockPaidOverviewInvoice(VendorLedgerEntry[2], PeriodNo[2], WorkDate() + 1);
        VerifyOverviewInvoiceEligible(VendorLedgerEntry[1], PeriodNo[1], 1000);
        VerifyOverviewInvoiceEligible(VendorLedgerEntry[2], PeriodNo[2], 1000);
        IRS1099VendorOverview.OpenView();

        // [WHEN] The existing period selector is changed from "P1" to "P2".
        IRS1099VendorOverview.IRSReportingPeriodNoField.SetValue(PeriodNo[2]);

        // [THEN] Only the newly selected period's paid invoice is shown.
        VerifyOverviewRow(
            IRS1099VendorOverview, VendorLedgerEntry[2]."Vendor No.", VendorLedgerEntry[2]."IRS 1099 Form No.",
            VendorLedgerEntry[2]."IRS 1099 Form Box No.", 1000, 1000);
        IRS1099VendorOverview.Close();
    end;

    [Test]
    procedure VendorFilterExcludesOtherAdjustment()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        OtherVendorNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662605] The vendor filter excludes adjustment-only rows belonging to other vendors.
        Initialize();

        // [GIVEN] Vendor "V1" has a paid invoice of 1000 and an adjustment of 100.
        MockPaidOverviewInvoice(VendorLedgerEntry, PeriodNo, WorkDate());
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 100);

        // [GIVEN] Vendor "V2" has only an adjustment of 200 for the same form and box.
        OtherVendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(
            WorkDate(), VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.");
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), OtherVendorNo, VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 200);

        // [WHEN] The existing calculation facade is called for "V1" only.
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, '', VendorLedgerEntry."Vendor No.");

        // [THEN] Only "V1" remains, with calculated amount 1000 and reporting amount 1100.
        VerifyFilteredOverviewBuffer(
            TempVendFormBoxBuffer, VendorLedgerEntry, 1100,
            OverviewVendorAdjustmentErr);
    end;

    [Test]
    procedure FormFilterExcludesOtherAdjustment()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
        OtherFormNo: Code[20];
        OtherFormBoxNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662605] The form filter excludes adjustment-only rows belonging to other forms.
        Initialize();

        // [GIVEN] Vendor "V" has a paid invoice of 1000 and an adjustment of 100 for form "F1".
        MockPaidOverviewInvoice(VendorLedgerEntry, PeriodNo, WorkDate());
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 100);

        // [GIVEN] The same vendor has only an adjustment of 200 for form "F2".
        OtherFormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        OtherFormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), OtherFormNo);
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), VendorLedgerEntry."Vendor No.", OtherFormNo, OtherFormBoxNo, 200);

        // [WHEN] The existing calculation facade is called for "F1" only.
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(
            TempVendFormBoxBuffer, PeriodNo, VendorLedgerEntry."IRS 1099 Form No.", '');

        // [THEN] Only "F1" remains, with calculated amount 1000 and reporting amount 1100.
        VerifyFilteredOverviewBuffer(
            TempVendFormBoxBuffer, VendorLedgerEntry, 1100,
            OverviewFormAdjustmentErr);
    end;

    [Test]
    [HandlerFunctions('SelectOverviewFormLookupHandler')]
    procedure OverviewRecalculationUsesExactSelectors()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        IRS1099VendorOverview: TestPage "IRS 1099 Vendor Overview";
        PeriodNo: Code[20];
        OtherVendorNo: Code[20];
        OtherFormNo: Code[20];
        OtherFormBoxNo: Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662605] Changing either selector automatically recalculates amounts using exact vendor and form selectors.
        Initialize();

        // [GIVEN] Vendor "V1" has a paid invoice of 1000 plus an adjustment of 100 for form "F1".
        MockPaidOverviewInvoice(VendorLedgerEntry, PeriodNo, WorkDate());
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 100);

        // [GIVEN] "V2" has an adjustment of 200 for "F1" and "V1" has an adjustment of 300 for "F2".
        OtherVendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(
            WorkDate(), VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.");
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), OtherVendorNo, VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 200);
        OtherFormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(WorkDate());
        OtherFormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(WorkDate(), OtherFormNo);
        LibraryIRS1099FormBox.AddAdjustmentAmountForVendor(
            WorkDate(), VendorLedgerEntry."Vendor No.", OtherFormNo, OtherFormBoxNo, 300);
        IRS1099VendorOverview.OpenView();
        IRS1099VendorOverview.VendorNoFilterField.SetValue(VendorLedgerEntry."Vendor No.");

        // [WHEN] Form "F1" is selected for vendor "V1".
        IRS1099VendorOverview.FormNoFilterField.SetValue(VendorLedgerEntry."IRS 1099 Form No.");

        // [THEN] Only their calculated and adjusted reporting amounts are shown.
        VerifyOverviewRow(
            IRS1099VendorOverview, VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 1000, 1100);

        // [WHEN] The vendor is changed to "V2".
        IRS1099VendorOverview.VendorNoFilterField.SetValue(OtherVendorNo);

        // [THEN] Only "V2"'s adjustment is shown automatically.
        VerifyOverviewRow(
            IRS1099VendorOverview, OtherVendorNo, VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 0, 200);

        // [GIVEN] "V1" and "F1" are calculated again.
        IRS1099VendorOverview.VendorNoFilterField.SetValue(VendorLedgerEntry."Vendor No.");
        VerifyOverviewRow(
            IRS1099VendorOverview, VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", 1000, 1100);

        // [WHEN] Form "F2" is selected from the lookup.
        LibraryVariableStorage.Enqueue(PeriodNo);
        LibraryVariableStorage.Enqueue(OtherFormNo);
        IRS1099VendorOverview.FormNoFilterField.Lookup();

        // [THEN] Only "F2"'s adjustment is shown automatically.
        VerifyOverviewRow(IRS1099VendorOverview, VendorLedgerEntry."Vendor No.", OtherFormNo, OtherFormBoxNo, 0, 300);
        IRS1099VendorOverview.Close();

        // [WHEN] The overview is reopened by the same user.
        Clear(IRS1099VendorOverview);
        IRS1099VendorOverview.OpenView();

        // [THEN] All three selectors and their calculated results are restored.
        IRS1099VendorOverview.IRSReportingPeriodNoField.AssertEquals(PeriodNo);
        IRS1099VendorOverview.VendorNoFilterField.AssertEquals(VendorLedgerEntry."Vendor No.");
        IRS1099VendorOverview.FormNoFilterField.AssertEquals(OtherFormNo);
        VerifyOverviewRow(IRS1099VendorOverview, VendorLedgerEntry."Vendor No.", OtherFormNo, OtherFormBoxNo, 0, 300);
        IRS1099VendorOverview.VendorNoFilterField.SetValue('');
        IRS1099VendorOverview.IRSReportingPeriodNoField.SetValue('');
        IRS1099VendorOverview.Close();
        LibraryVariableStorage.AssertEmpty();
    end;

    [Test]
    [HandlerFunctions('OverviewLineDetailsHandler')]
    procedure OverviewDetailsAllocateAcrossYears()
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        IRS1099VendorOverview: TestPage "IRS 1099 Vendor Overview";
        PeriodNo: array[2] of Code[20];
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 662605] Overview details show each year's paid contribution without changing invoice liability.
        Initialize();

        // [GIVEN] Invoice "I" is 20000, liable for 15000, paid 11000 in 2025 and 8000 in 2026.
        MockCrossYearOverviewInvoice(VendorLedgerEntry, PeriodNo[1], PeriodNo[2]);
        SetCollectOverviewDetails(false);
        IRS1099VendorOverview.OpenView();
        IRS1099VendorOverview.IRSReportingPeriodNoField.SetValue(PeriodNo[1]);
        IRS1099VendorOverview.VendorNoFilterField.SetValue(VendorLedgerEntry."Vendor No.");

        // [WHEN] The form filter is set for 2025.
        IRS1099VendorOverview.FormNoFilterField.SetValue(VendorLedgerEntry."IRS 1099 Form No.");

        // [THEN] Both the overview and its sole detail contribute 8250; invoice liability remains 15000.
        VerifyOverviewAllocationAndDetails(IRS1099VendorOverview, VendorLedgerEntry, 8250);

        // [WHEN] The reporting period is changed to 2026.
        IRS1099VendorOverview.IRSReportingPeriodNoField.SetValue(PeriodNo[2]);

        // [THEN] Both the overview and its sole detail contribute 6000, retaining invoice dates and liability.
        VerifyOverviewAllocationAndDetails(IRS1099VendorOverview, VendorLedgerEntry, 6000);
        IRS1099VendorOverview.VendorNoFilterField.SetValue('');
        IRS1099VendorOverview.IRSReportingPeriodNoField.SetValue('');
        IRS1099VendorOverview.Close();
        LibraryVariableStorage.AssertEmpty();
    end;

    local procedure Initialize()
    begin
        LibraryVariableStorage.Clear();
        LibrarySetupStorage.Restore();
        LibraryIRSReportingPeriod.RemoveAllReportingPeriodsWithRelatedData();
        if not IsInitialized then begin
            LibrarySetupStorage.SaveGeneralLedgerSetup();
            LibrarySetupStorage.Save(Database::"IRS Forms Setup");
        end;
        LibraryERM.SetAllowPostingFromTo(WorkDate(), WorkDate());
        LibraryTestInitialize.OnTestInitialize(Codeunit::"IRS 1099 Form Calc. Tests");
        if IsInitialized then
            exit;
        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"IRS 1099 Form Calc. Tests");

        IsInitialized := true;
        Commit();
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"IRS 1099 Form Calc. Tests");
    end;

    local procedure CreateVendorLedgerEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; PostingDate: Date; DocumentType: Enum "Gen. Journal Document Type"; VendorNo: Code[20]; FormNo: Code[20]; FormBoxNo: Code[20]; Amount: Decimal)
    begin
        InsertVendorLedgerEntry(VendorLedgerEntry, PostingDate, DocumentType, LibraryUTUtility.GetNewCode10(), VendorNo, 0, FormNo, FormBoxNo, Amount);
    end;

    local procedure InsertVendorLedgerEntry(var VendorLedgerEntry: Record "Vendor Ledger Entry"; PostingDate: Date; DocumentType: Enum "Gen. Journal Document Type"; DocumentNo: Code[20]; VendorNo: Code[20]; TransactionNo: Integer; FormNo: Code[20]; FormBoxNo: Code[20]; Amount: Decimal)
    var
        RecRef: RecordRef;
    begin
        RecRef.GetTable(VendorLedgerEntry);
        VendorLedgerEntry."Entry No." :=
            LibraryUtility.GetNewLineNo(RecRef, VendorLedgerEntry.FieldNo("Entry No."));
        VendorLedgerEntry."Document No." := DocumentNo;
        VendorLedgerEntry."Document Type" := DocumentType;
        VendorLedgerEntry."Vendor No." := VendorNo;
        VendorLedgerEntry."Posting Date" := PostingDate;
        VendorLedgerEntry.Open := true;
        VendorLedgerEntry."Transaction No." := TransactionNo;
        VendorLedgerEntry."IRS 1099 Subject For Reporting" := true;
        VendorLedgerEntry."IRS 1099 Reporting Period" :=
            LibraryIRSReportingPeriod.GetReportingPeriod(VendorLedgerEntry."Posting Date", VendorLedgerEntry."Posting Date");
        VendorLedgerEntry."IRS 1099 Form No." := FormNo;
        VendorLedgerEntry."IRS 1099 Form Box No." := FormBoxNo;
        vendorLedgerEntry."IRS 1099 Reporting Amount" := -Amount;
        VendorLedgerEntry.Insert();
    end;

    local procedure CreateDetailedVendorLedgerEntry(VendorLedgerEntryNo: BigInteger; AppliedVendLedgerEntryNo: BigInteger; EntryType: Enum "Detailed CV Ledger Entry Type"; VendorNo: Code[20]; Amount: Decimal; LedgerEntryAmount: Boolean)
    begin
        InsertDetailedVendorLedgerEntry(
          VendorLedgerEntryNo, AppliedVendLedgerEntryNo, EntryType, VendorNo, 0, Amount, LedgerEntryAmount);
    end;

    local procedure InsertDetailedVendorLedgerEntry(VendorLedgerEntryNo: BigInteger; AppliedVendLedgerEntryNo: BigInteger; EntryType: Enum "Detailed CV Ledger Entry Type"; VendorNo: Code[20]; TransactionNo: Integer; NewAmount: Decimal; LedgerEntryAmount: Boolean)
    var
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        RecRef: RecordRef;
    begin
        RecRef.GetTable(DetailedVendorLedgEntry);
        DetailedVendorLedgEntry."Entry No." :=
            LibraryUtility.GetNewLineNo(RecRef, DetailedVendorLedgEntry.FieldNo("Entry No."));
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := VendorLedgerEntryNo;
        DetailedVendorLedgEntry."Ledger Entry Amount" := LedgerEntryAmount;
        DetailedVendorLedgEntry."Applied Vend. Ledger Entry No." := AppliedVendLedgerEntryNo;
        DetailedVendorLedgEntry."Entry Type" := EntryType;
        DetailedVendorLedgEntry."Vendor No." := VendorNo;
        DetailedVendorLedgEntry.Amount := NewAmount;
        DetailedVendorLedgEntry."Amount (LCY)" := NewAmount;
        DetailedVendorLedgEntry."Transaction No." := TransactionNo;
        DetailedVendorLedgEntry.Insert();
    end;

    local procedure MockAppliedOverviewPayment(VendorLedgerEntry: Record "Vendor Ledger Entry"; PostingDate: Date; Amount: Decimal)
    var
        PaymentVendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        CreateVendorLedgerEntry(
            PaymentVendorLedgerEntry, PostingDate, PaymentVendorLedgerEntry."Document Type"::Payment,
            VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."IRS 1099 Form Box No.", 0);
        CreateDetailedVendorLedgerEntry(
            PaymentVendorLedgerEntry."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Initial Entry",
            VendorLedgerEntry."Vendor No.", Amount, true);
        InsertDetailedVendorLedgerEntry(
            VendorLedgerEntry."Entry No.", VendorLedgerEntry."Entry No.", DetailedVendorLedgEntry."Entry Type"::Application,
            VendorLedgerEntry."Vendor No.", PaymentVendorLedgerEntry."Entry No.", Amount, false);
        InsertDetailedVendorLedgerEntry(
            PaymentVendorLedgerEntry."Entry No.", VendorLedgerEntry."Entry No.", DetailedVendorLedgEntry."Entry Type"::Application,
            VendorLedgerEntry."Vendor No.", PaymentVendorLedgerEntry."Entry No.", -Amount, false);
    end;

    local procedure MockCrossYearOverviewInvoice(var VendorLedgerEntry: Record "Vendor Ledger Entry"; var FirstPeriodNo: Code[20]; var SecondPeriodNo: Code[20])
    var
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendorNo: Code[20];
    begin
        FirstPeriodNo := LibraryIRSReportingPeriod.CreateReportingPeriod(DMY2Date(1, 1, 2025), DMY2Date(31, 12, 2025));
        SecondPeriodNo := LibraryIRSReportingPeriod.CreateReportingPeriod(DMY2Date(1, 1, 2026), DMY2Date(31, 12, 2026));
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(DMY2Date(1, 1, 2025), DMY2Date(31, 12, 2025));
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(DMY2Date(1, 1, 2025), DMY2Date(31, 12, 2025), FormNo);
        LibraryIRS1099FormBox.CreateSpecificFormInReportingPeriod(DMY2Date(1, 1, 2026), DMY2Date(31, 12, 2026), FormNo);
        LibraryIRS1099FormBox.CreateSpecificFormBoxInReportingPeriod(
            DMY2Date(1, 1, 2026), DMY2Date(31, 12, 2026), FormNo, FormBoxNo);
        VendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(
            DMY2Date(1, 1, 2025), DMY2Date(31, 12, 2025), FormNo, FormBoxNo);
        MockOverviewInvoice(VendorLedgerEntry, DMY2Date(15, 1, 2025), VendorNo, FormNo, FormBoxNo, 20000, 15000);
        MockAppliedOverviewPayment(VendorLedgerEntry, DMY2Date(15, 12, 2025), 11000);
        MockAppliedOverviewPayment(VendorLedgerEntry, DMY2Date(15, 1, 2026), 8000);
    end;

    local procedure MockOverviewInvoice(var VendorLedgerEntry: Record "Vendor Ledger Entry"; PostingDate: Date; VendorNo: Code[20]; FormNo: Code[20]; FormBoxNo: Code[20]; InvoiceAmount: Decimal; ReportingAmount: Decimal)
    var
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        CreateVendorLedgerEntry(
            VendorLedgerEntry, PostingDate, VendorLedgerEntry."Document Type"::Invoice,
            VendorNo, FormNo, FormBoxNo, InvoiceAmount);
        VendorLedgerEntry."Document Date" := PostingDate - 1;
        VendorLedgerEntry."IRS 1099 Reporting Amount" := -ReportingAmount;
        VendorLedgerEntry.Modify();
        CreateDetailedVendorLedgerEntry(
            VendorLedgerEntry."Entry No.", 0, DetailedVendorLedgEntry."Entry Type"::"Initial Entry",
            VendorNo, -InvoiceAmount, true);
    end;

    local procedure MockPaidOverviewInvoice(var VendorLedgerEntry: Record "Vendor Ledger Entry"; var PeriodNo: Code[20]; PostingDate: Date)
    var
        FormNo: Code[20];
        FormBoxNo: Code[20];
        VendorNo: Code[20];
    begin
        PeriodNo := LibraryIRSReportingPeriod.CreateOneDayReportingPeriod(PostingDate);
        FormNo := LibraryIRS1099FormBox.CreateSingleFormInReportingPeriod(PostingDate);
        FormBoxNo := LibraryIRS1099FormBox.CreateSingleFormBoxInReportingPeriod(PostingDate, FormNo);
        VendorNo := LibraryIRS1099FormBox.CreateVendorNoWithFormBoxForNonPosting(PostingDate, FormNo, FormBoxNo);
        MockOverviewInvoice(VendorLedgerEntry, PostingDate, VendorNo, FormNo, FormBoxNo, 1000, 1000);
        MockAppliedOverviewPayment(VendorLedgerEntry, PostingDate, 1000);
    end;

    local procedure SetCollectOverviewDetails(CollectDetails: Boolean)
    var
        IRSFormsSetup: Record "IRS Forms Setup";
    begin
        IRSFormsSetup.Get();
        IRSFormsSetup.Validate("Collect Details For Line", CollectDetails);
        IRSFormsSetup.Modify(true);
    end;

    local procedure VerifyFilteredOverviewBuffer(var TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary; VendorLedgerEntry: Record "Vendor Ledger Entry"; ExpectedReportingAmount: Decimal; FilterError: Text)
    begin
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.AreEqual(1, TempVendFormBoxBuffer.Count(), FilterError);
        TempVendFormBoxBuffer.FindFirst();
        Assert.AreEqual(VendorLedgerEntry."Vendor No.", TempVendFormBoxBuffer."Vendor No.", OverviewVendorRetainedErr);
        Assert.AreEqual(VendorLedgerEntry."IRS 1099 Form No.", TempVendFormBoxBuffer."Form No.", OverviewFormRetainedErr);
        Assert.AreEqual(VendorLedgerEntry."IRS 1099 Form Box No.", TempVendFormBoxBuffer."Form Box No.", OverviewFormBoxRetainedErr);
        Assert.AreEqual(1000, TempVendFormBoxBuffer.Amount, OverviewInvoiceAmountErr);
        Assert.AreEqual(ExpectedReportingAmount, TempVendFormBoxBuffer."Reporting Amount", OverviewAdjustmentAmountErr);
    end;

    local procedure VerifyOverviewAllocationAndDetails(var IRS1099VendorOverview: TestPage "IRS 1099 Vendor Overview"; VendorLedgerEntry: Record "Vendor Ledger Entry"; ExpectedAmount: Decimal)
    var
        IRSFormsSetup: Record "IRS Forms Setup";
        OverviewAmount: Decimal;
    begin
        VerifyOverviewRow(
            IRS1099VendorOverview, VendorLedgerEntry."Vendor No.", VendorLedgerEntry."IRS 1099 Form No.",
            VendorLedgerEntry."IRS 1099 Form Box No.", ExpectedAmount, ExpectedAmount);
        IRS1099VendorOverview.First();
        OverviewAmount := IRS1099VendorOverview.Amount.AsDecimal();
        IRS1099VendorOverview.Amount.Drilldown();
        Assert.IsTrue(LibraryVariableStorage.DequeueBoolean(), OverviewDetailMissingErr);
        Assert.AreEqual(VendorLedgerEntry."Entry No.", LibraryVariableStorage.DequeueInteger(), OverviewDetailInvoiceErr);
        Assert.AreEqual(OverviewAmount, LibraryVariableStorage.DequeueDecimal(), OverviewDetailContributionErr);
        Assert.AreEqual(15000, Abs(LibraryVariableStorage.DequeueDecimal()), OverviewInvoiceLiabilityErr);
        Assert.AreEqual(VendorLedgerEntry."Posting Date", LibraryVariableStorage.DequeueDate(), OverviewPostingDateErr);
        Assert.AreEqual(VendorLedgerEntry."Document Date", LibraryVariableStorage.DequeueDate(), OverviewDocumentDateErr);
        Assert.AreEqual(VendorLedgerEntry."Document No.", LibraryVariableStorage.DequeueText(), OverviewDocumentNoErr);
        Assert.IsFalse(LibraryVariableStorage.DequeueBoolean(), OverviewDetailCountErr);
        VendorLedgerEntry.Get(VendorLedgerEntry."Entry No.");
        Assert.AreEqual(15000, Abs(VendorLedgerEntry."IRS 1099 Reporting Amount"), OverviewStoredLiabilityErr);
        IRSFormsSetup.Get();
        Assert.IsFalse(IRSFormsSetup."Collect Details For Line", OverviewCollectDetailsErr);
    end;

    local procedure VerifyOverviewInvoiceEligible(VendorLedgerEntry: Record "Vendor Ledger Entry"; PeriodNo: Code[20]; ExpectedAmount: Decimal)
    var
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
    begin
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(
            TempVendFormBoxBuffer, PeriodNo, VendorLedgerEntry."IRS 1099 Form No.", VendorLedgerEntry."Vendor No.");
        TempVendFormBoxBuffer.Reset();
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.AreEqual(1, TempVendFormBoxBuffer.Count(), OverviewEligibleInvoiceErr);
        TempVendFormBoxBuffer.FindFirst();
        Assert.AreEqual(ExpectedAmount, TempVendFormBoxBuffer.Amount, OverviewPaidAmountErr);
    end;

    local procedure VerifyOverviewRow(var IRS1099VendorOverview: TestPage "IRS 1099 Vendor Overview"; VendorNo: Code[20]; FormNo: Code[20]; FormBoxNo: Code[20]; ExpectedAmount: Decimal; ExpectedReportingAmount: Decimal)
    var
        TempVendFormBoxBuffer: Record "IRS 1099 Vend. Form Box Buffer" temporary;
        PeriodNo: Code[20];
    begin
        Assert.IsTrue(IRS1099VendorOverview.First(), OverviewSelectedRowErr);
        IRS1099VendorOverview."Vendor No.".AssertEquals(VendorNo);
        IRS1099VendorOverview."Form No.".AssertEquals(FormNo);
        IRS1099VendorOverview."Form Box No.".AssertEquals(FormBoxNo);
        IRS1099VendorOverview.Amount.AssertEquals(ExpectedAmount);
        Assert.IsFalse(IRS1099VendorOverview.Next(), OverviewExactSelectorsErr);
        PeriodNo := CopyStr(IRS1099VendorOverview.IRSReportingPeriodNoField.Value, 1, MaxStrLen(PeriodNo));
        LibraryIRS1099FormBox.GetVendorFormBoxAmount(TempVendFormBoxBuffer, PeriodNo, FormNo, VendorNo);
        TempVendFormBoxBuffer.SetRange("Buffer Type", TempVendFormBoxBuffer."Buffer Type"::Amount);
        Assert.RecordCount(TempVendFormBoxBuffer, 1);
        TempVendFormBoxBuffer.FindFirst();
        Assert.AreEqual(ExpectedReportingAmount, TempVendFormBoxBuffer."Reporting Amount", OverviewSelectedReportingAmountErr);
    end;

    [ModalPageHandler]
    procedure CancelOverviewFormLookupHandler(var IRS1099Forms: TestPage "IRS 1099 Forms")
    begin
        IRS1099Forms.Cancel().Invoke();
    end;

    [ModalPageHandler]
    procedure OverviewLineDetailsHandler(var IRS1099FormDocLineDetails: TestPage "IRS 1099 Form Doc Line Details")
    begin
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails.First());
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails."Vendor Ledger Entry No.".AsInteger());
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails."Calculated Amount".AsDecimal());
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails."IRS 1099 Reporting Amount".AsDecimal());
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails."Posting Date".AsDate());
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails."Document Date".AsDate());
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails."Document No.".Value);
        LibraryVariableStorage.Enqueue(IRS1099FormDocLineDetails.Next());
    end;

    [ModalPageHandler]
    procedure SelectOverviewFormLookupHandler(var IRS1099Forms: TestPage "IRS 1099 Forms")
    begin
        IRS1099Forms.GoToKey(LibraryVariableStorage.DequeueText(), LibraryVariableStorage.DequeueText());
        IRS1099Forms.OK().Invoke();
    end;
}