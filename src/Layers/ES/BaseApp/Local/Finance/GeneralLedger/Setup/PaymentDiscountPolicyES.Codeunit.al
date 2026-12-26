// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

using Microsoft.Finance.GeneralLedger.Account;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.ReceivablesPayables;

codeunit 10800 "Payment Discount Policy ES" implements "Payment Discount Policy"
{
    Permissions = tabledata "Payment Discount Context" = r;

    var
        MissingLegacyContextErr: Label 'The payment discount context does not contain the original Spanish discount setup. Complete context initialization or migration before processing the document.';

    procedure CheckVATPaymentDiscountAdjustment(GLSetup: Record "General Ledger Setup")
    begin
        GLSetup.TestField("Payment Discount Type", GLSetup."Payment Discount Type"::"Adjust for Payment Disc.");
    end;

    procedure CheckPaymentDiscountPosting(GLSetup: Record "General Ledger Setup")
    begin
        GLSetup.TestField("Payment Discount Type", GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines");
    end;

    procedure ShouldAdjustVATForPaymentDiscount(GLSetup: Record "General Ledger Setup"): Boolean
    begin
        // Preserve the ledger-posting checks independently of the ES option-based setup validation.
        exit(not GLSetup."Pmt. Disc. Excl. VAT" and GLSetup."Adjust for Payment Disc.");
    end;

    procedure ShouldCalculatePaymentDiscountOnLines(GLSetup: Record "General Ledger Setup"): Boolean
    begin
        exit(GLSetup."Payment Discount Type" = GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines");
    end;

    procedure CalculateLineAmountForVAT(GLSetup: Record "General Ledger Setup"; LineAmount: Decimal; PaymentDiscountAmount: Decimal): Decimal
    begin
        exit(LineAmount - PaymentDiscountAmount);
    end;

    procedure CalculateInvoiceDiscount(GLSetup: Record "General Ledger Setup"; LineAmount: Decimal; LineDiscountAmount: Decimal; DiscountPercent: Decimal; RoundingPrecision: Decimal; var Remainder: Decimal): Decimal
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
    begin
        exit(PaymentDiscountPolicy.CalculateInvoiceDiscount(
            GetDiscountCombination(GLSetup), LineAmount, LineDiscountAmount, DiscountPercent, RoundingPrecision, Remainder));
    end;

    procedure CalculateLinePaymentDiscount(GLSetup: Record "General Ledger Setup"; LineAmount: Decimal; LineDiscountAmount: Decimal; InvoiceDiscountAmount: Decimal; DiscountPercent: Decimal; var Remainder: Decimal) DiscountAmount: Decimal
    var
        PaymentDiscountPolicy: Codeunit "Payment Discount Policy";
    begin
        if not ShouldCalculatePaymentDiscountOnLines(GLSetup) then
            exit(0);

        GLSetup.TestField("Discount Calculation");
        if LineAmount = 0 then
            exit(0);

        exit(PaymentDiscountPolicy.CalculateLinePaymentDiscount(
            GetDiscountCombination(GLSetup), LineAmount, LineDiscountAmount, InvoiceDiscountAmount, DiscountPercent, Remainder));
    end;

    procedure CalculatePaymentDiscountBase(GLSetup: Record "General Ledger Setup"; GenJournalLine: Record "Gen. Journal Line"; VATAmountLCY: Decimal): Decimal
    begin
        if GLSetup."Pmt. Disc. Excl. VAT" then
            exit(GenJournalLine."Sales/Purch. (LCY)" * GenJournalLine.Amount / GenJournalLine."Amount (LCY)");

        exit(GenJournalLine.Amount);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Policy", 'OnResolveLegacyInvoiceLineCalculation', '', false, false)]
    local procedure ResolveLegacyInvoiceLineCalculation(var UseCalculation: Boolean)
    begin
        UseCalculation := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Policy", 'OnResolveAccountDiscountExclusion', '', false, false)]
    local procedure ResolveAccountDiscountExclusion(AccountNo: Code[20]; var Excluded: Boolean)
    var
        GLAccount: Record "G/L Account";
    begin
        Excluded := Excluded or GLAccount.InvoiceDiscountAllowed(AccountNo);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Context Mgt.", 'OnAfterResolveLegacySetup', '', false, false)]
    local procedure ResolveLegacySetup(GLSetup: Record "General Ledger Setup"; var Method: Enum "Payment Discount Method"; var Combination: Enum "Discount Combination")
    begin
        case GLSetup."Payment Discount Type" of
            GLSetup."Payment Discount Type"::"Full Amount",
            GLSetup."Payment Discount Type"::"Pmt. Disc. Excl. VAT",
            GLSetup."Payment Discount Type"::"Adjust for Payment Disc.":
                Method := Method::"Conditional Ledger";
            GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines":
                Method := Method::"Deduct on Invoice Lines";
            else
                GLSetup.FieldError("Payment Discount Type");
        end;

        Combination := GetDiscountCombination(GLSetup);
    end;

    local procedure GetDiscountCombination(GLSetup: Record "General Ledger Setup") Combination: Enum "Discount Combination"
    begin
        case GLSetup."Discount Calculation" of
            GLSetup."Discount Calculation"::" ":
                Combination := Combination::" ";
            GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.":
                Combination := Combination::"Line + Invoice + Payment";
            GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.":
                Combination := Combination::"Line + Invoice * Payment";
            GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. + Payment Disc.":
                Combination := Combination::"Line * Invoice + Payment";
            GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.":
                Combination := Combination::"Line * Invoice * Payment";
            else
                GLSetup.FieldError("Discount Calculation");
        end;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Context Mgt.", 'OnAfterCompareDiscountSetup', '', false, false)]
    local procedure CompareLegacySetup(FirstGLSetup: Record "General Ledger Setup"; SecondGLSetup: Record "General Ledger Setup"; var Compatible: Boolean)
    begin
        if FirstGLSetup."Global Discount Configured" and SecondGLSetup."Global Discount Configured" then
            exit;
        Compatible := Compatible and
            (FirstGLSetup."Payment Discount Type" = SecondGLSetup."Payment Discount Type") and
            (FirstGLSetup."Discount Calculation" = SecondGLSetup."Discount Calculation");
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Context Mgt.", 'OnBeforeInsertContext', '', false, false)]
    local procedure CaptureLegacyContext(var PaymentDiscountContext: Record "Payment Discount Context"; GLSetup: Record "General Ledger Setup")
    begin
        if PaymentDiscountContext."Global Calculation Selected" then
            ConfigureLegacySetup(GLSetup);
        PaymentDiscountContext."Payment Discount Type ES" := GLSetup."Payment Discount Type";
        PaymentDiscountContext."Discount Calculation ES" := GLSetup."Discount Calculation";
        PaymentDiscountContext."Legacy Setup Captured ES" := true;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Payment Discount Context Mgt.", 'OnAfterApplyToSetup', '', false, false)]
    local procedure ApplyLegacyContext(PaymentDiscountContext: Record "Payment Discount Context"; var GLSetup: Record "General Ledger Setup")
    begin
        if not PaymentDiscountContext."Legacy Setup Captured ES" then
            Error(MissingLegacyContextErr);

        GLSetup."Payment Discount Type" := PaymentDiscountContext."Payment Discount Type ES";
        GLSetup."Discount Calculation" := PaymentDiscountContext."Discount Calculation ES";
    end;

    [EventSubscriber(ObjectType::Table, Database::"General Ledger Setup", 'OnAfterSelectPaymentDiscountPolicy', '', false, false)]
    local procedure OnAfterSelectPaymentDiscountPolicy(GLSetup: Record "General Ledger Setup"; var PaymentDiscountPolicy: Interface "Payment Discount Policy")
    var
        PaymentDiscountPolicyES: Codeunit "Payment Discount Policy ES";
    begin
        if GLSetup.UseGlobalPaymentDiscountSetup() then
            exit;
        PaymentDiscountPolicy := PaymentDiscountPolicyES;
    end;

    [EventSubscriber(ObjectType::Table, Database::"General Ledger Setup", 'OnConfigureGlobalPaymentDiscount', '', false, false)]
    local procedure ConfigureLegacySetup(var GLSetup: Record "General Ledger Setup")
    begin
        if GLSetup."Payment Discount Method" = GLSetup."Payment Discount Method"::"Deduct on Invoice Lines" then begin
            GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Calc. Pmt. Disc. on Lines";
            case GLSetup."Discount Combination" of
                GLSetup."Discount Combination"::"Line + Invoice + Payment":
                    GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. + Payment Disc.";
                GLSetup."Discount Combination"::"Line + Invoice * Payment":
                    GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. + Inv. Disc. * Payment Disc.";
                GLSetup."Discount Combination"::"Line * Invoice + Payment":
                    GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. + Payment Disc.";
                GLSetup."Discount Combination"::"Line * Invoice * Payment":
                    GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::"Line Disc. * Inv. Disc. * Payment Disc.";
            end;
        end else begin
            GLSetup."Discount Calculation" := GLSetup."Discount Calculation"::" ";
            if GLSetup."Pmt. Disc. Excl. VAT" then
                GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Pmt. Disc. Excl. VAT"
            else
                if GLSetup."Adjust for Payment Disc." then
                    GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Adjust for Payment Disc."
                else
                    GLSetup."Payment Discount Type" := GLSetup."Payment Discount Type"::"Full Amount";
        end;
    end;

    internal procedure InitializeLegacyLedgerDiscount(GenJnlLine: Record "Gen. Journal Line"; var OriginalDiscount: Decimal; var RemainingDiscount: Decimal; var GivenDiscountLCY: Decimal; RoundingPrecision: Decimal): Boolean
    var
        GLSetup: Record "General Ledger Setup";
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        if not IsNullGuid(GenJnlLine."Payment Discount Context ID") then begin
            PaymentDiscountContext.Get(GenJnlLine."Payment Discount Context ID");
            if PaymentDiscountContext."Global Calculation Selected" or
               (PaymentDiscountContext.Method <> PaymentDiscountContext.Method::"Conditional Ledger")
            then
                exit(false);
        end;
        GLSetup.Get();
        if not IsNullGuid(GenJnlLine."Payment Discount Context ID") then
            PaymentDiscountContextMgt.ApplyToSetup(GenJnlLine."Payment Discount Context ID", GLSetup);
        if ShouldCalculatePaymentDiscountOnLines(GLSetup) then
            GivenDiscountLCY := GenJnlLine."Pmt. Discount Given/Rec. (LCY)"
        else
            if GenJnlLine."Amount (LCY)" <> 0 then begin
                OriginalDiscount := Round(
                    CalculatePaymentDiscountBase(GLSetup, GenJnlLine, 0) * GenJnlLine."Payment Discount %" / 100, RoundingPrecision);
                RemainingDiscount := OriginalDiscount;
            end;
        exit(true);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", 'OnBeforeCalcPmtDiscPossible', '', false, false)]
    local procedure PreserveLegacyLedgerDiscount(var GenJnlLine: Record "Gen. Journal Line"; var CVLedgEntryBuf: Record "CV Ledger Entry Buffer"; var IsHandled: Boolean; RoundingPrecision: Decimal)
    begin
        if IsHandled then
            exit;
        if InitializeLegacyLedgerDiscount(
            GenJnlLine, CVLedgEntryBuf."Original Pmt. Disc. Possible", CVLedgEntryBuf."Remaining Pmt. Disc. Possible",
            CVLedgEntryBuf."Pmt. Disc. Given (LCY)", RoundingPrecision)
        then
            IsHandled := true;
    end;
}
