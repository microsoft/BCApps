// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.PaymentTerms;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Finance.VAT.Ledger;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Payables;
using Microsoft.Purchases.Posting;
using Microsoft.Purchases.Vendor;
using Microsoft.Upgrade;
using Microsoft.Utilities;
using System.TestLibraries.Upgrade;
using System.TestLibraries.Utilities;
using System.Upgrade;

codeunit 134501 "ERM Installment Purchase"
{
    Subtype = Test;
    TestPermissions = NonRestrictive;
    EventSubscriberInstance = Manual;

    trigger OnRun()
    begin
        // [FEATURE] [Payment Installments] [Purchase]
    end;

    var
        Assert: Codeunit Assert;
        LibraryERM: Codeunit "Library - ERM";
        LibraryInstallments: Codeunit "Library - ERM Installments";
        LibraryPurchase: Codeunit "Library - Purchase";
        LibraryUtility: Codeunit "Library - Utility";
        FailurePlanID: Guid;
        ForcedFailureErr: Label 'Forced failure after the second purchase installment.';

    [Test]
    procedure DisabledFeatureIgnoresGlobalRulesForPurchaseInvoiceAndJournal()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        GenJournalLine: Record "Gen. Journal Line";
        OrdinaryTerms: Record "Payment Terms";
        PurchaseInstallmentPosting: Codeunit "Purchase Installment Posting";
        InstallmentTermsCode: Code[10];
    begin
        // [SCENARIO] Disabled global rules neither create a purchase schedule nor restrict ordinary journal use.
        // [GIVEN] An ordinary purchase invoice and disabled global installment rules.
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, '');
        InstallmentTermsCode := PurchaseHeader."Payment Terms Code";
        LibraryERM.CreatePaymentTerms(OrdinaryTerms);
        PurchaseHeader.Validate("Payment Terms Code", OrdinaryTerms.Code);
        PurchaseHeader.Modify(true);
        LibraryInstallments.SetFeatureEnabled(false);

        // [WHEN] Installment payment terms are selected while the feature is disabled.
        PurchaseHeader.Validate("Payment Terms Code", InstallmentTermsCode);
        PurchaseHeader.Modify(true);
        // [THEN] No global plan is created and ordinary vendor journal validation accepts the terms.
        Assert.IsTrue(IsNullGuid(PurchaseHeader."Installment Plan ID"), 'Disabled global rules must not create a purchase installment plan.');
        GenJournalLine."Account Type" := GenJournalLine."Account Type"::Vendor;
        GenJournalLine."Document Type" := GenJournalLine."Document Type"::Invoice;
        GenJournalLine."Payment Terms Code" := InstallmentTermsCode;
        PurchaseInstallmentPosting.CheckJournalLine(GenJournalLine);
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry.SetRange("Vendor No.", PurchInvHeader."Pay-to Vendor No.");
        VendorLedgerEntry.SetRange("Document No.", PurchInvHeader."No.");
        VendorLedgerEntry.SetRange("Document Type", VendorLedgerEntry."Document Type"::Invoice);
        Assert.RecordCount(VendorLedgerEntry, 1);
        VendorLedgerEntry.FindFirst();
        Assert.IsTrue(IsNullGuid(VendorLedgerEntry."Installment Plan ID"), 'Disabled global rules must preserve ordinary invoice posting.');
        VerifyInvoiceBalance(PurchInvHeader, 125, false);
    end;

    [Test]
    procedure PurchaseInvoicePostsOnePayablePerInstallment()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        Plan: Record "Purchase Installment Plan";
        PlanLine: Record "Purchase Installment Plan Line";
        TempPlanLine: Record "Purchase Installment Plan Line" temporary;
        PurchaseInstallmentMgt: Codeunit "Purchase Installment Mgt.";
        PostedInvoiceNo: Code[20];
        PlanID: Guid;
        AnchorEntryNo: BigInteger;
        InstallmentNo: Integer;
    begin
        // [SCENARIO] Posting a purchase installment invoice creates one payable per previewed obligation.
        // [GIVEN] A purchase invoice with a three-installment draft schedule.
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, '');
        PlanID := PurchaseHeader."Installment Plan ID";
        Assert.IsFalse(IsNullGuid(PlanID), 'A purchase invoice with installment terms must own a purchase plan.');
        PurchaseInstallmentMgt.CalculatePreview(PurchaseHeader, TempPlanLine);
        Assert.AreEqual(3, TempPlanLine.Count(), 'The purchase preview must contain one line per installment.');

        // [WHEN] The purchase invoice is posted.
        PostedInvoiceNo := LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true);

        // [THEN] The posted plan owns three vendor entries sharing the invoice anchor and matching each schedule line.
        PurchInvHeader.Get(PostedInvoiceNo);
        PurchInvHeader.TestField("Installment Plan ID", PlanID);
        Plan.Get(PlanID);
        Plan.TestField(Status, Plan.Status::Posted);
        Plan.TestField("Posted Invoice No.", PostedInvoiceNo);
        VendorLedgerEntry.SetRange("Installment Plan ID", PlanID);
        Assert.AreEqual(3, VendorLedgerEntry.Count(), 'Posting must create one vendor ledger entry per installment.');
        PlanLine.SetCurrentKey("Plan ID", "Installment No.");
        PlanLine.SetRange("Plan ID", PlanID);
        PlanLine.FindSet();
        AnchorEntryNo := 0;
        repeat
            InstallmentNo += 1;
            PlanLine.TestField("Installment No.", InstallmentNo);
            VendorLedgerEntry.SetRange("Installment No.", InstallmentNo);
            VendorLedgerEntry.FindFirst();
            VendorLedgerEntry.TestField("Document No.", PostedInvoiceNo);
            VendorLedgerEntry.TestField("Installment Plan ID", PlanID);
            VendorLedgerEntry.TestField("No. of Installments", 3);
            PlanLine.TestField("Vendor Ledger Entry No.", VendorLedgerEntry."Entry No.");
            if AnchorEntryNo = 0 then
                AnchorEntryNo := VendorLedgerEntry."Invoice Entry No.";
            VendorLedgerEntry.TestField("Invoice Entry No.", AnchorEntryNo);
        until PlanLine.Next() = 0;
        VerifyPostedSchedule(PurchInvHeader, TempPlanLine);
        VerifyAccounting(PurchInvHeader, PurchaseLine."No.", 100, 25);
    end;

    [Test]
    procedure DiscountedPostingPreservesPreviewAndPostsPurchasesAndVATOnce()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        TempPreview: Record "Purchase Installment Plan Line" temporary;
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PurchCalcDiscByType: Codeunit "Purch - Calc Disc. By Type";
        PurchaseInstallmentMgt: Codeunit "Purchase Installment Mgt.";
    begin
        // [SCENARIO] Invoice discount and VAT are posted once while every payable matches the preview.
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, '');
        PurchCalcDiscByType.ApplyInvDiscBasedOnAmt(10, PurchaseHeader);
        PurchaseInstallmentMgt.CalculatePreview(PurchaseHeader, TempPreview);

        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        VerifyPostedSchedule(Invoice, TempPreview);
        VerifyAccounting(Invoice, PurchaseLine."No.", 90, 22.5);
        VendorLedgerEntry.SetRange("Installment Plan ID", Invoice."Installment Plan ID");
        VendorLedgerEntry.CalcSums("Purchase (LCY)", "Inv. Discount (LCY)");
        Assert.AreEqual(-90, VendorLedgerEntry."Purchase (LCY)", 'Purchase statistics must not be multiplied by the number of installments.');
        Assert.AreEqual(-10, VendorLedgerEntry."Inv. Discount (LCY)", 'Invoice discount statistics must reconcile to the invoice.');
        VerifyInvoiceBalance(Invoice, 112.5, false);
    end;

    [Test]
    procedure ForeignCurrencyPostingPreservesIndependentLCYResidual()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        TempPreview: Record "Purchase Installment Plan Line" temporary;
        PlanLine: Record "Purchase Installment Plan Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        PurchaseInstallmentMgt: Codeunit "Purchase Installment Mgt.";
        CurrencyFactor: Decimal;
    begin
        // [SCENARIO] FCY posting preserves independently rounded document and LCY allocations.
        LibraryInstallments.CreatePurchaseInvoice(
            PurchaseHeader, PurchaseLine, LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 0.3, 0.3));
        PurchaseLine.Validate("Direct Unit Cost", 100.03);
        PurchaseLine.Modify(true);
        CurrencyFactor := PurchaseHeader."Currency Factor";
        PurchaseInstallmentMgt.CalculatePreview(PurchaseHeader, TempPreview);

        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        VerifyPostedSchedule(Invoice, TempPreview);
        PlanLine.Get(Invoice."Installment Plan ID", 30000);
        Assert.AreNotEqual(
            Round(PlanLine.Amount / CurrencyFactor, 0.01), PlanLine."Amount (LCY)",
            'The final LCY residual must not be derived from its rounded document-currency amount.');
        VendorLedgerEntry.SetRange("Installment Plan ID", Invoice."Installment Plan ID");
        VendorLedgerEntry.FindSet();
        repeat
            VendorLedgerEntry.TestField("Original Currency Factor", CurrencyFactor);
            VendorLedgerEntry.TestField("Adjusted Currency Factor", CurrencyFactor);
        until VendorLedgerEntry.Next() = 0;
    end;

    [Test]
    procedure FailureAfterSecondInstallmentRollsBackAndCanBeRetried()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        TempPreview: Record "Purchase Installment Plan Line" temporary;
        PurchaseInstallmentMgt: Codeunit "Purchase Installment Mgt.";
        PostingObserver: Codeunit "ERM Installment Purchase";
        PurchPost: Codeunit "Purch.-Post";
        PlanID: Guid;
        PostingNo: Code[20];
    begin
        // [SCENARIO] Failure after a later payable rolls back the complete transaction and permits one clean retry.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', false);
        PurchaseInstallmentMgt.CalculatePreview(PurchaseHeader, TempPreview);
        PreparePostingAttempt(PurchaseHeader);
        PlanID := PurchaseHeader."Installment Plan ID";
        PostingNo := PurchaseHeader."Posting No.";
        Commit();
        PostingObserver.SetFailurePlan(PlanID);
        BindSubscription(PostingObserver);
        PurchPost.SetSuppressCommit(true);

        asserterror PurchPost.Run(PurchaseHeader);

        Assert.ExpectedError(ForcedFailureErr);
        UnbindSubscription(PostingObserver);
        VerifyDraftAfterRollback(PlanID, PostingNo);
        PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        Clear(PurchPost);
        PurchPost.SetSuppressCommit(true);
        PurchPost.Run(PurchaseHeader);
        Invoice.Get(PostingNo);
        VerifyPostedSchedule(Invoice, TempPreview);
        VerifyAccounting(Invoice, PurchaseLine."No.", 100, 25);
        Invoice.SetRange("Installment Plan ID", PlanID);
        Assert.RecordCount(Invoice, 1);
    end;

    [Test]
    procedure PostingPreviewDoesNotPersistPayablesOrPostedSchedule()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchPost: Codeunit "Purch.-Post";
        PlanID: Guid;
        PostingNo: Code[20];
    begin
        // [SCENARIO] Preview rolls back posted ownership, every payable, and all financial entries.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', false);
        PreparePostingAttempt(PurchaseHeader);
        PlanID := PurchaseHeader."Installment Plan ID";
        PostingNo := PurchaseHeader."Posting No.";
        Commit();
        PurchPost.SetPreviewMode(true);

        asserterror PurchPost.Run(PurchaseHeader);

        Assert.ExpectedError('Preview mode.');
        VerifyDraftAfterRollback(PlanID, PostingNo);
    end;

    [Test]
    procedure PartialPaymentDiscountAndUnapplyPreserveOtherInstallments()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        OriginalLine: Record "Purchase Installment Plan Line";
        PlanLine: Record "Purchase Installment Plan Line";
        Entry: Record "Vendor Ledger Entry";
        DetailedEntry: Record "Detailed Vendor Ledg. Entry";
        VendorPostingGroup: Record "Vendor Posting Group";
        GLEntry: Record "G/L Entry";
        PaymentNo: Code[20];
    begin
        // [SCENARIO] Only the selected payable earns its discount; unapply preserves an earlier partial payment.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', true);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        OriginalLine.Get(Invoice."Installment Plan ID", 10000);

        PayInstallment(Invoice."Installment Plan ID", 1, 10, WorkDate());

        GetInstallment(Entry, Invoice."Installment Plan ID", 1);
        Entry.CalcFields("Remaining Amount");
        Entry.TestField("Remaining Amount", -31.67);
        Entry.TestField("Remaining Pmt. Disc. Possible", -0.83);
        FilterLastApplicationDetails(DetailedEntry, Entry);
        DetailedEntry.SetRange("Entry Type", DetailedEntry."Entry Type"::"Payment Discount");
        Assert.IsTrue(DetailedEntry.IsEmpty(), 'A partial payment must not earn a proportional discount.');
        PaymentNo := PayInstallment(Invoice."Installment Plan ID", 1, 30.84, WorkDate());
        VerifyRemaining(Invoice."Installment Plan ID", 1, 0);
        VerifyRemaining(Invoice."Installment Plan ID", 2, -41.67);
        VerifyRemaining(Invoice."Installment Plan ID", 3, -41.66);
        VerifyInvoiceBalance(Invoice, 83.33, false);
        VendorPostingGroup.Get(Entry."Vendor Posting Group");
        GLEntry.SetRange("G/L Account No.", VendorPostingGroup."Payment Disc. Credit Acc.");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(-0.83, GLEntry.Amount, 'The realized discount must reconcile to the native discount income account.');

        UnapplyEntry(Entry, WorkDate());

        VerifyRemaining(Invoice."Installment Plan ID", 1, -31.67);
        VerifyInvoiceBalance(Invoice, 115, false);
        Entry.Get(Entry."Entry No.");
        Entry.TestField("Remaining Pmt. Disc. Possible", -0.83);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, 'Unapplication must reverse the discount income.');
        PlanLine.Get(OriginalLine."Plan ID", OriginalLine."Line No.");
        Assert.AreEqual(OriginalLine.SystemId, PlanLine.SystemId, 'Settlement must retain the saved schedule identity.');
        Assert.AreEqual(OriginalLine.Amount, PlanLine.Amount, 'Settlement must not rewrite the original obligation.');
        Assert.AreEqual(
            OriginalLine."Original Pmt. Disc. Possible", PlanLine."Original Pmt. Disc. Possible",
            'Settlement must not rewrite the original discount allocation.');
        LibraryERM.FindVendorLedgerEntry(Entry, Entry."Document Type"::Payment, PaymentNo);
        Entry.CalcFields("Remaining Amount");
        Entry.TestField("Remaining Amount", 30.84);
    end;

    [Test]
    procedure LatePaymentDoesNotReceiveExpiredInstallmentDiscount()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        Entry: Record "Vendor Ledger Entry";
        DetailedEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        // [SCENARIO] Paying after the first installment discount date leaves the unpaid discount amount outstanding.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', true);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));

        PayInstallment(Invoice."Installment Plan ID", 1, 40.84, WorkDate() + 11);

        VerifyRemaining(Invoice."Installment Plan ID", 1, -0.83);
        VerifyRemaining(Invoice."Installment Plan ID", 2, -41.67);
        VerifyInvoiceBalance(Invoice, 84.16, false);
        GetInstallment(Entry, Invoice."Installment Plan ID", 1);
        FilterLastApplicationDetails(DetailedEntry, Entry);
        DetailedEntry.SetRange("Entry Type", DetailedEntry."Entry Type"::"Payment Discount");
        Assert.IsTrue(DetailedEntry.IsEmpty(), 'An expired installment discount must not be realized.');
    end;

    [Test]
    procedure MultiInstallmentPaymentUnapplyAndReapplyPreserveInvoiceBalances()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        PlanLine: Record "Purchase Installment Plan Line";
        Entry: Record "Vendor Ledger Entry";
        PaymentEntry: Record "Vendor Ledger Entry";
        TempApplyParameters: Record "Apply Unapply Parameters";
        VendEntryApplyPostedEntries: Codeunit "VendEntry-Apply Posted Entries";
        ApplicationID: Code[50];
        PaymentNo: Code[20];
        EntryNos: array[3] of BigInteger;
        Sequence: Integer;
    begin
        // [SCENARIO] Paying the anchor first does not close the invoice; a later multi-entry payment can be unapplied and reapplied.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', false);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        for Sequence := 1 to 3 do begin
            GetInstallment(Entry, Invoice."Installment Plan ID", Sequence);
            EntryNos[Sequence] := Entry."Entry No.";
        end;
        PayInstallment(Invoice."Installment Plan ID", 3, 41.66, WorkDate());
        VerifyInvoiceBalance(Invoice, 83.34, false);
        ApplicationID := LibraryUtility.GenerateGUID();
        for Sequence := 1 to 2 do begin
            Entry.Get(EntryNos[Sequence]);
            SelectEntry(Entry, ApplicationID, -41.67);
        end;

        PaymentNo := PostPayment(Entry, ApplicationID, 83.34, WorkDate());

        VerifyInvoiceBalance(Invoice, 0, true);
        LibraryERM.FindVendorLedgerEntry(PaymentEntry, PaymentEntry."Document Type"::Payment, PaymentNo);
        UnapplyEntry(PaymentEntry, WorkDate());
        VerifyInvoiceBalance(Invoice, 83.34, false);
        VerifyRemaining(Invoice."Installment Plan ID", 1, -41.67);
        VerifyRemaining(Invoice."Installment Plan ID", 2, -41.67);
        VerifyRemaining(Invoice."Installment Plan ID", 3, 0);
        ApplicationID := LibraryUtility.GenerateGUID();
        for Sequence := 1 to 2 do begin
            Entry.Get(EntryNos[Sequence]);
            SelectEntry(Entry, ApplicationID, -41.67);
        end;
        PaymentEntry.Get(PaymentEntry."Entry No.");
        PaymentEntry.Validate("Applying Entry", true);
        PaymentEntry.Validate("Applies-to ID", ApplicationID);
        PaymentEntry.Validate("Amount to Apply", 83.34);
        PaymentEntry.Modify(true);
        TempApplyParameters."Document No." := PaymentNo;
        TempApplyParameters."Posting Date" := WorkDate();
        Assert.IsTrue(VendEntryApplyPostedEntries.Apply(PaymentEntry, TempApplyParameters), 'The original payment must be reapplied.');
        VerifyInvoiceBalance(Invoice, 0, true);
        Entry.Reset();
        Entry.SetRange("Installment Plan ID", Invoice."Installment Plan ID");
        Assert.RecordCount(Entry, 3);
        for Sequence := 1 to 3 do begin
            GetInstallment(Entry, Invoice."Installment Plan ID", Sequence);
            Entry.TestField("Entry No.", EntryNos[Sequence]);
            Entry.TestField(Open, false);
            PlanLine.Get(Invoice."Installment Plan ID", Sequence * 10000);
            Entry.TestField("Due Date", PlanLine."Due Date");
            Entry.CalcFields("Original Amount", "Original Amt. (LCY)");
            Entry.TestField("Original Amount", -PlanLine.Amount);
            Entry.TestField("Original Amt. (LCY)", -PlanLine."Amount (LCY)");
        end;
    end;

    [Test]
    procedure ForeignCurrencyPaymentGainUnapplyAndReapplyPreserveAllocations()
    begin
        // [SCENARIO] A selected vendor payment realizes and reverses only its own installment exchange gain.
        VerifyForeignCurrencySettlement(2, 20.83);
    end;

    [Test]
    procedure ForeignCurrencyPaymentLossUnapplyAndReapplyPreserveAllocations()
    begin
        // [SCENARIO] A selected vendor payment realizes and reverses only its own installment exchange loss.
        VerifyForeignCurrencySettlement(0.5, -41.67);
    end;

    [Test]
    procedure CancelUnpaidPurchaseInvoiceClosesEveryInstallmentAndReversesAccounting()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        CancelledDocument: Record "Cancelled Document";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO] Cancelling an unpaid purchase invoice closes every payable and reverses purchases and VAT once.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', false);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        Commit();

        Assert.IsTrue(CorrectPostedPurchInvoice.CancelPostedInvoice(Invoice), 'Native purchase cancellation must succeed.');

        Assert.IsTrue(CancelledDocument.FindPurchCancelledInvoice(Invoice."No."), 'Cancellation must retain the original document link.');
        VerifyInvoiceBalance(Invoice, 0, true);
        VerifyRemaining(Invoice."Installment Plan ID", 1, 0);
        VerifyRemaining(Invoice."Installment Plan ID", 2, 0);
        VerifyRemaining(Invoice."Installment Plan ID", 3, 0);
        VerifyReversedAccounting(Invoice, CancelledDocument."Cancelled By Doc. No.", PurchaseLine."No.");
    end;

    [Test]
    procedure CorrectUnpaidPurchaseInvoiceCreatesIndependentFrozenSchedule()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        ReplacementHeader: Record "Purchase Header";
        ReplacementInvoice: Record "Purch. Inv. Header";
        OriginalLine: Record "Purchase Installment Plan Line";
        ReplacementLine: Record "Purchase Installment Plan Line";
        Rule: Record "Payment Term Installment";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO] Correction owns a new plan copied from posted terms, not subsequently changed reusable setup.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', false);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        OriginalLine.Get(Invoice."Installment Plan ID", 10000);
        Rule.Get(Invoice."Payment Terms Code", 10000);
        Evaluate(Rule."Due Date Calculation", '<90D>');
        Rule.Modify(true);
        Commit();

        CorrectPostedPurchInvoice.CancelPostedInvoiceStartNewInvoice(Invoice, ReplacementHeader);

        Assert.AreNotEqual(Invoice."Installment Plan ID", ReplacementHeader."Installment Plan ID", 'Replacement invoices must not reuse settled plans.');
        ReplacementLine.Get(ReplacementHeader."Installment Plan ID", 10000);
        Assert.AreEqual(
            OriginalLine."Due Date Calculation", ReplacementLine."Due Date Calculation",
            'Correction must retain the frozen installment rules.');
        ReplacementHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        ReplacementHeader.Modify(true);
        ReplacementInvoice.Get(LibraryPurchase.PostPurchaseDocument(ReplacementHeader, true, true));
        VerifyInvoiceBalance(Invoice, 0, true);
        VerifyInvoiceBalance(ReplacementInvoice, 125, false);
        VerifyRemaining(ReplacementInvoice."Installment Plan ID", 1, -41.67);
        VerifyRemaining(ReplacementInvoice."Installment Plan ID", 2, -41.67);
        VerifyRemaining(ReplacementInvoice."Installment Plan ID", 3, -41.66);
        ReplacementLine.Get(ReplacementInvoice."Installment Plan ID", 10000);
        Assert.AreNotEqual(
            OriginalLine."Vendor Ledger Entry No.", ReplacementLine."Vendor Ledger Entry No.",
            'A replacement must create independently owned payables.');
    end;

    [Test]
    procedure SelectedPurchaseCreditAndUnapplyPreserveEarlierPayments()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        CreditHeader: Record "Purchase Header";
        Entry: Record "Vendor Ledger Entry";
        CreditEntry: Record "Vendor Ledger Entry";
        DetailedEntry: Record "Detailed Vendor Ledg. Entry";
        PlanLine: Record "Purchase Installment Plan Line";
        OriginalDiscount: Decimal;
        CreditNo: Code[20];
    begin
        // [SCENARIO] A selected partial credit affects only its payable; unapply preserves an earlier payment and original terms.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', true);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        PayInstallment(Invoice."Installment Plan ID", 3, 10, WorkDate());
        CreateCreditCopy(Invoice, CreditHeader);
        GetInstallment(Entry, Invoice."Installment Plan ID", 2);
        OriginalDiscount := Entry."Remaining Pmt. Disc. Possible";
        SetCreditAmountAndApplication(CreditHeader, Entry, 20);

        CreditNo := LibraryPurchase.PostPurchaseDocument(CreditHeader, true, true);

        VerifyRemaining(Invoice."Installment Plan ID", 1, -41.67);
        VerifyRemaining(Invoice."Installment Plan ID", 2, -21.67);
        VerifyRemaining(Invoice."Installment Plan ID", 3, -31.66);
        VerifyInvoiceBalance(Invoice, 95, false);
        LibraryERM.FindVendorLedgerEntry(CreditEntry, CreditEntry."Document Type"::"Credit Memo", CreditNo);
        Assert.IsTrue(IsNullGuid(CreditEntry."Installment Plan ID"), 'Credits must remain one native entry, not create mirrored schedules.');
        DetailedEntry.SetRange("Document No.", CreditNo);
        DetailedEntry.SetRange("Entry Type", DetailedEntry."Entry Type"::"Payment Discount");
        Assert.IsTrue(DetailedEntry.IsEmpty(), 'A purchase credit must not realize a cash payment discount.');

        UnapplyEntry(CreditEntry, WorkDate());

        VerifyRemaining(Invoice."Installment Plan ID", 2, -41.67);
        VerifyRemaining(Invoice."Installment Plan ID", 3, -31.66);
        VerifyInvoiceBalance(Invoice, 115, false);
        Entry.Get(Entry."Entry No.");
        Entry.TestField("Remaining Pmt. Disc. Possible", OriginalDiscount);
        PlanLine.Get(Invoice."Installment Plan ID", 20000);
        Assert.AreEqual(0.42, PlanLine."Original Pmt. Disc. Possible", 'Credits must not rewrite the original schedule discount.');
        CreditEntry.Get(CreditEntry."Entry No.");
        CreditEntry.CalcFields("Remaining Amount");
        CreditEntry.TestField("Remaining Amount", 20);
    end;

    [Test]
    procedure NativePurchaseCancellationRejectsPartlyPaidNonAnchorInstallment()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        CorrectPostedPurchInvoice: Codeunit "Correct Posted Purch. Invoice";
    begin
        // [SCENARIO] Paying a non-anchor installment must prevent automatic cancellation of the invoice.
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, '', false);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        PayInstallment(Invoice."Installment Plan ID", 1, 10, WorkDate());
        Commit();

        asserterror CorrectPostedPurchInvoice.CancelPostedInvoice(Invoice);

        Assert.ExpectedError('fully or partially paid');
        VerifyRemaining(Invoice."Installment Plan ID", 1, -31.67);
        VerifyRemaining(Invoice."Installment Plan ID", 2, -41.67);
        VerifyRemaining(Invoice."Installment Plan ID", 3, -41.66);
        VerifyInvoiceBalance(Invoice, 115, false);
    end;

    [Test]
    procedure VendorUpgradeInitializesOrdinaryEntriesAfterCustomerUpgrade()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        OrdinaryTerms: Record "Payment Terms";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        OriginalDetailedEntry: Record "Detailed Vendor Ledg. Entry";
        LibraryAssert: Codeunit "Library Assert";
        InstallmentLedgerUpgrade: Codeunit "Installment Ledger Upgrade";
        VendorModifiedAt: DateTime;
    begin
        // [SCENARIO] Vendor initialization runs independently of the completed customer upgrade and preserves financial and audit data.
        // [GIVEN] An ordinary posted invoice predates the vendor invoice-group fields.
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, '');
        LibraryERM.CreatePaymentTerms(OrdinaryTerms);
        PurchaseHeader.Validate("Payment Terms Code", OrdinaryTerms.Code);
        PurchaseHeader.Modify(true);
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        VendorLedgerEntry.Get(PurchInvHeader."Vendor Ledger Entry No.");
        VendorLedgerEntry."Invoice Entry No." := 0;
        VendorLedgerEntry.Modify();
        VendorModifiedAt := VendorLedgerEntry.SystemModifiedAt;
        DetailedVendorLedgEntry.SetRange("Vendor Ledger Entry No.", VendorLedgerEntry."Entry No.");
        DetailedVendorLedgEntry.ModifyAll("Invoice Entry No.", 0);
        DetailedVendorLedgEntry.FindFirst();
        OriginalDetailedEntry := DetailedVendorLedgEntry;
        PrepareVendorUpgradeAfterCustomerUpgrade();

        // [WHEN] The vendor upgrade runs after the customer upgrade has already completed.
        InstallmentLedgerUpgrade.UpgradeVendorInvoiceGroups();
        InstallmentLedgerUpgrade.UpgradeVendorInvoiceGroups();

        // [THEN] Ordinary entries use their own ledger anchor without changing amounts or audit timestamps.
        VendorLedgerEntry.Get(VendorLedgerEntry."Entry No.");
        VendorLedgerEntry.TestField("Invoice Entry No.", VendorLedgerEntry."Entry No.");
        LibraryAssert.AreEqualDateTime(VendorModifiedAt, VendorLedgerEntry.SystemModifiedAt, 'Initialization must preserve the vendor ledger audit timestamp.');
        DetailedVendorLedgEntry.Get(OriginalDetailedEntry."Entry No.");
        DetailedVendorLedgEntry.TestField("Invoice Entry No.", VendorLedgerEntry."Entry No.");
        Assert.AreEqual(OriginalDetailedEntry.Amount, DetailedVendorLedgEntry.Amount, 'Initialization must not change vendor amounts.');
        Assert.AreEqual(OriginalDetailedEntry."Amount (LCY)", DetailedVendorLedgEntry."Amount (LCY)", 'Initialization must not change vendor LCY amounts.');
        LibraryAssert.AreEqualDateTime(OriginalDetailedEntry.SystemModifiedAt, DetailedVendorLedgEntry.SystemModifiedAt, 'Initialization must preserve the detailed entry audit timestamp.');
    end;

    [Test]
    procedure VendorUpgradeRetriesIncompletePlansAndContinuesWithValidPlans()
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        PurchInvHeader: Record "Purch. Inv. Header";
        OtherPurchInvHeader: Record "Purch. Inv. Header";
        Plan: Record "Purchase Installment Plan";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        InstallmentLedgerUpgrade: Codeunit "Installment Ledger Upgrade";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
    begin
        // [SCENARIO] An inconsistent purchase plan does not block valid groups or permanently complete the vendor upgrade.
        // [GIVEN] A posted plan has inconsistent invoice identity, while another posted plan is valid.
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, '');
        PurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        Plan.Get(PurchInvHeader."Installment Plan ID");
        Plan."Posted Invoice SystemId" := CreateGuid();
        Plan.Modify();
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, '');
        OtherPurchInvHeader.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        ClearVendorInvoiceGroups(Plan.ID);
        ClearVendorInvoiceGroups(OtherPurchInvHeader."Installment Plan ID");
        PrepareVendorUpgradeAfterCustomerUpgrade();

        // [WHEN] The vendor upgrade encounters the inconsistent plan.
        InstallmentLedgerUpgrade.UpgradeVendorInvoiceGroups();

        // [THEN] The valid plan is grouped, but the incomplete upgrade remains retryable.
        Assert.IsFalse(UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetPurchaseInstallmentInvoiceGroupUpgradeTag()), 'An incomplete vendor backfill must not set its upgrade tag.');
        VerifyVendorInvoiceGroups(OtherPurchInvHeader);
        VendorLedgerEntry.SetRange("Installment Plan ID", Plan.ID);
        VendorLedgerEntry.FindSet();
        repeat
            VendorLedgerEntry.TestField("Invoice Entry No.", VendorLedgerEntry."Entry No.");
        until VendorLedgerEntry.Next() = 0;

        // [WHEN] The invoice identity is repaired and the upgrade is repeated.
        Plan."Posted Invoice SystemId" := PurchInvHeader.SystemId;
        Plan.Modify();
        InstallmentLedgerUpgrade.UpgradeVendorInvoiceGroups();
        InstallmentLedgerUpgrade.UpgradeVendorInvoiceGroups();

        // [THEN] Both groups retain their correct anchors and the vendor upgrade completes independently.
        Assert.IsTrue(UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetPurchaseInstallmentInvoiceGroupUpgradeTag()), 'A successful vendor backfill must set its own upgrade tag.');
        VerifyVendorInvoiceGroups(PurchInvHeader);
        VerifyVendorInvoiceGroups(OtherPurchInvHeader);
    end;

    [Test]
    procedure PurchaseInstallmentRetainsBigIntegerLedgerEntryNumbers()
    var
        PlanLine: Record "Purchase Installment Plan Line";
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
        PurchaseInstallmentPosting: Codeunit "Purchase Installment Posting";
        PurchaseInstallmentHistory: Codeunit "Purchase Installment History";
        EntryNo: BigInteger;
        DetailedEntryNo: BigInteger;
    begin
        // [SCENARIO] Recording and grouping a purchase installment preserves an entry number beyond the Integer range.
        // [GIVEN] A vendor installment and its initial detailed entry have a large ledger entry number.
        if VendorLedgerEntry.FindLast() then
            EntryNo := VendorLedgerEntry."Entry No.";
        if EntryNo < 2147483647 then
            EntryNo := 2147483647;
        EntryNo += 1;
        if DetailedVendorLedgEntry.FindLast() then
            DetailedEntryNo := DetailedVendorLedgEntry."Entry No.";
        DetailedEntryNo += 1;
        PlanLine."Plan ID" := CreateGuid();
        PlanLine."Line No." := 10000;
        PlanLine."Installment No." := 1;
        PlanLine.Amount := 100;
        PlanLine."Amount (LCY)" := 100;
        PlanLine.Insert();
        VendorLedgerEntry.Init();
        VendorLedgerEntry."Entry No." := EntryNo;
        VendorLedgerEntry."Installment Plan ID" := PlanLine."Plan ID";
        VendorLedgerEntry."Installment No." := PlanLine."Installment No.";
        VendorLedgerEntry."No. of Installments" := 1;
        VendorLedgerEntry.Insert();
        DetailedVendorLedgEntry.Init();
        DetailedVendorLedgEntry."Entry No." := DetailedEntryNo;
        DetailedVendorLedgEntry."Vendor Ledger Entry No." := EntryNo;
        DetailedVendorLedgEntry."Entry Type" := DetailedVendorLedgEntry."Entry Type"::"Initial Entry";
        DetailedVendorLedgEntry.Amount := -PlanLine.Amount;
        DetailedVendorLedgEntry."Amount (LCY)" := -PlanLine."Amount (LCY)";
        DetailedVendorLedgEntry.Insert();

        // [WHEN] The posted installment is recorded and its invoice group is restored.
        PurchaseInstallmentPosting.RecordPostedLine(PlanLine, VendorLedgerEntry, 1);
        ClearVendorInvoiceGroups(PlanLine."Plan ID");
        PurchaseInstallmentHistory.SetInvoiceGroup(PlanLine."Plan ID", EntryNo);

        // [THEN] The plan relation and both ledger group anchors retain the full entry number.
        PlanLine.Get(PlanLine."Plan ID", PlanLine."Line No.");
        PlanLine.TestField("Vendor Ledger Entry No.", EntryNo);
        PlanLine.Validate("Vendor Ledger Entry No.", EntryNo);
        VendorLedgerEntry.Get(EntryNo);
        VendorLedgerEntry.TestField("Invoice Entry No.", EntryNo);
        DetailedVendorLedgEntry.Get(DetailedEntryNo);
        DetailedVendorLedgEntry.TestField("Invoice Entry No.", EntryNo);
    end;

    local procedure CreateSettlementInvoice(var PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; CurrencyCode: Code[10]; WithDiscounts: Boolean)
    var
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
        PlanLine: Record "Purchase Installment Plan Line";
        GLSetup: Record "General Ledger Setup";
    begin
        LibraryInstallments.CreatePurchaseInvoice(PurchaseHeader, PurchaseLine, CurrencyCode);
        LibraryPurchase.CreateVendorPostingGroup(VendorPostingGroup);
        Vendor.Get(PurchaseHeader."Pay-to Vendor No.");
        Vendor.Validate("Vendor Posting Group", VendorPostingGroup.Code);
        Vendor.Validate("Block Payment Tolerance", true);
        Vendor.Modify(true);
        PurchaseHeader.Validate("Vendor Posting Group", VendorPostingGroup.Code);
        PurchaseHeader.Validate("Vendor Invoice No.", LibraryUtility.GenerateGUID());
        PurchaseHeader.Modify(true);
        GLSetup.Get();
        Clear(GLSetup."Payment Discount Grace Period");
        GLSetup.Modify(true);
        if WithDiscounts then
            exit;
        PlanLine.SetRange("Plan ID", PurchaseHeader."Installment Plan ID");
        PlanLine.FindSet(true);
        repeat
            PlanLine."Discount %" := 0;
            Clear(PlanLine."Discount Date Calculation");
            PlanLine.Modify(true);
        until PlanLine.Next() = 0;
    end;

    local procedure GetInstallment(var Entry: Record "Vendor Ledger Entry"; PlanID: Guid; Sequence: Integer)
    var
        PlanLine: Record "Purchase Installment Plan Line";
    begin
        PlanLine.SetRange("Plan ID", PlanID);
        PlanLine.SetRange("Installment No.", Sequence);
        PlanLine.FindFirst();
        Entry.Reset();
        Entry.Get(PlanLine."Vendor Ledger Entry No.");
    end;

    local procedure VerifyRemaining(PlanID: Guid; Sequence: Integer; ExpectedAmount: Decimal)
    var
        Entry: Record "Vendor Ledger Entry";
    begin
        GetInstallment(Entry, PlanID, Sequence);
        Entry.CalcFields("Remaining Amount");
        Entry.TestField("Remaining Amount", ExpectedAmount);
        Entry.TestField(Open, ExpectedAmount <> 0);
    end;

    local procedure VerifyInvoiceBalance(Invoice: Record "Purch. Inv. Header"; ExpectedRemaining: Decimal; ExpectedClosed: Boolean)
    begin
        Invoice.CalcFields("Remaining Amount", Closed);
        Assert.AreEqual(ExpectedRemaining, Invoice."Remaining Amount", 'The invoice balance must include every installment, not just its anchor.');
        Assert.AreEqual(ExpectedClosed, Invoice.Closed, 'The invoice must close only after every installment is settled.');
    end;

    local procedure VerifyPostedSchedule(Invoice: Record "Purch. Inv. Header"; var TempPreview: Record "Purchase Installment Plan Line" temporary)
    var
        Plan: Record "Purchase Installment Plan";
        PlanLine: Record "Purchase Installment Plan Line";
        Entry: Record "Vendor Ledger Entry";
        DetailedEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        Plan.Get(Invoice."Installment Plan ID");
        Plan.TestField(Status, Plan.Status::Posted);
        Plan.TestField("Posted Invoice SystemId", Invoice.SystemId);
        TempPreview.Reset();
        PlanLine.SetRange("Plan ID", Plan.ID);
        Assert.AreEqual(TempPreview.Count(), PlanLine.Count(), 'Posting must preserve every previewed obligation.');
        Entry.SetRange("Installment Plan ID", Plan.ID);
        Assert.AreEqual(TempPreview.Count(), Entry.Count(), 'Posting must not duplicate or omit a payable.');
        Entry.Reset();
        TempPreview.FindSet();
        repeat
            PlanLine.Get(Plan.ID, TempPreview."Line No.");
            PlanLine.TestField(Amount, TempPreview.Amount);
            PlanLine.TestField("Amount (LCY)", TempPreview."Amount (LCY)");
            PlanLine.TestField("Due Date", TempPreview."Due Date");
            PlanLine.TestField("Pmt. Discount Date", TempPreview."Pmt. Discount Date");
            PlanLine.TestField("Original Pmt. Disc. Possible", TempPreview."Original Pmt. Disc. Possible");
            Entry.Get(PlanLine."Vendor Ledger Entry No.");
            Entry.TestField("Installment Plan ID", Plan.ID);
            Entry.TestField("Installment No.", PlanLine."Installment No.");
            Entry.TestField("No. of Installments", TempPreview.Count());
            Entry.TestField("Invoice Entry No.", Invoice."Vendor Ledger Entry No.");
            Entry.TestField("Due Date", TempPreview."Due Date");
            Entry.TestField("Pmt. Discount Date", TempPreview."Pmt. Discount Date");
            Entry.TestField("Original Pmt. Disc. Possible", -TempPreview."Original Pmt. Disc. Possible");
            Entry.CalcFields("Original Amount", "Original Amt. (LCY)");
            Entry.TestField("Original Amount", -TempPreview.Amount);
            Entry.TestField("Original Amt. (LCY)", -TempPreview."Amount (LCY)");
            DetailedEntry.SetRange("Vendor Ledger Entry No.", Entry."Entry No.");
            DetailedEntry.SetRange("Entry Type", DetailedEntry."Entry Type"::"Initial Entry");
            Assert.RecordCount(DetailedEntry, 1);
            DetailedEntry.FindFirst();
            DetailedEntry.TestField(Amount, -TempPreview.Amount);
            DetailedEntry.TestField("Amount (LCY)", -TempPreview."Amount (LCY)");
            DetailedEntry.TestField("Initial Entry Due Date", TempPreview."Due Date");
        until TempPreview.Next() = 0;
        Invoice.TestField("Vendor Ledger Entry No.", PlanLine."Vendor Ledger Entry No.");
        PlanLine.SetRange("Plan ID", Plan.ID);
        PlanLine.CalcSums(Amount, "Amount (LCY)");
        Plan.TestField(Amount, PlanLine.Amount);
        Plan.TestField("Amount (LCY)", PlanLine."Amount (LCY)");
        VerifyInvoiceBalance(Invoice, Plan.Amount, false);
    end;

    local procedure VerifyAccounting(Invoice: Record "Purch. Inv. Header"; PurchaseAccountNo: Code[20]; ExpectedNetLCY: Decimal; ExpectedVATLCY: Decimal)
    var
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
        Vendor: Record Vendor;
        VendorPostingGroup: Record "Vendor Posting Group";
    begin
        GLEntry.SetRange("Document No.", Invoice."No.");
        GLEntry.SetRange("G/L Account No.", PurchaseAccountNo);
        Assert.RecordCount(GLEntry, 1);
        GLEntry.FindFirst();
        Assert.AreEqual(ExpectedNetLCY, GLEntry.Amount, 'Purchases must be posted once for the complete invoice.');
        VATEntry.SetRange("Document No.", Invoice."No.");
        VATEntry.SetRange(Type, VATEntry.Type::Purchase);
        Assert.RecordCount(VATEntry, 1);
        VATEntry.FindFirst();
        Assert.AreEqual(ExpectedNetLCY, VATEntry.Base, 'The VAT base must not be multiplied by the number of installments.');
        Assert.AreEqual(ExpectedVATLCY, VATEntry.Amount, 'VAT must be posted once for the complete invoice.');
        Vendor.Get(Invoice."Pay-to Vendor No.");
        VendorPostingGroup.Get(Vendor."Vendor Posting Group");
        GLEntry.SetRange("G/L Account No.", VendorPostingGroup."Payables Account");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(-(ExpectedNetLCY + ExpectedVATLCY), GLEntry.Amount, 'The payables control account must reconcile to all installments.');
        GLEntry.SetRange("G/L Account No.");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, 'The complete posting transaction must balance.');
    end;

    local procedure SelectEntry(var Entry: Record "Vendor Ledger Entry"; ApplicationID: Code[50]; Amount: Decimal)
    begin
        Entry."Applies-to ID" := ApplicationID;
        Entry."Amount to Apply" := Amount;
        Entry.Modify(true);
    end;

    local procedure PayInstallment(PlanID: Guid; Sequence: Integer; Amount: Decimal; PostingDate: Date): Code[20]
    var
        Entry: Record "Vendor Ledger Entry";
        ApplicationID: Code[50];
    begin
        GetInstallment(Entry, PlanID, Sequence);
        ApplicationID := LibraryUtility.GenerateGUID();
        SelectEntry(Entry, ApplicationID, -Amount);
        exit(PostPayment(Entry, ApplicationID, Amount, PostingDate));
    end;

    local procedure PostPayment(Entry: Record "Vendor Ledger Entry"; ApplicationID: Code[50]; Amount: Decimal; PostingDate: Date): Code[20]
    var
        GenJournalLine: Record "Gen. Journal Line";
        GenJournalTemplate: Record "Gen. Journal Template";
        GenJournalBatch: Record "Gen. Journal Batch";
    begin
        LibraryERM.FindGenJournalTemplate(GenJournalTemplate);
        LibraryERM.CreateGenJournalBatch(GenJournalBatch, GenJournalTemplate.Name);
        LibraryERM.CreateGeneralJnlLineWithBalAcc(
            GenJournalLine, GenJournalTemplate.Name, GenJournalBatch.Name, GenJournalLine."Document Type"::Payment,
            GenJournalLine."Account Type"::Vendor, Entry."Vendor No.",
            GenJournalLine."Bal. Account Type"::"G/L Account", LibraryERM.CreateGLAccountNo(), Amount);
        GenJournalLine.Validate("Posting Date", PostingDate);
        if Entry."Currency Code" <> '' then
            GenJournalLine.Validate("Currency Code", Entry."Currency Code");
        GenJournalLine.Validate("Applies-to ID", ApplicationID);
        GenJournalLine.Modify(true);
        LibraryERM.PostGeneralJnlLine(GenJournalLine);
        exit(GenJournalLine."Document No.");
    end;

    local procedure UnapplyEntry(Entry: Record "Vendor Ledger Entry"; PostingDate: Date)
    var
        DetailedEntry: Record "Detailed Vendor Ledg. Entry";
        TempApplyParameters: Record "Apply Unapply Parameters";
        VendEntryApplyPostedEntries: Codeunit "VendEntry-Apply Posted Entries";
    begin
        DetailedEntry.Get(VendEntryApplyPostedEntries.FindLastApplEntry(Entry."Entry No."));
        TempApplyParameters."Document No." := DetailedEntry."Document No.";
        TempApplyParameters."Posting Date" := PostingDate;
        VendEntryApplyPostedEntries.PostUnApplyVendorCommit(DetailedEntry, TempApplyParameters, false);
    end;

    local procedure FilterLastApplicationDetails(var DetailedEntry: Record "Detailed Vendor Ledg. Entry"; Entry: Record "Vendor Ledger Entry")
    var
        VendEntryApplyPostedEntries: Codeunit "VendEntry-Apply Posted Entries";
    begin
        DetailedEntry.Reset();
        DetailedEntry.Get(VendEntryApplyPostedEntries.FindLastApplEntry(Entry."Entry No."));
        DetailedEntry.TestField("Transaction No.");
        DetailedEntry.SetRange("Vendor No.", Entry."Vendor No.");
        DetailedEntry.SetRange("Transaction No.", DetailedEntry."Transaction No.");
    end;

    local procedure VerifyForeignCurrencySettlement(PaymentExchangeRate: Decimal; ExpectedGain: Decimal)
    var
        PurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        Invoice: Record "Purch. Inv. Header";
        OriginalLine: Record "Purchase Installment Plan Line";
        PlanLine: Record "Purchase Installment Plan Line";
        Entry: Record "Vendor Ledger Entry";
        PaymentEntry: Record "Vendor Ledger Entry";
        Currency: Record Currency;
        GLEntry: Record "G/L Entry";
        TempApplyParameters: Record "Apply Unapply Parameters";
        VendEntryApplyPostedEntries: Codeunit "VendEntry-Apply Posted Entries";
        ApplicationID: Code[50];
        PaymentNo: Code[20];
    begin
        CreateSettlementInvoice(PurchaseHeader, PurchaseLine, LibraryERM.CreateCurrencyWithExchangeRate(WorkDate(), 1, 1), false);
        Invoice.Get(LibraryPurchase.PostPurchaseDocument(PurchaseHeader, true, true));
        OriginalLine.Get(Invoice."Installment Plan ID", 10000);
        LibraryERM.CreateExchangeRate(Invoice."Currency Code", WorkDate() + 1, PaymentExchangeRate, 1);

        PaymentNo := PayInstallment(Invoice."Installment Plan ID", 1, OriginalLine.Amount, WorkDate() + 1);

        VerifyRemaining(Invoice."Installment Plan ID", 1, 0);
        VerifyInvoiceBalance(Invoice, 83.33, false);
        Currency.Get(Invoice."Currency Code");
        GLEntry.SetFilter("G/L Account No.", '%1|%2', Currency."Realized Gains Acc.", Currency."Realized Losses Acc.");
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(-ExpectedGain, GLEntry.Amount, 'Realized currency effects must belong only to the selected installment.');
        LibraryERM.FindVendorLedgerEntry(PaymentEntry, PaymentEntry."Document Type"::Payment, PaymentNo);

        UnapplyEntry(PaymentEntry, WorkDate() + 1);

        VerifyRemaining(Invoice."Installment Plan ID", 1, -OriginalLine.Amount);
        VerifyInvoiceBalance(Invoice, 125, false);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, 'Unapplication must reverse realized currency effects.');
        GetInstallment(Entry, Invoice."Installment Plan ID", 1);
        ApplicationID := LibraryUtility.GenerateGUID();
        SelectEntry(Entry, ApplicationID, -OriginalLine.Amount);
        PaymentEntry.Get(PaymentEntry."Entry No.");
        PaymentEntry.Validate("Applying Entry", true);
        PaymentEntry.Validate("Applies-to ID", ApplicationID);
        PaymentEntry.Validate("Amount to Apply", OriginalLine.Amount);
        PaymentEntry.Modify(true);
        TempApplyParameters."Document No." := PaymentNo;
        TempApplyParameters."Posting Date" := WorkDate() + 1;
        Assert.IsTrue(VendEntryApplyPostedEntries.Apply(PaymentEntry, TempApplyParameters), 'The original foreign-currency payment must be reapplied.');
        VerifyInvoiceBalance(Invoice, 83.33, false);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(-ExpectedGain, GLEntry.Amount, 'Reapplication must restore the realized currency posting.');
        PlanLine.Get(OriginalLine."Plan ID", OriginalLine."Line No.");
        Assert.AreEqual(OriginalLine.SystemId, PlanLine.SystemId, 'The schedule identity must survive foreign-currency settlement.');
        PlanLine.TestField(Amount, OriginalLine.Amount);
        PlanLine.TestField("Amount (LCY)", OriginalLine."Amount (LCY)");
        PlanLine.TestField("Vendor Ledger Entry No.", OriginalLine."Vendor Ledger Entry No.");
    end;

    local procedure CreateCreditCopy(Invoice: Record "Purch. Inv. Header"; var CreditHeader: Record "Purchase Header")
    var
        CopyDocumentMgt: Codeunit "Copy Document Mgt.";
    begin
        LibraryPurchase.CreatePurchHeader(CreditHeader, CreditHeader."Document Type"::"Credit Memo", Invoice."Pay-to Vendor No.");
        CopyDocumentMgt.SetProperties(true, false, false, false, false, false, false);
        CopyDocumentMgt.CopyPurchDoc("Purchase Document Type From"::"Posted Invoice", Invoice."No.", CreditHeader);
        CreditHeader.Validate("Vendor Cr. Memo No.", LibraryUtility.GenerateGUID());
        CreditHeader.Modify(true);
        Assert.IsTrue(IsNullGuid(CreditHeader."Installment Plan ID"), 'A copied credit must not own an invoice installment schedule.');
    end;

    local procedure SetCreditAmountAndApplication(var CreditHeader: Record "Purchase Header"; var Entry: Record "Vendor Ledger Entry"; Amount: Decimal)
    var
        PurchaseLine: Record "Purchase Line";
        ApplicationID: Code[50];
    begin
        PurchaseLine.SetRange("Document Type", CreditHeader."Document Type");
        PurchaseLine.SetRange("Document No.", CreditHeader."No.");
        PurchaseLine.SetRange(Type, PurchaseLine.Type::"G/L Account");
        PurchaseLine.FindFirst();
        PurchaseLine.Validate("Direct Unit Cost", Amount / (1 + PurchaseLine."VAT %" / 100));
        PurchaseLine.Modify(true);
        CreditHeader.Validate("Applies-to Doc. No.", '');
        ApplicationID := LibraryUtility.GenerateGUID();
        SelectEntry(Entry, ApplicationID, -Amount);
        CreditHeader.Validate("Applies-to ID", ApplicationID);
        CreditHeader.Modify(true);
    end;

    local procedure VerifyReversedAccounting(Invoice: Record "Purch. Inv. Header"; CreditNo: Code[20]; PurchaseAccountNo: Code[20])
    var
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
    begin
        GLEntry.SetFilter("Document No.", '%1|%2', Invoice."No.", CreditNo);
        GLEntry.SetRange("G/L Account No.", PurchaseAccountNo);
        Assert.RecordCount(GLEntry, 2);
        GLEntry.CalcSums(Amount);
        Assert.AreEqual(0, GLEntry.Amount, 'Cancellation must reverse purchases exactly once.');
        VATEntry.SetFilter("Document No.", '%1|%2', Invoice."No.", CreditNo);
        VATEntry.SetRange(Type, VATEntry.Type::Purchase);
        Assert.RecordCount(VATEntry, 2);
        VATEntry.CalcSums(Base, Amount);
        Assert.AreEqual(0, VATEntry.Base, 'Cancellation must reverse the original VAT base.');
        Assert.AreEqual(0, VATEntry.Amount, 'Cancellation must reverse VAT exactly once.');
    end;

    local procedure PreparePostingAttempt(var PurchaseHeader: Record "Purchase Header")
    begin
        PurchaseHeader.Receive := true;
        PurchaseHeader.Invoice := true;
        PurchaseHeader."Posting No." := LibraryUtility.GenerateGUID();
        PurchaseHeader.Modify(true);
    end;

    local procedure VerifyDraftAfterRollback(PlanID: Guid; PostingNo: Code[20])
    var
        Plan: Record "Purchase Installment Plan";
        PlanLine: Record "Purchase Installment Plan Line";
        Entry: Record "Vendor Ledger Entry";
        DetailedEntry: Record "Detailed Vendor Ledg. Entry";
        Invoice: Record "Purch. Inv. Header";
        GLEntry: Record "G/L Entry";
        VATEntry: Record "VAT Entry";
    begin
        Plan.Get(PlanID);
        Plan.TestField(Status, Plan.Status::Draft);
        Assert.IsTrue(IsNullGuid(Plan."Posted Invoice SystemId"), 'Posted ownership must roll back.');
        PlanLine.SetRange("Plan ID", PlanID);
        Assert.RecordCount(PlanLine, 3);
        PlanLine.SetFilter("Vendor Ledger Entry No.", '<>0');
        Assert.IsTrue(PlanLine.IsEmpty(), 'No partial payable links may survive rollback.');
        PlanLine.SetRange("Vendor Ledger Entry No.");
        PlanLine.SetFilter(Amount, '<>0');
        Assert.IsTrue(PlanLine.IsEmpty(), 'Calculated posting amounts must not survive rollback.');
        Entry.SetRange("Installment Plan ID", PlanID);
        Assert.IsTrue(Entry.IsEmpty(), 'All installment payables must roll back.');
        DetailedEntry.SetRange("Document No.", PostingNo);
        Assert.IsTrue(DetailedEntry.IsEmpty(), 'Detailed vendor entries must roll back.');
        Invoice.SetRange("Installment Plan ID", PlanID);
        Assert.IsTrue(Invoice.IsEmpty(), 'The posted invoice must roll back.');
        GLEntry.SetRange("Document No.", PostingNo);
        Assert.IsTrue(GLEntry.IsEmpty(), 'Purchases, VAT, and control-account postings must roll back together.');
        VATEntry.SetRange("Document No.", PostingNo);
        Assert.IsTrue(VATEntry.IsEmpty(), 'VAT entries must roll back.');
    end;

    procedure SetFailurePlan(PlanID: Guid)
    begin
        FailurePlanID := PlanID;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", 'OnAfterVendLedgEntryInsert', '', false, false)]
    local procedure FailAfterSecondInstallment(var VendorLedgerEntry: Record "Vendor Ledger Entry")
    begin
        if not IsNullGuid(FailurePlanID) and (VendorLedgerEntry."Installment Plan ID" = FailurePlanID) and
           (VendorLedgerEntry."Installment No." = 2)
        then
            Error(ForcedFailureErr);
    end;

    local procedure PrepareVendorUpgradeAfterCustomerUpgrade()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
        UpgradeTagLibrary: Codeunit "Upgrade Tag Library";
    begin
        if not UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetInstallmentInvoiceGroupUpgradeTag()) then
            UpgradeTag.SetUpgradeTag(UpgradeTagDefinitions.GetInstallmentInvoiceGroupUpgradeTag());
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefinitions.GetPurchaseInstallmentInvoiceGroupUpgradeTag()) then
            UpgradeTagLibrary.DeleteUpgradeTag(UpgradeTagDefinitions.GetPurchaseInstallmentInvoiceGroupUpgradeTag(), CopyStr(CompanyName(), 1, 30));
    end;

    local procedure ClearVendorInvoiceGroups(PlanID: Guid)
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        VendorLedgerEntry.SetRange("Installment Plan ID", PlanID);
        VendorLedgerEntry.FindSet();
        repeat
            VendorLedgerEntry."Invoice Entry No." := 0;
            VendorLedgerEntry.Modify();
            DetailedVendorLedgEntry.SetRange("Vendor Ledger Entry No.", VendorLedgerEntry."Entry No.");
            DetailedVendorLedgEntry.ModifyAll("Invoice Entry No.", 0);
        until VendorLedgerEntry.Next() = 0;
    end;

    local procedure VerifyVendorInvoiceGroups(PurchInvHeader: Record "Purch. Inv. Header")
    var
        VendorLedgerEntry: Record "Vendor Ledger Entry";
        DetailedVendorLedgEntry: Record "Detailed Vendor Ledg. Entry";
    begin
        VendorLedgerEntry.SetRange("Installment Plan ID", PurchInvHeader."Installment Plan ID");
        Assert.AreEqual(3, VendorLedgerEntry.Count(), 'Backfill must preserve all vendor installments.');
        VendorLedgerEntry.FindSet();
        repeat
            VendorLedgerEntry.TestField("Invoice Entry No.", PurchInvHeader."Vendor Ledger Entry No.");
            DetailedVendorLedgEntry.SetRange("Vendor Ledger Entry No.", VendorLedgerEntry."Entry No.");
            DetailedVendorLedgEntry.SetFilter("Invoice Entry No.", '<>%1', PurchInvHeader."Vendor Ledger Entry No.");
            Assert.IsTrue(DetailedVendorLedgEntry.IsEmpty(), 'All detailed entries must share the posted invoice anchor.');
            DetailedVendorLedgEntry.SetRange("Invoice Entry No.");
            DetailedVendorLedgEntry.CalcSums(Amount, "Amount (LCY)");
            VendorLedgerEntry.CalcFields("Original Amount", "Original Amt. (LCY)");
            Assert.AreEqual(VendorLedgerEntry."Original Amount", DetailedVendorLedgEntry.Amount, 'Backfill must not change vendor installment amounts.');
            Assert.AreEqual(VendorLedgerEntry."Original Amt. (LCY)", DetailedVendorLedgEntry."Amount (LCY)", 'Backfill must not change vendor installment LCY amounts.');
        until VendorLedgerEntry.Next() = 0;
    end;
}
