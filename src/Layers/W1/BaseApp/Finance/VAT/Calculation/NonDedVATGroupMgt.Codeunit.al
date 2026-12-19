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
        EditedDifferenceErr: Label 'Edited VAT differences require group-aware statistics integration before general purchase redistribution.';

    internal procedure ErrorHandledCalculation()
    begin
        Error(HandledCalculationErr);
    end;

    internal procedure CheckCompany(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line")
    begin
        if (PurchaseHeader.CurrentCompany() <> CompanyName()) or (PurchaseLine.CurrentCompany() <> CompanyName()) then
            Error(SourceCompanyErr);
        if PurchaseLine.FilterGroup() = 100 then
            Error(ReservedFilterGroupErr);
        PurchaseLine.FilterGroup(100);
        if PurchaseLine.GetFilters() <> '' then
            Error(ReservedFilterGroupErr);
    end;

    internal procedure AddLine(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; TempPreviousVATAmountLine: Record "VAT Amount Line"; TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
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
            SetScope(PurchaseHeader, PurchaseLine, QtyType, TempNonDedVATGroup);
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

    internal procedure Redistribute(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group") LineWasModified: Boolean
    var
        TempGroupVATAmountLine: Record "VAT Amount Line";
        SourceFilters: Text;
        OriginalFilterGroup: Integer;
    begin
        CheckCompany(PurchaseHeader, PurchaseLine);
        if QtyType = QtyType::Shipping then
            exit(false);
        SourceFilters := PurchaseLine.GetFilters();
        ValidatePair(PurchaseHeader, QtyType, SourceFilters, TempVATAmountLine, TempNonDedVATGroup);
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
                    RedistributeBase(PurchaseHeader, QtyType, PurchaseLine, TempNonDedVATGroup);
                    LineWasModified := true;
                end;
                PurchaseLine.FilterGroup(100);
                ClearSourceGroupFilter(PurchaseLine);
                PurchaseLine.FilterGroup(OriginalFilterGroup);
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

    local procedure RedistributeBase(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    var
        Currency: Record Currency;
        Part: Decimal;
        Total: Decimal;
        Remainder: Decimal;
        NonDeductibleBase: Decimal;
        TotalNonDeductibleBase: Decimal;
        TotalNonDeductibleVAT: Decimal;
    begin
        Currency.Initialize(PurchaseHeader."Currency Code");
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
                    TotalNonDeductibleBase += PurchaseLine."Non-Deductible VAT Base";
                    TotalNonDeductibleVAT += PurchaseLine."Non-Deductible VAT Amount";
                    PurchaseLine.Modify();
                end;
            until PurchaseLine.Next() = 0;
        if (TotalNonDeductibleBase <> TempNonDedVATGroup."Non-Deductible VAT Base") or
           (TotalNonDeductibleVAT <> TempNonDedVATGroup."Non-Deductible VAT Amount")
        then
            Error(GroupTotalsErr);
    end;

    local procedure ValidateSource(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; var PurchaseLine: Record "Purchase Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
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
                if (TempNonDedVATGroup."Line Amount" <> TempCurrentNonDedVATGroup."Line Amount") or
                   (TempNonDedVATGroup.Quantity <> TempCurrentNonDedVATGroup.Quantity) or
                   (TempNonDedVATGroup."VAT %" <> TempCurrentNonDedVATGroup."VAT %") or
                   (TempNonDedVATGroup."Non-Deductible VAT %" <> TempCurrentNonDedVATGroup."Non-Deductible VAT %") or
                   (TempNonDedVATGroup."Source Invoice Discount" <> TempCurrentNonDedVATGroup."Source Invoice Discount") or
                   (TempNonDedVATGroup."Source VAT Difference" <> TempCurrentNonDedVATGroup."Source VAT Difference") or
                   (TempNonDedVATGroup."Source Non-Ded. VAT Diff." <> TempCurrentNonDedVATGroup."Source Non-Ded. VAT Diff.") or
                   (TempNonDedVATGroup."Includes Prepayment" <> TempCurrentNonDedVATGroup."Includes Prepayment")
                then
                    Error(ChangedSourceErr);
            until TempCurrentNonDedVATGroup.Next() = 0;
        TempNonDedVATGroup.Reset();
    end;

    local procedure SetScope(PurchaseHeader: Record "Purchase Header"; PurchaseLine: Record "Purchase Line"; QtyType: Option General,Invoicing,Shipping; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
    begin
        if StrLen(PurchaseLine.GetFilters()) > MaxStrLen(TempNonDedVATGroup."Source Filters") then
            Error(SourceFiltersErr);
        if StrLen(CompanyName()) > MaxStrLen(TempNonDedVATGroup."Source Company") then
            Error(SourceCompanyErr);
        TempNonDedVATGroup."Document Type" := PurchaseHeader."Document Type";
        TempNonDedVATGroup."Document No." := PurchaseHeader."No.";
        TempNonDedVATGroup."Quantity Type" := QtyType;
        TempNonDedVATGroup."Currency Code" := PurchaseHeader."Currency Code";
        TempNonDedVATGroup."Source Company" := CopyStr(CompanyName(), 1, MaxStrLen(TempNonDedVATGroup."Source Company"));
        TempNonDedVATGroup."Source Filters" := CopyStr(PurchaseLine.GetFilters(), 1, MaxStrLen(TempNonDedVATGroup."Source Filters"));
        TempNonDedVATGroup."Prices Including VAT" := PurchaseHeader."Prices Including VAT";
        TempNonDedVATGroup."VAT Base Discount %" := PurchaseHeader."VAT Base Discount %";
        TempNonDedVATGroup."Currency Factor" := PurchaseHeader."Currency Factor";
        TempNonDedVATGroup."Posting Date" := PurchaseHeader."Posting Date";
        TempNonDedVATGroup."Tax Area Code" := PurchaseHeader."Tax Area Code";
        TempNonDedVATGroup."Tax Liable" := PurchaseHeader."Tax Liable";
    end;

    local procedure ValidatePair(PurchaseHeader: Record "Purchase Header"; QtyType: Option General,Invoicing,Shipping; SourceFilters: Text; var TempVATAmountLine: Record "VAT Amount Line"; var TempNonDedVATGroup: Record "Non-Ded. VAT Group")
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
                if (QtyType = QtyType::General) and
                   ((TempNonDedVATGroup."VAT Difference" <> TempNonDedVATGroup."Source VAT Difference") or
                    (TempNonDedVATGroup."Non-Deductible VAT Diff." <> TempNonDedVATGroup."Source Non-Ded. VAT Diff."))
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
