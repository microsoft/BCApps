// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reversal;

using Microsoft.Finance.Deferral;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Ledger;

/// <summary>
/// Handles the posting phase of reversal operations by creating correcting ledger entries.
/// Integrates with the posting engine to create offsetting transactions and manages G/L register creation.
/// </summary>
/// <remarks>
/// Extensibility: Integration events for custom posting logic and G/L register printing customization.
/// Dependencies: Gen. Jnl.-Post Batch codeunit, G/L Register management, and Deferral posting integration.
/// </remarks>
codeunit 179 "Reversal-Post"
{
    TableNo = "Reversal Entry";

    trigger OnRun()
    var
        GLReg: Record "G/L Register";
        GLEntry: Record "G/L Entry";
        GenJnlTemplate: Record "Gen. Journal Template";
        GenJnlPostReverse: Codeunit "Gen. Jnl.-Post Reverse";
        Txt: Text[1024];
        WarningText: Text[250];
        Number: BigInteger;
        IsTransactionReversal: Boolean;
        Handled: Boolean;
        VATAllocOnCost: Boolean;
    begin
        OnBeforeOnRun(Rec);
        Rec.Reset();
        Rec.SetRange("Entry Type", Rec."Entry Type"::"Fixed Asset");
        if Rec.FindFirst() then
            WarningText := Text007;
        Rec.SetRange("Entry Type");
        if PrintRegister then
            Txt := Text004 + WarningText + '\' + Text005
        else
            Txt := Text004 + WarningText + '\' + Text002;

        OnRunOnAfterCreateTxt(PrintRegister, Txt, WarningText);

        if not Rec.FindFirst() then
            Error(Text006);

        if not HideDialog then
            if not Confirm(Txt, false) then
                exit;

        Handled := false;
        OnRunOnAfterConfirm(Rec, Handled, PrintRegister, HideDialog);
        if Handled then
            exit;

    IsTransactionReversal := Rec."Reversal Type" = Rec."Reversal Type"::Transaction;
        if Rec."Reversal Type" = Rec."Reversal Type"::Register then begin
            TempGLReg.DeleteAll();
            FromRegNo := 0;
            repeat
                TempGLReg."No." := Rec."G/L Register No.";
                if TempGLReg.Insert() then;
                if FromRegNo = 0 then
                    FromRegNo := TempGLReg."No."
                else
                    if FromRegNo > TempGLReg."No." then
                        FromRegNo := TempGLReg."No.";
                if ToRegNo = 0 then
                    ToRegNo := TempGLReg."No."
                else
                    if ToRegNo < TempGLReg."No." then
                        ToRegNo := TempGLReg."No.";
            until Rec.Next() = 0;

            if TempGLReg.FindSet() then
                repeat
                    Rec.SetRange("G/L Register No.", TempGLReg."No.");
                    Rec.SetRange("VAT Allocation", true);
                    VATAllocOnCost := not Rec.IsEmpty();
                    ReversalEntry := Rec;
                    ReversalEntry.SetReverseFilter(TempGLReg."No.", Rec."Reversal Type");
                    ReversalEntry.CheckEntries(VATAllocOnCost);
                    Rec.Get(1);
                    if Rec."Reversal Type" = Rec."Reversal Type"::Register then
                        Number := TempGLReg."No."
                    else
                        Number := Rec."Transaction No.";
                    if FromRegNo = ToRegNo then
                        if not ReversalEntry.VerifyReversalEntries(Rec, Number, Rec."Reversal Type") then
                            Error(Text008);
                    GenJnlPostReverse.Reverse(ReversalEntry, Rec);
                until TempGLReg.Next() = 0;
        end else begin
            Rec.SetRange("G/L Register No.", TempGLReg."No.");
            Rec.SetRange("VAT Allocation", true);
            VATAllocOnCost := not Rec.IsEmpty();
            ReversalEntry := Rec;
            if Rec."Reversal Type" = Rec."Reversal Type"::Transaction then
                ReversalEntry.SetReverseFilter(Rec."Transaction No.", Rec."Reversal Type")
            else
                ReversalEntry.SetReverseFilter(Rec."G/L Register No.", Rec."Reversal Type");
            OnRunOnBeforeCheckEntries(Rec);
            ReversalEntry.CheckEntries(VATAllocOnCost);
            Rec.Get(1);
            if Rec."Reversal Type" = Rec."Reversal Type"::Register then
                Number := Rec."G/L Register No."
            else
                Number := Rec."Transaction No.";
            if not ReversalEntry.VerifyReversalEntries(Rec, Number, Rec."Reversal Type") then
                Error(Text008);
            GenJnlPostReverse.Reverse(ReversalEntry, Rec);
            if PrintRegister then begin
                GenJnlTemplate.Validate(Type);
                if GenJnlTemplate."Posting Report ID" <> 0 then
                    if GLReg.FindLast() then begin
                        GLReg.SetRecFilter();
                        OnBeforeGLRegPostingReportPrint(GenJnlTemplate."Posting Report ID", false, false, GLReg, Handled);
                        if not Handled then
                            REPORT.Run(GenJnlTemplate."Posting Report ID", false, false, GLReg);
                    end;
            end;
        end;
        OnRunOnBeforeDeleteAll(Rec, Number);
        Rec.DeleteAll();
        if IsTransactionReversal then begin
            GLEntry.SetCurrentKey("Transaction No.");
            GLEntry.SetRange("Transaction No.", Number);
            DeletePostedDeferrals(GLEntry);
        end else
            if TempGLReg.FindSet() then
                repeat
                    GLReg.Get(TempGLReg."No.");
                    GLEntry.SetRange("Entry No.", GLReg."From Entry No.", GLReg."To Entry No.");
                    GLEntry.SetFilter("G/L Register No.", '0|%1', GLReg."No.");
                    DeletePostedDeferrals(GLEntry);
                until TempGLReg.Next() = 0;
        if not HideDialog then
            Message(Text003);
    end;

    var
        ReversalEntry: Record "Reversal Entry";
        TempGLReg: Record "G/L Register" temporary;
        FromRegNo: BigInteger;
        ToRegNo: BigInteger;
        PrintRegister: Boolean;
        HideDialog: Boolean;

#pragma warning disable AA0074
        Text002: Label 'Do you want to reverse the entries?';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text003: Label 'The entries were successfully reversed.';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text004: Label 'To reverse these entries, correcting entries will be posted.';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text005: Label 'Do you want to reverse the entries and print the report?';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text006: Label 'There is nothing to reverse.';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text007: Label '\There are one or more FA Ledger Entries. You should consider using the fixed asset function Cancel Entries.';
#pragma warning restore AA0074
#pragma warning disable AA0074
        Text008: Label 'Changes have been made to posted entries after the window was opened.\Close and reopen the window to continue.';
#pragma warning restore AA0074

    local procedure DeletePostedDeferrals(var GLEntry: Record "G/L Entry")
    var
        PostedDeferralHeader: Record "Posted Deferral Header";
    begin
        if GLEntry.FindSet() then
            repeat
                PostedDeferralHeader.DeleteForGLEntry(GLEntry."Entry No.");
            until GLEntry.Next() = 0;
    end;

    /// <summary>
    /// Sets whether to print the G/L register after posting reversal entries.
    /// </summary>
    /// <param name="NewPrintRegister">True to print G/L register after posting, false otherwise</param>
    procedure SetPrint(NewPrintRegister: Boolean)
    begin
        PrintRegister := NewPrintRegister;
    end;

    /// <summary>
    /// Sets whether to hide confirmation dialogs during reversal posting.
    /// </summary>
    /// <param name="NewHideDialog">True to hide dialogs, false to show confirmation prompts</param>
    procedure SetHideDialog(NewHideDialog: Boolean)
    begin
        HideDialog := NewHideDialog;
    end;

    /// <summary>
    /// Integration event raised before printing the G/L register posting report, allowing customization of report settings.
    /// </summary>
    /// <param name="ReportID">Report ID that can be modified by subscribers</param>
    /// <param name="ReqWindow">Whether to show the report request window</param>
    /// <param name="SystemPrinter">Whether to use the system printer</param>
    /// <param name="GLRegister">G/L register record being printed</param>
    /// <param name="Handled">Set to true to skip standard report printing</param>
    [IntegrationEvent(false, false)]
    local procedure OnBeforeGLRegPostingReportPrint(var ReportID: Integer; ReqWindow: Boolean; SystemPrinter: Boolean; var GLRegister: Record "G/L Register"; var Handled: Boolean)
    begin
    end;

    /// <summary>
    /// Integration event raised before starting the reversal posting process, allowing preprocessing of reversal entries.
    /// </summary>
    /// <param name="ReversalEntry">Reversal entry record being processed</param>
    [IntegrationEvent(true, false)]
    local procedure OnBeforeOnRun(var ReversalEntry: Record "Reversal Entry")
    begin
    end;

    /// <summary>
    /// Integration event raised before deleting reversal entries after successful posting.
    /// </summary>
    /// <param name="ReversalEntry">Reversal entry record being deleted</param>
    /// <param name="Number">Transaction or register number being reversed</param>
    [IntegrationEvent(false, false)]
    local procedure OnRunOnBeforeDeleteAll(var ReversalEntry: Record "Reversal Entry"; Number: BigInteger)
    begin
    end;

    /// <summary>
    /// Integration event raised after user confirmation, allowing custom handling of the reversal process.
    /// </summary>
    /// <param name="ReversalEntry">Reversal entry record being processed</param>
    /// <param name="Handled">Set to true to skip standard processing</param>
    /// <param name="PrintRegister">Whether to print G/L register after posting</param>
    /// <param name="HideDialog">Whether dialogs are hidden during processing</param>
    [IntegrationEvent(false, false)]
    local procedure OnRunOnAfterConfirm(var ReversalEntry: Record "Reversal Entry"; var Handled: Boolean; PrintRegister: Boolean; HideDialog: Boolean)
    begin
    end;

    /// <summary>
    /// Integration event raised after creating confirmation text, allowing customization of user messages.
    /// </summary>
    /// <param name="PrintRegister">Whether G/L register will be printed</param>
    /// <param name="Txt">Confirmation message text that can be modified</param>
    /// <param name="WarningText">Warning message text</param>
    [IntegrationEvent(false, false)]
    local procedure OnRunOnAfterCreateTxt(PrintRegister: Boolean; var Txt: Text[1024]; WarningText: Text[250])
    begin
    end;

    /// <summary>
    /// Integration event raised before validating reversal entries, allowing custom pre-validation logic.
    /// </summary>
    /// <param name="ReversalEntry">Reversal entry record being validated</param>
    [IntegrationEvent(false, false)]
    local procedure OnRunOnBeforeCheckEntries(var ReversalEntry: Record "Reversal Entry")
    begin
    end;
}

