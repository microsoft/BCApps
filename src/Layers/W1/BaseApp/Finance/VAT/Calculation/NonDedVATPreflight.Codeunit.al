// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.VAT.Setup;
using Microsoft.Foundation.Enums;
using Microsoft.Purchases.Document;
using System.Utilities;

codeunit 6265 "Non-Ded. VAT Preflight"
{
    Access = Public;

    trigger OnRun()
    var
        PurchaseLine: Record "Purchase Line";
        GenJournalLine: Record "Gen. Journal Line";
        TempErrorMessage: Record "Error Message" temporary;
    begin
        TempErrorMessage.LogMessage(
            Database::"VAT Setup", 0, TempErrorMessage."Message Type"::Warning,
            StrSubstNo(InventoryScopeMsg, CompanyName()));
        if not NonDeductibleVAT.IsNonDeductibleVATEnabled() then
            TempErrorMessage.LogMessage(
                Database::"VAT Setup", 0, TempErrorMessage."Message Type"::Warning, FeatureDisabledMsg);
        CheckPurchaseLines(PurchaseLine, TempErrorMessage);
        CheckGenJournalLines(GenJournalLine, TempErrorMessage);
        TempErrorMessage.ShowErrors();
    end;

    var
        NonDeductibleVAT: Codeunit "Non-Deductible VAT";
        NonDedVATImpl: Codeunit "Non-Ded. VAT Impl.";
        InventoryScopeMsg: Label 'Read-only non-deductible VAT inventory for company %1. Uninitialized lines require evidence review. Country mappings, conversion, amount reconciliation and activation readiness are not checked.', Comment = '%1 = company name';
        FeatureDisabledMsg: Label 'Non-deductible VAT is currently disabled. Rates are checked against the current configuration; this inventory does not simulate activation.';
        TemporaryBufferRequiredErr: Label 'Non-deductible VAT preflight requires a temporary Error Message record.';
        CurrentCompanyRequiredErr: Label 'Non-deductible VAT preflight can only scan records in the current company.';
        UninitializedRateMsg: Label 'Uninitialized rate: initialization or override intent is not proven. Review source evidence before conversion, including when the percentage is zero or matches current defaults.';
        CapturedRateMsg: Label 'Captured %1 rate: %2. Retain the recorded intent; this is not activation approval.', Comment = '%1 = rate state, %2 = non-deductible VAT percentage';
        RecordContextMsg: Label 'Company: %1; record: %2', Comment = '%1 = company name, %2 = record ID';
        MixedPurchaseRatesErr: Label 'Different non-deductible VAT rates share VAT identifier %1 in this purchase document. Resolve the grouping conflict before conversion.', Comment = '%1 = VAT identifier';

    /// <summary>
    /// Appends read-only diagnostics for transactional purchase lines within the supplied filters.
    /// </summary>
    /// <param name="PurchaseLine">Unposted purchase lines to inventory, including released and partially posted documents.</param>
    /// <param name="TempErrorMessage">Temporary output buffer; no transaction or setup records are changed.</param>
    procedure CheckPurchaseLines(PurchaseLine: Record "Purchase Line"; var TempErrorMessage: Record "Error Message" temporary)
    var
        MixedVATIdentifiersByDocument: Dictionary of [Text, List of [Code[20]]];
    begin
        if not TempErrorMessage.IsTemporary() then
            Error(TemporaryBufferRequiredErr);
        if PurchaseLine.CurrentCompany() <> CompanyName() then
            Error(CurrentCompanyRequiredErr);
        if PurchaseLine.FindSet() then
            repeat
                if PurchaseLine.HasTypeToFillMandatoryFields() and (PurchaseLine."No." <> '') then
                    CheckPurchaseLine(PurchaseLine, MixedVATIdentifiersByDocument, TempErrorMessage);
            until PurchaseLine.Next() = 0;
    end;

    /// <summary>
    /// Appends read-only diagnostics independently for relevant main and balancing journal sides within the supplied filters.
    /// </summary>
    /// <param name="GenJournalLine">Unposted journal lines to inventory.</param>
    /// <param name="TempErrorMessage">Temporary output buffer; no transaction or setup records are changed.</param>
    procedure CheckGenJournalLines(GenJournalLine: Record "Gen. Journal Line"; var TempErrorMessage: Record "Error Message" temporary)
    begin
        if not TempErrorMessage.IsTemporary() then
            Error(TemporaryBufferRequiredErr);
        if GenJournalLine.CurrentCompany() <> CompanyName() then
            Error(CurrentCompanyRequiredErr);
        if GenJournalLine.FindSet() then
            repeat
                CheckJournalSide(GenJournalLine, false, TempErrorMessage);
                CheckJournalSide(GenJournalLine, true, TempErrorMessage);
            until GenJournalLine.Next() = 0;
    end;

    local procedure CheckPurchaseLine(PurchaseLine: Record "Purchase Line"; var MixedVATIdentifiersByDocument: Dictionary of [Text, List of [Code[20]]]; var TempErrorMessage: Record "Error Message" temporary)
    begin
        LogRateState(
            PurchaseLine, PurchaseLine.FieldNo("Non-Ded. VAT Rate State"),
            PurchaseLine."Non-Deductible VAT %", PurchaseLine."Non-Ded. VAT Rate State", TempErrorMessage);
        ClearLastError();
        if not TryCheckRate(
             PurchaseLine."VAT Bus. Posting Group", PurchaseLine."VAT Prod. Posting Group", Enum::"General Posting Type"::Purchase,
             PurchaseLine."Non-Deductible VAT %", PurchaseLine."Non-Ded. VAT Rate State")
        then
            LogRateError(PurchaseLine, PurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage);
        if not TryCheckPrepayment(PurchaseLine) then
            LogRateError(PurchaseLine, PurchaseLine.FieldNo("Prepayment %"), TempErrorMessage);
        if not TryCheckCalculation(
             PurchaseLine."VAT Calculation Type", PurchaseLine."Deferral Code" <> '', false, PurchaseLine."Non-Deductible VAT %")
        then
            LogRateError(PurchaseLine, PurchaseLine.FieldNo("VAT Calculation Type"), TempErrorMessage);

        if HasMixedPurchaseRates(PurchaseLine, MixedVATIdentifiersByDocument) then
            LogDiagnostic(
                PurchaseLine, PurchaseLine.FieldNo("Non-Deductible VAT %"), TempErrorMessage."Message Type"::Error,
                StrSubstNo(MixedPurchaseRatesErr, PurchaseLine."VAT Identifier"), TempErrorMessage);
    end;

    local procedure HasMixedPurchaseRates(PurchaseLine: Record "Purchase Line"; var MixedVATIdentifiersByDocument: Dictionary of [Text, List of [Code[20]]]): Boolean
    var
        NonDedVATPurchaseRates: Query "Non-Ded. VAT Purchase Rates";
        MixedVATIdentifiers: List of [Code[20]];
        DocumentKey: Text;
    begin
        DocumentKey := Format(PurchaseLine."Document Type".AsInteger(), 0, 9) + ':' + PurchaseLine."Document No.";
        if not MixedVATIdentifiersByDocument.Get(DocumentKey, MixedVATIdentifiers) then begin
            NonDedVATPurchaseRates.SetRange(DocumentType, PurchaseLine."Document Type");
            NonDedVATPurchaseRates.SetRange(DocumentNo, PurchaseLine."Document No.");
            NonDedVATPurchaseRates.Open();
            while NonDedVATPurchaseRates.Read() do
                if NonDedVATPurchaseRates.MinimumRate <> NonDedVATPurchaseRates.MaximumRate then
                    MixedVATIdentifiers.Add(NonDedVATPurchaseRates.VATIdentifier);
            NonDedVATPurchaseRates.Close();
            MixedVATIdentifiersByDocument.Add(DocumentKey, MixedVATIdentifiers);
        end;
        exit(MixedVATIdentifiers.Contains(PurchaseLine."VAT Identifier"));
    end;

    local procedure CheckJournalSide(GenJournalLine: Record "Gen. Journal Line"; BalancingAccount: Boolean; var TempErrorMessage: Record "Error Message" temporary)
    var
        GeneralPostingType: Enum "General Posting Type";
        RateState: Enum "Non-Deductible VAT Rate State";
        CalculationType: Enum "Tax Calculation Type";
        VATBusPostingGroup: Code[20];
        VATProdPostingGroup: Code[20];
        NonDeductibleVATPct: Decimal;
        RateFieldNo: Integer;
        StateFieldNo: Integer;
        CalculationFieldNo: Integer;
        HasAccount: Boolean;
        HasSplit: Boolean;
    begin
        if BalancingAccount then begin
            GeneralPostingType := GenJournalLine."Bal. Gen. Posting Type";
            RateState := GenJournalLine."Bal. Non-Ded. VAT Rate State";
            CalculationType := GenJournalLine."Bal. VAT Calculation Type";
            VATBusPostingGroup := GenJournalLine."Bal. VAT Bus. Posting Group";
            VATProdPostingGroup := GenJournalLine."Bal. VAT Prod. Posting Group";
            NonDeductibleVATPct := GenJournalLine."Bal. Non-Ded. VAT %";
            RateFieldNo := GenJournalLine.FieldNo("Bal. Non-Ded. VAT %");
            StateFieldNo := GenJournalLine.FieldNo("Bal. Non-Ded. VAT Rate State");
            CalculationFieldNo := GenJournalLine.FieldNo("Bal. VAT Calculation Type");
            HasAccount := GenJournalLine."Bal. Account No." <> '';
            HasSplit :=
                (GenJournalLine."Bal. Non-Ded. VAT Base" <> 0) or (GenJournalLine."Bal. Non-Ded. VAT Amount" <> 0) or
                (GenJournalLine."Bal. Non-Ded. VAT Base LCY" <> 0) or (GenJournalLine."Bal. Non-Ded. VAT Amount LCY" <> 0);
        end else begin
            GeneralPostingType := GenJournalLine."Gen. Posting Type";
            RateState := GenJournalLine."Non-Ded. VAT Rate State";
            CalculationType := GenJournalLine."VAT Calculation Type";
            VATBusPostingGroup := GenJournalLine."VAT Bus. Posting Group";
            VATProdPostingGroup := GenJournalLine."VAT Prod. Posting Group";
            NonDeductibleVATPct := GenJournalLine."Non-Deductible VAT %";
            RateFieldNo := GenJournalLine.FieldNo("Non-Deductible VAT %");
            StateFieldNo := GenJournalLine.FieldNo("Non-Ded. VAT Rate State");
            CalculationFieldNo := GenJournalLine.FieldNo("VAT Calculation Type");
            HasAccount := GenJournalLine."Account No." <> '';
            HasSplit :=
                (GenJournalLine."Non-Deductible VAT Base" <> 0) or (GenJournalLine."Non-Deductible VAT Amount" <> 0) or
                (GenJournalLine."Non-Deductible VAT Base LCY" <> 0) or (GenJournalLine."Non-Deductible VAT Amount LCY" <> 0) or
                (GenJournalLine."Non-Deductible VAT Base ACY" <> 0) or (GenJournalLine."Non-Deductible VAT Amount ACY" <> 0) or
                (GenJournalLine."Non-Deductible VAT Diff." <> 0);
        end;
        if not HasAccount and (GeneralPostingType <> GeneralPostingType::Purchase) and
           (RateState = RateState::Uninitialized) and (NonDeductibleVATPct = 0) and not HasSplit
        then
            exit;

        LogRateState(GenJournalLine, StateFieldNo, NonDeductibleVATPct, RateState, TempErrorMessage);
        ClearLastError();
        if not TryCheckRate(VATBusPostingGroup, VATProdPostingGroup, GeneralPostingType, NonDeductibleVATPct, RateState) then
            LogRateError(GenJournalLine, RateFieldNo, TempErrorMessage);
        if not TryCheckCalculation(CalculationType, GenJournalLine."Deferral Code" <> '', BalancingAccount, NonDeductibleVATPct) then
            LogRateError(GenJournalLine, CalculationFieldNo, TempErrorMessage);
    end;

    [TryFunction]
    local procedure TryCheckRate(VATBusPostingGroup: Code[20]; VATProdPostingGroup: Code[20]; GeneralPostingType: Enum "General Posting Type"; NonDeductibleVATPct: Decimal; RateState: Enum "Non-Deductible VAT Rate State")
    var
        VATPostingSetup: Record "VAT Posting Setup";
        DefaultGLAccount: Record "G/L Account";
    begin
        if GeneralPostingType = GeneralPostingType::Purchase then
            VATPostingSetup.Get(VATBusPostingGroup, VATProdPostingGroup);
        // Validate legacy numeric data without resolving a default or classifying the source.
        if RateState = RateState::Uninitialized then
            RateState := RateState::Explicit;
        NonDeductibleVAT.InitializeNonDeductibleVATRate(
            VATPostingSetup, GeneralPostingType, DefaultGLAccount, NonDeductibleVATPct, RateState);
    end;

    [TryFunction]
    local procedure TryCheckPrepayment(PurchaseLine: Record "Purchase Line")
    begin
        NonDeductibleVAT.CheckPrepmtWithNonDeductubleVATInPurchaseLine(PurchaseLine);
    end;

    [TryFunction]
    local procedure TryCheckCalculation(CalculationType: Enum "Tax Calculation Type"; HasDeferral: Boolean; BalancingAccount: Boolean; NonDeductibleVATPct: Decimal)
    begin
        NonDedVATImpl.CheckNonDeductibleVATRateCalculation(CalculationType, HasDeferral, BalancingAccount, NonDeductibleVATPct);
    end;

    local procedure LogRateState(SourceRecord: Variant; FieldNo: Integer; NonDeductibleVATPct: Decimal; RateState: Enum "Non-Deductible VAT Rate State"; var TempErrorMessage: Record "Error Message" temporary)
    begin
        case RateState of
            RateState::Uninitialized:
                LogDiagnostic(SourceRecord, FieldNo, TempErrorMessage."Message Type"::Warning, UninitializedRateMsg, TempErrorMessage);
            RateState::Automatic, RateState::Explicit:
                LogDiagnostic(
                    SourceRecord, FieldNo, TempErrorMessage."Message Type"::Information,
                    StrSubstNo(CapturedRateMsg, RateState, NonDeductibleVATPct), TempErrorMessage);
        end;
    end;

    local procedure LogRateError(SourceRecord: Variant; FieldNo: Integer; var TempErrorMessage: Record "Error Message" temporary)
    var
        ErrorText: Text;
    begin
        ErrorText := GetLastErrorText();
        ClearLastError();
        LogDiagnostic(SourceRecord, FieldNo, TempErrorMessage."Message Type"::Error, ErrorText, TempErrorMessage);
    end;

    local procedure LogDiagnostic(SourceRecord: Variant; FieldNo: Integer; MessageType: Option; MessageText: Text; var TempErrorMessage: Record "Error Message" temporary)
    var
        SourceRecordRef: RecordRef;
    begin
        SourceRecordRef.GetTable(SourceRecord);
        TempErrorMessage.LogDetailedMessage(
            SourceRecord, FieldNo, MessageType, MessageText,
            CopyStr(StrSubstNo(RecordContextMsg, CompanyName(), SourceRecordRef.RecordId()), 1, MaxStrLen(TempErrorMessage."Additional Information")), '');
    end;
}
