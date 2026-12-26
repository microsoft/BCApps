// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

using Microsoft.Finance.GeneralLedger.Journal;

codeunit 352 "Payment Discount Policy" implements "Payment Discount Policy"
{
    Permissions = tabledata "Payment Discount Context" = r;

    var
        CapturedContext: Record "Payment Discount Context";
        HasCapturedContext: Boolean;
        MissingCombinationErr: Label 'Choose a discount combination before deducting payment discounts on invoice lines.';
        UnsupportedCombinationErr: Label 'Discount combination %1 is not supported.', Comment = '%1 = Discount combination';

    internal procedure SetContext(ContextID: Guid)
    var
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        PaymentDiscountContextMgt.CheckContextChange(ContextID, ContextID);
        CapturedContext.Get(ContextID);
        HasCapturedContext := true;
    end;

    internal procedure SetConfiguration(Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    begin
        CheckCombination(Method, Combination);
        Clear(CapturedContext);
        CapturedContext.Method := Method;
        CapturedContext.Combination := Combination;
        HasCapturedContext := true;
    end;

    internal procedure UseInvoiceLineDiscountCalculation(ContextID: Guid; GLSetup: Record "General Ledger Setup") UseCalculation: Boolean
    var
        PaymentDiscountContext: Record "Payment Discount Context";
    begin
        if GLSetup.ShouldCalculatePaymentDiscountOnLines(ContextID) then
            exit(true);
        if not IsNullGuid(ContextID) then begin
            PaymentDiscountContext.Get(ContextID);
            if PaymentDiscountContext.Method <> PaymentDiscountContext.Method::"Conditional Ledger" then
                exit(false);
        end;
        OnResolveLegacyInvoiceLineCalculation(GLSetup, UseCalculation);
    end;

    internal procedure IsAccountExcludedFromDiscount(AccountNo: Code[20]) Excluded: Boolean
    begin
        OnResolveAccountDiscountExclusion(AccountNo, Excluded);
    end;

    [IntegrationEvent(false, false)]
    local procedure OnResolveLegacyInvoiceLineCalculation(GLSetup: Record "General Ledger Setup"; var UseCalculation: Boolean)
    begin
    end;

    [IntegrationEvent(false, false)]
    local procedure OnResolveAccountDiscountExclusion(AccountNo: Code[20]; var Excluded: Boolean)
    begin
    end;

    procedure CheckVATPaymentDiscountAdjustment(GLSetup: Record "General Ledger Setup")
    begin
        GLSetup.TestField("Adjust for Payment Disc.", true);
    end;

    procedure CheckPaymentDiscountPosting(GLSetup: Record "General Ledger Setup")
    begin
        if ShouldCalculatePaymentDiscountOnLines(GLSetup) then
            exit;
        GLSetup.TestField("Adjust for Payment Disc.", true);
    end;

    procedure ShouldAdjustVATForPaymentDiscount(GLSetup: Record "General Ledger Setup"): Boolean
    begin
        exit(not GLSetup."Pmt. Disc. Excl. VAT" and GLSetup."Adjust for Payment Disc.");
    end;

    procedure ShouldCalculatePaymentDiscountOnLines(GLSetup: Record "General Ledger Setup"): Boolean
    begin
        exit(HasCapturedContext and (CapturedContext.Method = CapturedContext.Method::"Deduct on Invoice Lines"));
    end;

    procedure CalculateLineAmountForVAT(GLSetup: Record "General Ledger Setup"; LineAmount: Decimal; PaymentDiscountAmount: Decimal): Decimal
    begin
        if ShouldCalculatePaymentDiscountOnLines(GLSetup) then
            exit(LineAmount - PaymentDiscountAmount);
        exit(LineAmount);
    end;

    procedure CalculateInvoiceDiscount(GLSetup: Record "General Ledger Setup"; LineAmount: Decimal; LineDiscountAmount: Decimal; DiscountPercent: Decimal; RoundingPrecision: Decimal; var Remainder: Decimal) DiscountAmount: Decimal
    begin
        if HasCapturedContext then
            exit(CalculateInvoiceDiscount(CapturedContext.Combination, LineAmount, LineDiscountAmount, DiscountPercent, RoundingPrecision, Remainder));
        exit(CalculateInvoiceDiscount("Discount Combination"::" ", LineAmount, LineDiscountAmount, DiscountPercent, RoundingPrecision, Remainder));
    end;

    internal procedure CalculateInvoiceDiscount(Combination: Enum "Discount Combination"; LineAmount: Decimal; LineDiscountAmount: Decimal; DiscountPercent: Decimal; RoundingPrecision: Decimal; var Remainder: Decimal) DiscountAmount: Decimal
    var
        DiscountBase: Decimal;
    begin
        case Combination of
            Combination::" ",
            Combination::"Line * Invoice + Payment",
            Combination::"Line * Invoice * Payment":
                DiscountBase := LineAmount;
            Combination::"Line + Invoice + Payment",
            Combination::"Line + Invoice * Payment":
                DiscountBase := LineAmount + LineDiscountAmount;
            else
                Error(UnsupportedCombinationErr, Combination);
        end;
        Remainder += DiscountBase * DiscountPercent / 100;
        DiscountAmount := Round(Remainder, RoundingPrecision);
        Remainder -= DiscountAmount;
    end;

    procedure CalculateLinePaymentDiscount(GLSetup: Record "General Ledger Setup"; LineAmount: Decimal; LineDiscountAmount: Decimal; InvoiceDiscountAmount: Decimal; DiscountPercent: Decimal; var Remainder: Decimal): Decimal
    begin
        if ShouldCalculatePaymentDiscountOnLines(GLSetup) then
            exit(CalculateLinePaymentDiscount(CapturedContext.Combination, LineAmount, LineDiscountAmount, InvoiceDiscountAmount, DiscountPercent, Remainder));
        exit(0);
    end;

    internal procedure CalculateLinePaymentDiscount(Combination: Enum "Discount Combination"; LineAmount: Decimal; LineDiscountAmount: Decimal; InvoiceDiscountAmount: Decimal; DiscountPercent: Decimal; var Remainder: Decimal) DiscountAmount: Decimal
    var
        DiscountBase: Decimal;
    begin
        CheckCombination("Payment Discount Method"::"Deduct on Invoice Lines", Combination);
        if LineAmount = 0 then
            exit(0);

        case Combination of
            Combination::"Line + Invoice + Payment",
            Combination::"Line * Invoice + Payment":
                DiscountBase := LineAmount + LineDiscountAmount;
            Combination::"Line + Invoice * Payment",
            Combination::"Line * Invoice * Payment":
                DiscountBase := LineAmount - InvoiceDiscountAmount;
            else
                Error(UnsupportedCombinationErr, Combination);
        end;
        Remainder += DiscountBase * DiscountPercent / 100;
        DiscountAmount := Round(Remainder, 0.01);
        Remainder -= DiscountAmount;
    end;

    internal procedure CheckCombination(Method: Enum "Payment Discount Method"; Combination: Enum "Discount Combination")
    begin
        if Method = Method::"Deduct on Invoice Lines" then
            if Combination = Combination::" " then
                Error(MissingCombinationErr);
    end;

    procedure CalculatePaymentDiscountBase(GLSetup: Record "General Ledger Setup"; GenJournalLine: Record "Gen. Journal Line"; VATAmountLCY: Decimal): Decimal
    begin
        if not GLSetup."Pmt. Disc. Excl. VAT" then
            exit(GenJournalLine.Amount);

        if GenJournalLine."Sales/Purch. (LCY)" = 0 then
            exit((GenJournalLine."Amount (LCY)" + VATAmountLCY) * GenJournalLine.Amount / GenJournalLine."Amount (LCY)");

        exit(GenJournalLine."Sales/Purch. (LCY)" * GenJournalLine.Amount / GenJournalLine."Amount (LCY)");
    end;
}
