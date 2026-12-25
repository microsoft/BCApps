// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Enums;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Purchases.Setup;
using Microsoft.Purchases.Vendor;

codeunit 6267 "Non-Ded. VAT Group Mgt."
{
    Access = Internal;

    var
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        NonDedVATImpl: Codeunit "Non-Ded. VAT Impl.";
        InvalidGroupScopeErr: Label 'The non-deductible VAT groups do not match the purchase calculation scope. Recalculate the VAT groups.';
        MissingGroupErr: Label 'A non-deductible VAT group is missing. Recalculate the VAT groups.';
        GroupTotalsErr: Label 'The non-deductible VAT groups do not reconcile to the VAT amount lines.';
        GroupSignErr: Label 'The VAT rounding correction cannot be assigned to a non-deductible VAT group without changing its sign.';
        SourceCompanyErr: Label 'Non-deductible VAT grouping requires purchase records in the current company.';
        PrepaymentErr: Label 'Non-deductible VAT grouping does not support nonzero non-deductible VAT on prepayment lines.';
        SourceFiltersErr: Label 'The purchase source filters are too long for non-deductible VAT grouping.';
        ReservedFilterGroupErr: Label 'Purchase filter group 100 must be empty for non-deductible VAT redistribution.';
        HandledCalculationErr: Label 'An extension handled VAT calculation without non-deductible VAT groups.';
        ChangedSourceErr: Label 'The purchase lines changed after non-deductible VAT calculation. Recalculate the VAT groups.';
        ZeroAllocationBaseErr: Label 'A non-deductible VAT base cannot be allocated from a zero group amount.';
        InvalidSplitErr: Label 'A non-deductible VAT group contains a split outside its full base or VAT amount.';
        EditedDifferenceErr: Label 'Directly edited VAT differences or invoice discounts cannot be redistributed. Use the explicit non-deductible VAT group editing operations.';
        PostingQuantityErr: Label 'The purchase quantity does not match the non-deductible VAT posting scope.';
        PostingTotalsErr: Label 'The divided purchase amounts do not reconcile to their non-deductible VAT group.';
        PostingRemainderErr: Label 'The non-deductible VAT posting remainder belongs to a different calculation. Clear the remainders and recalculate the VAT groups.';
        PostingComponentErr: Label 'The paired purchase posting path does not support VAT component %1. Use the existing posting path until its group-aware adapter is available.', Comment = '%1 = VAT amount line field caption';
        PostingPrepaymentErr: Label 'The paired purchase posting path does not support prepayment lines. Use the existing posting path.';
        PostingMixedRatesErr: Label 'Mixed-rate purchase posting remains blocked until paired posting and statistics acceptance is complete.';
        PostingEditedAmountsErr: Label 'Apply VAT differences and invoice discounts through the explicit non-deductible VAT group editing operations before paired purchase posting.';
        PostingKeyErr: Label 'The paired purchase posting path requires the standard five-field VAT amount-line key. Use the existing posting path until its group-aware adapter is available.';
        StatisticsEditedAmountsErr: Label 'Non-deductible VAT statistics are read-only. Recalculate the paired buffers instead of editing their amounts.';
        EditQuantityScopeErr: Label 'Non-deductible VAT group amounts can only be edited in the General or Invoicing quantity scope.';
        EditRoundingPrecisionErr: Label 'The edited amount must be rounded to the currency amount rounding precision of %1.', Comment = '%1 = amount rounding precision';
        EditRoundingAdjustmentErr: Label 'Non-deductible VAT group editing does not support document rounding corrections or unmapped tax components.';
        EditDifferenceLimitErr: Label 'The total absolute VAT or non-deductible VAT difference for the document must not exceed %1.', Comment = '%1 = maximum VAT difference allowed';
        EditInvoiceDiscountErr: Label 'Invoice discounts are calculated automatically for invoice discount code %1 and cannot be edited by non-deductible VAT group.', Comment = '%1 = invoice discount code';
        EditDocumentTypeErr: Label 'VAT differences cannot be edited on purchase quotes or blanket orders.';
        StatisticsHeaderChangedErr: Label 'The purchase header changed after the non-deductible VAT statistics were calculated. Reopen the statistics before editing.';
        StatisticsPersistentHeaderErr: Label 'Live non-deductible VAT statistics require a stored purchase document in the current company.';
        StatisticsEditFieldErr: Label 'Only VAT amount, non-deductible VAT amount and invoice discount amount can be edited in non-deductible VAT statistics.';
        PairedStatisticsRequiredErr: Label 'Mixed non-deductible VAT rates or captured authority require the paired VAT amount-line and rate-group operations.';

    internal procedure RequiresRateGroups(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"): Boolean
    var
        TempSourceGroup: Record "Non-Ded. VAT Group";
        TempEnvelope: Record "VAT Amount Line";
        Rate: Decimal;
        Captured: Boolean;
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                if not PurchaseLine.ZeroAmountLine(0) then begin
                    Captured := PurchaseLine."Non-Ded. VAT Rate State" <> PurchaseLine."Non-Ded. VAT Rate State"::Uninitialized;
                    Rate := 0;
                    if Captured then
                        Rate := PurchaseLine."Non-Deductible VAT %";
                    if not TempSourceGroup.Get(
                         PurchaseLine."VAT Identifier", PurchaseLine."VAT Calculation Type", PurchaseLine."Tax Group Code",
                         PurchaseLine."Use Tax", false, Captured, Rate)
                    then begin
                        TempSourceGroup.Init();
                        TempSourceGroup."VAT Identifier" := PurchaseLine."VAT Identifier";
                        TempSourceGroup."VAT Calculation Type" := PurchaseLine."VAT Calculation Type";
                        TempSourceGroup."Tax Group Code" := PurchaseLine."Tax Group Code";
                        TempSourceGroup."Use Tax" := PurchaseLine."Use Tax";
                        TempSourceGroup.Positive := false;
                        TempSourceGroup.Captured := Captured;
                        TempSourceGroup."Captured Rate" := Rate;
                        TempSourceGroup."Non-Deductible VAT %" := PurchaseLine."Non-Deductible VAT %";
                        TempSourceGroup.Insert();
                    end;
                    TempEnvelope.TransferFields(TempSourceGroup);
                    TempSourceGroup.SetEnvelopeFilter(TempEnvelope);
                    if TempSourceGroup.Count() > 1 then
                        exit(true);
                    TempSourceGroup.Reset();
                end;
            until PurchaseLine.Next() = 0;
        exit(false);
    end;

    internal procedure CheckSingleRateSource(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line")
    begin
        if RequiresRateGroups(PurchaseHeader, PurchaseLine) then
            Error(PairedStatisticsRequiredErr);
    end;

    internal procedure RequiresRateGroups(PurchInvHeader: Record "Purch. Inv. Header"; PurchInvLine: Record "Purch. Inv. Line"): Boolean
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        if (PurchInvHeader.CurrentCompany() <> CompanyName()) or (PurchInvLine.CurrentCompany() <> CompanyName()) then
            Error(SourceCompanyErr);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := PurchInvHeader."No.";
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        if PurchInvLine.FindSet() then
            repeat
                TempPurchaseLine.Init();
                TempPurchaseLine.TransferFields(PurchInvLine, false, true);
                TempPurchaseLine."Document Type" := PurchaseHeader."Document Type";
                TempPurchaseLine."Document No." := PurchaseHeader."No.";
                TempPurchaseLine."Line No." := PurchInvLine."Line No.";
                TempPurchaseLine."Non-Ded. VAT Rate State" := PurchInvLine."Non-Ded. VAT Rate State";
                TempPurchaseLine.Insert();
            until PurchInvLine.Next() = 0;
        exit(RequiresRateGroups(PurchaseHeader, TempPurchaseLine));
    end;

    internal procedure RequiresRateGroups(PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr."; PurchCrMemoLine: Record "Purch. Cr. Memo Line"): Boolean
    var
        PurchaseHeader: Record "Purchase Header";
        TempPurchaseLine: Record "Purchase Line" temporary;
    begin
        if (PurchCrMemoHeader.CurrentCompany() <> CompanyName()) or (PurchCrMemoLine.CurrentCompany() <> CompanyName()) then
            Error(SourceCompanyErr);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::"Credit Memo";
        PurchaseHeader."No." := PurchCrMemoHeader."No.";
        PurchCrMemoLine.SetRange("Document No.", PurchCrMemoHeader."No.");
        if PurchCrMemoLine.FindSet() then
            repeat
                TempPurchaseLine.Init();
                TempPurchaseLine.TransferFields(PurchCrMemoLine, false, true);
                TempPurchaseLine."Document Type" := PurchaseHeader."Document Type";
                TempPurchaseLine."Document No." := PurchaseHeader."No.";
                TempPurchaseLine."Line No." := PurchCrMemoLine."Line No.";
                TempPurchaseLine."Non-Ded. VAT Rate State" := PurchCrMemoLine."Non-Ded. VAT Rate State";
                TempPurchaseLine.Insert();
            until PurchCrMemoLine.Next() = 0;
        exit(RequiresRateGroups(PurchaseHeader, TempPurchaseLine));
    end;

    internal procedure UpdateStatisticsAmount(var PurchaseHeader: Record "Purchase Header"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; AmountFieldNo: Integer; NewAmount: Decimal): Boolean
    begin
        exit(UpdateStatisticsAmount(PurchaseHeader, 0, TempVATAmountLine, TempNonDedVATGroup, AmountFieldNo, NewAmount));
    end;

    internal procedure UpdateStatisticsAmount(var PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; AmountFieldNo: Integer; NewAmount: Decimal): Boolean
    var
        CurrentPurchaseHeader: Record "Purchase Header";
        PurchaseLine: Record "Purchase Line";
        TempEditedVATAmountLine: Record "VAT Amount Line";
        TempEditedNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempSelectedGroup: Record "Non-Ded. VAT Group";
        PurchCalcDiscByType: Codeunit "Purch - Calc Disc. By Type";
        LineWasModified: Boolean;
    begin
        if PurchaseHeader.IsTemporary() or (PurchaseHeader.CurrentCompany() <> CompanyName()) then
            Error(StatisticsPersistentHeaderErr);
        CurrentPurchaseHeader.LockTable();
        CurrentPurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        if CurrentPurchaseHeader.SystemRowVersion <> PurchaseHeader.SystemRowVersion then
            Error(StatisticsHeaderChangedErr);
        CurrentPurchaseHeader.TestStatusOpen();
        if not (QtyType in [QtyType::General, QtyType::Invoicing]) then
            Error(EditQuantityScopeErr);
        TempSelectedGroup := TempNonDedVATGroup;
        CopyStatistics(CurrentPurchaseHeader, QtyType, TempVATAmountLine, TempNonDedVATGroup, TempEditedVATAmountLine, TempEditedNonDedVATGroup);
        GetSelectedGroup(TempSelectedGroup, TempEditedNonDedVATGroup);
        if (AmountFieldNo = TempNonDedVATGroup.FieldNo("Invoice Discount Amount")) and
           (NewAmount <> TempEditedNonDedVATGroup."Invoice Discount Amount")
        then
            if not PurchCalcDiscByType.InvoiceDiscIsAllowed(CurrentPurchaseHeader."Invoice Disc. Code") then
                Error(EditInvoiceDiscountErr, CurrentPurchaseHeader."Invoice Disc. Code");
        case AmountFieldNo of
            TempNonDedVATGroup.FieldNo("VAT Amount"):
                LineWasModified := UpdateVATAmount(CurrentPurchaseHeader, PurchaseLine, QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup, NewAmount);
            TempNonDedVATGroup.FieldNo("Non-Deductible VAT Amount"):
                LineWasModified := UpdateNonDeductibleVATAmount(CurrentPurchaseHeader, PurchaseLine, QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup, NewAmount);
            TempNonDedVATGroup.FieldNo("Invoice Discount Amount"):
                LineWasModified := UpdateGroupAmount(CurrentPurchaseHeader, PurchaseLine, QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup, "Non-Ded. VAT Amount Type"::InvoiceDiscount, NewAmount, true);
            else
                Error(StatisticsEditFieldErr);
        end;
        if not LineWasModified then
            exit(false);
        if AmountFieldNo = TempNonDedVATGroup.FieldNo("Invoice Discount Amount") then begin
            PurchaseLine.SetRange("Document Type", CurrentPurchaseHeader."Document Type");
            PurchaseLine.SetRange("Document No.", CurrentPurchaseHeader."No.");
            PurchaseLine.CalcSums("Inv. Discount Amount");
            CurrentPurchaseHeader."Invoice Discount Calculation" := CurrentPurchaseHeader."Invoice Discount Calculation"::Amount;
            CurrentPurchaseHeader."Invoice Discount Value" := PurchaseLine."Inv. Discount Amount";
            CurrentPurchaseHeader.Modify();
            PurchCalcDiscByType.ResetRecalculateInvoiceDisc(CurrentPurchaseHeader);
        end;
        CurrentPurchaseHeader.Get(CurrentPurchaseHeader."Document Type", CurrentPurchaseHeader."No.");
        CopyStatistics(CurrentPurchaseHeader, QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup);
        GetSelectedGroup(TempSelectedGroup, TempNonDedVATGroup);
        PurchaseHeader := CurrentPurchaseHeader;
        exit(true);
    end;

    internal procedure UpdateVATAmount(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; NewAmount: Decimal): Boolean
    begin
        exit(UpdateGroupAmount(PurchaseHeader, PurchaseLine, QtyType, TempVATAmountLine, TempNonDedVATGroup, "Non-Ded. VAT Amount Type"::VAT, NewAmount, false));
    end;

    internal procedure UpdateNonDeductibleVATAmount(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; NewAmount: Decimal): Boolean
    begin
        exit(UpdateGroupAmount(PurchaseHeader, PurchaseLine, QtyType, TempVATAmountLine, TempNonDedVATGroup, "Non-Ded. VAT Amount Type"::NonDeductibleVAT, NewAmount, false));
    end;

    internal procedure UpdateInvoiceDiscountAmount(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; NewAmount: Decimal): Boolean
    begin
        exit(UpdateGroupAmount(PurchaseHeader, PurchaseLine, QtyType, TempVATAmountLine, TempNonDedVATGroup, "Non-Ded. VAT Amount Type"::InvoiceDiscount, NewAmount, false));
    end;

    local procedure UpdateGroupAmount(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; AmountType: Enum "Non-Ded. VAT Amount Type"; NewAmount: Decimal; InitializeInvoiceDiscountPolicy: Boolean): Boolean
    var
        Currency: Record Currency;
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VendorInvoiceDisc: Record "Vendor Invoice Disc.";
        TempEditedVATAmountLine: Record "VAT Amount Line";
        TempEditedNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempSelectedGroup: Record "Non-Ded. VAT Group";
        TempValidationVATAmountLine: Record "VAT Amount Line";
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        if not (QtyType in [QtyType::General, QtyType::Invoicing]) then
            Error(EditQuantityScopeErr);
        if not PurchaseHeader.IsTemporary() then begin
            PurchaseHeader.LockTable();
            PurchaseHeader.Get(PurchaseHeader."Document Type", PurchaseHeader."No.");
        end;
        PurchaseHeader.TestStatusOpen();
        Currency.Initialize(PurchaseHeader."Currency Code", true);
        if NewAmount <> Round(NewAmount, Currency."Amount Rounding Precision") then
            Error(EditRoundingPrecisionErr, Currency."Amount Rounding Precision");
        TempSelectedGroup := TempNonDedVATGroup;
        CopyStatistics(PurchaseHeader, QtyType, TempVATAmountLine, TempNonDedVATGroup, TempEditedVATAmountLine, TempEditedNonDedVATGroup);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.LockTable();
        ValidatePair(PurchaseHeader, QtyType, PurchaseLine.GetFilters(), TempEditedVATAmountLine, TempEditedNonDedVATGroup);
        ValidateSource(PurchaseHeader, QtyType, PurchaseLine, TempEditedNonDedVATGroup, true);
        CheckEditCalculation(PurchaseHeader, Currency, TempEditedVATAmountLine);
        if TempEditedNonDedVATGroup.FindSet() then
            repeat
                TempEditedNonDedVATGroup.TestField("Includes Prepayment", false);
            until TempEditedNonDedVATGroup.Next() = 0;
        GetSelectedGroup(TempSelectedGroup, TempEditedNonDedVATGroup);
        if ((AmountType = AmountType::VAT) and (NewAmount = TempEditedNonDedVATGroup."VAT Amount")) or
           ((AmountType = AmountType::NonDeductibleVAT) and (NewAmount = TempEditedNonDedVATGroup."Non-Deductible VAT Amount")) or
           ((AmountType = AmountType::InvoiceDiscount) and (NewAmount = TempEditedNonDedVATGroup."Invoice Discount Amount"))
        then
            exit(false);
        PurchasesPayablesSetup.Get();
        if AmountType = AmountType::InvoiceDiscount then begin
            VendorInvoiceDisc.SetRange(Code, PurchaseHeader."Invoice Disc. Code");
            if PurchasesPayablesSetup."Calc. Inv. Discount" then
                if not VendorInvoiceDisc.IsEmpty() then
                    Error(EditInvoiceDiscountErr, PurchaseHeader."Invoice Disc. Code");
            if (QtyType = QtyType::Invoicing) and not InitializeInvoiceDiscountPolicy then
                PurchaseHeader.TestField("Invoice Discount Calculation", PurchaseHeader."Invoice Discount Calculation"::Amount);
            TempValidationVATAmountLine.TransferFields(TempEditedNonDedVATGroup);
            TempValidationVATAmountLine.Validate("Invoice Discount Amount", NewAmount);
            TempEditedNonDedVATGroup."Invoice Discount Amount" := NewAmount;
            TempEditedNonDedVATGroup."VAT Difference" := 0;
            TempEditedNonDedVATGroup."Non-Deductible VAT Diff." := 0;
        end else begin
            PurchasesPayablesSetup.TestField("Allow VAT Difference", true);
            if PurchaseHeader."Document Type" in [PurchaseHeader."Document Type"::Quote, PurchaseHeader."Document Type"::"Blanket Order"] then
                Error(EditDocumentTypeErr);
            if AmountType = AmountType::VAT then begin
                TempEditedNonDedVATGroup.TestField("VAT %");
                TempEditedNonDedVATGroup.TestField("VAT Base");
                TempEditedNonDedVATGroup."VAT Difference" := NewAmount - TempEditedNonDedVATGroup."Calculated VAT Amount";
                TempEditedNonDedVATGroup."Non-Deductible VAT Diff." :=
                    Round(NewAmount * TempEditedNonDedVATGroup."Non-Deductible VAT %" / 100, Currency."Amount Rounding Precision") -
                    TempEditedNonDedVATGroup."Calc. Non-Ded. VAT Amount";
            end else
                TempEditedNonDedVATGroup."Non-Deductible VAT Diff." := NewAmount - TempEditedNonDedVATGroup."Calc. Non-Ded. VAT Amount";
        end;
        TempEditedNonDedVATGroup.Modify();
        RecalculateEditedGroups(PurchaseHeader, Currency, TempEditedVATAmountLine, TempEditedNonDedVATGroup);
        GetSelectedGroup(TempSelectedGroup, TempEditedNonDedVATGroup);
        case AmountType of
            AmountType::VAT:
                TempEditedNonDedVATGroup.TestField("VAT Amount", NewAmount);
            AmountType::NonDeductibleVAT:
                TempEditedNonDedVATGroup.TestField("Non-Deductible VAT Amount", NewAmount);
            AmountType::InvoiceDiscount:
                TempEditedNonDedVATGroup.TestField("Invoice Discount Amount", NewAmount);
        end;
        CheckEditedDifferences(PurchaseHeader, PurchaseLine, QtyType, Currency, TempEditedNonDedVATGroup);
        Redistribute(PurchaseHeader, QtyType, PurchaseLine, TempEditedVATAmountLine, TempEditedNonDedVATGroup, true);
        if InitializeInvoiceDiscountPolicy and (QtyType = QtyType::Invoicing) and (AmountType = AmountType::InvoiceDiscount) then
            PurchaseHeader."Invoice Discount Calculation" := PurchaseHeader."Invoice Discount Calculation"::Amount;

        TempEditedNonDedVATGroup.Reset();
        if TempEditedNonDedVATGroup.FindSet() then
            repeat
                TempEditedNonDedVATGroup."Source Invoice Discount" := TempEditedNonDedVATGroup."Invoice Discount Amount";
                TempEditedNonDedVATGroup."Source VAT Difference" := TempEditedNonDedVATGroup."VAT Difference";
                TempEditedNonDedVATGroup."Source Non-Ded. VAT Diff." := TempEditedNonDedVATGroup."Non-Deductible VAT Diff.";
                TempEditedNonDedVATGroup.Modified := false;
                TempEditedNonDedVATGroup.Modify();
            until TempEditedNonDedVATGroup.Next() = 0;
        TempEditedVATAmountLine.ModifyAll(Modified, false);
        ValidateSource(PurchaseHeader, QtyType, PurchaseLine, TempEditedNonDedVATGroup, true);
        CopyStatistics(PurchaseHeader, QtyType, TempEditedVATAmountLine, TempEditedNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup);
        GetSelectedGroup(TempSelectedGroup, TempNonDedVATGroup);
        exit(true);
    end;

    local procedure GetSelectedGroup(TempSelectedGroup: Record "Non-Ded. VAT Group"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        TempNonDedVATGroup.Reset();
        if not TempNonDedVATGroup.Get(
             TempSelectedGroup."VAT Identifier", TempSelectedGroup."VAT Calculation Type", TempSelectedGroup."Tax Group Code",
             TempSelectedGroup."Use Tax", TempSelectedGroup.Positive, TempSelectedGroup.Captured, TempSelectedGroup."Captured Rate")
        then
            Error(MissingGroupErr);
    end;

    local procedure CheckEditCalculation(PurchaseHeader: Record "Purchase Header"; Currency: Record Currency; TempVATAmountLine: Record "VAT Amount Line")
    var
        TempCalculatedVATAmountLine: Record "VAT Amount Line";
        TotalVATAmount: Decimal;
    begin
        TempVATAmountLine.Reset();
        if TempVATAmountLine.FindSet() then
            repeat
                TempCalculatedVATAmountLine := TempVATAmountLine;
                TempCalculatedVATAmountLine.Insert();
            until TempVATAmountLine.Next() = 0;
        TempCalculatedVATAmountLine.UpdateFullVATLines(
            TotalVATAmount, Currency, PurchaseHeader."Currency Factor", PurchaseHeader."Prices Including VAT",
            PurchaseHeader."VAT Base Discount %", PurchaseHeader."Tax Area Code", PurchaseHeader."Tax Liable", PurchaseHeader."Posting Date");
        if TempCalculatedVATAmountLine.FindSet() then
            repeat
                TempVATAmountLine.Get(
                    TempCalculatedVATAmountLine."VAT Identifier", TempCalculatedVATAmountLine."VAT Calculation Type", TempCalculatedVATAmountLine."Tax Group Code",
                    TempCalculatedVATAmountLine."Use Tax", TempCalculatedVATAmountLine.Positive);
                if (TempVATAmountLine."VAT Base" <> TempCalculatedVATAmountLine."VAT Base") or
                   (TempVATAmountLine."VAT Amount" <> TempCalculatedVATAmountLine."VAT Amount") or
                   (TempVATAmountLine."Amount Including VAT" <> TempCalculatedVATAmountLine."Amount Including VAT")
                then
                    Error(EditRoundingAdjustmentErr);
            until TempCalculatedVATAmountLine.Next() = 0;
    end;

    local procedure RecalculateEditedGroups(PurchaseHeader: Record "Purchase Header"; Currency: Record Currency; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TotalVATAmount: Decimal;
    begin
        TempVATAmountLine.Reset();
        if TempVATAmountLine.FindSet() then
            repeat
                TempVATAmountLine."Invoice Discount Amount" := 0;
                TempVATAmountLine."VAT Difference" := 0;
                TempNonDedVATGroup.SetEnvelopeFilter(TempVATAmountLine);
                if not TempNonDedVATGroup.FindSet() then
                    Error(MissingGroupErr);
                repeat
                    TempVATAmountLine."Invoice Discount Amount" += TempNonDedVATGroup."Invoice Discount Amount";
                    TempVATAmountLine."VAT Difference" += TempNonDedVATGroup."VAT Difference";
                until TempNonDedVATGroup.Next() = 0;
                TempVATAmountLine.Modify();
            until TempVATAmountLine.Next() = 0;
        TempVATAmountLine.UpdateFullVATLines(
            TotalVATAmount, Currency, PurchaseHeader."Currency Factor", PurchaseHeader."Prices Including VAT",
            PurchaseHeader."VAT Base Discount %", PurchaseHeader."Tax Area Code", PurchaseHeader."Tax Liable", PurchaseHeader."Posting Date");
        Complete(PurchaseHeader, Currency, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.ModifyAll(Modified, true);
    end;

    local procedure CheckEditedDifferences(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; Currency: Record Currency; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempDocumentVATAmountLine: Record "VAT Amount Line";
        TempDocumentNonDedVATGroup: Record "Non-Ded. VAT Group";
        TotalVATDifference: Decimal;
        TotalNonDeductibleVATDifference: Decimal;
    begin
        PurchaseLine.Reset();
        if (QtyType = QtyType::Invoicing) and not PurchaseLine.IsTemporary() then
            CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempDocumentVATAmountLine, TempDocumentNonDedVATGroup)
        else
            CalculateStatistics(PurchaseHeader, PurchaseLine, QtyType, TempDocumentVATAmountLine, TempDocumentNonDedVATGroup);
        TempNonDedVATGroup.Reset();
        if TempNonDedVATGroup.FindSet() then
            repeat
                GetSelectedGroup(TempNonDedVATGroup, TempDocumentNonDedVATGroup);
                TempDocumentNonDedVATGroup."VAT Difference" += TempNonDedVATGroup."VAT Difference" - TempNonDedVATGroup."Source VAT Difference";
                TempDocumentNonDedVATGroup."Non-Deductible VAT Diff." +=
                    TempNonDedVATGroup."Non-Deductible VAT Diff." - TempNonDedVATGroup."Source Non-Ded. VAT Diff.";
                TempDocumentNonDedVATGroup.Modify();
            until TempNonDedVATGroup.Next() = 0;
        TempDocumentNonDedVATGroup.Reset();
        if TempDocumentNonDedVATGroup.FindSet() then
            repeat
                TotalVATDifference += Abs(TempDocumentNonDedVATGroup."VAT Difference");
                TotalNonDeductibleVATDifference += Abs(TempDocumentNonDedVATGroup."Non-Deductible VAT Diff.");
            until TempDocumentNonDedVATGroup.Next() = 0;
        if (TotalVATDifference > Currency."Max. VAT Difference Allowed") or
           (TotalNonDeductibleVATDifference > Currency."Max. VAT Difference Allowed")
        then
            Error(EditDifferenceLimitErr, Currency."Max. VAT Difference Allowed");
    end;

    internal procedure CalculateStatistics(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempSourcePurchaseLine: Record "Purchase Line" temporary;
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        CheckPostingKey();
        CheckStatisticsQuantityType(QtyType);
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        PurchaseLine.SetLoadFields();
        if PurchaseLine.FindSet() then
            repeat
                TempSourcePurchaseLine := PurchaseLine;
                TempSourcePurchaseLine.Insert();
                TempSourcePurchaseLine.Mark(PurchaseLine.Mark());
            until PurchaseLine.Next() = 0;
        TempSourcePurchaseLine.CopyFilters(PurchaseLine);
        TempSourcePurchaseLine.FilterGroup(PurchaseLine.FilterGroup());
        TempSourcePurchaseLine.SetView(PurchaseLine.GetView(false));
        TempSourcePurchaseLine.MarkedOnly(PurchaseLine.MarkedOnly());
        TempSourcePurchaseLine.CalcVATAmountLines(QtyType, PurchaseHeader, TempSourcePurchaseLine, TempVATAmountLine, TempNonDedVATGroup);
        TempVATAmountLine.ModifyAll(Modified, false);
        TempNonDedVATGroup.ModifyAll(Modified, false);
        ValidateStatistics(PurchaseHeader, QtyType, TempVATAmountLine, TempNonDedVATGroup);
    end;

    internal procedure CalculatePostedStatistics(PurchInvHeader: Record "Purch. Inv. Header"; PurchInvLine: Record "Purch. Inv. Line"; var PurchaseHeader: Record "Purchase Header"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempSourcePurchaseLine: Record "Purchase Line" temporary;
        TempPostedVATAmountLine: Record "VAT Amount Line";
        TempPostedNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        if (PurchInvHeader.CurrentCompany() <> CompanyName()) or (PurchInvLine.CurrentCompany() <> CompanyName()) then
            Error(SourceCompanyErr);
        Clear(PurchaseHeader);
        PurchaseHeader.TransferFields(PurchInvHeader, false, true);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::Invoice;
        PurchaseHeader."No." := PurchInvHeader."No.";
        PurchInvLine.SetRange("Document No.", PurchInvHeader."No.");
        if PurchInvLine.FindSet() then
            repeat
                Clear(TempSourcePurchaseLine);
                TempSourcePurchaseLine.TransferFields(PurchInvLine, false, true);
                TempSourcePurchaseLine."Non-Ded. VAT Rate State" := PurchInvLine."Non-Ded. VAT Rate State";
                AddPostedStatisticsLine(PurchaseHeader, TempSourcePurchaseLine, Database::"Purch. Inv. Line", PurchInvLine.GetFilters(), TempPostedVATAmountLine, TempPostedNonDedVATGroup);
            until PurchInvLine.Next() = 0;
        CopyStatistics(PurchaseHeader, 0, TempPostedVATAmountLine, TempPostedNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup, Database::"Purch. Inv. Line");
    end;

    internal procedure CalculatePostedStatistics(PurchCrMemoHeader: Record "Purch. Cr. Memo Hdr."; PurchCrMemoLine: Record "Purch. Cr. Memo Line"; var PurchaseHeader: Record "Purchase Header"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempSourcePurchaseLine: Record "Purchase Line" temporary;
        TempPostedVATAmountLine: Record "VAT Amount Line";
        TempPostedNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        if (PurchCrMemoHeader.CurrentCompany() <> CompanyName()) or (PurchCrMemoLine.CurrentCompany() <> CompanyName()) then
            Error(SourceCompanyErr);
        Clear(PurchaseHeader);
        PurchaseHeader.TransferFields(PurchCrMemoHeader, false, true);
        PurchaseHeader."Document Type" := PurchaseHeader."Document Type"::"Credit Memo";
        PurchaseHeader."No." := PurchCrMemoHeader."No.";
        PurchCrMemoLine.SetRange("Document No.", PurchCrMemoHeader."No.");
        if PurchCrMemoLine.FindSet() then
            repeat
                Clear(TempSourcePurchaseLine);
                TempSourcePurchaseLine.TransferFields(PurchCrMemoLine, false, true);
                TempSourcePurchaseLine."Non-Ded. VAT Rate State" := PurchCrMemoLine."Non-Ded. VAT Rate State";
                AddPostedStatisticsLine(PurchaseHeader, TempSourcePurchaseLine, Database::"Purch. Cr. Memo Line", PurchCrMemoLine.GetFilters(), TempPostedVATAmountLine, TempPostedNonDedVATGroup);
            until PurchCrMemoLine.Next() = 0;
        CopyStatistics(PurchaseHeader, 0, TempPostedVATAmountLine, TempPostedNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup, Database::"Purch. Cr. Memo Line");
    end;

    local procedure AddPostedStatisticsLine(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; SourceTableID: Integer; SourceFilters: Text; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempPostedVATAmountLine: Record "VAT Amount Line";
        Captured: Boolean;
        Rate: Decimal;
    begin
        if (PurchaseLine.Amount = 0) and (PurchaseLine."Amount Including VAT" = 0) and
           (PurchaseLine."VAT Base Amount" = 0) and (PurchaseLine."Non-Deductible VAT Base" = 0) and
           (PurchaseLine."Non-Deductible VAT Amount" = 0) and (PurchaseLine."Non-Deductible VAT Diff." = 0)
        then
            exit;
        TempPostedVATAmountLine."VAT Identifier" := PurchaseLine."VAT Identifier";
        TempPostedVATAmountLine."VAT Calculation Type" := PurchaseLine."VAT Calculation Type";
        TempPostedVATAmountLine."Tax Group Code" := PurchaseLine."Tax Group Code";
        TempPostedVATAmountLine."Use Tax" := PurchaseLine."Use Tax";
        TempPostedVATAmountLine.Positive := PurchaseLine."Line Amount" >= 0;
        TempPostedVATAmountLine."VAT %" := PurchaseLine."VAT %";
        TempPostedVATAmountLine."VAT Base" := PurchaseLine.Amount;
        TempPostedVATAmountLine."VAT Amount" := PurchaseLine."Amount Including VAT" - PurchaseLine.Amount;
        TempPostedVATAmountLine."Amount Including VAT" := PurchaseLine."Amount Including VAT";
        TempPostedVATAmountLine."Line Amount" := PurchaseLine."Line Amount";
        if PurchaseLine."Allow Invoice Disc." then
            TempPostedVATAmountLine."Inv. Disc. Base Amount" := PurchaseLine."Line Amount";
        TempPostedVATAmountLine."Invoice Discount Amount" := PurchaseLine."Inv. Discount Amount";
        TempPostedVATAmountLine.Quantity := PurchaseLine."Quantity (Base)";
        TempPostedVATAmountLine."VAT Difference" := PurchaseLine."VAT Difference";
        TempPostedVATAmountLine."Calculated VAT Amount" := TempPostedVATAmountLine."VAT Amount" - TempPostedVATAmountLine."VAT Difference";
        TempPostedVATAmountLine."Non-Deductible VAT %" := PurchaseLine."Non-Deductible VAT %";
        TempPostedVATAmountLine."Non-Deductible VAT Base" := PurchaseLine."Non-Deductible VAT Base";
        TempPostedVATAmountLine."Non-Deductible VAT Amount" := PurchaseLine."Non-Deductible VAT Amount";
        TempPostedVATAmountLine."Non-Deductible VAT Diff." := PurchaseLine."Non-Deductible VAT Diff.";
        TempPostedVATAmountLine."Calc. Non-Ded. VAT Amount" := TempPostedVATAmountLine."Non-Deductible VAT Amount" - TempPostedVATAmountLine."Non-Deductible VAT Diff.";
        TempPostedVATAmountLine."Deductible VAT Base" := PurchaseLine."VAT Base Amount" - TempPostedVATAmountLine."Non-Deductible VAT Base";
        TempPostedVATAmountLine."Deductible VAT Amount" := TempPostedVATAmountLine."VAT Amount" - TempPostedVATAmountLine."Non-Deductible VAT Amount";
        Captured := PurchaseLine."Non-Ded. VAT Rate State" <> PurchaseLine."Non-Ded. VAT Rate State"::Uninitialized;
        if Captured then
            Rate := PurchaseLine."Non-Deductible VAT %";
        if not TempNonDedVATGroup.Get(
             TempPostedVATAmountLine."VAT Identifier", TempPostedVATAmountLine."VAT Calculation Type", TempPostedVATAmountLine."Tax Group Code",
             TempPostedVATAmountLine."Use Tax", TempPostedVATAmountLine.Positive, Captured, Rate)
        then begin
            TempNonDedVATGroup.Init();
            TempNonDedVATGroup.TransferFields(TempPostedVATAmountLine);
            TempNonDedVATGroup.Captured := Captured;
            TempNonDedVATGroup."Captured Rate" := Rate;
            TempNonDedVATGroup."Taxable Base" := PurchaseLine."VAT Base Amount";
            SetScope(PurchaseHeader, SourceFilters, 0, TempNonDedVATGroup);
            TempNonDedVATGroup."Source Table ID" := SourceTableID;
            TempNonDedVATGroup.Insert();
        end else begin
            TempNonDedVATGroup.TestField("VAT %", TempPostedVATAmountLine."VAT %");
            TempNonDedVATGroup.TestField("Non-Deductible VAT %", TempPostedVATAmountLine."Non-Deductible VAT %");
            TempNonDedVATGroup."VAT Base" += TempPostedVATAmountLine."VAT Base";
            TempNonDedVATGroup."VAT Amount" += TempPostedVATAmountLine."VAT Amount";
            TempNonDedVATGroup."Amount Including VAT" += TempPostedVATAmountLine."Amount Including VAT";
            TempNonDedVATGroup."Line Amount" += TempPostedVATAmountLine."Line Amount";
            TempNonDedVATGroup."Inv. Disc. Base Amount" += TempPostedVATAmountLine."Inv. Disc. Base Amount";
            TempNonDedVATGroup."Invoice Discount Amount" += TempPostedVATAmountLine."Invoice Discount Amount";
            TempNonDedVATGroup.Quantity += TempPostedVATAmountLine.Quantity;
            TempNonDedVATGroup."VAT Difference" += TempPostedVATAmountLine."VAT Difference";
            TempNonDedVATGroup."Calculated VAT Amount" += TempPostedVATAmountLine."Calculated VAT Amount";
            TempNonDedVATGroup."Taxable Base" += PurchaseLine."VAT Base Amount";
            TempNonDedVATGroup."Non-Deductible VAT Base" += TempPostedVATAmountLine."Non-Deductible VAT Base";
            TempNonDedVATGroup."Non-Deductible VAT Amount" += TempPostedVATAmountLine."Non-Deductible VAT Amount";
            TempNonDedVATGroup."Non-Deductible VAT Diff." += TempPostedVATAmountLine."Non-Deductible VAT Diff.";
            TempNonDedVATGroup."Calc. Non-Ded. VAT Amount" += TempPostedVATAmountLine."Calc. Non-Ded. VAT Amount";
            TempNonDedVATGroup."Deductible VAT Base" += TempPostedVATAmountLine."Deductible VAT Base";
            TempNonDedVATGroup."Deductible VAT Amount" += TempPostedVATAmountLine."Deductible VAT Amount";
        end;
        TempNonDedVATGroup."Source Invoice Discount" := TempNonDedVATGroup."Invoice Discount Amount";
        TempNonDedVATGroup."Source VAT Difference" := TempNonDedVATGroup."VAT Difference";
        TempNonDedVATGroup."Source Non-Ded. VAT Diff." := TempNonDedVATGroup."Non-Deductible VAT Diff.";
        TempNonDedVATGroup.Modify();
        TempVATAmountLine := TempPostedVATAmountLine;
        TempVATAmountLine.InsertLine();
        TempNonDedVATGroup.SetEnvelopeFilter(TempVATAmountLine);
        if TempNonDedVATGroup.Count() > 1 then begin
            TempVATAmountLine."Non-Deductible VAT %" := 0;
            TempVATAmountLine.Modify();
        end;
        OnAfterAddPostedStatisticsLine(TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.Reset();
    end;

    internal procedure CopyStatistics(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; TempSourceVATAmountLine: Record "VAT Amount Line"; TempSourceNonDedVATGroup: Record "Non-Ded. VAT Group"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        CopyStatistics(PurchaseHeader, QtyType, TempSourceVATAmountLine, TempSourceNonDedVATGroup, TempVATAmountLine, TempNonDedVATGroup, 0);
    end;

    internal procedure CopyStatistics(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; TempSourceVATAmountLine: Record "VAT Amount Line"; TempSourceNonDedVATGroup: Record "Non-Ded. VAT Group"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; SourceTableID: Integer)
    var
        TempVATAmountLineSnapshot: Record "VAT Amount Line";
        TempNonDedVATGroupSnapshot: Record "Non-Ded. VAT Group";
    begin
        if (TempSourceVATAmountLine.CurrentCompany() <> CompanyName()) or
           (TempSourceNonDedVATGroup.CurrentCompany() <> CompanyName()) or
           (TempVATAmountLine.CurrentCompany() <> CompanyName()) or
           (TempNonDedVATGroup.CurrentCompany() <> CompanyName())
        then
            Error(SourceCompanyErr);
        TempSourceVATAmountLine.Reset();
        if TempSourceVATAmountLine.FindSet() then
            repeat
                TempVATAmountLineSnapshot := TempSourceVATAmountLine;
                TempVATAmountLineSnapshot.Insert();
            until TempSourceVATAmountLine.Next() = 0;
        TempSourceNonDedVATGroup.Reset();
        if TempSourceNonDedVATGroup.FindSet() then
            repeat
                TempNonDedVATGroupSnapshot := TempSourceNonDedVATGroup;
                TempNonDedVATGroupSnapshot.Insert();
            until TempSourceNonDedVATGroup.Next() = 0;
        ValidateStatistics(PurchaseHeader, QtyType, TempVATAmountLineSnapshot, TempNonDedVATGroupSnapshot, SourceTableID);

        TempVATAmountLine.Reset();
        TempVATAmountLine.DeleteAll();
        if TempVATAmountLineSnapshot.FindSet() then
            repeat
                TempVATAmountLine := TempVATAmountLineSnapshot;
                TempVATAmountLine.Insert();
            until TempVATAmountLineSnapshot.Next() = 0;
        TempNonDedVATGroup.Reset();
        TempNonDedVATGroup.DeleteAll();
        if TempNonDedVATGroupSnapshot.FindSet() then
            repeat
                TempNonDedVATGroup := TempNonDedVATGroupSnapshot;
                TempNonDedVATGroup.Insert();
            until TempNonDedVATGroupSnapshot.Next() = 0;
    end;

    local procedure ValidateStatistics(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        ValidateStatistics(PurchaseHeader, QtyType, TempVATAmountLine, TempNonDedVATGroup, 0);
    end;

    local procedure ValidateStatistics(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; SourceTableID: Integer)
    var
        SourceFilters: Text;
    begin
        if (PurchaseHeader.CurrentCompany() <> CompanyName()) or
           (TempVATAmountLine.CurrentCompany() <> CompanyName()) or
           (TempNonDedVATGroup.CurrentCompany() <> CompanyName())
        then
            Error(SourceCompanyErr);
        CheckPostingKey();
        CheckStatisticsQuantityType(QtyType);
        case SourceTableID of
            Database::"Purch. Inv. Line":
                begin
                    PurchaseHeader.TestField("Document Type", PurchaseHeader."Document Type"::Invoice);
                    if QtyType <> QtyType::General then
                        Error(InvalidGroupScopeErr);
                end;
            Database::"Purch. Cr. Memo Line":
                begin
                    PurchaseHeader.TestField("Document Type", PurchaseHeader."Document Type"::"Credit Memo");
                    if QtyType <> QtyType::General then
                        Error(InvalidGroupScopeErr);
                end;
            else
                if SourceTableID <> 0 then
                    Error(InvalidGroupScopeErr);
        end;
        TempNonDedVATGroup.Reset();
        SourceFilters := '';
        if TempNonDedVATGroup.FindFirst() then
            SourceFilters := TempNonDedVATGroup."Source Filters";
        ValidatePair(PurchaseHeader, QtyType, SourceFilters, TempVATAmountLine, TempNonDedVATGroup, false, SourceTableID);
        if TempNonDedVATGroup.FindSet() then
            repeat
                if TempNonDedVATGroup.Modified or
                   (TempNonDedVATGroup."Invoice Discount Amount" <> TempNonDedVATGroup."Source Invoice Discount") or
                   (TempNonDedVATGroup."VAT Difference" <> TempNonDedVATGroup."Source VAT Difference") or
                   (TempNonDedVATGroup."Non-Deductible VAT Diff." <> TempNonDedVATGroup."Source Non-Ded. VAT Diff.")
                then
                    Error(StatisticsEditedAmountsErr);
                CheckPostingSplit(TempNonDedVATGroup."Taxable Base", TempNonDedVATGroup."Non-Deductible VAT Base");
                CheckPostingSplit(TempNonDedVATGroup."VAT Amount", TempNonDedVATGroup."Non-Deductible VAT Amount");
                if (TempNonDedVATGroup."VAT Amount" <> TempNonDedVATGroup."Deductible VAT Amount" + TempNonDedVATGroup."Non-Deductible VAT Amount") or
                   (TempNonDedVATGroup."Amount Including VAT" <> TempNonDedVATGroup."VAT Base" + TempNonDedVATGroup."VAT Amount")
                then
                    Error(GroupTotalsErr);
            until TempNonDedVATGroup.Next() = 0;
        if TempVATAmountLine.FindSet() then
            repeat
                if TempVATAmountLine.Modified then
                    Error(StatisticsEditedAmountsErr);
                TempNonDedVATGroup.SetEnvelopeFilter(TempVATAmountLine);
                TempNonDedVATGroup.FindFirst();
                CheckPostingProjection(TempVATAmountLine, TempNonDedVATGroup);
            until TempVATAmountLine.Next() = 0;
        TempNonDedVATGroup.Reset();
    end;

    local procedure CheckStatisticsQuantityType(QtyType: Option General,Invoicing,Shipping)
    begin
        if not (QtyType in [QtyType::General, QtyType::Invoicing, QtyType::Shipping]) then
            Error(InvalidGroupScopeErr);
    end;

    internal procedure CheckPostingKey()
    var
        TempVATAmountLine: Record "VAT Amount Line";
        VATRecordRef: RecordRef;
        VATKeyRef: KeyRef;
    begin
        VATRecordRef.GetTable(TempVATAmountLine);
        VATKeyRef := VATRecordRef.KeyIndex(1);
        if VATKeyRef.FieldCount() <> 5 then
            Error(PostingKeyErr);
    end;

    internal procedure PreparePosting(PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; var TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group")
    var
        TempOtherGroup: Record "Non-Ded. VAT Group";
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        CheckPostingKey();
        ValidatePair(PurchaseHeader, 1, PurchaseLine.GetFilters(), TempVATAmountLine, TempNonDedVATGroup);
        ValidateSource(PurchaseHeader, 1, PurchaseLine, TempNonDedVATGroup);
        if PurchaseLine.FindSet() then
            repeat
                if not PurchaseLine.ZeroAmountLine(1) then begin
                    if not FindSourceGroup(PurchaseLine, TempNonDedVATGroup) then
                        Error(MissingGroupErr);
                    if TempNonDedVATGroup."Non-Deductible VAT %" <> PurchaseLine."Non-Deductible VAT %" then
                        Error(PostingMixedRatesErr);
                end;
            until PurchaseLine.Next() = 0;
        TempNonDedVATGroup.Reset();
        TempOtherGroup.Copy(TempNonDedVATGroup, true);
        if TempNonDedVATGroup.FindSet() then
            repeat
                TempOtherGroup.Reset();
                TempOtherGroup.SetRange("VAT Identifier", TempNonDedVATGroup."VAT Identifier");
                TempOtherGroup.SetFilter("Non-Deductible VAT %", '<>%1', TempNonDedVATGroup."Non-Deductible VAT %");
                if not TempOtherGroup.IsEmpty() then
                    Error(PostingMixedRatesErr);
                TempVATAmountLine.Get(
                    TempNonDedVATGroup."VAT Identifier", TempNonDedVATGroup."VAT Calculation Type", TempNonDedVATGroup."Tax Group Code",
                    TempNonDedVATGroup."Use Tax", TempNonDedVATGroup.Positive);
                CheckPostingGroupInputs(TempVATAmountLine, TempNonDedVATGroup);
            until TempNonDedVATGroup.Next() = 0;
        TempNonDedVATGroup.Reset();
        TempNonDedVATGroupRemainder.Reset();
        TempNonDedVATGroupRemainder.DeleteAll();
    end;

    internal procedure CheckPostingQuantity(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; Quantity: Decimal)
    var
        SourceQuantity: Decimal;
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        if (PurchaseLine."Document Type" <> PurchaseHeader."Document Type") or (PurchaseLine."Document No." <> PurchaseHeader."No.") then
            Error(InvalidGroupScopeErr);
        case QtyType of
            QtyType::General:
                SourceQuantity := PurchaseLine.Quantity;
            QtyType::Invoicing:
                SourceQuantity := PurchaseLine."Qty. to Invoice";
            QtyType::Shipping:
                if PurchaseHeader.IsCreditDocType() then
                    SourceQuantity := PurchaseLine."Return Qty. to Ship"
                else
                    SourceQuantity := PurchaseLine."Qty. to Receive";
            else
                Error(PostingQuantityErr);
        end;
        if Quantity <> SourceQuantity then
            Error(PostingQuantityErr);
    end;

    internal procedure GetPostingGroup(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        SourceFilters: Text;
    begin
        CheckPostingKey();
        if not FindSourceGroup(PurchaseLine, TempNonDedVATGroup) then
            Error(MissingGroupErr);
        SourceFilters := TempNonDedVATGroup."Source Filters";
        ValidatePair(PurchaseHeader, QtyType, SourceFilters, TempVATAmountLine, TempNonDedVATGroup);
        if not FindSourceGroup(PurchaseLine, TempNonDedVATGroup) then
            Error(MissingGroupErr);
        TempNonDedVATGroup.TestField("Non-Deductible VAT %", PurchaseLine."Non-Deductible VAT %");
        TempVATAmountLine.Get(
            TempNonDedVATGroup."VAT Identifier", TempNonDedVATGroup."VAT Calculation Type", TempNonDedVATGroup."Tax Group Code",
            TempNonDedVATGroup."Use Tax", TempNonDedVATGroup.Positive);
        CheckPostingGroupInputs(TempVATAmountLine, TempNonDedVATGroup);
    end;

    internal procedure CheckPostingSource(OriginalPurchaseHeader: Record "Purchase Header"; PurchaseHeader: Record "Purchase Header"; OriginalPurchaseLine: Record "Purchase Line"; PurchaseLine: Record "Purchase Line"; OriginalQuantity: Decimal; Quantity: Decimal)
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        if (OriginalQuantity <> Quantity) or
           (OriginalPurchaseHeader."Document Type" <> PurchaseHeader."Document Type") or
           (OriginalPurchaseHeader."No." <> PurchaseHeader."No.") or
           (OriginalPurchaseHeader."Currency Code" <> PurchaseHeader."Currency Code") or
           (OriginalPurchaseHeader."Prices Including VAT" <> PurchaseHeader."Prices Including VAT") or
           (OriginalPurchaseHeader."VAT Base Discount %" <> PurchaseHeader."VAT Base Discount %") or
           (OriginalPurchaseHeader."Currency Factor" <> PurchaseHeader."Currency Factor") or
           (OriginalPurchaseHeader."Posting Date" <> PurchaseHeader."Posting Date") or
           (OriginalPurchaseHeader."Tax Area Code" <> PurchaseHeader."Tax Area Code") or
           (OriginalPurchaseHeader."Tax Liable" <> PurchaseHeader."Tax Liable") or
           (OriginalPurchaseLine."Document Type" <> PurchaseLine."Document Type") or
           (OriginalPurchaseLine."Document No." <> PurchaseLine."Document No.") or
           (OriginalPurchaseLine."Line No." <> PurchaseLine."Line No.") or
           (OriginalPurchaseLine."VAT Identifier" <> PurchaseLine."VAT Identifier") or
           (OriginalPurchaseLine."VAT Calculation Type" <> PurchaseLine."VAT Calculation Type") or
           (OriginalPurchaseLine."Tax Group Code" <> PurchaseLine."Tax Group Code") or
           (OriginalPurchaseLine."VAT Bus. Posting Group" <> PurchaseLine."VAT Bus. Posting Group") or
           (OriginalPurchaseLine."VAT Prod. Posting Group" <> PurchaseLine."VAT Prod. Posting Group") or
           ((OriginalPurchaseLine."VAT Calculation Type" <> OriginalPurchaseLine."VAT Calculation Type"::"Sales Tax") and
            (OriginalPurchaseLine."VAT %" <> PurchaseLine."VAT %")) or
           (OriginalPurchaseLine."Use Tax" <> PurchaseLine."Use Tax") or
           (OriginalPurchaseLine."Non-Ded. VAT Rate State" <> PurchaseLine."Non-Ded. VAT Rate State") or
           (OriginalPurchaseLine."Non-Deductible VAT %" <> PurchaseLine."Non-Deductible VAT %") or
           (OriginalPurchaseLine.Quantity <> PurchaseLine.Quantity) or
           (OriginalPurchaseLine."Qty. to Invoice" <> PurchaseLine."Qty. to Invoice") or
           (OriginalPurchaseLine."Direct Unit Cost" <> PurchaseLine."Direct Unit Cost") or
           (OriginalPurchaseLine."Line Discount %" <> PurchaseLine."Line Discount %")
        then
            Error(ChangedSourceErr);
        if ((OriginalQuantity = 0) or (OriginalPurchaseLine."Direct Unit Cost" = 0)) and
           ((PurchaseLine."Line Amount" <> 0) or (PurchaseLine."Line Discount Amount" <> 0) or
            (PurchaseLine."Inv. Discount Amount" <> 0) or (PurchaseLine."VAT Base Amount" <> 0) or
            (PurchaseLine.Amount <> 0) or (PurchaseLine."Amount Including VAT" <> 0) or
            (PurchaseLine."Non-Deductible VAT Base" <> 0) or (PurchaseLine."Non-Deductible VAT Amount" <> 0))
        then
            Error(PostingTotalsErr);
    end;

    local procedure CheckPostingGroupInputs(TempVATAmountLine: Record "VAT Amount Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        TempNonDedVATGroup.TestField("Source Table ID", 0);
        if (TempNonDedVATGroup."Line Amount" = TempNonDedVATGroup."Invoice Discount Amount") and
           ((TempNonDedVATGroup."VAT Base" <> 0) or (TempNonDedVATGroup."VAT Amount" <> 0))
        then
            Error(ZeroAllocationBaseErr);
        if TempNonDedVATGroup."Includes Prepayment" then
            Error(PostingPrepaymentErr);
        if (TempNonDedVATGroup."Invoice Discount Amount" <> TempNonDedVATGroup."Source Invoice Discount") or
           (TempNonDedVATGroup."VAT Difference" <> TempNonDedVATGroup."Source VAT Difference") or
           (TempNonDedVATGroup."Non-Deductible VAT Diff." <> TempNonDedVATGroup."Source Non-Ded. VAT Diff.")
        then
            Error(PostingEditedAmountsErr);
        CheckPostingProjection(TempVATAmountLine, TempNonDedVATGroup);
    end;

    internal procedure CheckPostingProjection(TempVATAmountLine: Record "VAT Amount Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempEmptyVATAmountLine: Record "VAT Amount Line";
        VATRecordRef: RecordRef;
        EmptyVATRecordRef: RecordRef;
        GroupRecordRef: RecordRef;
        VATFieldRef: FieldRef;
        EmptyFieldRef: FieldRef;
        FieldAmount: Decimal;
        FieldIndex: Integer;
    begin
        TempEmptyVATAmountLine.Init();
        VATRecordRef.GetTable(TempVATAmountLine);
        EmptyVATRecordRef.GetTable(TempEmptyVATAmountLine);
        GroupRecordRef.GetTable(TempNonDedVATGroup);
        for FieldIndex := 1 to VATRecordRef.FieldCount() do begin
            VATFieldRef := VATRecordRef.FieldIndex(FieldIndex);
            if (VATFieldRef.Number < 2000000000) and not GroupRecordRef.FieldExist(VATFieldRef.Number) then begin
                EmptyFieldRef := EmptyVATRecordRef.Field(VATFieldRef.Number);
                if VATFieldRef.Type = FieldType::Decimal then begin
                    FieldAmount := VATFieldRef.Value;
                    if FieldAmount <> 0 then
                        Error(PostingComponentErr, VATFieldRef.Caption);
                end else
                    if Format(VATFieldRef.Value, 0, 9) <> Format(EmptyFieldRef.Value, 0, 9) then
                        Error(PostingComponentErr, VATFieldRef.Caption);
            end;
        end;
    end;

    internal procedure GetPostingRemainder(TempNonDedVATGroup: Record "Non-Ded. VAT Group"; var TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group")
    begin
        TempNonDedVATGroup.TestField("Source Table ID", 0);
        if TempNonDedVATGroupRemainder.Get(
             TempNonDedVATGroup."VAT Identifier", TempNonDedVATGroup."VAT Calculation Type", TempNonDedVATGroup."Tax Group Code",
             TempNonDedVATGroup."Use Tax", TempNonDedVATGroup.Positive, TempNonDedVATGroup.Captured, TempNonDedVATGroup."Captured Rate")
        then begin
            CheckPostingRemainder(TempNonDedVATGroup, TempNonDedVATGroupRemainder);
            exit;
        end;
        TempNonDedVATGroupRemainder := TempNonDedVATGroup;
        TempNonDedVATGroupRemainder."Source Group Line Amount" := TempNonDedVATGroup."Line Amount";
        TempNonDedVATGroupRemainder."Source Group Quantity" := TempNonDedVATGroup.Quantity;
        TempNonDedVATGroupRemainder."Source Group VAT Base" := TempNonDedVATGroup."VAT Base";
        TempNonDedVATGroupRemainder."Source Group Amount Incl. VAT" := TempNonDedVATGroup."Amount Including VAT";
        TempNonDedVATGroupRemainder."Line Amount" := 0;
        TempNonDedVATGroupRemainder.Quantity := 0;
        TempNonDedVATGroupRemainder."VAT Base" := 0;
        TempNonDedVATGroupRemainder."VAT Amount" := 0;
        TempNonDedVATGroupRemainder."Amount Including VAT" := 0;
        TempNonDedVATGroupRemainder."Invoice Discount Amount" := 0;
        TempNonDedVATGroupRemainder."Non-Deductible VAT Base" := 0;
        TempNonDedVATGroupRemainder."Non-Deductible VAT Amount" := 0;
        TempNonDedVATGroupRemainder.Insert();
    end;

    internal procedure CheckPostingRemainder(TempNonDedVATGroup: Record "Non-Ded. VAT Group"; TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group")
    begin
        TempNonDedVATGroup.TestField("Source Table ID", 0);
        TempNonDedVATGroupRemainder.TestField("Source Table ID", 0);
        if (TempNonDedVATGroupRemainder."Document Type" <> TempNonDedVATGroup."Document Type") or
           (TempNonDedVATGroupRemainder."Document No." <> TempNonDedVATGroup."Document No.") or
           (TempNonDedVATGroupRemainder."Quantity Type" <> TempNonDedVATGroup."Quantity Type") or
           (TempNonDedVATGroupRemainder."Currency Code" <> TempNonDedVATGroup."Currency Code") or
           (TempNonDedVATGroupRemainder."Source Company" <> TempNonDedVATGroup."Source Company") or
           (TempNonDedVATGroupRemainder."Source Filters" <> TempNonDedVATGroup."Source Filters") or
           (TempNonDedVATGroupRemainder."Prices Including VAT" <> TempNonDedVATGroup."Prices Including VAT") or
           (TempNonDedVATGroupRemainder."VAT Base Discount %" <> TempNonDedVATGroup."VAT Base Discount %") or
           (TempNonDedVATGroupRemainder."Currency Factor" <> TempNonDedVATGroup."Currency Factor") or
           (TempNonDedVATGroupRemainder."Posting Date" <> TempNonDedVATGroup."Posting Date") or
           (TempNonDedVATGroupRemainder."Tax Area Code" <> TempNonDedVATGroup."Tax Area Code") or
           (TempNonDedVATGroupRemainder."Tax Liable" <> TempNonDedVATGroup."Tax Liable") or
           (TempNonDedVATGroupRemainder."VAT %" <> TempNonDedVATGroup."VAT %") or
           (TempNonDedVATGroupRemainder."Inv. Disc. Base Amount" <> TempNonDedVATGroup."Inv. Disc. Base Amount") or
           (TempNonDedVATGroupRemainder.Modified <> TempNonDedVATGroup.Modified) or
           (TempNonDedVATGroupRemainder."Includes Prepayment" <> TempNonDedVATGroup."Includes Prepayment") or
           (TempNonDedVATGroupRemainder."Non-Deductible VAT %" <> TempNonDedVATGroup."Non-Deductible VAT %") or
           (TempNonDedVATGroupRemainder."VAT Clause Code" <> TempNonDedVATGroup."VAT Clause Code") or
           (TempNonDedVATGroupRemainder."Tax Category" <> TempNonDedVATGroup."Tax Category") or
           (TempNonDedVATGroupRemainder."Source Group Line Amount" <> TempNonDedVATGroup."Line Amount") or
           (TempNonDedVATGroupRemainder."Source Group Quantity" <> TempNonDedVATGroup.Quantity) or
           (TempNonDedVATGroupRemainder."Source Group VAT Base" <> TempNonDedVATGroup."VAT Base") or
           (TempNonDedVATGroupRemainder."Source Group Amount Incl. VAT" <> TempNonDedVATGroup."Amount Including VAT") or
           (TempNonDedVATGroupRemainder."Calculated VAT Amount" <> TempNonDedVATGroup."Calculated VAT Amount") or
           (TempNonDedVATGroupRemainder."VAT Difference" <> TempNonDedVATGroup."VAT Difference") or
           (TempNonDedVATGroupRemainder."Taxable Base" <> TempNonDedVATGroup."Taxable Base") or
           (TempNonDedVATGroupRemainder."Calc. Non-Ded. VAT Amount" <> TempNonDedVATGroup."Calc. Non-Ded. VAT Amount") or
           (TempNonDedVATGroupRemainder."Deductible VAT Base" <> TempNonDedVATGroup."Deductible VAT Base") or
           (TempNonDedVATGroupRemainder."Deductible VAT Amount" <> TempNonDedVATGroup."Deductible VAT Amount") or
           (TempNonDedVATGroupRemainder."Non-Deductible VAT Diff." <> TempNonDedVATGroup."Non-Deductible VAT Diff.") or
           (TempNonDedVATGroupRemainder."Source Invoice Discount" <> TempNonDedVATGroup."Source Invoice Discount") or
           (TempNonDedVATGroupRemainder."Source VAT Difference" <> TempNonDedVATGroup."Source VAT Difference") or
           (TempNonDedVATGroupRemainder."Source Non-Ded. VAT Diff." <> TempNonDedVATGroup."Source Non-Ded. VAT Diff.")
        then
            Error(PostingRemainderErr);
    end;

    internal procedure DividePostingAmounts(var PurchaseLine: Record "Purchase Line"; TempVATAmountLine: Record "VAT Amount Line"; var TempVATAmountLineRemainder: Record "VAT Amount Line"; TaxableBase: Decimal; AmountRoundingPrecision: Decimal)
    begin
        // Use rounded net amounts so VAT-inclusive bases are not rounded a second time.
        // The VAT Base remainder carries taxable-base residue, not the raw tax-envelope base.
        PurchaseLine."VAT Base Amount" := DividePostingComponent(
            TaxableBase, PurchaseLine.Amount, TempVATAmountLine."Amount Including VAT" - TempVATAmountLine."VAT Amount",
            TempVATAmountLineRemainder."VAT Base", AmountRoundingPrecision);
        PurchaseLine."Non-Deductible VAT Base" := DividePostingComponent(
            TempVATAmountLine."Non-Deductible VAT Base", PurchaseLine."VAT Base Amount", TaxableBase,
            TempVATAmountLineRemainder."Non-Deductible VAT Base", AmountRoundingPrecision);
        PurchaseLine."Non-Deductible VAT Amount" := DividePostingComponent(
            TempVATAmountLine."Non-Deductible VAT Amount", PurchaseLine."Amount Including VAT" - PurchaseLine.Amount, TempVATAmountLine."VAT Amount",
            TempVATAmountLineRemainder."Non-Deductible VAT Amount", AmountRoundingPrecision);
        CheckPostingSplit(PurchaseLine."VAT Base Amount", PurchaseLine."Non-Deductible VAT Base");
        CheckPostingSplit(PurchaseLine."Amount Including VAT" - PurchaseLine.Amount, PurchaseLine."Non-Deductible VAT Amount");
    end;

    local procedure DividePostingComponent(Amount: Decimal; Part: Decimal; Total: Decimal; var Remainder: Decimal; AmountRoundingPrecision: Decimal) Result: Decimal
    begin
        if Amount = 0 then begin
            if Remainder <> 0 then
                Error(PostingRemainderErr);
            exit(0);
        end;
        if Total = 0 then
            Error(ZeroAllocationBaseErr);
        if Part = 0 then
            exit(0);
        Remainder += Amount * Part / Total;
        Result := Round(Remainder, AmountRoundingPrecision);
        Remainder -= Result;
    end;

    local procedure CheckPostingSplit(FullAmount: Decimal; NonDeductibleAmount: Decimal)
    begin
        if ((FullAmount >= 0) and ((NonDeductibleAmount < 0) or (NonDeductibleAmount > FullAmount))) or
           ((FullAmount < 0) and ((NonDeductibleAmount > 0) or (NonDeductibleAmount < FullAmount)))
        then
            Error(InvalidSplitErr);
    end;

    internal procedure AddPostedLine(PurchaseLine: Record "Purchase Line"; Quantity: Decimal; TempNonDedVATGroup: Record "Non-Ded. VAT Group"; var TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group"; AmountRoundingPrecision: Decimal)
    begin
        CheckPostingSplit(PurchaseLine."VAT Base Amount", PurchaseLine."Non-Deductible VAT Base");
        CheckPostingSplit(PurchaseLine."Amount Including VAT" - PurchaseLine.Amount, PurchaseLine."Non-Deductible VAT Amount");
        TempNonDedVATGroupRemainder."Line Amount" += PurchaseLine."Line Amount";
        TempNonDedVATGroupRemainder.Quantity += Quantity;
        TempNonDedVATGroupRemainder."Divided VAT Base" += PurchaseLine."VAT Base Amount";
        TempNonDedVATGroupRemainder."Divided VAT Amount" += PurchaseLine."Amount Including VAT" - PurchaseLine.Amount;
        TempNonDedVATGroupRemainder."Divided Amount Incl. VAT" += PurchaseLine."Amount Including VAT";
        TempNonDedVATGroupRemainder."Divided Non-Ded. VAT Base" += PurchaseLine."Non-Deductible VAT Base";
        TempNonDedVATGroupRemainder."Divided Non-Ded. VAT Amount" += PurchaseLine."Non-Deductible VAT Amount";
        TempNonDedVATGroupRemainder."Divided Invoice Discount" += PurchaseLine."Inv. Discount Amount";
        if Abs(TempNonDedVATGroupRemainder."Line Amount") > Abs(TempNonDedVATGroup."Line Amount") then
            Error(PostingTotalsErr);
        if (TempNonDedVATGroupRemainder."Line Amount" = TempNonDedVATGroup."Line Amount") and
           (TempNonDedVATGroupRemainder.Quantity = TempNonDedVATGroup.Quantity)
        then
            CheckPostedGroup(TempNonDedVATGroup, TempNonDedVATGroupRemainder, AmountRoundingPrecision);
        TempNonDedVATGroupRemainder.Modify();
    end;

    internal procedure CheckPostingTotals(var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; var TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group"; AmountRoundingPrecision: Decimal)
    begin
        TempNonDedVATGroup.Reset();
        TempNonDedVATGroupRemainder.Reset();
        if TempNonDedVATGroup.FindSet() then
            repeat
                if not TempNonDedVATGroupRemainder.Get(
                     TempNonDedVATGroup."VAT Identifier", TempNonDedVATGroup."VAT Calculation Type", TempNonDedVATGroup."Tax Group Code",
                     TempNonDedVATGroup."Use Tax", TempNonDedVATGroup.Positive, TempNonDedVATGroup.Captured, TempNonDedVATGroup."Captured Rate")
                then
                    Error(PostingTotalsErr);
                CheckPostedGroup(TempNonDedVATGroup, TempNonDedVATGroupRemainder, AmountRoundingPrecision);
            until TempNonDedVATGroup.Next() = 0;
        if TempNonDedVATGroup.Count() <> TempNonDedVATGroupRemainder.Count() then
            Error(PostingTotalsErr);
    end;

    local procedure CheckPostedGroup(TempNonDedVATGroup: Record "Non-Ded. VAT Group"; TempNonDedVATGroupRemainder: Record "Non-Ded. VAT Group"; AmountRoundingPrecision: Decimal)
    begin
        if (TempNonDedVATGroupRemainder."Line Amount" <> TempNonDedVATGroup."Line Amount") or
           (TempNonDedVATGroupRemainder.Quantity <> TempNonDedVATGroup.Quantity) or
           (TempNonDedVATGroupRemainder."Divided VAT Base" <> TempNonDedVATGroup."Taxable Base") or
           (TempNonDedVATGroupRemainder."Divided VAT Amount" <> TempNonDedVATGroup."VAT Amount") or
           (TempNonDedVATGroupRemainder."Divided Amount Incl. VAT" <> TempNonDedVATGroup."Amount Including VAT") or
           (TempNonDedVATGroupRemainder."Divided Non-Ded. VAT Base" <> TempNonDedVATGroup."Non-Deductible VAT Base") or
           (TempNonDedVATGroupRemainder."Divided Non-Ded. VAT Amount" <> TempNonDedVATGroup."Non-Deductible VAT Amount") or
           (TempNonDedVATGroupRemainder."Divided Invoice Discount" <> TempNonDedVATGroup."Invoice Discount Amount") or
           (Round(TempNonDedVATGroupRemainder."VAT Base", AmountRoundingPrecision) <> 0) or
           (Round(TempNonDedVATGroupRemainder."VAT Amount", AmountRoundingPrecision) <> 0) or
           (Round(TempNonDedVATGroupRemainder."Amount Including VAT", AmountRoundingPrecision) <> 0) or
           (Round(TempNonDedVATGroupRemainder."Invoice Discount Amount", AmountRoundingPrecision) <> 0) or
           (Round(TempNonDedVATGroupRemainder."Non-Deductible VAT Base", AmountRoundingPrecision) <> 0) or
           (Round(TempNonDedVATGroupRemainder."Non-Deductible VAT Amount", AmountRoundingPrecision) <> 0)
        then
            Error(PostingTotalsErr);
    end;

    internal procedure ErrorHandledCalculation()
    begin
        Error(HandledCalculationErr);
    end;

    internal procedure CheckCompany(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line")
    var
        OriginalFilterGroup: Integer;
    begin
        if (PurchaseHeader.CurrentCompany() <> CompanyName()) or (PurchaseLine.CurrentCompany() <> CompanyName()) then
            Error(SourceCompanyErr);
        OriginalFilterGroup := PurchaseLine.FilterGroup();
        if OriginalFilterGroup = 100 then
            Error(ReservedFilterGroupErr);
        PurchaseLine.FilterGroup(100);
        if PurchaseLine.GetFilters() <> '' then
            Error(ReservedFilterGroupErr);
        PurchaseLine.FilterGroup(OriginalFilterGroup);
    end;

    internal procedure AddLine(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; SourceFilters: Text; QtyType: Option General,Invoicing,Shipping; TempPreviousVATAmountLine: Record "VAT Amount Line"; TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        VATPostingSetup: Record "VAT Posting Setup";
        DefaultGLAccount: Record "G/L Account";
        RateState: Enum "Non-Deductible VAT Rate State";
        Rate: Decimal;
        Captured: Boolean;
    begin
        RateState := PurchaseLine."Non-Ded. VAT Rate State";
        Captured := RateState <> RateState::Uninitialized;
        if Captured then begin
            VATPostingSetup.Get(PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group");
            Rate := PurchaseLine."Non-Deductible VAT %";
            NonDedVATImpl.InitializeNonDeductibleVATRate(VATPostingSetup, Enum::"General Posting Type"::Purchase, DefaultGLAccount, Rate, RateState);
            NonDedVATImpl.CheckNonDeductibleVATRateCalculation(PurchaseLine."VAT Calculation Type", PurchaseLine."Deferral Code" <> '', false, Rate);
            if PurchaseLine."Prepayment Line" and (Rate <> 0) then
                Error(PrepaymentErr);
        end;

        if not TempNonDedVATGroup.Get(
             TempVATAmountLine."VAT Identifier", TempVATAmountLine."VAT Calculation Type", TempVATAmountLine."Tax Group Code",
             TempVATAmountLine."Use Tax", TempVATAmountLine.Positive, Captured, Rate)
        then begin
            TempNonDedVATGroup.Init();
            TempNonDedVATGroup."VAT Identifier" := TempVATAmountLine."VAT Identifier";
            TempNonDedVATGroup."VAT Calculation Type" := TempVATAmountLine."VAT Calculation Type";
            TempNonDedVATGroup."Tax Group Code" := TempVATAmountLine."Tax Group Code";
            TempNonDedVATGroup."Use Tax" := TempVATAmountLine."Use Tax";
            TempNonDedVATGroup.Positive := TempVATAmountLine.Positive;
            TempNonDedVATGroup.Captured := Captured;
            TempNonDedVATGroup."Captured Rate" := Rate;
            TempNonDedVATGroup."Non-Deductible VAT %" := PurchaseLine."Non-Deductible VAT %";
            TempNonDedVATGroup."VAT %" := TempVATAmountLine."VAT %";
            TempNonDedVATGroup."VAT Clause Code" := TempVATAmountLine."VAT Clause Code";
            TempNonDedVATGroup."Tax Category" := TempVATAmountLine."Tax Category";
            SetScope(PurchaseHeader, SourceFilters, QtyType, TempNonDedVATGroup);
            TempNonDedVATGroup.Modified := true;
            TempNonDedVATGroup.Insert();
        end;
        TempNonDedVATGroup."Line Amount" += TempVATAmountLine."Line Amount" - TempPreviousVATAmountLine."Line Amount";
        TempNonDedVATGroup."Inv. Disc. Base Amount" += TempVATAmountLine."Inv. Disc. Base Amount" - TempPreviousVATAmountLine."Inv. Disc. Base Amount";
        TempNonDedVATGroup."Invoice Discount Amount" += TempVATAmountLine."Invoice Discount Amount" - TempPreviousVATAmountLine."Invoice Discount Amount";
        TempNonDedVATGroup."Source Invoice Discount" += TempVATAmountLine."Invoice Discount Amount" - TempPreviousVATAmountLine."Invoice Discount Amount";
        TempNonDedVATGroup.Quantity += TempVATAmountLine.Quantity - TempPreviousVATAmountLine.Quantity;
        TempNonDedVATGroup."VAT Difference" += TempVATAmountLine."VAT Difference" - TempPreviousVATAmountLine."VAT Difference";
        TempNonDedVATGroup."Source VAT Difference" += TempVATAmountLine."VAT Difference" - TempPreviousVATAmountLine."VAT Difference";
        TempNonDedVATGroup."Non-Deductible VAT Diff." += PurchaseLine."Non-Deductible VAT Diff.";
        TempNonDedVATGroup."Source Non-Ded. VAT Diff." += PurchaseLine."Non-Deductible VAT Diff.";
        TempNonDedVATGroup."Includes Prepayment" := TempNonDedVATGroup."Includes Prepayment" or PurchaseLine."Prepayment Line";
        TempNonDedVATGroup.Modify();
    end;

    internal procedure Complete(PurchaseHeader: Record "Purchase Header"; Currency: Record Currency; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempCorrectionGroup: Record "Non-Ded. VAT Group";
        TotalWeight: Decimal;
        CumulativeWeight: Decimal;
        AllocatedBase: Decimal;
        AllocatedVAT: Decimal;
        CumulativeTaxableBase: Decimal;
        AllocatedTaxableBase: Decimal;
        TotalLineAmount: Decimal;
        TotalDiscount: Decimal;
        TotalDifference: Decimal;
        LargestAmount: Decimal;
    begin
        TempVATAmountLine.Reset();
        if TempVATAmountLine.FindSet() then
            repeat
                TempNonDedVATGroup.SetEnvelopeFilter(TempVATAmountLine);
                if not TempNonDedVATGroup.FindSet() then
                    Error(MissingGroupErr);
                TotalWeight := 0;
                TotalLineAmount := 0;
                TotalDiscount := 0;
                TotalDifference := 0;
                LargestAmount := -1;
                repeat
                    TotalWeight += Abs(TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount");
                    TotalLineAmount += TempNonDedVATGroup."Line Amount";
                    TotalDiscount += TempNonDedVATGroup."Invoice Discount Amount";
                    TotalDifference += TempNonDedVATGroup."VAT Difference";
                    if Abs(TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount") > LargestAmount then begin
                        LargestAmount := Abs(TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount");
                        TempCorrectionGroup := TempNonDedVATGroup;
                    end;
                until TempNonDedVATGroup.Next() = 0;
                if (TotalLineAmount <> TempVATAmountLine."Line Amount") or
                   (TotalDiscount <> TempVATAmountLine."Invoice Discount Amount") or
                   (TotalDifference <> TempVATAmountLine."VAT Difference") or
                   (TempVATAmountLine."Amount Including VAT" <> TempVATAmountLine."VAT Base" + TempVATAmountLine."VAT Amount")
                then
                    Error(GroupTotalsErr);
                if (TotalWeight = 0) and
                   ((TempVATAmountLine."VAT Base" <> 0) or (TempVATAmountLine."VAT Amount" <> TempVATAmountLine."VAT Difference"))
                then
                    Error(ZeroAllocationBaseErr);
                CumulativeWeight := 0;
                AllocatedBase := 0;
                AllocatedVAT := 0;
                CumulativeTaxableBase := 0;
                AllocatedTaxableBase := 0;
                TempVATAmountLine."Non-Deductible VAT Base" := 0;
                TempVATAmountLine."Non-Deductible VAT Amount" := 0;
                TempVATAmountLine."Calc. Non-Ded. VAT Amount" := 0;
                TempVATAmountLine."Non-Deductible VAT Diff." := 0;
                TempVATAmountLine."Deductible VAT Base" := 0;
                TempVATAmountLine."Deductible VAT Amount" := 0;
                TempNonDedVATGroup.FindSet();
                repeat
                    if (TempNonDedVATGroup.Captured <> TempCorrectionGroup.Captured) or
                       (TempNonDedVATGroup."Captured Rate" <> TempCorrectionGroup."Captured Rate")
                    then
                        AllocateGroup(PurchaseHeader, Currency, TotalWeight, false, CumulativeWeight, AllocatedBase, AllocatedVAT, CumulativeTaxableBase, AllocatedTaxableBase, TempVATAmountLine, TempNonDedVATGroup);
                until TempNonDedVATGroup.Next() = 0;
                TempNonDedVATGroup.Get(
                    TempCorrectionGroup."VAT Identifier", TempCorrectionGroup."VAT Calculation Type", TempCorrectionGroup."Tax Group Code",
                    TempCorrectionGroup."Use Tax", TempCorrectionGroup.Positive, TempCorrectionGroup.Captured, TempCorrectionGroup."Captured Rate");
                // The largest group closes the signed tax envelope; key order breaks equal-weight ties.
                AllocateGroup(PurchaseHeader, Currency, TotalWeight, true, CumulativeWeight, AllocatedBase, AllocatedVAT, CumulativeTaxableBase, AllocatedTaxableBase, TempVATAmountLine, TempNonDedVATGroup);
                if (Round(TempVATAmountLine."VAT Base" * (1 - PurchaseHeader."VAT Base Discount %" / 100), Currency."Amount Rounding Precision") <>
                    TempVATAmountLine."Deductible VAT Base" + TempVATAmountLine."Non-Deductible VAT Base") or
                   (TempVATAmountLine."VAT Amount" <> TempVATAmountLine."Deductible VAT Amount" + TempVATAmountLine."Non-Deductible VAT Amount")
                then
                    Error(GroupTotalsErr);
                TempVATAmountLine.Modify();
            until TempVATAmountLine.Next() = 0;
        OnAfterComplete(PurchaseHeader, Currency, TempVATAmountLine, TempNonDedVATGroup);
        TempNonDedVATGroup.Reset();
    end;

    local procedure AllocateGroup(PurchaseHeader: Record "Purchase Header"; Currency: Record Currency; TotalWeight: Decimal; LastGroup: Boolean; var CumulativeWeight: Decimal; var AllocatedBase: Decimal; var AllocatedVAT: Decimal; var CumulativeTaxableBase: Decimal; var AllocatedTaxableBase: Decimal; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        TempGroupVATAmountLine: Record "VAT Amount Line";
        BaseToAllocate: Decimal;
        NewAllocatedBase: Decimal;
        NewAllocatedVAT: Decimal;
        Factor: Decimal;
        AdjustBaseForDifference: Boolean;
    begin
        CumulativeWeight += Abs(TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount");
        BaseToAllocate := TempVATAmountLine."VAT Base";
        AdjustBaseForDifference := PurchaseHeader."Prices Including VAT" and
            (TempVATAmountLine."VAT Calculation Type" in [TempVATAmountLine."VAT Calculation Type"::"Normal VAT", TempVATAmountLine."VAT Calculation Type"::"Reverse Charge VAT"]);
        if AdjustBaseForDifference then
            BaseToAllocate += TempVATAmountLine."VAT Difference";
        if LastGroup then begin
            NewAllocatedBase := BaseToAllocate;
            NewAllocatedVAT := TempVATAmountLine."VAT Amount" - TempVATAmountLine."VAT Difference";
        end else begin
            if TotalWeight = 0 then begin
                if (BaseToAllocate <> 0) or (TempVATAmountLine."VAT Amount" <> TempVATAmountLine."VAT Difference") then
                    Error(ZeroAllocationBaseErr);
                Factor := 0;
            end else
                Factor := CumulativeWeight / TotalWeight;
            NewAllocatedBase := Round(BaseToAllocate * Factor, Currency."Amount Rounding Precision");
            NewAllocatedVAT := Round((TempVATAmountLine."VAT Amount" - TempVATAmountLine."VAT Difference") * Factor, Currency."Amount Rounding Precision");
        end;
        TempNonDedVATGroup."VAT Amount" := NewAllocatedVAT - AllocatedVAT + TempNonDedVATGroup."VAT Difference";
        TempNonDedVATGroup."VAT Base" := NewAllocatedBase - AllocatedBase;
        AllocatedBase := NewAllocatedBase;
        AllocatedVAT := NewAllocatedVAT;
        if AdjustBaseForDifference then begin
            TempNonDedVATGroup."VAT Base" -= TempNonDedVATGroup."VAT Difference";
            if PurchaseHeader."VAT Base Discount %" = 0 then
                TempNonDedVATGroup."VAT Base" := TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount" - TempNonDedVATGroup."VAT Amount";
        end;
        TempNonDedVATGroup."Amount Including VAT" := TempNonDedVATGroup."VAT Base" + TempNonDedVATGroup."VAT Amount";
        TempNonDedVATGroup."Calculated VAT Amount" := TempNonDedVATGroup."VAT Amount" - TempNonDedVATGroup."VAT Difference";
        CumulativeTaxableBase += TempNonDedVATGroup."VAT Base" * (1 - PurchaseHeader."VAT Base Discount %" / 100);
        TempNonDedVATGroup."Taxable Base" := Round(CumulativeTaxableBase, Currency."Amount Rounding Precision") - AllocatedTaxableBase;
        AllocatedTaxableBase += TempNonDedVATGroup."Taxable Base";
        if (TempNonDedVATGroup.Positive and ((TempNonDedVATGroup."VAT Base" < 0) or (TempNonDedVATGroup."VAT Amount" < 0))) or
           (not TempNonDedVATGroup.Positive and ((TempNonDedVATGroup."VAT Base" > 0) or (TempNonDedVATGroup."VAT Amount" > 0)))
        then
            Error(GroupSignErr);
        if TempNonDedVATGroup.Captured then begin
            TempNonDedVATGroup.TestField("Non-Deductible VAT %", TempNonDedVATGroup."Captured Rate");
            if TempNonDedVATGroup."Captured Rate" = 0 then
                TempNonDedVATGroup.TestField("Non-Deductible VAT Diff.", 0);
        end;
        TempGroupVATAmountLine.TransferFields(TempNonDedVATGroup);
        TempGroupVATAmountLine."VAT Base" := TempNonDedVATGroup."Taxable Base";
        TempGroupVATAmountLine."Amount Including VAT" := TempNonDedVATGroup."Taxable Base" + TempNonDedVATGroup."VAT Amount";
        NonDeductibleVAT.UpdateNonDeductibleAmountsWithDiffInVATAmountLine(TempGroupVATAmountLine, Currency);
        if ((TempGroupVATAmountLine."VAT Base" >= 0) and
            ((TempGroupVATAmountLine."Non-Deductible VAT Base" < 0) or (TempGroupVATAmountLine."Non-Deductible VAT Base" > TempGroupVATAmountLine."VAT Base"))) or
           ((TempGroupVATAmountLine."VAT Base" < 0) and
            ((TempGroupVATAmountLine."Non-Deductible VAT Base" > 0) or (TempGroupVATAmountLine."Non-Deductible VAT Base" < TempGroupVATAmountLine."VAT Base"))) or
           ((TempGroupVATAmountLine."VAT Amount" >= 0) and
            ((TempGroupVATAmountLine."Non-Deductible VAT Amount" < 0) or (TempGroupVATAmountLine."Non-Deductible VAT Amount" > TempGroupVATAmountLine."VAT Amount"))) or
           ((TempGroupVATAmountLine."VAT Amount" < 0) and
            ((TempGroupVATAmountLine."Non-Deductible VAT Amount" > 0) or (TempGroupVATAmountLine."Non-Deductible VAT Amount" < TempGroupVATAmountLine."VAT Amount")))
        then
            Error(InvalidSplitErr);
        TempGroupVATAmountLine."Deductible VAT Base" := TempGroupVATAmountLine."VAT Base" - TempGroupVATAmountLine."Non-Deductible VAT Base";
        TempGroupVATAmountLine."Deductible VAT Amount" := TempGroupVATAmountLine."VAT Amount" - TempGroupVATAmountLine."Non-Deductible VAT Amount";
        TempGroupVATAmountLine."VAT Base" := TempNonDedVATGroup."VAT Base";
        TempGroupVATAmountLine."Amount Including VAT" := TempNonDedVATGroup."Amount Including VAT";
        TempNonDedVATGroup.TransferFields(TempGroupVATAmountLine, false);
        TempNonDedVATGroup.Modify();
        NonDeductibleVAT.Increment(TempVATAmountLine, TempGroupVATAmountLine);
    end;

    internal procedure Redistribute(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"): Boolean
    begin
        exit(Redistribute(PurchaseHeader, QtyType, PurchaseLine, TempVATAmountLine, TempNonDedVATGroup, false));
    end;

    local procedure Redistribute(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; ApplyEdits: Boolean) LineWasModified: Boolean
    var
        TempGroupVATAmountLine: Record "VAT Amount Line";
        TempOriginalPurchaseLine: Record "Purchase Line" temporary;
        DocumentPurchaseLine: Record "Purchase Line";
        Currency: Record Currency;
        SourceFilters: Text;
        OriginalFilterGroup: Integer;
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        if QtyType = QtyType::Shipping then
            exit(false);
        SourceFilters := PurchaseLine.GetFilters();
        ValidatePair(PurchaseHeader, QtyType, SourceFilters, TempVATAmountLine, TempNonDedVATGroup, ApplyEdits);
        ValidateSource(PurchaseHeader, QtyType, PurchaseLine, TempNonDedVATGroup);
        if PurchaseLine.FindSet() then
            repeat
                if not PurchaseLine.ZeroAmountLine(QtyType) then
                    if not FindSourceGroup(PurchaseLine, TempNonDedVATGroup) then
                        Error(MissingGroupErr);
            until PurchaseLine.Next() = 0;
        TempNonDedVATGroup.Reset();
        OriginalFilterGroup := PurchaseLine.FilterGroup();
        if OriginalFilterGroup = 100 then
            Error(ReservedFilterGroupErr);
        PurchaseLine.FilterGroup(100);
        if PurchaseLine.GetFilters() <> '' then begin
            PurchaseLine.FilterGroup(OriginalFilterGroup);
            Error(ReservedFilterGroupErr);
        end;
        PurchaseLine.FilterGroup(OriginalFilterGroup);
        if (QtyType = QtyType::Invoicing) and (ApplyEdits or not PurchaseLine.IsTemporary()) then begin
            CheckEditInvoiceQuantities(PurchaseLine, TempNonDedVATGroup);
            PurchaseLine.FilterGroup(100);
            ClearSourceGroupFilter(PurchaseLine);
            PurchaseLine.FilterGroup(OriginalFilterGroup);
            if not PurchaseLine.IsTemporary() then begin
                DocumentPurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
                DocumentPurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
                if (PurchaseLine.GetFilters() <> DocumentPurchaseLine.GetFilters()) or (PurchaseLine.Count() <> DocumentPurchaseLine.Count()) then
                    Error(InvalidGroupScopeErr);
                Currency.Initialize(PurchaseHeader."Currency Code");
                if PurchaseLine.FindSet() then
                    repeat
                        TempOriginalPurchaseLine := PurchaseLine;
                        if PurchaseHeader."Invoice Discount Calculation" <> PurchaseHeader."Invoice Discount Calculation"::Amount then begin
                            TempOriginalPurchaseLine."Inv. Disc. Amount to Invoice" := 0;
                            if PurchaseLine.Quantity <> 0 then
                                TempOriginalPurchaseLine."Inv. Disc. Amount to Invoice" :=
                                    Round(PurchaseLine."Inv. Discount Amount" * PurchaseLine."Qty. to Invoice" / PurchaseLine.Quantity, Currency."Amount Rounding Precision");
                        end;
                        TempOriginalPurchaseLine.Insert();
                    until PurchaseLine.Next() = 0;
            end;
        end;
        if TempNonDedVATGroup.FindSet() then
            repeat
                TempGroupVATAmountLine.Reset();
                TempGroupVATAmountLine.DeleteAll();
                TempGroupVATAmountLine.Init();
                TempGroupVATAmountLine.TransferFields(TempNonDedVATGroup);
                TempGroupVATAmountLine.Insert();
                PurchaseLine.FilterGroup(100);
                SetSourceGroupFilter(PurchaseLine, TempNonDedVATGroup);
                PurchaseLine.FilterGroup(OriginalFilterGroup);
                if PurchaseLine.UpdateVATOnLines(QtyType, PurchaseHeader, PurchaseLine, TempGroupVATAmountLine) then begin
                    if not ((QtyType = QtyType::Invoicing) and not PurchaseLine.IsTemporary()) then
                        RedistributeBase(PurchaseHeader, QtyType, PurchaseLine, TempNonDedVATGroup, ApplyEdits);
                    LineWasModified := true;
                end;
                PurchaseLine.FilterGroup(100);
                ClearSourceGroupFilter(PurchaseLine);
                PurchaseLine.FilterGroup(OriginalFilterGroup);
            until TempNonDedVATGroup.Next() = 0;
        if LineWasModified and (QtyType = QtyType::Invoicing) and not PurchaseLine.IsTemporary() then
            RefreshFullLineAmounts(PurchaseHeader, PurchaseLine, TempOriginalPurchaseLine);
    end;

    local procedure RefreshFullLineAmounts(PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; var TempOriginalPurchaseLine: Record "Purchase Line" temporary)
    var
        TempEditedPurchaseLine: Record "Purchase Line" temporary;
        TempGeneralVATAmountLine: Record "VAT Amount Line";
        TempGeneralNonDedVATGroup: Record "Non-Ded. VAT Group";
        TempDiscountValidationVATAmountLine: Record "VAT Amount Line";
        DifferenceChanged: Boolean;
        DeferralAmount: Decimal;
    begin
        if PurchaseLine.FindSet() then
            repeat
                TempOriginalPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.");
                if PurchaseLine."Inv. Disc. Amount to Invoice" <> TempOriginalPurchaseLine."Inv. Disc. Amount to Invoice" then begin
                    PurchaseLine."Inv. Discount Amount" += PurchaseLine."Inv. Disc. Amount to Invoice" - TempOriginalPurchaseLine."Inv. Disc. Amount to Invoice";
                    TempDiscountValidationVATAmountLine.Init();
                    TempDiscountValidationVATAmountLine."Inv. Disc. Base Amount" := PurchaseLine."Line Amount";
                    TempDiscountValidationVATAmountLine.Validate("Invoice Discount Amount", PurchaseLine."Inv. Discount Amount");
                    PurchaseLine.Modify();
                end;
                TempEditedPurchaseLine := PurchaseLine;
                TempEditedPurchaseLine.Insert();
            until PurchaseLine.Next() = 0;
        CalculateStatistics(PurchaseHeader, PurchaseLine, 0, TempGeneralVATAmountLine, TempGeneralNonDedVATGroup);
        TempGeneralVATAmountLine.ModifyAll(Modified, true);
        TempGeneralNonDedVATGroup.ModifyAll(Modified, true);
        Redistribute(PurchaseHeader, 0, PurchaseLine, TempGeneralVATAmountLine, TempGeneralNonDedVATGroup, true);
        if TempEditedPurchaseLine.FindSet() then
            repeat
                PurchaseLine.Get(TempEditedPurchaseLine."Document Type", TempEditedPurchaseLine."Document No.", TempEditedPurchaseLine."Line No.");
                DifferenceChanged := (PurchaseLine."VAT Difference" <> TempEditedPurchaseLine."VAT Difference") or
                    (PurchaseLine."Non-Deductible VAT Diff." <> TempEditedPurchaseLine."Non-Deductible VAT Diff.");
                if (PurchaseLine."Inv. Disc. Amount to Invoice" <> TempEditedPurchaseLine."Inv. Disc. Amount to Invoice") or
                   (PurchaseLine."Recalculate Invoice Disc." <> TempEditedPurchaseLine."Recalculate Invoice Disc.") or DifferenceChanged
                then begin
                    DeferralAmount := PurchaseLine.GetDeferralAmount();
                    PurchaseLine."Inv. Disc. Amount to Invoice" := TempEditedPurchaseLine."Inv. Disc. Amount to Invoice";
                    PurchaseLine."Recalculate Invoice Disc." := TempEditedPurchaseLine."Recalculate Invoice Disc.";
                    PurchaseLine."VAT Difference" := TempEditedPurchaseLine."VAT Difference";
                    PurchaseLine."Non-Deductible VAT Diff." := TempEditedPurchaseLine."Non-Deductible VAT Diff.";
                    UpdateLineDependencies(PurchaseLine, DifferenceChanged, DeferralAmount);
                    PurchaseLine.Modify();
                end;
            until TempEditedPurchaseLine.Next() = 0;
    end;

    local procedure CheckEditInvoiceQuantities(PurchaseLine: Record "Purchase Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        OriginalFilterGroup: Integer;
        QuantityToInvoice: Decimal;
    begin
        OriginalFilterGroup := PurchaseLine.FilterGroup();
        TempNonDedVATGroup.Reset();
        if TempNonDedVATGroup.FindSet() then
            repeat
                QuantityToInvoice := 0;
                PurchaseLine.FilterGroup(100);
                SetSourceGroupFilter(PurchaseLine, TempNonDedVATGroup);
                PurchaseLine.FilterGroup(OriginalFilterGroup);
                if PurchaseLine.FindSet() then
                    repeat
                        if not PurchaseLine.ZeroAmountLine(1) then
                            QuantityToInvoice += PurchaseLine."Qty. to Invoice (Base)";
                    until PurchaseLine.Next() = 0;
                if QuantityToInvoice <> TempNonDedVATGroup.Quantity then
                    Error(PostingQuantityErr);
            until TempNonDedVATGroup.Next() = 0;
    end;

    local procedure FindSourceGroup(PurchaseLine: Record "Purchase Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"): Boolean
    var
        Rate: Decimal;
        Captured: Boolean;
    begin
        Captured := PurchaseLine."Non-Ded. VAT Rate State" <> PurchaseLine."Non-Ded. VAT Rate State"::Uninitialized;
        if Captured then
            Rate := PurchaseLine."Non-Deductible VAT %";
        exit(TempNonDedVATGroup.Get(
            PurchaseLine."VAT Identifier", PurchaseLine."VAT Calculation Type", PurchaseLine."Tax Group Code",
            PurchaseLine."Use Tax", PurchaseLine."Line Amount" >= 0, Captured, Rate));
    end;

    local procedure RedistributeBase(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group"; ApplyEdits: Boolean)
    var
        Currency: Record Currency;
        Part: Decimal;
        Total: Decimal;
        Remainder: Decimal;
        NonDeductibleBase: Decimal;
        TotalNonDeductibleBase: Decimal;
        TotalNonDeductibleVAT: Decimal;
        VATRemainder: Decimal;
        VATDifferenceRemainder: Decimal;
        NonDeductibleDifferenceRemainder: Decimal;
        DifferencePart: Decimal;
        DifferenceTotal: Decimal;
        TotalVATDifference: Decimal;
        TotalNonDeductibleDifference: Decimal;
        TotalInvoiceDiscount: Decimal;
        PreviousNonDeductibleVATAmount: Decimal;
        DeferralAmount: Decimal;
        CumulativeVATAmount: Decimal;
        AllocatedNonDeductibleVAT: Decimal;
        NewAllocatedNonDeductibleVAT: Decimal;
    begin
        Currency.Initialize(PurchaseHeader."Currency Code");
        Remainder := 0;
        AllocatedNonDeductibleVAT := 0;
        if PurchaseLine.FindSet() then
            repeat
                if not PurchaseLine.ZeroAmountLine(QtyType) then begin
                    if QtyType = QtyType::Invoicing then begin
                        Part := Round(PurchaseLine."Line Amount" * PurchaseLine."Qty. to Invoice" / PurchaseLine.Quantity, Currency."Amount Rounding Precision") -
                            PurchaseLine."Inv. Disc. Amount to Invoice";
                        Total := TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount";
                    end else
                        if PurchaseHeader."Prices Including VAT" then begin
                            Part := PurchaseLine.CalcLineAmount();
                            Total := TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount";
                        end else begin
                            Part := PurchaseLine.Amount;
                            Total := TempNonDedVATGroup."VAT Base";
                        end;
                    if Total = 0 then begin
                        if TempNonDedVATGroup."Non-Deductible VAT Base" <> 0 then
                            Error(ZeroAllocationBaseErr);
                        NonDeductibleBase := 0;
                    end else
                        NonDeductibleBase := Remainder + TempNonDedVATGroup."Non-Deductible VAT Base" * Part / Total;
                    PurchaseLine."Non-Deductible VAT Base" := Round(NonDeductibleBase, Currency."Amount Rounding Precision");
                    Remainder := NonDeductibleBase - PurchaseLine."Non-Deductible VAT Base";
                    PreviousNonDeductibleVATAmount := PurchaseLine."Non-Deductible VAT Amount";
                    if ApplyEdits or (QtyType = QtyType::Invoicing) then
                        DeferralAmount := PurchaseLine.GetDeferralAmount();
                    if QtyType = QtyType::Invoicing then
                        PurchaseLine."Non-Deductible VAT Amount" :=
                            DividePostingComponent(TempNonDedVATGroup."Non-Deductible VAT Amount", Part, Total, VATRemainder, Currency."Amount Rounding Precision");
                    if ApplyEdits then begin
                        if QtyType = QtyType::Invoicing then begin
                            TotalInvoiceDiscount += PurchaseLine."Inv. Disc. Amount to Invoice";
                        end else begin
                            CheckPostingSplit(TempNonDedVATGroup."VAT Amount", PurchaseLine."Amount Including VAT" - PurchaseLine.Amount);
                            CumulativeVATAmount += PurchaseLine."Amount Including VAT" - PurchaseLine.Amount;
                            if TempNonDedVATGroup."VAT Amount" = 0 then
                                NewAllocatedNonDeductibleVAT := 0
                            else
                                NewAllocatedNonDeductibleVAT :=
                                    Round(TempNonDedVATGroup."Non-Deductible VAT Amount" * CumulativeVATAmount / TempNonDedVATGroup."VAT Amount", Currency."Amount Rounding Precision");
                            PurchaseLine."Non-Deductible VAT Amount" := NewAllocatedNonDeductibleVAT - AllocatedNonDeductibleVAT;
                            AllocatedNonDeductibleVAT := NewAllocatedNonDeductibleVAT;
                            CheckPostingSplit(PurchaseLine."Amount Including VAT" - PurchaseLine.Amount, PurchaseLine."Non-Deductible VAT Amount");
                            DifferencePart := PurchaseLine.CalcLineAmount();
                            DifferenceTotal := TempNonDedVATGroup."Line Amount" - TempNonDedVATGroup."Invoice Discount Amount";
                            PurchaseLine."VAT Difference" :=
                                DividePostingComponent(TempNonDedVATGroup."VAT Difference", DifferencePart, DifferenceTotal, VATDifferenceRemainder, Currency."Amount Rounding Precision");
                            PurchaseLine."Non-Deductible VAT Diff." :=
                                DividePostingComponent(TempNonDedVATGroup."Non-Deductible VAT Diff.", DifferencePart, DifferenceTotal, NonDeductibleDifferenceRemainder, Currency."Amount Rounding Precision");
                            TotalInvoiceDiscount += PurchaseLine."Inv. Discount Amount";
                        end;
                        TotalVATDifference += PurchaseLine."VAT Difference";
                        TotalNonDeductibleDifference += PurchaseLine."Non-Deductible VAT Diff.";
                    end;
                    if (ApplyEdits or (QtyType = QtyType::Invoicing)) and
                       (PreviousNonDeductibleVATAmount <> PurchaseLine."Non-Deductible VAT Amount")
                    then
                        UpdateLineDependencies(PurchaseLine, true, DeferralAmount);
                    TotalNonDeductibleBase += PurchaseLine."Non-Deductible VAT Base";
                    TotalNonDeductibleVAT += PurchaseLine."Non-Deductible VAT Amount";
                    PurchaseLine.Modify();
                end;
            until PurchaseLine.Next() = 0;
        if (TotalNonDeductibleBase <> TempNonDedVATGroup."Non-Deductible VAT Base") or
           (TotalNonDeductibleVAT <> TempNonDedVATGroup."Non-Deductible VAT Amount")
        then
            Error(GroupTotalsErr);
        if ApplyEdits and
           ((TotalVATDifference <> TempNonDedVATGroup."VAT Difference") or
            (TotalNonDeductibleDifference <> TempNonDedVATGroup."Non-Deductible VAT Diff.") or
            (TotalInvoiceDiscount <> TempNonDedVATGroup."Invoice Discount Amount"))
        then
            Error(GroupTotalsErr);
        if ApplyEdits and (QtyType = QtyType::General) and (CumulativeVATAmount <> TempNonDedVATGroup."VAT Amount") then
            Error(GroupTotalsErr);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterAddPostedStatisticsLine(var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnAfterComplete(PurchaseHeader: Record "Purchase Header"; Currency: Record Currency; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
    end;

    local procedure UpdateLineDependencies(var PurchaseLine: Record "Purchase Line"; UpdateCost: Boolean; PreviousDeferralAmount: Decimal)
    begin
        if UpdateCost then begin
            if not ((PurchaseLine.Type = PurchaseLine.Type::"Charge (Item)") and (PurchaseLine."Quantity Invoiced" <> PurchaseLine."Qty. Assigned")) then begin
                PurchaseLine.SetUpdateFromVAT(true);
                PurchaseLine.UpdateUnitCost();
            end;
            if PurchaseLine.Type = PurchaseLine.Type::"Charge (Item)" then
                PurchaseLine.UpdateItemChargeAssgnt();
        end;
        if (PurchaseLine."Deferral Code" <> '') and (PreviousDeferralAmount <> PurchaseLine.GetDeferralAmount()) then
            PurchaseLine.UpdateDeferralAmounts();
    end;

    local procedure ValidateSource(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        ValidateSource(PurchaseHeader, QtyType, PurchaseLine, TempNonDedVATGroup, false);
    end;

    local procedure ValidateSource(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; CheckCalculatedAmounts: Boolean)
    var
        TempCurrentVATAmountLine: Record "VAT Amount Line";
        TempCurrentNonDedVATGroup: Record "Non-Ded. VAT Group";
    begin
        PurchaseLine.CalcVATAmountLines(QtyType, PurchaseHeader, PurchaseLine, TempCurrentVATAmountLine, TempCurrentNonDedVATGroup);
        TempNonDedVATGroup.Reset();
        if TempCurrentNonDedVATGroup.Count() <> TempNonDedVATGroup.Count() then
            Error(ChangedSourceErr);
        if TempCurrentNonDedVATGroup.FindSet() then
            repeat
                if not TempNonDedVATGroup.Get(
                     TempCurrentNonDedVATGroup."VAT Identifier", TempCurrentNonDedVATGroup."VAT Calculation Type", TempCurrentNonDedVATGroup."Tax Group Code",
                     TempCurrentNonDedVATGroup."Use Tax", TempCurrentNonDedVATGroup.Positive, TempCurrentNonDedVATGroup.Captured, TempCurrentNonDedVATGroup."Captured Rate")
                then
                    Error(ChangedSourceErr);
                if CheckCalculatedAmounts and
                   ((TempNonDedVATGroup."Inv. Disc. Base Amount" <> TempCurrentNonDedVATGroup."Inv. Disc. Base Amount") or
                    (TempNonDedVATGroup."Invoice Discount Amount" <> TempCurrentNonDedVATGroup."Invoice Discount Amount") or
                    (TempNonDedVATGroup."VAT Difference" <> TempCurrentNonDedVATGroup."VAT Difference") or
                    (TempNonDedVATGroup."Non-Deductible VAT Diff." <> TempCurrentNonDedVATGroup."Non-Deductible VAT Diff.") or
                    (TempNonDedVATGroup."VAT Base" <> TempCurrentNonDedVATGroup."VAT Base") or
                    (TempNonDedVATGroup."Taxable Base" <> TempCurrentNonDedVATGroup."Taxable Base") or
                    (TempNonDedVATGroup."VAT Amount" <> TempCurrentNonDedVATGroup."VAT Amount") or
                    (TempNonDedVATGroup."Amount Including VAT" <> TempCurrentNonDedVATGroup."Amount Including VAT") or
                    (TempNonDedVATGroup."Calculated VAT Amount" <> TempCurrentNonDedVATGroup."Calculated VAT Amount") or
                    (TempNonDedVATGroup."Non-Deductible VAT Base" <> TempCurrentNonDedVATGroup."Non-Deductible VAT Base") or
                    (TempNonDedVATGroup."Non-Deductible VAT Amount" <> TempCurrentNonDedVATGroup."Non-Deductible VAT Amount") or
                    (TempNonDedVATGroup."Calc. Non-Ded. VAT Amount" <> TempCurrentNonDedVATGroup."Calc. Non-Ded. VAT Amount") or
                    (TempNonDedVATGroup."Deductible VAT Base" <> TempCurrentNonDedVATGroup."Deductible VAT Base") or
                    (TempNonDedVATGroup."Deductible VAT Amount" <> TempCurrentNonDedVATGroup."Deductible VAT Amount"))
                then
                    Error(ChangedSourceErr);
                if (TempNonDedVATGroup."Line Amount" <> TempCurrentNonDedVATGroup."Line Amount") or
                   (TempNonDedVATGroup.Quantity <> TempCurrentNonDedVATGroup.Quantity) or
                   (TempNonDedVATGroup."VAT %" <> TempCurrentNonDedVATGroup."VAT %") or
                   (TempNonDedVATGroup."Non-Deductible VAT %" <> TempCurrentNonDedVATGroup."Non-Deductible VAT %") or
                   (TempNonDedVATGroup."Source Invoice Discount" <> TempCurrentNonDedVATGroup."Source Invoice Discount") or
                   (TempNonDedVATGroup."Source VAT Difference" <> TempCurrentNonDedVATGroup."Source VAT Difference") or
                   (TempNonDedVATGroup."Source Non-Ded. VAT Diff." <> TempCurrentNonDedVATGroup."Source Non-Ded. VAT Diff.") or
                   (TempNonDedVATGroup."VAT Clause Code" <> TempCurrentNonDedVATGroup."VAT Clause Code") or
                   (TempNonDedVATGroup."Tax Category" <> TempCurrentNonDedVATGroup."Tax Category") or
                   (TempNonDedVATGroup."Includes Prepayment" <> TempCurrentNonDedVATGroup."Includes Prepayment")
                then
                    Error(ChangedSourceErr);
            until TempCurrentNonDedVATGroup.Next() = 0;
        TempNonDedVATGroup.Reset();
    end;

    local procedure SetScope(PurchaseHeader: Record "Purchase Header"; SourceFilters: Text; QtyType: Option General,Invoicing,Shipping; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        if StrLen(SourceFilters) > MaxStrLen(TempNonDedVATGroup."Source Filters") then
            Error(SourceFiltersErr);
        if StrLen(CompanyName()) > MaxStrLen(TempNonDedVATGroup."Source Company") then
            Error(SourceCompanyErr);
        TempNonDedVATGroup."Document Type" := PurchaseHeader."Document Type";
        TempNonDedVATGroup."Document No." := PurchaseHeader."No.";
        TempNonDedVATGroup."Quantity Type" := QtyType;
        TempNonDedVATGroup."Currency Code" := PurchaseHeader."Currency Code";
        TempNonDedVATGroup."Source Company" := CopyStr(CompanyName(), 1, MaxStrLen(TempNonDedVATGroup."Source Company"));
        TempNonDedVATGroup."Source Filters" := CopyStr(SourceFilters, 1, MaxStrLen(TempNonDedVATGroup."Source Filters"));
        TempNonDedVATGroup."Prices Including VAT" := PurchaseHeader."Prices Including VAT";
        TempNonDedVATGroup."VAT Base Discount %" := PurchaseHeader."VAT Base Discount %";
        TempNonDedVATGroup."Currency Factor" := PurchaseHeader."Currency Factor";
        TempNonDedVATGroup."Posting Date" := PurchaseHeader."Posting Date";
        TempNonDedVATGroup."Tax Area Code" := PurchaseHeader."Tax Area Code";
        TempNonDedVATGroup."Tax Liable" := PurchaseHeader."Tax Liable";
    end;

    local procedure ValidatePair(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; SourceFilters: Text; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        ValidatePair(PurchaseHeader, QtyType, SourceFilters, TempVATAmountLine, TempNonDedVATGroup, false);
    end;

    local procedure ValidatePair(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; SourceFilters: Text; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; ApplyEdits: Boolean)
    begin
        ValidatePair(PurchaseHeader, QtyType, SourceFilters, TempVATAmountLine, TempNonDedVATGroup, ApplyEdits, 0);
    end;

    local procedure ValidatePair(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; SourceFilters: Text; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group"; ApplyEdits: Boolean; SourceTableID: Integer)
    var
        TotalBase: Decimal;
        TotalVAT: Decimal;
        TotalIncludingVAT: Decimal;
        TotalNonDeductibleBase: Decimal;
        TotalNonDeductibleVAT: Decimal;
        TotalNonDeductibleDifference: Decimal;
    begin
        TempNonDedVATGroup.Reset();
        if TempNonDedVATGroup.FindSet() then
            repeat
                TempNonDedVATGroup.TestField("Source Table ID", SourceTableID);
                if not ApplyEdits and
                   ((TempNonDedVATGroup."VAT Difference" <> TempNonDedVATGroup."Source VAT Difference") or
                    (TempNonDedVATGroup."Non-Deductible VAT Diff." <> TempNonDedVATGroup."Source Non-Ded. VAT Diff.") or
                    (TempNonDedVATGroup."Invoice Discount Amount" <> TempNonDedVATGroup."Source Invoice Discount"))
                then
                    Error(EditedDifferenceErr);
                if TempNonDedVATGroup.Captured then begin
                    TempNonDedVATGroup.TestField("Non-Deductible VAT %", TempNonDedVATGroup."Captured Rate");
                    if TempNonDedVATGroup."Captured Rate" = 0 then begin
                        TempNonDedVATGroup.TestField("Non-Deductible VAT Base", 0);
                        TempNonDedVATGroup.TestField("Non-Deductible VAT Amount", 0);
                        TempNonDedVATGroup.TestField("Non-Deductible VAT Diff.", 0);
                    end;
                end else
                    TempNonDedVATGroup.TestField("Captured Rate", 0);
                if TempNonDedVATGroup."Taxable Base" <> TempNonDedVATGroup."Deductible VAT Base" + TempNonDedVATGroup."Non-Deductible VAT Base" then
                    Error(GroupTotalsErr);
                if (TempNonDedVATGroup."Document Type" <> PurchaseHeader."Document Type") or
                   (TempNonDedVATGroup."Document No." <> PurchaseHeader."No.") or
                   (TempNonDedVATGroup."Quantity Type" <> QtyType) or
                   (TempNonDedVATGroup."Currency Code" <> PurchaseHeader."Currency Code") or
                   (TempNonDedVATGroup."Source Company" <> CompanyName()) or
                   (TempNonDedVATGroup."Source Filters" <> SourceFilters) or
                   (TempNonDedVATGroup."Prices Including VAT" <> PurchaseHeader."Prices Including VAT") or
                   (TempNonDedVATGroup."VAT Base Discount %" <> PurchaseHeader."VAT Base Discount %") or
                   (TempNonDedVATGroup."Currency Factor" <> PurchaseHeader."Currency Factor") or
                   (TempNonDedVATGroup."Posting Date" <> PurchaseHeader."Posting Date") or
                   (TempNonDedVATGroup."Tax Area Code" <> PurchaseHeader."Tax Area Code") or
                   (TempNonDedVATGroup."Tax Liable" <> PurchaseHeader."Tax Liable")
                then
                    Error(InvalidGroupScopeErr);
                if not TempVATAmountLine.Get(
                     TempNonDedVATGroup."VAT Identifier", TempNonDedVATGroup."VAT Calculation Type", TempNonDedVATGroup."Tax Group Code",
                     TempNonDedVATGroup."Use Tax", TempNonDedVATGroup.Positive)
                then
                    Error(MissingGroupErr);
                TempNonDedVATGroup.TestField("VAT Clause Code", TempVATAmountLine."VAT Clause Code");
                TempNonDedVATGroup.TestField("Tax Category", TempVATAmountLine."Tax Category");
            until TempNonDedVATGroup.Next() = 0;
        TempVATAmountLine.Reset();
        if TempVATAmountLine.FindSet() then
            repeat
                TotalBase := 0;
                TotalVAT := 0;
                TotalIncludingVAT := 0;
                TotalNonDeductibleBase := 0;
                TotalNonDeductibleVAT := 0;
                TotalNonDeductibleDifference := 0;
                TempNonDedVATGroup.SetEnvelopeFilter(TempVATAmountLine);
                if not TempNonDedVATGroup.FindSet() then
                    Error(MissingGroupErr);
                repeat
                    TotalBase += TempNonDedVATGroup."VAT Base";
                    TotalVAT += TempNonDedVATGroup."VAT Amount";
                    TotalIncludingVAT += TempNonDedVATGroup."Amount Including VAT";
                    TotalNonDeductibleBase += TempNonDedVATGroup."Non-Deductible VAT Base";
                    TotalNonDeductibleVAT += TempNonDedVATGroup."Non-Deductible VAT Amount";
                    TotalNonDeductibleDifference += TempNonDedVATGroup."Non-Deductible VAT Diff.";
                until TempNonDedVATGroup.Next() = 0;
                if (TotalBase <> TempVATAmountLine."VAT Base") or (TotalVAT <> TempVATAmountLine."VAT Amount") or
                   (TotalIncludingVAT <> TempVATAmountLine."Amount Including VAT") or
                   (TotalNonDeductibleBase <> TempVATAmountLine."Non-Deductible VAT Base") or
                   (TotalNonDeductibleVAT <> TempVATAmountLine."Non-Deductible VAT Amount") or
                   (TotalNonDeductibleDifference <> TempVATAmountLine."Non-Deductible VAT Diff.")
                then
                    Error(GroupTotalsErr);
            until TempVATAmountLine.Next() = 0;
        TempNonDedVATGroup.Reset();
    end;

    local procedure SetSourceGroupFilter(var PurchaseLine: Record "Purchase Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        PurchaseLine.SetRange("VAT Identifier", TempNonDedVATGroup."VAT Identifier");
        PurchaseLine.SetRange("VAT Calculation Type", TempNonDedVATGroup."VAT Calculation Type");
        PurchaseLine.SetRange("Tax Group Code", TempNonDedVATGroup."Tax Group Code");
        PurchaseLine.SetRange("Use Tax", TempNonDedVATGroup."Use Tax");
        if TempNonDedVATGroup.Positive then
            PurchaseLine.SetFilter("Line Amount", '>=%1', 0)
        else
            PurchaseLine.SetFilter("Line Amount", '<%1', 0);
        if TempNonDedVATGroup.Captured then begin
            PurchaseLine.SetFilter("Non-Ded. VAT Rate State", '<>%1', PurchaseLine."Non-Ded. VAT Rate State"::Uninitialized);
            PurchaseLine.SetRange("Non-Deductible VAT %", TempNonDedVATGroup."Captured Rate");
        end else
            PurchaseLine.SetRange("Non-Ded. VAT Rate State", PurchaseLine."Non-Ded. VAT Rate State"::Uninitialized);
    end;

    local procedure ClearSourceGroupFilter(var PurchaseLine: Record "Purchase Line")
    begin
        PurchaseLine.SetRange("VAT Identifier");
        PurchaseLine.SetRange("VAT Calculation Type");
        PurchaseLine.SetRange("Tax Group Code");
        PurchaseLine.SetRange("Use Tax");
        PurchaseLine.SetRange("Line Amount");
        PurchaseLine.SetRange("Non-Ded. VAT Rate State");
        PurchaseLine.SetRange("Non-Deductible VAT %");
    end;
}
