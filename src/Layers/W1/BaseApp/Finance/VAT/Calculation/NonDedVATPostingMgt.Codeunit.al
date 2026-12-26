// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Finance.Currency;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Purchases.Document;

codeunit 6268 "Non-Ded. VAT Posting Mgt."
{
    Access = Internal;

    var
        PostingSourceErr: Label 'The paired invoice posting buffers changed outside their checked posting group.';
        PostingTotalsErr: Label 'The reverse-charge posting amounts do not reconcile to their full VAT envelope.';
        PostingSplitErr: Label 'A non-deductible amount is outside its full VAT component.';
        PostingRateErr: Label 'The reverse-charge posting group does not match its VAT posting setup.';
        CurrencyScopeErr: Label 'The non-deductible VAT currency groups belong to a different purchase document or conversion scope.';
        CurrencySourceErr: Label 'The purchase currency conversion source or finalized amounts changed outside the checked non-deductible VAT route.';
        CurrencyGroupLengthErr: Label 'The purchase currency group is too long to retain its non-deductible VAT rate and sign.';

    internal procedure CheckCurrencyScope(PurchaseHeader: Record "Purchase Header"; var TempCurrencyGroup: Record "Invoice Posting Buffer" temporary; var TempCurrencyScope: Record "Purchase Header" temporary)
    begin
        if (PurchaseHeader.CurrentCompany() <> CompanyName()) or
           (TempCurrencyGroup.CurrentCompany() <> CompanyName()) or (TempCurrencyScope.CurrentCompany() <> CompanyName())
        then
            Error(CurrencyScopeErr);
        TempCurrencyScope.Reset();
        if TempCurrencyScope.IsEmpty() then begin
            TempCurrencyGroup.Reset();
            if not TempCurrencyGroup.IsEmpty() then
                Error(CurrencyScopeErr);
            TempCurrencyScope := PurchaseHeader;
            TempCurrencyScope.Insert();
        end;
        TempCurrencyScope.FindFirst();
        if (TempCurrencyScope.CurrentCompany() <> CompanyName()) or
           (TempCurrencyScope."Document Type" <> PurchaseHeader."Document Type") or
           (TempCurrencyScope."No." <> PurchaseHeader."No.") or
           (TempCurrencyScope."Buy-from Vendor No." <> PurchaseHeader."Buy-from Vendor No.") or
           (TempCurrencyScope."Pay-to Vendor No." <> PurchaseHeader."Pay-to Vendor No.") or
           (TempCurrencyScope."Journal Templ. Name" <> PurchaseHeader."Journal Templ. Name") or
           (TempCurrencyScope."Currency Code" <> PurchaseHeader."Currency Code") or
           (TempCurrencyScope."Currency Factor" <> PurchaseHeader."Currency Factor") or
           (TempCurrencyScope."Posting Date" <> PurchaseHeader."Posting Date") or
           (TempCurrencyScope."Document Date" <> PurchaseHeader."Document Date") or
           (TempCurrencyScope."VAT Reporting Date" <> PurchaseHeader."VAT Reporting Date") or
           (TempCurrencyScope."Prices Including VAT" <> PurchaseHeader."Prices Including VAT") or
           (TempCurrencyScope."VAT Base Discount %" <> PurchaseHeader."VAT Base Discount %") or
           (TempCurrencyScope."Tax Area Code" <> PurchaseHeader."Tax Area Code") or
           (TempCurrencyScope."Tax Liable" <> PurchaseHeader."Tax Liable")
        then
            Error(CurrencyScopeErr);
    end;

    internal procedure CheckCurrencyLine(ExpectedPurchaseLine: Record "Purchase Line"; PurchaseLine: Record "Purchase Line")
    begin
        if (PurchaseLine.CurrentCompany() <> CompanyName()) or
           (ExpectedPurchaseLine."Document Type" <> PurchaseLine."Document Type") or
           (ExpectedPurchaseLine."Document No." <> PurchaseLine."Document No.") or
           (ExpectedPurchaseLine."Line No." <> PurchaseLine."Line No.") or
           (ExpectedPurchaseLine.Type <> PurchaseLine.Type) or (ExpectedPurchaseLine."No." <> PurchaseLine."No.") or
           (ExpectedPurchaseLine."Gen. Bus. Posting Group" <> PurchaseLine."Gen. Bus. Posting Group") or
           (ExpectedPurchaseLine."Gen. Prod. Posting Group" <> PurchaseLine."Gen. Prod. Posting Group") or
           (ExpectedPurchaseLine."VAT Bus. Posting Group" <> PurchaseLine."VAT Bus. Posting Group") or
           (ExpectedPurchaseLine."VAT Prod. Posting Group" <> PurchaseLine."VAT Prod. Posting Group") or
           (ExpectedPurchaseLine."VAT Calculation Type" <> PurchaseLine."VAT Calculation Type") or
           (ExpectedPurchaseLine."VAT Identifier" <> PurchaseLine."VAT Identifier") or
           (ExpectedPurchaseLine."VAT %" <> PurchaseLine."VAT %") or
           (ExpectedPurchaseLine."Tax Area Code" <> PurchaseLine."Tax Area Code") or
           (ExpectedPurchaseLine."Tax Group Code" <> PurchaseLine."Tax Group Code") or
           (ExpectedPurchaseLine."Tax Liable" <> PurchaseLine."Tax Liable") or
           (ExpectedPurchaseLine."Use Tax" <> PurchaseLine."Use Tax") or
           (ExpectedPurchaseLine."Currency Code" <> PurchaseLine."Currency Code") or
           (ExpectedPurchaseLine."Dimension Set ID" <> PurchaseLine."Dimension Set ID") or
           (ExpectedPurchaseLine."Job No." <> PurchaseLine."Job No.") or
           (ExpectedPurchaseLine."Deferral Code" <> PurchaseLine."Deferral Code") or
           (ExpectedPurchaseLine."Spend Request No." <> PurchaseLine."Spend Request No.") or
           (ExpectedPurchaseLine."Non-Ded. VAT Rate State" <> PurchaseLine."Non-Ded. VAT Rate State") or
           (ExpectedPurchaseLine."Non-Deductible VAT %" <> PurchaseLine."Non-Deductible VAT %") or
           (ExpectedPurchaseLine."Qty. to Invoice" <> PurchaseLine."Qty. to Invoice") or
           (ExpectedPurchaseLine.Amount <> PurchaseLine.Amount) or
           (ExpectedPurchaseLine."Amount Including VAT" <> PurchaseLine."Amount Including VAT") or
           (ExpectedPurchaseLine."VAT Base Amount" <> PurchaseLine."VAT Base Amount") or
           (ExpectedPurchaseLine."Line Amount" <> PurchaseLine."Line Amount") or
           (ExpectedPurchaseLine."Line Discount Amount" <> PurchaseLine."Line Discount Amount") or
           (ExpectedPurchaseLine."Inv. Discount Amount" <> PurchaseLine."Inv. Discount Amount") or
           (ExpectedPurchaseLine."VAT Difference" <> PurchaseLine."VAT Difference") or
           (ExpectedPurchaseLine."Non-Deductible VAT Base" <> PurchaseLine."Non-Deductible VAT Base") or
           (ExpectedPurchaseLine."Non-Deductible VAT Amount" <> PurchaseLine."Non-Deductible VAT Amount") or
           (ExpectedPurchaseLine."Non-Deductible VAT Diff." <> PurchaseLine."Non-Deductible VAT Diff.")
        then
            Error(CurrencySourceErr);
    end;

    internal procedure SplitCurrencyAmounts(PurchaseHeader: Record "Purchase Header"; SourcePurchaseLine: Record "Purchase Line"; var PurchaseLine: Record "Purchase Line"; var TempCurrencyGroup: Record "Invoice Posting Buffer" temporary; var TempCurrencyScope: Record "Purchase Header" temporary)
    var
        CurrencyLCY: Record Currency;
        ExpectedPurchaseLine: Record "Purchase Line";
        TempCurrencyIdentity: Record "Invoice Posting Buffer" temporary;
        GroupID: Text;
        SignMarker: Text;
    begin
        CheckCurrencyScope(PurchaseHeader, TempCurrencyGroup, TempCurrencyScope);
        if (SourcePurchaseLine.CurrentCompany() <> CompanyName()) or (PurchaseLine.CurrentCompany() <> CompanyName()) or
           (SourcePurchaseLine."Document Type" <> PurchaseHeader."Document Type") or
           (SourcePurchaseLine."Document No." <> PurchaseHeader."No.") or
           (SourcePurchaseLine."Currency Code" <> PurchaseHeader."Currency Code") or
           (SourcePurchaseLine."Document Type" <> PurchaseLine."Document Type") or
           (SourcePurchaseLine."Document No." <> PurchaseLine."Document No.") or
           (SourcePurchaseLine."Line No." <> PurchaseLine."Line No.") or
           (SourcePurchaseLine."Non-Ded. VAT Rate State" <> PurchaseLine."Non-Ded. VAT Rate State") or
           (SourcePurchaseLine."Non-Deductible VAT %" <> PurchaseLine."Non-Deductible VAT %") or
           (PurchaseLine."Non-Deductible VAT %" < 0) or (PurchaseLine."Non-Deductible VAT %" > 100)
        then
            Error(CurrencySourceErr);
        if PurchaseHeader."Currency Code" = '' then begin
            CheckCurrencyLine(SourcePurchaseLine, PurchaseLine);
            exit;
        end;
        ExpectedPurchaseLine := SourcePurchaseLine;
        ExpectedPurchaseLine.Amount := PurchaseLine.Amount;
        ExpectedPurchaseLine."Amount Including VAT" := PurchaseLine."Amount Including VAT";
        ExpectedPurchaseLine."VAT Base Amount" := PurchaseLine."VAT Base Amount";
        ExpectedPurchaseLine."Line Amount" := PurchaseLine."Line Amount";
        ExpectedPurchaseLine."Line Discount Amount" := PurchaseLine."Line Discount Amount";
        ExpectedPurchaseLine."Inv. Discount Amount" := PurchaseLine."Inv. Discount Amount";
        ExpectedPurchaseLine."VAT Difference" := PurchaseLine."VAT Difference";
        CheckCurrencyLine(ExpectedPurchaseLine, PurchaseLine);
        CurrencyLCY.Initialize('', true);
        TempCurrencyIdentity."Journal Templ. Name" := PurchaseHeader."Journal Templ. Name";
        TempCurrencyIdentity.Type := SourcePurchaseLine.Type;
        TempCurrencyIdentity."G/L Account" := SourcePurchaseLine."No.";
        TempCurrencyIdentity."Gen. Bus. Posting Group" := SourcePurchaseLine."Gen. Bus. Posting Group";
        TempCurrencyIdentity."Gen. Prod. Posting Group" := SourcePurchaseLine."Gen. Prod. Posting Group";
        TempCurrencyIdentity."VAT Bus. Posting Group" := SourcePurchaseLine."VAT Bus. Posting Group";
        TempCurrencyIdentity."VAT Prod. Posting Group" := SourcePurchaseLine."VAT Prod. Posting Group";
        TempCurrencyIdentity."Tax Area Code" := SourcePurchaseLine."Tax Area Code";
        TempCurrencyIdentity."Tax Group Code" := SourcePurchaseLine."Tax Group Code";
        TempCurrencyIdentity."Tax Liable" := SourcePurchaseLine."Tax Liable";
        TempCurrencyIdentity."Use Tax" := SourcePurchaseLine."Use Tax";
        TempCurrencyIdentity."Dimension Set ID" := SourcePurchaseLine."Dimension Set ID";
        TempCurrencyIdentity."Job No." := SourcePurchaseLine."Job No.";
        TempCurrencyIdentity."Deferral Code" := SourcePurchaseLine."Deferral Code";
        TempCurrencyIdentity."Spend Request No." := SourcePurchaseLine."Spend Request No.";
        if SourcePurchaseLine.Type = SourcePurchaseLine.Type::"Fixed Asset" then
            TempCurrencyIdentity."Fixed Asset Line No." := SourcePurchaseLine."Line No.";
        TempCurrencyIdentity."Non-Ded. VAT Rate State" := SourcePurchaseLine."Non-Ded. VAT Rate State";
        TempCurrencyIdentity."Non-Deductible VAT %" := SourcePurchaseLine."Non-Deductible VAT %";
        TempCurrencyIdentity.BuildPrimaryKey();
        TempCurrencyIdentity.TestField("Non-Ded. VAT Rate State", SourcePurchaseLine."Non-Ded. VAT Rate State");
        TempCurrencyIdentity.TestField("Non-Deductible VAT %", SourcePurchaseLine."Non-Deductible VAT %");
        if (SourcePurchaseLine."VAT Base Amount" < 0) or
           ((SourcePurchaseLine."VAT Base Amount" = 0) and (SourcePurchaseLine.Amount < 0)) or
           ((SourcePurchaseLine."VAT Base Amount" = 0) and (SourcePurchaseLine.Amount = 0) and (SourcePurchaseLine."Amount Including VAT" < 0))
        then
            SignMarker := '|NDC:-|'
        else
            SignMarker := '|NDC:+|';
        GroupID := TempCurrencyIdentity."Group ID" + SignMarker +
            Format(SourcePurchaseLine."Non-Deductible VAT %", 0, 9);
        if StrLen(GroupID) > MaxStrLen(TempCurrencyIdentity."Group ID") then
            Error(CurrencyGroupLengthErr);
        TempCurrencyGroup.Reset();
        if not TempCurrencyGroup.Get(GroupID) then begin
            TempCurrencyGroup := TempCurrencyIdentity;
            TempCurrencyGroup."Group ID" := CopyStr(GroupID, 1, MaxStrLen(TempCurrencyGroup."Group ID"));
            TempCurrencyGroup.Insert();
        end;
        TempCurrencyGroup.TestField("Non-Ded. VAT Rate State", SourcePurchaseLine."Non-Ded. VAT Rate State");
        TempCurrencyGroup.TestField("Non-Deductible VAT %", SourcePurchaseLine."Non-Deductible VAT %");
        PurchaseLine."Non-Deductible VAT Base" := SplitCurrencyComponent(
            PurchaseLine."VAT Base Amount", PurchaseLine."Non-Deductible VAT %", CurrencyLCY."Amount Rounding Precision",
            TempCurrencyGroup."VAT Base Amount", TempCurrencyGroup."Non-Deductible VAT Base");
        PurchaseLine."Non-Deductible VAT Amount" := SplitCurrencyComponent(
            PurchaseLine."Amount Including VAT" - PurchaseLine.Amount, PurchaseLine."Non-Deductible VAT %", CurrencyLCY."Amount Rounding Precision",
            TempCurrencyGroup."VAT Amount", TempCurrencyGroup."Non-Deductible VAT Amount");
        TempCurrencyGroup.Modify();
    end;

    local procedure SplitCurrencyComponent(FullAmount: Decimal; Rate: Decimal; Precision: Decimal; var FullTotal: Decimal; var NonDeductibleTotal: Decimal) NonDeductibleAmount: Decimal
    begin
        if FullAmount = 0 then
            exit(0);
        if ((FullTotal < 0) and (FullAmount > 0)) or ((FullTotal > 0) and (FullAmount < 0)) then
            Error(CurrencySourceErr);
        FullTotal += FullAmount;
        NonDeductibleAmount := Round(FullTotal * Rate / 100, Precision) - NonDeductibleTotal;
        if ((FullAmount > 0) and ((NonDeductibleAmount < 0) or (NonDeductibleAmount > FullAmount))) or
           ((FullAmount < 0) and ((NonDeductibleAmount > 0) or (NonDeductibleAmount < FullAmount)))
        then
            Error(PostingSplitErr);
        NonDeductibleTotal += NonDeductibleAmount;
    end;

    internal procedure CheckCurrencyTotals(PurchaseHeader: Record "Purchase Header"; var TempCurrencyGroup: Record "Invoice Posting Buffer" temporary; var TempCurrencyScope: Record "Purchase Header" temporary; TotalPurchaseLineLCY: Record "Purchase Line")
    var
        CurrencyLCY: Record Currency;
    begin
        CheckCurrencyScope(PurchaseHeader, TempCurrencyGroup, TempCurrencyScope);
        if PurchaseHeader."Currency Code" = '' then
            exit;
        CurrencyLCY.Initialize('', true);
        TempCurrencyGroup.Reset();
        if TempCurrencyGroup.FindSet() then
            repeat
                if (TempCurrencyGroup."Non-Deductible VAT Base" <>
                    Round(TempCurrencyGroup."VAT Base Amount" * TempCurrencyGroup."Non-Deductible VAT %" / 100, CurrencyLCY."Amount Rounding Precision")) or
                   (TempCurrencyGroup."Non-Deductible VAT Amount" <>
                    Round(TempCurrencyGroup."VAT Amount" * TempCurrencyGroup."Non-Deductible VAT %" / 100, CurrencyLCY."Amount Rounding Precision"))
                then
                    Error(CurrencySourceErr);
            until TempCurrencyGroup.Next() = 0;
        TempCurrencyGroup.CalcSums("Non-Deductible VAT Base", "Non-Deductible VAT Amount");
        if (TempCurrencyGroup."Non-Deductible VAT Base" <> TotalPurchaseLineLCY."Non-Deductible VAT Base") or
           (TempCurrencyGroup."Non-Deductible VAT Amount" <> TotalPurchaseLineLCY."Non-Deductible VAT Amount")
        then
            Error(CurrencySourceErr);
    end;

    internal procedure CheckPostingBuffers(var TempInvoicePostingBuffer: Record "Invoice Posting Buffer"; var TempSourceBuffer: Record "Invoice Posting Buffer")
    var
        PostingRecordRef: RecordRef;
        SourceRecordRef: RecordRef;
        PostingFieldRef: FieldRef;
        SourceFieldRef: FieldRef;
        PostingAmount: Decimal;
        SourceAmount: Decimal;
        FieldIndex: Integer;
    begin
        TempInvoicePostingBuffer.Reset();
        TempSourceBuffer.Reset();
        if TempInvoicePostingBuffer.Count() <> TempSourceBuffer.Count() then
            Error(PostingSourceErr);
        if TempInvoicePostingBuffer.FindSet() then
            repeat
                if not TempSourceBuffer.Get(TempInvoicePostingBuffer."Group ID") then
                    Error(PostingSourceErr);
                PostingRecordRef.GetTable(TempInvoicePostingBuffer);
                SourceRecordRef.GetTable(TempSourceBuffer);
                for FieldIndex := 1 to PostingRecordRef.FieldCount() do begin
                    PostingFieldRef := PostingRecordRef.FieldIndex(FieldIndex);
                    if PostingFieldRef.Number < 2000000000 then begin
                        SourceFieldRef := SourceRecordRef.Field(PostingFieldRef.Number);
                        if PostingFieldRef.Type = FieldType::Decimal then begin
                            PostingAmount := PostingFieldRef.Value;
                            SourceAmount := SourceFieldRef.Value;
                            if PostingAmount <> SourceAmount then
                                Error(PostingSourceErr);
                        end else
                            if Format(PostingFieldRef.Value, 0, 9) <> Format(SourceFieldRef.Value, 0, 9) then
                                Error(PostingSourceErr);
                    end;
                end;
            until TempInvoicePostingBuffer.Next() = 0;
    end;

    internal procedure CalculateReverseChargeVAT(PurchaseHeader: Record "Purchase Header"; var TempInvoicePostingBuffer: Record "Invoice Posting Buffer")
    var
        CurrencyLCY: Record Currency;
        CurrencyACY: Record Currency;
        TempVATEnvelopeLCY: Record "VAT Amount Line";
        TempVATEnvelopeACY: Record "VAT Amount Line";
        TempVATRemainderLCY: Record "VAT Amount Line";
        TempVATRemainderACY: Record "VAT Amount Line";
        VATPostingSetup: Record "VAT Posting Setup";
        NonDedVATGroupMgt: Codeunit "Non-Ded. VAT Group Mgt.";
        TotalVAT: Decimal;
        SourceBaseLCY: Decimal;
        SourceBaseACY: Decimal;
    begin
        NonDedVATGroupMgt.CheckPostingKey();
        CurrencyLCY.Initialize('', true);
        // Invoice Posting Buffer's ACY fields carry the source document currency.
        CurrencyACY.Initialize(PurchaseHeader."Currency Code", true);
        TempInvoicePostingBuffer.Reset();
        TempInvoicePostingBuffer.SetRange("VAT Calculation Type", TempInvoicePostingBuffer."VAT Calculation Type"::"Reverse Charge VAT");
        if TempInvoicePostingBuffer.FindSet() then
            repeat
                GetPostingSetup(TempInvoicePostingBuffer, VATPostingSetup);
                GetSourceBases(PurchaseHeader, TempInvoicePostingBuffer, SourceBaseLCY, SourceBaseACY);
                AddEnvelope(TempInvoicePostingBuffer, VATPostingSetup, SourceBaseLCY, TempVATEnvelopeLCY);
                AddEnvelope(TempInvoicePostingBuffer, VATPostingSetup, SourceBaseACY, TempVATEnvelopeACY);
            until TempInvoicePostingBuffer.Next() = 0;

        CopyEnvelopeInputs(TempVATEnvelopeLCY, TempVATRemainderLCY);
        CopyEnvelopeInputs(TempVATEnvelopeACY, TempVATRemainderACY);
        TempVATEnvelopeLCY.UpdateFullVATLines(TotalVAT, CurrencyLCY, 1, false, 0, '', false, PurchaseHeader."Posting Date");
        CheckCalculatedEnvelopes(TempVATEnvelopeLCY, TempVATRemainderLCY, CurrencyLCY);
        TotalVAT := 0;
        TempVATEnvelopeACY.UpdateFullVATLines(TotalVAT, CurrencyACY, 1, false, 0, '', false, PurchaseHeader."Posting Date");
        CheckCalculatedEnvelopes(TempVATEnvelopeACY, TempVATRemainderACY, CurrencyACY);

        if TempInvoicePostingBuffer.FindSet() then
            repeat
                GetPostingSetup(TempInvoicePostingBuffer, VATPostingSetup);
                GetSourceBases(PurchaseHeader, TempInvoicePostingBuffer, SourceBaseLCY, SourceBaseACY);
                SelectEnvelope(TempInvoicePostingBuffer, VATPostingSetup, TempVATEnvelopeLCY, TempVATRemainderLCY);
                SelectEnvelope(TempInvoicePostingBuffer, VATPostingSetup, TempVATEnvelopeACY, TempVATRemainderACY);
                TempInvoicePostingBuffer."VAT Base Amount" := AllocateComponent(
                    Round(TempVATEnvelopeLCY."VAT Base", CurrencyLCY."Amount Rounding Precision"), SourceBaseLCY, TempVATEnvelopeLCY."Line Amount",
                    TempVATRemainderLCY."VAT Base", CurrencyLCY."Amount Rounding Precision");
                TempInvoicePostingBuffer."VAT Base Amount (ACY)" := AllocateComponent(
                    Round(TempVATEnvelopeACY."VAT Base", CurrencyACY."Amount Rounding Precision"), SourceBaseACY, TempVATEnvelopeACY."Line Amount",
                    TempVATRemainderACY."VAT Base", CurrencyACY."Amount Rounding Precision");
                TempInvoicePostingBuffer."VAT Amount" := AllocateComponent(
                    TempVATEnvelopeLCY."VAT Amount", SourceBaseLCY, TempVATEnvelopeLCY."Line Amount",
                    TempVATRemainderLCY."VAT Amount", CurrencyLCY."Amount Rounding Precision");
                TempInvoicePostingBuffer."VAT Amount (ACY)" := AllocateComponent(
                    TempVATEnvelopeACY."VAT Amount", SourceBaseACY, TempVATEnvelopeACY."Line Amount",
                    TempVATRemainderACY."VAT Amount", CurrencyACY."Amount Rounding Precision");
                SplitInputVAT(TempInvoicePostingBuffer, CurrencyLCY."Amount Rounding Precision", CurrencyACY."Amount Rounding Precision");
                TempInvoicePostingBuffer.Modify();
                TempVATRemainderLCY."Line Amount" += SourceBaseLCY;
                TempVATRemainderACY."Line Amount" += SourceBaseACY;
                TempVATRemainderLCY."Calculated VAT Amount" += TempInvoicePostingBuffer."VAT Amount";
                TempVATRemainderACY."Calculated VAT Amount" += TempInvoicePostingBuffer."VAT Amount (ACY)";
                TempVATRemainderLCY."Amount Including VAT" += TempInvoicePostingBuffer."VAT Base Amount";
                TempVATRemainderACY."Amount Including VAT" += TempInvoicePostingBuffer."VAT Base Amount (ACY)";
                TempVATRemainderLCY.Modify();
                TempVATRemainderACY.Modify();
            until TempInvoicePostingBuffer.Next() = 0;
        CheckEnvelopes(TempVATEnvelopeLCY, TempVATRemainderLCY, CurrencyLCY."Amount Rounding Precision");
        CheckEnvelopes(TempVATEnvelopeACY, TempVATRemainderACY, CurrencyACY."Amount Rounding Precision");
        TempInvoicePostingBuffer.Reset();
    end;

    local procedure CopyEnvelopeInputs(var TempVATEnvelope: Record "VAT Amount Line"; var TempVATEnvelopeInput: Record "VAT Amount Line")
    begin
        if TempVATEnvelope.FindSet() then
            repeat
                TempVATEnvelopeInput := TempVATEnvelope;
                TempVATEnvelopeInput.Insert();
            until TempVATEnvelope.Next() = 0;
    end;

    local procedure CheckCalculatedEnvelopes(var TempVATEnvelope: Record "VAT Amount Line"; var TempVATEnvelopeInput: Record "VAT Amount Line"; Currency: Record Currency)
    var
        TempPreviousVATEnvelope: Record "VAT Amount Line";
        RawVATAmount: Decimal;
        ExpectedVATAmount: Decimal;
    begin
        TempVATEnvelope.Reset();
        if TempVATEnvelope.Count() <> TempVATEnvelopeInput.Count() then
            Error(PostingTotalsErr);
        if TempVATEnvelope.FindSet() then
            repeat
                if not TempVATEnvelopeInput.Get(
                     TempVATEnvelope."VAT Identifier", TempVATEnvelope."VAT Calculation Type", TempVATEnvelope."Tax Group Code",
                     TempVATEnvelope."Use Tax", TempVATEnvelope.Positive)
                then
                    Error(PostingTotalsErr);
                if (TempPreviousVATEnvelope."VAT Identifier" <> TempVATEnvelope."VAT Identifier") or
                   (TempPreviousVATEnvelope."VAT Calculation Type" <> TempVATEnvelope."VAT Calculation Type") or
                   (TempPreviousVATEnvelope."Tax Group Code" <> TempVATEnvelope."Tax Group Code") or
                   (TempPreviousVATEnvelope."Use Tax" <> TempVATEnvelope."Use Tax")
                then
                    TempPreviousVATEnvelope."VAT Amount" := 0;
                RawVATAmount := TempVATEnvelopeInput."Line Amount" * TempVATEnvelopeInput."VAT %" / 100;
                ExpectedVATAmount := Round(
                    RawVATAmount + TempPreviousVATEnvelope."VAT Amount", Currency."Amount Rounding Precision", Currency.VATRoundingDirection());
                if (TempVATEnvelope."Line Amount" <> TempVATEnvelopeInput."Line Amount") or
                   (TempVATEnvelope."VAT %" <> TempVATEnvelopeInput."VAT %") or
                   (TempVATEnvelope."VAT Base" <> TempVATEnvelopeInput."Line Amount") or
                   (TempVATEnvelope."VAT Amount" <> ExpectedVATAmount)
                then
                    Error(PostingTotalsErr);
                TempPreviousVATEnvelope := TempVATEnvelopeInput;
                if TempVATEnvelope.Positive then
                    TempPreviousVATEnvelope."VAT Amount" := 0
                else
                    TempPreviousVATEnvelope."VAT Amount" :=
                        RawVATAmount - Round(RawVATAmount, Currency."Amount Rounding Precision", Currency.VATRoundingDirection());
            until TempVATEnvelope.Next() = 0;
        TempVATEnvelopeInput.DeleteAll();
    end;

    local procedure GetPostingSetup(TempInvoicePostingBuffer: Record "Invoice Posting Buffer"; var VATPostingSetup: Record "VAT Posting Setup")
    begin
        VATPostingSetup.Get(TempInvoicePostingBuffer."VAT Bus. Posting Group", TempInvoicePostingBuffer."VAT Prod. Posting Group");
        if (VATPostingSetup."VAT Calculation Type" <> TempInvoicePostingBuffer."VAT Calculation Type") or
           ((TempInvoicePostingBuffer."VAT %" <> 0) and (VATPostingSetup."VAT %" <> TempInvoicePostingBuffer."VAT %")) or
           (TempInvoicePostingBuffer."Non-Deductible VAT %" < 0) or (TempInvoicePostingBuffer."Non-Deductible VAT %" > 100)
        then
            Error(PostingRateErr);
    end;

    local procedure GetSourceBases(PurchaseHeader: Record "Purchase Header"; TempInvoicePostingBuffer: Record "Invoice Posting Buffer"; var BaseLCY: Decimal; var BaseACY: Decimal)
    begin
        BaseLCY := TempInvoicePostingBuffer."VAT Base Amount" * (1 - PurchaseHeader."VAT Base Discount %" / 100);
        BaseACY := TempInvoicePostingBuffer."VAT Base Amount (ACY)" * (1 - PurchaseHeader."VAT Base Discount %" / 100);
        if ((BaseLCY < 0) and (BaseACY > 0)) or ((BaseLCY > 0) and (BaseACY < 0)) then
            Error(PostingTotalsErr);
    end;

    local procedure IsPositive(TempInvoicePostingBuffer: Record "Invoice Posting Buffer"): Boolean
    begin
        if TempInvoicePostingBuffer."VAT Base Amount" <> 0 then
            exit(TempInvoicePostingBuffer."VAT Base Amount" > 0);
        exit(TempInvoicePostingBuffer."VAT Base Amount (ACY)" >= 0);
    end;

    local procedure AddEnvelope(TempInvoicePostingBuffer: Record "Invoice Posting Buffer"; VATPostingSetup: Record "VAT Posting Setup"; SourceBase: Decimal; var TempVATEnvelope: Record "VAT Amount Line")
    begin
        if not TempVATEnvelope.Get(
             VATPostingSetup."VAT Identifier", TempInvoicePostingBuffer."VAT Calculation Type", TempInvoicePostingBuffer."Tax Group Code",
             TempInvoicePostingBuffer."Use Tax", IsPositive(TempInvoicePostingBuffer))
        then begin
            TempVATEnvelope.Init();
            TempVATEnvelope."VAT Identifier" := VATPostingSetup."VAT Identifier";
            TempVATEnvelope."VAT Calculation Type" := TempInvoicePostingBuffer."VAT Calculation Type";
            TempVATEnvelope."Tax Group Code" := TempInvoicePostingBuffer."Tax Group Code";
            TempVATEnvelope."Use Tax" := TempInvoicePostingBuffer."Use Tax";
            TempVATEnvelope.Positive := IsPositive(TempInvoicePostingBuffer);
            TempVATEnvelope."VAT %" := VATPostingSetup."VAT %";
            TempVATEnvelope.Insert();
        end;
        TempVATEnvelope.TestField("VAT %", VATPostingSetup."VAT %");
        TempVATEnvelope."Line Amount" += SourceBase;
        TempVATEnvelope.Modify();
    end;

    local procedure SelectEnvelope(TempInvoicePostingBuffer: Record "Invoice Posting Buffer"; VATPostingSetup: Record "VAT Posting Setup"; var TempVATEnvelope: Record "VAT Amount Line"; var TempVATRemainder: Record "VAT Amount Line")
    begin
        TempVATEnvelope.Get(
            VATPostingSetup."VAT Identifier", TempInvoicePostingBuffer."VAT Calculation Type", TempInvoicePostingBuffer."Tax Group Code",
            TempInvoicePostingBuffer."Use Tax", IsPositive(TempInvoicePostingBuffer));
        if not TempVATRemainder.Get(
             TempVATEnvelope."VAT Identifier", TempVATEnvelope."VAT Calculation Type", TempVATEnvelope."Tax Group Code",
             TempVATEnvelope."Use Tax", TempVATEnvelope.Positive)
        then begin
            TempVATRemainder := TempVATEnvelope;
            TempVATRemainder."VAT Base" := 0;
            TempVATRemainder."VAT Amount" := 0;
            TempVATRemainder."Line Amount" := 0;
            TempVATRemainder."Calculated VAT Amount" := 0;
            TempVATRemainder."Amount Including VAT" := 0;
            TempVATRemainder.Insert();
        end;
    end;

    local procedure AllocateComponent(Target: Decimal; Part: Decimal; Total: Decimal; var Remainder: Decimal; Precision: Decimal) Result: Decimal
    begin
        if Total = 0 then begin
            if Target <> 0 then
                Error(PostingTotalsErr);
            exit(0);
        end;
        if Part = 0 then
            exit(0);
        Remainder += Target * Part / Total;
        Result := Round(Remainder, Precision);
        Remainder -= Result;
    end;

    local procedure SplitInputVAT(var TempInvoicePostingBuffer: Record "Invoice Posting Buffer"; PrecisionLCY: Decimal; PrecisionACY: Decimal)
    begin
        TempInvoicePostingBuffer."Non-Deductible VAT Base" := SplitComponent(
            TempInvoicePostingBuffer."VAT Base Amount", TempInvoicePostingBuffer."Non-Deductible VAT %", PrecisionLCY);
        TempInvoicePostingBuffer."Non-Deductible VAT Amount" := SplitComponent(
            TempInvoicePostingBuffer."VAT Amount", TempInvoicePostingBuffer."Non-Deductible VAT %", PrecisionLCY);
        TempInvoicePostingBuffer."Non-Deductible VAT Base ACY" := SplitComponent(
            TempInvoicePostingBuffer."VAT Base Amount (ACY)", TempInvoicePostingBuffer."Non-Deductible VAT %", PrecisionACY);
        TempInvoicePostingBuffer."Non-Deductible VAT Amount ACY" := SplitComponent(
            TempInvoicePostingBuffer."VAT Amount (ACY)", TempInvoicePostingBuffer."Non-Deductible VAT %", PrecisionACY);
    end;

    local procedure SplitComponent(FullAmount: Decimal; Rate: Decimal; Precision: Decimal) NonDeductibleAmount: Decimal
    begin
        NonDeductibleAmount := Round(FullAmount * Rate / 100, Precision);
        if ((FullAmount >= 0) and ((NonDeductibleAmount < 0) or (NonDeductibleAmount > FullAmount))) or
           ((FullAmount < 0) and ((NonDeductibleAmount > 0) or (NonDeductibleAmount < FullAmount)))
        then
            Error(PostingSplitErr);
    end;

    local procedure CheckEnvelopes(var TempVATEnvelope: Record "VAT Amount Line"; var TempVATRemainder: Record "VAT Amount Line"; Precision: Decimal)
    begin
        if TempVATEnvelope.FindSet() then
            repeat
                if not TempVATRemainder.Get(
                     TempVATEnvelope."VAT Identifier", TempVATEnvelope."VAT Calculation Type", TempVATEnvelope."Tax Group Code",
                     TempVATEnvelope."Use Tax", TempVATEnvelope.Positive)
                then
                    Error(PostingTotalsErr);
                if (TempVATRemainder."Line Amount" <> TempVATEnvelope."Line Amount") or
                   (TempVATRemainder."Calculated VAT Amount" <> TempVATEnvelope."VAT Amount") or
                   (TempVATRemainder."Amount Including VAT" <> Round(TempVATEnvelope."VAT Base", Precision)) or
                   (Round(TempVATRemainder."VAT Base", Precision) <> 0) or
                   (Round(TempVATRemainder."VAT Amount", Precision) <> 0)
                then
                    Error(PostingTotalsErr);
            until TempVATEnvelope.Next() = 0;
    end;
}
