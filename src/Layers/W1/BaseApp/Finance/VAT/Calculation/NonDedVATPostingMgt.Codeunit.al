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
        PostingSplitErr: Label 'A reverse-charge non-deductible amount is outside its full VAT component.';
        PostingRateErr: Label 'The reverse-charge posting group does not match its VAT posting setup.';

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
