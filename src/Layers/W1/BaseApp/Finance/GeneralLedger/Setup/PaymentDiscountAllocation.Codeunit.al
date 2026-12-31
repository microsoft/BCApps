// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Posting;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Finance.VAT.Calculation;
using Microsoft.Service.Document;
using Microsoft.Service.History;
using Microsoft.Service.Posting;

codeunit 369 "Payment Discount Allocation"
{
    Access = Internal;
    Permissions = tabledata "Payment Discount Context" = r;

    procedure UseDocumentAllocation(ContextID: Guid) UseAllocation: Boolean
    var
        PaymentDiscountContext: Record "Payment Discount Context";
        PaymentDiscountContextMgt: Codeunit "Payment Discount Context Mgt.";
    begin
        if not IsNullGuid(ContextID) then begin
            PaymentDiscountContextMgt.CheckContextChange(ContextID, ContextID);
            PaymentDiscountContext.Get(ContextID);
            exit(PaymentDiscountContext.Method = PaymentDiscountContext.Method::"Conditional Document");
        end;
        OnResolveLegacyDocumentAllocation(UseAllocation);
    end;

    procedure CalculateCumulativeVATBase(Amount: Decimal; TotalAmount: Decimal; TotalVATBaseAmount: Decimal; VATPct: Decimal; VATBaseDiscountPct: Decimal; RoundingPrecision: Decimal): Decimal
    begin
        if VATPct = 0 then
            exit(Amount);
        exit(Round((TotalAmount + Amount) * (1 - VATBaseDiscountPct / 100), RoundingPrecision) - TotalVATBaseAmount);
    end;

    procedure CalculateVATBase(ContextID: Guid; Amount: Decimal; TotalAmount: Decimal; TotalVATBaseAmount: Decimal; VATPct: Decimal; VATBaseDiscountPct: Decimal; RoundingPrecision: Decimal): Decimal
    begin
        if UseDocumentAllocation(ContextID) then
            exit(CalculateCumulativeVATBase(Amount, TotalAmount, TotalVATBaseAmount, VATPct, VATBaseDiscountPct, RoundingPrecision));
        exit(Round(Amount * (1 - VATBaseDiscountPct / 100), RoundingPrecision));
    end;

    procedure CalculateVATBaseOnLines(ContextID: Guid; VATAmountLine: Record "VAT Amount Line"; LineAmount: Decimal; Amount: Decimal; VATPct: Decimal; VATBaseDiscountPct: Decimal; RoundingPrecision: Decimal; Remainder: Decimal): Decimal
    begin
        if UseDocumentAllocation(ContextID) then
            exit(CalculateVATBaseAllocation(VATAmountLine, LineAmount, Amount, VATPct, VATBaseDiscountPct, Remainder));
        exit(Round(Amount * (1 - VATBaseDiscountPct / 100), RoundingPrecision));
    end;

    procedure CalculateVATBaseAllocation(VATAmountLine: Record "VAT Amount Line"; LineAmount: Decimal; Amount: Decimal; VATPct: Decimal; VATBaseDiscountPct: Decimal; Remainder: Decimal): Decimal
    begin
        if (VATPct = 0) or (VATAmountLine.CalcLineAmount() = 0) then
            exit(Amount);
        exit(Remainder + VATAmountLine."VAT Base" * (1 - VATBaseDiscountPct / 100) * LineAmount / VATAmountLine.CalcLineAmount());
    end;

    procedure AllocateVATBase(VATAmountLine: Record "VAT Amount Line"; LineAmount: Decimal; Amount: Decimal; VATPct: Decimal; VATBaseDiscountPct: Decimal; RoundingPrecision: Decimal; var TempVATAmountLineRemainder: Record "VAT Amount Line" temporary) VATBaseAmount: Decimal
    begin
        if (VATPct = 0) or (VATAmountLine.CalcLineAmount() = 0) then
            exit(Amount);
        TempVATAmountLineRemainder."VAT Base (Lowered)" +=
            VATAmountLine."VAT Base" * (1 - VATBaseDiscountPct / 100) * LineAmount / VATAmountLine.CalcLineAmount();
        VATBaseAmount := Round(TempVATAmountLineRemainder."VAT Base (Lowered)", RoundingPrecision);
        TempVATAmountLineRemainder."VAT Base (Lowered)" -= VATBaseAmount;
    end;

    procedure CalculatePostingVATBase(ContextID: Guid; VATAmountLine: Record "VAT Amount Line"; LineAmount: Decimal; Amount: Decimal; VATPct: Decimal; VATBaseDiscountPct: Decimal; RoundingPrecision: Decimal; var TempVATAmountLineRemainder: Record "VAT Amount Line" temporary): Decimal
    begin
        if UseDocumentAllocation(ContextID) then
            exit(AllocateVATBase(VATAmountLine, LineAmount, Amount, VATPct, VATBaseDiscountPct, RoundingPrecision, TempVATAmountLineRemainder));
        exit(Round(Amount * (1 - VATBaseDiscountPct / 100), RoundingPrecision));
    end;

    procedure AllocatePaymentDiscount(VATAmountLine: Record "VAT Amount Line"; LineAmount: Decimal; PaymentDiscountPct: Decimal; AdjustForPaymentDiscount: Boolean; RoundingPrecision: Decimal; var TempVATAmountLineRemainder: Record "VAT Amount Line" temporary): Decimal
    var
        DiscountBase: Decimal;
    begin
        if AdjustForPaymentDiscount then
            DiscountBase := VATAmountLine."Amount Including VAT"
        else
            DiscountBase := VATAmountLine."VAT Base";
        exit(AllocatePaymentDiscountAmount(
            DiscountBase, LineAmount, VATAmountLine.CalcLineAmount(), PaymentDiscountPct, RoundingPrecision, TempVATAmountLineRemainder."Pmt. Discount Amount"));
    end;

    procedure AllocatePaymentDiscountAmount(DiscountBase: Decimal; LineAmount: Decimal; GroupLineAmount: Decimal; PaymentDiscountPct: Decimal; RoundingPrecision: Decimal; var Remainder: Decimal) DiscountAmount: Decimal
    begin
        if GroupLineAmount = 0 then
            exit(0);
        Remainder += DiscountBase * PaymentDiscountPct / 100 * LineAmount / GroupLineAmount;
        DiscountAmount := Round(Remainder, RoundingPrecision);
        Remainder -= DiscountAmount;
    end;

    procedure CalculatePrepaymentVATBase(Amount: Decimal; PaymentDiscountPct: Decimal; RoundingPrecision: Decimal): Decimal
    begin
        exit(Round(Amount * (1 - PaymentDiscountPct / 100), RoundingPrecision));
    end;

    procedure CalculatePrepaymentVATBase(ContextID: Guid; Amount: Decimal; PaymentDiscountPct: Decimal; RoundingPrecision: Decimal): Decimal
    begin
        if UseDocumentAllocation(ContextID) then
            exit(CalculatePrepaymentVATBase(Amount, PaymentDiscountPct, RoundingPrecision));
        exit(Amount);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Gen. Jnl.-Post Line", 'OnBeforeCalcPmtDiscPossible', '', false, false)]
    local procedure CopyDocumentDiscountToLedger(var GenJnlLine: Record "Gen. Journal Line"; var CVLedgEntryBuf: Record "CV Ledger Entry Buffer"; var IsHandled: Boolean; RoundingPrecision: Decimal)
    begin
        if IsHandled or not GenJnlLine."System-Created Entry" then
            exit;
        if not UseDocumentAllocation(GenJnlLine."Payment Discount Context ID") then
            exit;
        if GenJnlLine."Amount (LCY)" <> 0 then begin
            CVLedgEntryBuf."Original Pmt. Disc. Possible" := Round(GenJnlLine."Orig. Pmt. Disc. Possible", RoundingPrecision);
            CVLedgEntryBuf."Orig. Pmt. Disc. Possible(LCY)" := Round(GenJnlLine."Orig. Pmt. Disc. Possible(LCY)");
            CVLedgEntryBuf."Remaining Pmt. Disc. Possible" := CVLedgEntryBuf."Original Pmt. Disc. Possible";
        end;
        IsHandled := true;
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnUpdateVATAmountsOnAfterCalculateVATBaseAmount', '', false, false)]
    local procedure UpdateServiceVATBase(var ServiceLine: Record "Service Line"; var ServiceHeader: Record "Service Header"; var Currency: Record Currency; TotalAmount: Decimal; TotalVATBaseAmount: Decimal)
    begin
        if UseDocumentAllocation(ServiceHeader."Payment Discount Context ID") then
            ServiceLine."VAT Base Amount" := CalculateCumulativeVATBase(
                ServiceLine.Amount, TotalAmount, TotalVATBaseAmount, ServiceLine."VAT %", ServiceLine.GetVatBaseDiscountPct(ServiceHeader), Currency."Amount Rounding Precision");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnCalcVATAmountLinesOnBeforeVATAmountLineModifyShipping', '', false, false)]
    local procedure AddShippedServiceVATBase(var ServiceLine: Record "Service Line"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine."VAT Base (Lowered)" += ServiceLine."VAT Base Amount";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnCalcVATAmountLinesOnBeforeVATAmountLineModifyElseCase', '', false, false)]
    local procedure AddServiceVATBase(var ServiceLine: Record "Service Line"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine."VAT Base (Lowered)" += ServiceLine."VAT Base Amount";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnUpdateVATOnLinesOnAfterSetNewVATBaseAmountPriceInclVAT', '', false, false)]
    local procedure AllocateServiceVATBaseIncludingVAT(var ServiceLine: Record "Service Line"; var ServiceHeader: Record "Service Header"; var VATAmountLine: Record "VAT Amount Line"; var TempVATAmountLineRemainder: Record "VAT Amount Line" temporary; NewAmount: Decimal; var NewVATBaseAmount: Decimal)
    begin
        if UseDocumentAllocation(ServiceHeader."Payment Discount Context ID") then
            NewVATBaseAmount := CalculateVATBaseAllocation(
                VATAmountLine, ServiceLine.CalcLineAmount(), NewAmount, ServiceLine."VAT %", ServiceLine.GetVatBaseDiscountPct(ServiceHeader), TempVATAmountLineRemainder."VAT Base (Lowered)");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Line", 'OnUpdateVATOnLinesOnAfterSetNewVATBaseAmountPriceExclVAT', '', false, false)]
    local procedure AllocateServiceVATBaseExcludingVAT(var ServiceLine: Record "Service Line"; var ServiceHeader: Record "Service Header"; var VATAmountLine: Record "VAT Amount Line"; var TempVATAmountLineRemainder: Record "VAT Amount Line" temporary; NewAmount: Decimal; var NewVATBaseAmount: Decimal)
    begin
        if UseDocumentAllocation(ServiceHeader."Payment Discount Context ID") then
            NewVATBaseAmount := CalculateVATBaseAllocation(
                VATAmountLine, ServiceLine.CalcLineAmount(), NewAmount, ServiceLine."VAT %", ServiceLine.GetVatBaseDiscountPct(ServiceHeader), TempVATAmountLineRemainder."VAT Base (Lowered)");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Invoice Line", 'OnCalcVATAmountLinesOnBeforeInsertLine', '', false, false)]
    local procedure InitializeServiceInvoiceVATBase(ServInvHeader: Record "Service Invoice Header"; var TempVATAmountLine: Record "VAT Amount Line" temporary)
    begin
        if UseDocumentAllocation(ServInvHeader."Payment Discount Context ID") then
            TempVATAmountLine."VAT Base (Lowered)" := TempVATAmountLine."VAT Base" * (1 - ServInvHeader."Payment Discount %" / 100);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Invoice Line", 'OnAfterCopyToVATAmountLine', '', false, false)]
    local procedure CopyServiceInvoiceVATBase(ServiceInvoiceLine: Record "Service Invoice Line"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine."VAT Base (Lowered)" := ServiceInvoiceLine."VAT Base Amount";
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Cr.Memo Line", 'OnCalcVATAmountLinesOnBeforeInsertLine', '', false, false)]
    local procedure InitializeServiceCreditMemoVATBase(ServiceCrMemoHeader: Record "Service Cr.Memo Header"; var TempVATAmountLine: Record "VAT Amount Line" temporary)
    begin
        if UseDocumentAllocation(ServiceCrMemoHeader."Payment Discount Context ID") then
            TempVATAmountLine."VAT Base (Lowered)" := TempVATAmountLine."VAT Base" * (1 - ServiceCrMemoHeader."Payment Discount %" / 100);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Service Cr.Memo Line", 'OnAfterCopyToVATAmountLine', '', false, false)]
    local procedure CopyServiceCreditMemoVATBase(ServiceCrMemoLine: Record "Service Cr.Memo Line"; var VATAmountLine: Record "VAT Amount Line")
    begin
        VATAmountLine."VAT Base (Lowered)" := ServiceCrMemoLine."VAT Base Amount";
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Serv-Amounts Mgt.", 'OnDivideAmountOnBeforeTempVATAmountLineRemainderModify', '', false, false)]
    local procedure AllocateServicePaymentDiscount(var ServiceLine: Record "Service Line"; var TempVATAmountLine: Record "VAT Amount Line" temporary; var TempVATAmountLineRemainder: Record "VAT Amount Line" temporary; var ServiceHeader: Record "Service Header"; var Currency: Record Currency)
    begin
        if not UseDocumentAllocation(ServiceHeader."Payment Discount Context ID") then
            exit;
        ServiceLine."Pmt. Discount Amount" := AllocatePaymentDiscountAmount(
            TempVATAmountLine."VAT Base", ServiceLine.CalcLineAmount(), TempVATAmountLine.CalcLineAmount(),
            ServiceHeader."Payment Discount %", Currency."Amount Rounding Precision", TempVATAmountLineRemainder."Pmt. Discount Amount");
    end;

    [IntegrationEvent(false, false)]
    local procedure OnResolveLegacyDocumentAllocation(var UseAllocation: Boolean)
    begin
    end;
}
