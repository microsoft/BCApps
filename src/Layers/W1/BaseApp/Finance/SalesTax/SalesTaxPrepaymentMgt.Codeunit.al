// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;
using Microsoft.Finance.GeneralLedger.Journal;
using Microsoft.Finance.GeneralLedger.Setup;
using Microsoft.Finance.ReceivablesPayables;
using Microsoft.Finance.VAT.Calculation;
using Microsoft.Foundation.Enums;
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
using Microsoft.Sales.Document;
using Microsoft.Sales.History;

codeunit 10020 "Sales Tax Prepayment Mgt."
{
    Access = Internal;
    Permissions = tabledata "Sales Tax Prepayment Buffer" = rimd;

    var
        MissingAllocationErr: Label 'The recorded sales tax allocation for prepayment on order %1, line %2 is missing. Reverse the prepayment before changing the sales tax calculation mode.', Comment = '%1 = order number, %2 = order line number';
        InvalidPrepaymentErr: Label 'The prepayment amount on order %1, line %2 must be between zero and the net order line amount.', Comment = '%1 = order number, %2 = order line number';
        ChangedAllocationErr: Label 'The tax or posting setup on order %1, line %2 differs from its recorded prepayment. Restore the original setup and reverse the prepayment before changing it.', Comment = '%1 = order number, %2 = order line number';

    procedure CalculateSales(
        SalesHeader: Record "Sales Header"; var SalesLine: Record "Sales Line"; DocumentType: Option Invoice,"Credit Memo",Statistic;
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary)
    var
        SavedSalesLine: Record "Sales Line";
        TempSalesLine: Record "Sales Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TempRemainder: Record "Sales Tax Prepayment Buffer" temporary;
        TaxArea: Record "Tax Area";
        Currency: Record Currency;
        GenPostingSetup: Record "General Posting Setup";
        TaxCalculate: Codeunit "Sales Tax Calculate";
        Integration: Codeunit "Sales Tax Document Integration";
        Factor: Decimal;
        TaxAmount: Decimal;
    begin
        SavedSalesLine.Copy(SalesLine);
        TempAllocation.Reset();
        TempAllocation.DeleteAll();
        Currency.Initialize(SalesHeader."Currency Code");
        Factor := ExchangeFactor(SalesHeader."Currency Factor");
        SalesLine.Reset();
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        if SalesLine.FindSet() then
            repeat
                TempSalesLine := SalesLine;
                // Prepayments allocate monetary tax; quantity-based excise belongs to the goods invoice.
                TempSalesLine.Quantity := 0;
                TempSalesLine."Quantity (Base)" := 0;
                TempSalesLine.Insert();
            until SalesLine.Next() = 0;
        Integration.RemoveSalesPostingRoundingLines(SalesHeader, TempSalesLine);
        if DocumentType <> DocumentType::"Credit Memo" then begin
            TaxCalculate.CalculateSalesDocumentTax(SalesHeader, TempSalesLine, TempTaxLine, true, true);
            TaxArea.Get(SalesHeader."Tax Area Code");
            TempSalesLine.Reset();
            if TempSalesLine.FindSet() then
                repeat
                    if TempSalesLine."Prepmt. Line Amount" <> 0 then begin
                        GenPostingSetup.Get(TempSalesLine."Gen. Bus. Posting Group", TempSalesLine."Gen. Prod. Posting Group");
                        AllocateLine(
                            TempTaxLine, TempAllocation, TempRemainder, "Sales Tax Document Area"::Sales, SalesHeader."No.", TempSalesLine."Line No.",
                            TempSalesLine."Tax Area Code", TempSalesLine."Tax Group Code", false, TempSalesLine."Tax Liable",
                            TempSalesLine.Amount, TempSalesLine."Prepmt. Line Amount", TaxArea.GetDocumentTaxCountry(),
                            Factor, Currency."Amount Rounding Precision", GenPostingSetup.GetSalesPrepmtAccount(),
                            TempSalesLine."Dimension Set ID", TempSalesLine."Job No.");
                    end;
                until TempSalesLine.Next() = 0;
        end;
        AdjustForPostedAmounts(TempAllocation, "Sales Tax Document Area"::Sales, SalesHeader."No.", DocumentType);
        if SalesLine.FindSet() then
            repeat
                if HasPrepayment(SalesLine."Prepmt. Line Amount", SalesLine."Prepmt. Amt. Inv.", DocumentType) then
                    if TempSalesLine.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then begin
                        GenPostingSetup.Get(SalesLine."Gen. Bus. Posting Group", SalesLine."Gen. Prod. Posting Group");
                        CheckRecordedAllocation(
                            "Sales Tax Document Area"::Sales, SalesHeader."No.", SalesLine."Line No.", SalesLine."Prepmt. Amt. Inv.",
                            SalesLine."Tax Area Code", SalesLine."Tax Group Code", false, SalesLine."Dimension Set ID",
                            GenPostingSetup.GetSalesPrepmtAccount(), SalesLine."Job No.");
                        SalesLine.TestField("Prepmt. VAT Calc. Type", SalesLine."Prepmt. VAT Calc. Type"::"Sales Tax");
                        TaxAmount := GetLineTax(TempAllocation, SalesLine."Line No.", false, true);
                        SalesLine."Prepayment Amount" := PrepaymentAmount(
                            SalesLine."Prepmt. Line Amount", SalesLine."Prepmt. Amt. Inv.", SalesLine."Prepmt Amt Deducted", DocumentType);
                        SalesLine."Prepmt. VAT Base Amt." := SalesLine."Prepayment Amount";
                        SalesLine."Prepmt. Amt. Incl. VAT" := SalesLine."Prepayment Amount" + TaxAmount;
                        SalesLine."Prepayment VAT Difference" := 0;
                        SalesLine."Prepmt. Pmt. Discount Amount" :=
                            Round(SalesLine."Prepayment Amount" * SalesHeader."Payment Discount %" / 100, Currency."Amount Rounding Precision");
                        SalesLine.Modify();
                    end else begin
                        SalesLine."Prepayment Amount" := SalesLine.Amount;
                        SalesLine."Prepmt. VAT Base Amt." := SalesLine."VAT Base Amount";
                        SalesLine."Prepmt. Amt. Incl. VAT" := SalesLine."Amount Including VAT";
                        SalesLine.Modify();
                    end;
            until SalesLine.Next() = 0;
        SalesLine.Copy(SavedSalesLine);
        if SalesLine."Line No." <> 0 then
            SalesLine.Get(SavedSalesLine."Document Type", SavedSalesLine."Document No.", SavedSalesLine."Line No.");
    end;

    procedure CalculatePurchase(
        PurchaseHeader: Record "Purchase Header"; var PurchaseLine: Record "Purchase Line"; DocumentType: Option Invoice,"Credit Memo",Statistic;
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary)
    var
        SavedPurchaseLine: Record "Purchase Line";
        TempPurchaseLine: Record "Purchase Line" temporary;
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        TempRemainder: Record "Sales Tax Prepayment Buffer" temporary;
        TaxArea: Record "Tax Area";
        Currency: Record Currency;
        GenPostingSetup: Record "General Posting Setup";
        TaxCalculate: Codeunit "Sales Tax Calculate";
        Integration: Codeunit "Sales Tax Document Integration";
        Factor: Decimal;
        TaxAmount: Decimal;
    begin
        SavedPurchaseLine.Copy(PurchaseLine);
        TempAllocation.Reset();
        TempAllocation.DeleteAll();
        Currency.Initialize(PurchaseHeader."Currency Code");
        Factor := ExchangeFactor(PurchaseHeader."Currency Factor");
        PurchaseLine.Reset();
        PurchaseLine.SetRange("Document Type", PurchaseHeader."Document Type");
        PurchaseLine.SetRange("Document No.", PurchaseHeader."No.");
        if PurchaseLine.FindSet() then
            repeat
                TempPurchaseLine := PurchaseLine;
                TempPurchaseLine.Quantity := 0;
                TempPurchaseLine."Quantity (Base)" := 0;
                TempPurchaseLine.Insert();
            until PurchaseLine.Next() = 0;
        Integration.RemovePurchasePostingRoundingLines(PurchaseHeader, TempPurchaseLine);
        if DocumentType <> DocumentType::"Credit Memo" then begin
            TaxCalculate.CalculatePurchaseDocumentTax(PurchaseHeader, TempPurchaseLine, TempTaxLine, true, true);
            TaxArea.Get(PurchaseHeader."Tax Area Code");
            TempPurchaseLine.Reset();
            if TempPurchaseLine.FindSet() then
                repeat
                    if TempPurchaseLine."Prepmt. Line Amount" <> 0 then begin
                        GenPostingSetup.Get(TempPurchaseLine."Gen. Bus. Posting Group", TempPurchaseLine."Gen. Prod. Posting Group");
                        AllocateLine(
                            TempTaxLine, TempAllocation, TempRemainder, "Sales Tax Document Area"::Purchase, PurchaseHeader."No.", TempPurchaseLine."Line No.",
                            TempPurchaseLine."Tax Area Code", TempPurchaseLine."Tax Group Code", TempPurchaseLine."Use Tax", TempPurchaseLine."Tax Liable",
                            TempPurchaseLine.Amount, TempPurchaseLine."Prepmt. Line Amount", TaxArea.GetDocumentTaxCountry(),
                            Factor, Currency."Amount Rounding Precision", GenPostingSetup.GetPurchPrepmtAccount(),
                            TempPurchaseLine."Dimension Set ID", TempPurchaseLine."Job No.");
                    end;
                until TempPurchaseLine.Next() = 0;
        end;
        AdjustForPostedAmounts(TempAllocation, "Sales Tax Document Area"::Purchase, PurchaseHeader."No.", DocumentType);
        if PurchaseLine.FindSet() then
            repeat
                if HasPrepayment(PurchaseLine."Prepmt. Line Amount", PurchaseLine."Prepmt. Amt. Inv.", DocumentType) then
                    if TempPurchaseLine.Get(PurchaseLine."Document Type", PurchaseLine."Document No.", PurchaseLine."Line No.") then begin
                        GenPostingSetup.Get(PurchaseLine."Gen. Bus. Posting Group", PurchaseLine."Gen. Prod. Posting Group");
                        CheckRecordedAllocation(
                            "Sales Tax Document Area"::Purchase, PurchaseHeader."No.", PurchaseLine."Line No.", PurchaseLine."Prepmt. Amt. Inv.",
                            PurchaseLine."Tax Area Code", PurchaseLine."Tax Group Code", PurchaseLine."Use Tax", PurchaseLine."Dimension Set ID",
                            GenPostingSetup.GetPurchPrepmtAccount(), PurchaseLine."Job No.");
                        PurchaseLine.TestField("Prepmt. VAT Calc. Type", PurchaseLine."Prepmt. VAT Calc. Type"::"Sales Tax");
                        TaxAmount := GetLineTax(TempAllocation, PurchaseLine."Line No.", false, true);
                        PurchaseLine."Prepayment Amount" := PrepaymentAmount(
                            PurchaseLine."Prepmt. Line Amount", PurchaseLine."Prepmt. Amt. Inv.", PurchaseLine."Prepmt Amt Deducted", DocumentType);
                        PurchaseLine."Prepmt. VAT Base Amt." := PurchaseLine."Prepayment Amount";
                        PurchaseLine."Prepmt. Amt. Incl. VAT" := PurchaseLine."Prepayment Amount" + TaxAmount;
                        PurchaseLine."Prepayment VAT Difference" := 0;
                        PurchaseLine."Prepmt. Pmt. Discount Amount" :=
                            Round(PurchaseLine."Prepayment Amount" * PurchaseHeader."Payment Discount %" / 100, Currency."Amount Rounding Precision");
                        PurchaseLine.Modify();
                    end else begin
                        PurchaseLine."Prepayment Amount" := PurchaseLine.Amount;
                        PurchaseLine."Prepmt. VAT Base Amt." := PurchaseLine."VAT Base Amount";
                        PurchaseLine."Prepmt. Amt. Incl. VAT" := PurchaseLine."Amount Including VAT";
                        PurchaseLine.Modify();
                    end;
            until PurchaseLine.Next() = 0;
        PurchaseLine.Copy(SavedPurchaseLine);
        if PurchaseLine."Line No." <> 0 then
            PurchaseLine.Get(SavedPurchaseLine."Document Type", SavedPurchaseLine."Document No.", SavedPurchaseLine."Line No.");
    end;

    local procedure AllocateLine(
        var TempTaxLine: Record "Sales Tax Amount Line" temporary; var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        var TempRemainder: Record "Sales Tax Prepayment Buffer" temporary;
        DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; LineNo: Integer;
        TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; UseTax: Boolean; TaxLiable: Boolean;
        LineAmount: Decimal; PrepmtAmount: Decimal; TaxCountry: Enum "Sales Tax Country";
        Factor: Decimal; Precision: Decimal; AccountNo: Code[20]; DimensionSetID: Integer; JobNo: Code[20])
    var
        Share: Decimal;
    begin
        if (PrepmtAmount < 0) or (PrepmtAmount > LineAmount) then
            Error(InvalidPrepaymentErr, OrderNo, LineNo);
        if not TaxLiable or (TaxAreaCode = '') or (TaxGroupCode = '') then begin
            TempAllocation.Init();
            TempAllocation."Document Area" := DocumentArea;
            TempAllocation."Order No." := OrderNo;
            TempAllocation."Order Line No." := LineNo;
            TempAllocation.Insert();
            exit;
        end;
        if LineAmount = 0 then
            exit;
        TempTaxLine.Reset();
        TempTaxLine.SetRange("Tax Group Code", TaxGroupCode);
        TempTaxLine.SetRange("Use Tax", UseTax);
        TempTaxLine.SetRange(Positive, (DocumentArea = DocumentArea::Sales) and (LineAmount > 0));
        TempTaxLine.SetRange("Tax Type", TempTaxLine."Tax Type"::"Sales and Use Tax");
        if TaxCountry = TaxCountry::US then
            TempTaxLine.SetRange("Tax Area Code for Key", TaxAreaCode);
        if TempTaxLine.FindSet() then
            repeat
                if TempTaxLine."Tax Base Amount FCY" <> 0 then begin
                    Share := PrepmtAmount / TempTaxLine."Tax Base Amount FCY";
                    TempAllocation.Init();
                    TempAllocation."Document Area" := DocumentArea;
                    TempAllocation."Order No." := OrderNo;
                    TempAllocation."Order Line No." := LineNo;
                    TempAllocation."Tax Area Code" := TaxAreaCode;
                    TempAllocation."Tax Area Code for Key" := TempTaxLine."Tax Area Code for Key";
                    TempAllocation."Tax Jurisdiction Code" := TempTaxLine."Tax Jurisdiction Code";
                    TempAllocation."Tax Group Code" := TaxGroupCode;
                    TempAllocation."Expense/Capitalize" := TempTaxLine."Expense/Capitalize";
                    TempAllocation."Use Tax" := UseTax;
                    TempAllocation."Tax %" := TempTaxLine."Tax %";
                    TempAllocation."Tax Amount" := TempTaxLine."Tax Amount" * Share;
                    TempAllocation."Tax Amount FCY" := TempTaxLine."Tax Amount" * Factor * Share;
                    TempAllocation."Tax Base Amount" := TempTaxLine."Tax Base Amount" * Share;
                    TempAllocation."Tax Base Amount FCY" := TempTaxLine."Tax Base Amount FCY" * Share;
                    TempAllocation."G/L Account No." := AccountNo;
                    TempAllocation."Dimension Set ID" := DimensionSetID;
                    TempAllocation."Job No." := JobNo;
                    RoundAllocation(TempAllocation, TempRemainder, Precision);
                    TempAllocation.Insert();
                end;
            until TempTaxLine.Next() = 0;
    end;

    local procedure RoundAllocation(
        var Allocation: Record "Sales Tax Prepayment Buffer"; var TempRemainder: Record "Sales Tax Prepayment Buffer" temporary; Precision: Decimal)
    begin
        TempRemainder := Allocation;
        TempRemainder."Order Line No." := 0;
        if not TempRemainder.Find() then begin
            TempRemainder := Allocation;
            TempRemainder."Order Line No." := 0;
            TempRemainder."Tax Amount" := 0;
            TempRemainder."Tax Amount FCY" := 0;
            TempRemainder."Tax Base Amount" := 0;
            TempRemainder."Tax Base Amount FCY" := 0;
            TempRemainder.Insert();
        end;
        TempRemainder."Tax Amount" += Allocation."Tax Amount";
        TempRemainder."Tax Amount FCY" += Allocation."Tax Amount FCY";
        TempRemainder."Tax Base Amount" += Allocation."Tax Base Amount";
        TempRemainder."Tax Base Amount FCY" += Allocation."Tax Base Amount FCY";
        Allocation."Tax Amount" := Round(TempRemainder."Tax Amount");
        Allocation."Tax Amount FCY" := Round(TempRemainder."Tax Amount FCY", Precision);
        Allocation."Tax Base Amount" := Round(TempRemainder."Tax Base Amount");
        Allocation."Tax Base Amount FCY" := Round(TempRemainder."Tax Base Amount FCY", Precision);
        TempRemainder."Tax Amount" -= Allocation."Tax Amount";
        TempRemainder."Tax Amount FCY" -= Allocation."Tax Amount FCY";
        TempRemainder."Tax Base Amount" -= Allocation."Tax Base Amount";
        TempRemainder."Tax Base Amount FCY" -= Allocation."Tax Base Amount FCY";
        TempRemainder.Modify();
    end;

    local procedure CheckRecordedAllocation(
        DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; LineNo: Integer; InvoicedAmount: Decimal;
        TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; UseTax: Boolean; DimensionSetID: Integer; AccountNo: Code[20]; JobNo: Code[20])
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
    begin
        if InvoicedAmount = 0 then
            exit;
        Allocation.SetRange("Document Area", DocumentArea);
        Allocation.SetRange("Order No.", OrderNo);
        Allocation.SetRange("Order Line No.", LineNo);
        if not Allocation.FindSet() then
            Error(MissingAllocationErr, OrderNo, LineNo);
        repeat
            if Allocation."Tax Jurisdiction Code" <> '' then
                if (Allocation."Tax Area Code" <> TaxAreaCode) or (Allocation."Tax Group Code" <> TaxGroupCode) or
                   (Allocation."Use Tax" <> UseTax) or (Allocation."Dimension Set ID" <> DimensionSetID) or
                   (Allocation."G/L Account No." <> AccountNo) or (Allocation."Job No." <> JobNo)
                then
                    Error(ChangedAllocationErr, OrderNo, LineNo);
        until Allocation.Next() = 0;
    end;

    local procedure AdjustForPostedAmounts(
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; DocumentType: Option Invoice,"Credit Memo",Statistic)
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
    begin
        if DocumentType = DocumentType::Statistic then
            exit;
        Allocation.LockTable();
        Allocation.SetRange("Document Area", DocumentArea);
        Allocation.SetRange("Order No.", OrderNo);
        if Allocation.FindSet() then
            repeat
                TempAllocation := Allocation;
                if not TempAllocation.Get(
                    Allocation."Document Area", Allocation."Order No.", Allocation."Order Line No.",
                    Allocation."Tax Area Code for Key", Allocation."Tax Jurisdiction Code", Allocation."Tax Group Code",
                    Allocation."Expense/Capitalize", Allocation."Use Tax")
                then begin
                    TempAllocation := Allocation;
                    TempAllocation."Tax Amount" := 0;
                    TempAllocation."Tax Amount FCY" := 0;
                    TempAllocation."Tax Base Amount" := 0;
                    TempAllocation."Tax Base Amount FCY" := 0;
                    TempAllocation.Insert();
                end;
                // A credit reverses only the unconsumed allocation, never a new calculation at current rates.
                if DocumentType = DocumentType::"Credit Memo" then begin
                    TempAllocation."Tax Amount" := Allocation."Tax Amount" - Allocation."Deducted Tax Amount";
                    TempAllocation."Tax Amount FCY" := Allocation."Tax Amount FCY" - Allocation."Deducted Tax Amount FCY";
                    TempAllocation."Tax Base Amount" := Allocation."Tax Base Amount" - Allocation."Deducted Tax Base Amount";
                    TempAllocation."Tax Base Amount FCY" := Allocation."Tax Base Amount FCY" - Allocation."Deducted Tax Base Amount FCY";
                end else begin
                    TempAllocation."Tax Amount" -= Allocation."Tax Amount";
                    TempAllocation."Tax Amount FCY" -= Allocation."Tax Amount FCY";
                    TempAllocation."Tax Base Amount" -= Allocation."Tax Base Amount";
                    TempAllocation."Tax Base Amount FCY" -= Allocation."Tax Base Amount FCY";
                end;
                TempAllocation."Deducted Tax Amount" := 0;
                TempAllocation."Deducted Tax Amount FCY" := 0;
                TempAllocation."Deducted Tax Base Amount" := 0;
                TempAllocation."Deducted Tax Base Amount FCY" := 0;
                TempAllocation.Modify();
            until Allocation.Next() = 0;
    end;

    procedure Save(var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary; CreditMemo: Boolean; Deduction: Boolean)
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
        Sign: Integer;
    begin
        Sign := 1;
        if CreditMemo then
            Sign := -1;
        TempAllocation.Reset();
        if TempAllocation.FindSet() then
            repeat
                Allocation := TempAllocation;
                if not Allocation.Get(
                    TempAllocation."Document Area", TempAllocation."Order No.", TempAllocation."Order Line No.",
                    TempAllocation."Tax Area Code for Key", TempAllocation."Tax Jurisdiction Code", TempAllocation."Tax Group Code",
                    TempAllocation."Expense/Capitalize", TempAllocation."Use Tax")
                then begin
                    Allocation := TempAllocation;
                    Allocation."Tax Amount" := 0;
                    Allocation."Tax Amount FCY" := 0;
                    Allocation."Tax Base Amount" := 0;
                    Allocation."Tax Base Amount FCY" := 0;
                    Allocation.Insert();
                end;
                if Deduction then begin
                    Allocation."Deducted Tax Amount" += TempAllocation."Tax Amount";
                    Allocation."Deducted Tax Amount FCY" += TempAllocation."Tax Amount FCY";
                    Allocation."Deducted Tax Base Amount" += TempAllocation."Tax Base Amount";
                    Allocation."Deducted Tax Base Amount FCY" += TempAllocation."Tax Base Amount FCY";
                end else begin
                    Allocation."Tax Amount" += Sign * TempAllocation."Tax Amount";
                    Allocation."Tax Amount FCY" += Sign * TempAllocation."Tax Amount FCY";
                    Allocation."Tax Base Amount" += Sign * TempAllocation."Tax Base Amount";
                    Allocation."Tax Base Amount FCY" += Sign * TempAllocation."Tax Base Amount FCY";
                end;
                Allocation.Modify();
            until TempAllocation.Next() = 0;
    end;

    procedure RestoreDeduction(Delta: Record "Sales Tax Prepayment Buffer")
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
        SalesLine: Record "Sales Line";
        PurchaseLine: Record "Purchase Line";
        OrderLineExists: Boolean;
    begin
        if Delta."Document Area" = "Sales Tax Document Area"::Sales then
            OrderLineExists := SalesLine.Get(SalesLine."Document Type"::Order, Delta."Order No.", Delta."Order Line No.")
        else
            OrderLineExists := PurchaseLine.Get(PurchaseLine."Document Type"::Order, Delta."Order No.", Delta."Order Line No.");
        Allocation.LockTable();
        Allocation := Delta;
        if not Allocation.Get(
            Delta."Document Area", Delta."Order No.", Delta."Order Line No.",
            Delta."Tax Area Code for Key", Delta."Tax Jurisdiction Code", Delta."Tax Group Code",
            Delta."Expense/Capitalize", Delta."Use Tax")
        then begin
            if OrderLineExists then
                Error(MissingAllocationErr, Delta."Order No.", Delta."Order Line No.");
            Allocation.Insert();
            exit;
        end;
        if (Allocation."Tax Area Code" <> Delta."Tax Area Code") or
           (Allocation."Dimension Set ID" <> Delta."Dimension Set ID") or
           (Allocation."G/L Account No." <> Delta."G/L Account No.") or (Allocation."Job No." <> Delta."Job No.")
        then
            Error(ChangedAllocationErr, Delta."Order No.", Delta."Order Line No.");
        if OrderLineExists then begin
            if (Allocation."Deducted Tax Base Amount FCY" < Delta."Tax Base Amount FCY") or
               (Allocation."Deducted Tax Base Amount" < Delta."Tax Base Amount")
            then
                Error(MissingAllocationErr, Delta."Order No.", Delta."Order Line No.");
            Allocation."Deducted Tax Amount" -= Delta."Tax Amount";
            Allocation."Deducted Tax Amount FCY" -= Delta."Tax Amount FCY";
            Allocation."Deducted Tax Base Amount" -= Delta."Tax Base Amount";
            Allocation."Deducted Tax Base Amount FCY" -= Delta."Tax Base Amount FCY";
        end else begin
            Allocation."Tax Amount" += Delta."Tax Amount";
            Allocation."Tax Amount FCY" += Delta."Tax Amount FCY";
            Allocation."Tax Base Amount" += Delta."Tax Base Amount";
            Allocation."Tax Base Amount FCY" += Delta."Tax Base Amount FCY";
        end;
        Allocation.Modify();
    end;

    procedure ConsumeRecorded(var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary)
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
    begin
        Allocation.LockTable();
        TempAllocation.Reset();
        if TempAllocation.FindSet() then
            repeat
                Allocation := TempAllocation;
                if not Allocation.Get(
                    Allocation."Document Area", Allocation."Order No.", Allocation."Order Line No.",
                    Allocation."Tax Area Code for Key", Allocation."Tax Jurisdiction Code", Allocation."Tax Group Code",
                    Allocation."Expense/Capitalize", Allocation."Use Tax")
                then
                    Error(MissingAllocationErr, TempAllocation."Order No.", TempAllocation."Order Line No.");
                if (Allocation."Tax Base Amount FCY" - Allocation."Deducted Tax Base Amount FCY" < TempAllocation."Tax Base Amount FCY") or
                   (Allocation."Tax Base Amount" - Allocation."Deducted Tax Base Amount" < TempAllocation."Tax Base Amount") or
                   not HasRecordedAmount(Allocation."Tax Amount" - Allocation."Deducted Tax Amount", TempAllocation."Tax Amount") or
                   not HasRecordedAmount(Allocation."Tax Amount FCY" - Allocation."Deducted Tax Amount FCY", TempAllocation."Tax Amount FCY")
                then
                    Error(InvalidPrepaymentErr, TempAllocation."Order No.", TempAllocation."Order Line No.");
                if Allocation."Tax Base Amount FCY" - Allocation."Deducted Tax Base Amount FCY" = TempAllocation."Tax Base Amount FCY" then
                    if (Allocation."Tax Base Amount" - Allocation."Deducted Tax Base Amount" <> TempAllocation."Tax Base Amount") or
                       (Allocation."Tax Amount" - Allocation."Deducted Tax Amount" <> TempAllocation."Tax Amount") or
                       (Allocation."Tax Amount FCY" - Allocation."Deducted Tax Amount FCY" <> TempAllocation."Tax Amount FCY")
                    then
                        Error(ChangedAllocationErr, TempAllocation."Order No.", TempAllocation."Order Line No.");
            until TempAllocation.Next() = 0;
        Save(TempAllocation, false, true);
    end;

    local procedure HasRecordedAmount(Available: Decimal; Required: Decimal): Boolean
    begin
        if Required > 0 then
            exit(Available >= Required);
        if Required < 0 then
            exit(Available <= Required);
        exit(true);
    end;

    procedure GetLineTax(var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary; LineNo: Integer; Expense: Boolean; FCY: Boolean) Amount: Decimal
    begin
        TempAllocation.Reset();
        TempAllocation.SetRange("Order Line No.", LineNo);
        if TempAllocation.FindSet() then
            repeat
                if (Expense and (TempAllocation."Expense/Capitalize" or TempAllocation."Use Tax")) or
                   (not Expense and not TempAllocation."Use Tax")
                then
                    if FCY then
                        Amount += TempAllocation."Tax Amount FCY"
                    else
                        Amount += TempAllocation."Tax Amount";
            until TempAllocation.Next() = 0;
        TempAllocation.Reset();
    end;

    procedure GetRecordedTax(
        DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; LineNo: Integer; Remaining: Boolean; FCY: Boolean) Amount: Decimal
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
    begin
        Allocation.SetRange("Document Area", DocumentArea);
        Allocation.SetRange("Order No.", OrderNo);
        Allocation.SetRange("Order Line No.", LineNo);
        Allocation.SetRange("Use Tax", false);
        if Allocation.FindSet() then
            repeat
                if FCY then begin
                    Amount += Allocation."Tax Amount FCY";
                    if Remaining then
                        Amount -= Allocation."Deducted Tax Amount FCY";
                end else begin
                    Amount += Allocation."Tax Amount";
                    if Remaining then
                        Amount -= Allocation."Deducted Tax Amount";
                end;
            until Allocation.Next() = 0;
    end;

    procedure GetBufferExpense(var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary; PrepmtBuffer: Record "Prepayment Inv. Line Buffer"; FCY: Boolean) Amount: Decimal
    begin
        TempAllocation.Reset();
        TempAllocation.SetRange("G/L Account No.", PrepmtBuffer."G/L Account No.");
        TempAllocation.SetRange("Dimension Set ID", PrepmtBuffer."Dimension Set ID");
        TempAllocation.SetRange("Job No.", PrepmtBuffer."Job No.");
        TempAllocation.SetRange("Tax Area Code", PrepmtBuffer."Tax Area Code");
        TempAllocation.SetRange("Tax Group Code", PrepmtBuffer."Tax Group Code");
        if PrepmtBuffer."Line No." <> 0 then
            TempAllocation.SetRange("Order Line No.", PrepmtBuffer."Line No.");
        if TempAllocation.FindSet() then
            repeat
                if TempAllocation."Expense/Capitalize" or TempAllocation."Use Tax" then
                    if FCY then
                        Amount += TempAllocation."Tax Amount FCY"
                    else
                        Amount += TempAllocation."Tax Amount";
            until TempAllocation.Next() = 0;
        TempAllocation.Reset();
    end;

    procedure CopyTaxLines(
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary;
        var TempTaxLine: Record "Sales Tax Amount Line" temporary; Sign: Integer)
    var
        TaxLine: Record "Sales Tax Amount Line";
    begin
        TempAllocation.Reset();
        if TempAllocation.FindSet() then
            repeat
                if TempAllocation."Tax Jurisdiction Code" <> '' then begin
                    TaxLine.Init();
                    TaxLine."Tax Area Code" := TempAllocation."Tax Area Code";
                    TaxLine."Tax Area Code for Key" := TempAllocation."Tax Area Code for Key";
                    TaxLine."Tax Jurisdiction Code" := TempAllocation."Tax Jurisdiction Code";
                    TaxLine."Tax Group Code" := TempAllocation."Tax Group Code";
                    TaxLine."Tax %" := TempAllocation."Tax %";
                    TaxLine."Expense/Capitalize" := TempAllocation."Expense/Capitalize";
                    TaxLine."Use Tax" := TempAllocation."Use Tax";
                    TaxLine.Positive := Sign > 0;
                    if TempAllocation."Document Area" = "Sales Tax Document Area"::Purchase then
                        TaxLine.Positive := Sign < 0;
                    TaxLine."Tax Liable" := true;
                    TaxLine."Tax Amount" := Sign * TempAllocation."Tax Amount";
                    TaxLine."Tax Amount FCY" := Sign * TempAllocation."Tax Amount FCY";
                    TaxLine."Tax Base Amount" := Sign * TempAllocation."Tax Base Amount";
                    TaxLine."Tax Base Amount FCY" := Sign * TempAllocation."Tax Base Amount FCY";
                    TaxLine."Tax Amounts Specified" := true;
                    TempTaxLine.InsertRecordedTaxLine(TaxLine);
                end;
            until TempAllocation.Next() = 0;
        TempTaxLine.Reset();
    end;

    procedure PrepareJournalLine(var GenJnlLine: Record "Gen. Journal Line")
    begin
        GenJnlLine."Tax Liable" := false;
        GenJnlLine."Tax Group Code" := '';
        GenJnlLine.Quantity := 0;
        GenJnlLine."VAT Amount" := 0;
        GenJnlLine."VAT Amount (LCY)" := 0;
        GenJnlLine."Source Curr. VAT Amount" := 0;
        GenJnlLine."VAT Base Amount" := 0;
        GenJnlLine."VAT Base Amount (LCY)" := 0;
        GenJnlLine."Source Curr. VAT Base Amount" := 0;
        GenJnlLine."VAT Difference" := 0;
    end;

    procedure AddVATAmountLine(
        var VATAmountLine: Record "VAT Amount Line"; VATIdentifier: Code[20]; TaxGroupCode: Code[20];
        Amount: Decimal; AmountIncludingTax: Decimal; TaxCalculationType: Enum "Tax Calculation Type")
    begin
        VATAmountLine.Reset();
        VATAmountLine.SetRange("VAT Identifier", VATIdentifier);
        VATAmountLine.SetRange("VAT Calculation Type", TaxCalculationType);
        VATAmountLine.SetRange("Tax Group Code", TaxGroupCode);
        VATAmountLine.SetRange("Use Tax", false);
        VATAmountLine.SetRange(Positive, Amount >= 0);
        if not VATAmountLine.FindFirst() then begin
            VATAmountLine.Init();
            VATAmountLine."VAT Identifier" := VATIdentifier;
            VATAmountLine."VAT Calculation Type" := TaxCalculationType;
            VATAmountLine."Tax Group Code" := TaxGroupCode;
            VATAmountLine.Positive := Amount >= 0;
            VATAmountLine.Modified := true;
            VATAmountLine."Includes Prepayment" := true;
            VATAmountLine.Insert();
        end;
        VATAmountLine."Line Amount" += Amount;
        VATAmountLine."VAT Base" += Amount;
        VATAmountLine."VAT Amount" += AmountIncludingTax - Amount;
        VATAmountLine."Amount Including VAT" += AmountIncludingTax;
        VATAmountLine.Modify();
        VATAmountLine.Reset();
    end;

    procedure GetDeduction(
        DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; LineNo: Integer;
        AmountToDeduct: Decimal; RemainingPrepayment: Decimal; Precision: Decimal;
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary)
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
        Share: Decimal;
    begin
        if AmountToDeduct = 0 then
            exit;
        if (RemainingPrepayment <= 0) or (AmountToDeduct > RemainingPrepayment) then
            Error(InvalidPrepaymentErr, OrderNo, LineNo);
        Share := AmountToDeduct / RemainingPrepayment;
        Allocation.SetRange("Document Area", DocumentArea);
        Allocation.SetRange("Order No.", OrderNo);
        Allocation.SetRange("Order Line No.", LineNo);
        if not Allocation.FindSet() then
            Error(MissingAllocationErr, OrderNo, LineNo);
        repeat
            TempAllocation := Allocation;
            TempAllocation."Tax Amount" := Round((Allocation."Tax Amount" - Allocation."Deducted Tax Amount") * Share);
            TempAllocation."Tax Amount FCY" := Round((Allocation."Tax Amount FCY" - Allocation."Deducted Tax Amount FCY") * Share, Precision);
            TempAllocation."Tax Base Amount" := Round((Allocation."Tax Base Amount" - Allocation."Deducted Tax Base Amount") * Share);
            TempAllocation."Tax Base Amount FCY" := Round((Allocation."Tax Base Amount FCY" - Allocation."Deducted Tax Base Amount FCY") * Share, Precision);
            TempAllocation."Deducted Tax Amount" := 0;
            TempAllocation."Deducted Tax Amount FCY" := 0;
            TempAllocation."Deducted Tax Base Amount" := 0;
            TempAllocation."Deducted Tax Base Amount FCY" := 0;
            TempAllocation.Insert();
        until Allocation.Next() = 0;
    end;

    procedure ApplySalesDeductions(
        SalesHeader: Record "Sales Header"; var TempSourceLine: Record "Sales Line" temporary;
        var TempPreviewLine: Record "Sales Line" temporary; var TempTaxLine: Record "Sales Tax Amount Line" temporary;
        Persist: Boolean)
    var
        TempDeduction: Record "Sales Tax Prepayment Buffer" temporary;
        TempAllDeductions: Record "Sales Tax Prepayment Buffer" temporary;
        TempScope: Record "Sales Tax Prepayment Buffer" temporary;
        TempSyntheticLine: Record "Sales Line" temporary;
        SavedSourceLine: Record "Sales Line";
        ShipmentLine: Record "Sales Shipment Line";
        Currency: Record Currency;
        GenPostingSetup: Record "General Posting Setup";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
        TaxAmount: Decimal;
        OrderNo: Code[20];
        OrderLineNo: Integer;
    begin
        if CorrectionTax.ApplyReplacementSales(SalesHeader, TempPreviewLine, TempTaxLine, Persist) then
            exit;
        Currency.Initialize(SalesHeader."Currency Code");
        SavedSourceLine.Copy(TempSourceLine);
        TempSourceLine.Reset();
        TempSourceLine.SetRange("Prepayment Line", false);
        TempSourceLine.SetFilter("Prepmt Amt to Deduct", '<>%1', 0);
        TempSourceLine.SetFilter("Qty. to Invoice", '<>%1', 0);
        if TempSourceLine.FindSet() then
            repeat
                OrderNo := SalesHeader."No.";
                OrderLineNo := TempSourceLine."Line No.";
                if SalesHeader."Document Type" = SalesHeader."Document Type"::Invoice then begin
                    ShipmentLine.Get(TempSourceLine."Shipment No.", TempSourceLine."Shipment Line No.");
                    OrderNo := ShipmentLine."Order No.";
                    OrderLineNo := ShipmentLine."Order Line No.";
                end;
                GenPostingSetup.Get(TempSourceLine."Gen. Bus. Posting Group", TempSourceLine."Gen. Prod. Posting Group");
                AddDeductionScope(
                    TempScope, "Sales Tax Document Area"::Sales, OrderNo, OrderLineNo,
                    TempSourceLine."Prepmt Amt to Deduct", TempSourceLine."Prepmt. Amt. Inv." - TempSourceLine."Prepmt Amt Deducted",
                    TempSourceLine."Prepmt. Amount Inv. (LCY)", GenPostingSetup.GetSalesPrepmtAccount(), TempSourceLine."Dimension Set ID");
                if not Persist then begin
                    FindSalesDeductionLine(TempPreviewLine, TempSourceLine, GenPostingSetup.GetSalesPrepmtAccount(), TempSyntheticLine);
                    TempPreviewLine.Modify();
                end;
            until TempSourceLine.Next() = 0;
        if TempScope.FindSet() then
            repeat
                TempDeduction.Reset();
                TempDeduction.DeleteAll();
                GetDeduction(
                    TempScope."Document Area", TempScope."Order No.", TempScope."Order Line No.",
                    TempScope."Tax Base Amount FCY", TempScope."Tax Base Amount", Currency."Amount Rounding Precision", TempDeduction);
                AccumulateAllocations(TempDeduction, TempAllDeductions);
                if not Persist then begin
                    TaxAmount := GetLineTax(TempDeduction, TempScope."Order Line No.", false, true);
                    AllocateSalesDeductionTax(
                        TempPreviewLine, TempScope."G/L Account No.", TempScope."Dimension Set ID",
                        TaxAmount, Currency."Amount Rounding Precision");
                end;
            until TempScope.Next() = 0;
        TempSourceLine.Copy(SavedSourceLine);
        TempPreviewLine.Reset();
        if Persist then begin
            CorrectionTax.CaptureConsumption(
                "Sales Tax Document Area"::Sales, SalesHeader."Document Type".AsInteger(), SalesHeader."No.", TempAllDeductions, TempScope);
            Save(TempAllDeductions, false, true);
        end
        else
            CopyTaxLines(TempAllDeductions, TempTaxLine, -1);
    end;

    procedure ApplyPurchaseDeductions(
        PurchaseHeader: Record "Purchase Header"; var TempSourceLine: Record "Purchase Line" temporary;
        var TempPreviewLine: Record "Purchase Line" temporary; var TempTaxLine: Record "Sales Tax Amount Line" temporary;
        Persist: Boolean)
    var
        TempDeduction: Record "Sales Tax Prepayment Buffer" temporary;
        TempAllDeductions: Record "Sales Tax Prepayment Buffer" temporary;
        TempScope: Record "Sales Tax Prepayment Buffer" temporary;
        TempSyntheticLine: Record "Purchase Line" temporary;
        SavedSourceLine: Record "Purchase Line";
        ReceiptLine: Record "Purch. Rcpt. Line";
        Currency: Record Currency;
        GenPostingSetup: Record "General Posting Setup";
        CorrectionTax: Codeunit "Sales Tax Correction Mgt.";
        TaxAmount: Decimal;
        Expense: Decimal;
        OrderNo: Code[20];
        OrderLineNo: Integer;
    begin
        if CorrectionTax.ApplyReplacementPurchase(PurchaseHeader, TempPreviewLine, TempTaxLine, Persist) then
            exit;
        Currency.Initialize(PurchaseHeader."Currency Code");
        SavedSourceLine.Copy(TempSourceLine);
        TempSourceLine.Reset();
        TempSourceLine.SetRange("Prepayment Line", false);
        TempSourceLine.SetFilter("Prepmt Amt to Deduct", '<>%1', 0);
        TempSourceLine.SetFilter("Qty. to Invoice", '<>%1', 0);
        if TempSourceLine.FindSet() then
            repeat
                OrderNo := PurchaseHeader."No.";
                OrderLineNo := TempSourceLine."Line No.";
                if PurchaseHeader."Document Type" = PurchaseHeader."Document Type"::Invoice then begin
                    ReceiptLine.Get(TempSourceLine."Receipt No.", TempSourceLine."Receipt Line No.");
                    OrderNo := ReceiptLine."Order No.";
                    OrderLineNo := ReceiptLine."Order Line No.";
                end;
                GenPostingSetup.Get(TempSourceLine."Gen. Bus. Posting Group", TempSourceLine."Gen. Prod. Posting Group");
                AddDeductionScope(
                    TempScope, "Sales Tax Document Area"::Purchase, OrderNo, OrderLineNo,
                    TempSourceLine."Prepmt Amt to Deduct", TempSourceLine."Prepmt. Amt. Inv." - TempSourceLine."Prepmt Amt Deducted",
                    TempSourceLine."Prepmt. Amount Inv. (LCY)", GenPostingSetup.GetPurchPrepmtAccount(), TempSourceLine."Dimension Set ID");
                if not Persist then begin
                    FindPurchaseDeductionLine(TempPreviewLine, TempSourceLine, GenPostingSetup.GetPurchPrepmtAccount(), TempSyntheticLine);
                    TempPreviewLine.Modify();
                end;
            until TempSourceLine.Next() = 0;
        if TempScope.FindSet() then
            repeat
                TempDeduction.Reset();
                TempDeduction.DeleteAll();
                GetDeduction(
                    TempScope."Document Area", TempScope."Order No.", TempScope."Order Line No.",
                    TempScope."Tax Base Amount FCY", TempScope."Tax Base Amount", Currency."Amount Rounding Precision", TempDeduction);
                AccumulateAllocations(TempDeduction, TempAllDeductions);
                if not Persist then begin
                    TaxAmount := GetLineTax(TempDeduction, TempScope."Order Line No.", false, true);
                    Expense := GetLineTax(TempDeduction, TempScope."Order Line No.", true, true);
                    AllocatePurchaseDeductionTax(
                        TempPreviewLine, TempScope."G/L Account No.", TempScope."Dimension Set ID",
                        TaxAmount, Expense, Currency."Amount Rounding Precision");
                end;
            until TempScope.Next() = 0;
        TempSourceLine.Copy(SavedSourceLine);
        TempPreviewLine.Reset();
        if Persist then begin
            CorrectionTax.CaptureConsumption(
                "Sales Tax Document Area"::Purchase, PurchaseHeader."Document Type".AsInteger(), PurchaseHeader."No.", TempAllDeductions, TempScope);
            Save(TempAllDeductions, false, true);
        end
        else
            CopyTaxLines(TempAllDeductions, TempTaxLine, -1);
    end;

    local procedure AllocateSalesDeductionTax(
        var TempLine: Record "Sales Line" temporary; AccountNo: Code[20]; DimensionSetID: Integer; TaxAmount: Decimal; Precision: Decimal)
    var
        TotalAmount: Decimal;
        Remainder: Decimal;
        LineTax: Decimal;
    begin
        TempLine.Reset();
        TempLine.SetRange("Prepayment Line", true);
        TempLine.SetRange("No.", AccountNo);
        TempLine.SetRange("Dimension Set ID", DimensionSetID);
        TempLine.CalcSums(Amount);
        TempLine.TestField(Amount);
        TotalAmount := TempLine.Amount;
        TempLine.FindSet();
        repeat
            Remainder += TaxAmount * TempLine.Amount / TotalAmount;
            LineTax := Round(Remainder, Precision);
            Remainder -= LineTax;
            TempLine."Amount Including VAT" -= LineTax;
            TempLine.Modify();
        until TempLine.Next() = 0;
    end;

    local procedure AllocatePurchaseDeductionTax(
        var TempLine: Record "Purchase Line" temporary; AccountNo: Code[20]; DimensionSetID: Integer;
        TaxAmount: Decimal; Expense: Decimal; Precision: Decimal)
    var
        TotalAmount: Decimal;
        TaxRemainder: Decimal;
        ExpenseRemainder: Decimal;
        LineTax: Decimal;
        LineExpense: Decimal;
    begin
        TempLine.Reset();
        TempLine.SetRange("Prepayment Line", true);
        TempLine.SetRange("No.", AccountNo);
        TempLine.SetRange("Dimension Set ID", DimensionSetID);
        TempLine.CalcSums(Amount);
        TempLine.TestField(Amount);
        TotalAmount := TempLine.Amount;
        TempLine.FindSet();
        repeat
            TaxRemainder += TaxAmount * TempLine.Amount / TotalAmount;
            ExpenseRemainder += Expense * TempLine.Amount / TotalAmount;
            LineTax := Round(TaxRemainder, Precision);
            LineExpense := Round(ExpenseRemainder, Precision);
            TaxRemainder -= LineTax;
            ExpenseRemainder -= LineExpense;
            TempLine."Amount Including VAT" -= LineTax;
            TempLine."Tax To Be Expensed" -= LineExpense;
            TempLine.Modify();
        until TempLine.Next() = 0;
    end;

    local procedure AddDeductionScope(
        var TempScope: Record "Sales Tax Prepayment Buffer" temporary;
        DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; LineNo: Integer;
        AmountToDeduct: Decimal; RemainingPrepayment: Decimal; RemainingPrepaymentLCY: Decimal; AccountNo: Code[20]; DimensionSetID: Integer)
    begin
        TempScope.Init();
        TempScope."Document Area" := DocumentArea;
        TempScope."Order No." := OrderNo;
        TempScope."Order Line No." := LineNo;
        if not TempScope.Find() then begin
            TempScope."Tax Base Amount" := RemainingPrepayment;
            TempScope."Deducted Tax Base Amount" := RemainingPrepaymentLCY;
            TempScope."G/L Account No." := AccountNo;
            TempScope."Dimension Set ID" := DimensionSetID;
            TempScope.Insert();
        end;
        TempScope."Tax Base Amount FCY" += AmountToDeduct;
        TempScope.Modify();
    end;

    local procedure AccumulateAllocations(
        var TempAllocation: Record "Sales Tax Prepayment Buffer" temporary; var TempTotal: Record "Sales Tax Prepayment Buffer" temporary)
    begin
        TempAllocation.Reset();
        if TempAllocation.FindSet() then
            repeat
                TempTotal := TempAllocation;
                if TempTotal.Find() then begin
                    TempTotal."Tax Amount" += TempAllocation."Tax Amount";
                    TempTotal."Tax Amount FCY" += TempAllocation."Tax Amount FCY";
                    TempTotal."Tax Base Amount" += TempAllocation."Tax Base Amount";
                    TempTotal."Tax Base Amount FCY" += TempAllocation."Tax Base Amount FCY";
                    TempTotal.Modify();
                end else
                    TempTotal.Insert();
            until TempAllocation.Next() = 0;
    end;

    local procedure FindSalesDeductionLine(
        var TempPreviewLine: Record "Sales Line" temporary; SourceLine: Record "Sales Line"; AccountNo: Code[20];
        var TempSyntheticLine: Record "Sales Line" temporary)
    var
        LineNo: Integer;
    begin
        TempPreviewLine.Reset();
        if TempPreviewLine.FindLast() then
            LineNo := TempPreviewLine."Line No.";
        TempPreviewLine.SetRange("Prepayment Line", true);
        TempPreviewLine.SetRange("No.", AccountNo);
        TempPreviewLine.SetRange("Dimension Set ID", SourceLine."Dimension Set ID");
        if TempPreviewLine.FindFirst() then begin
            if TempSyntheticLine.Get(TempPreviewLine."Document Type", TempPreviewLine."Document No.", TempPreviewLine."Line No.") then begin
                TempPreviewLine."Line Amount" -= SourceLine."Prepmt Amt to Deduct";
                TempPreviewLine.Amount -= SourceLine."Prepmt Amt to Deduct";
                TempPreviewLine."VAT Base Amount" -= SourceLine."Prepmt Amt to Deduct";
                TempPreviewLine."Amount Including VAT" -= SourceLine."Prepmt Amt to Deduct";
            end;
            exit;
        end;
        TempPreviewLine := SourceLine;
        TempPreviewLine."Line No." := LineNo + 10000;
        TempPreviewLine.Type := TempPreviewLine.Type::"G/L Account";
        TempPreviewLine."No." := AccountNo;
        TempPreviewLine."Prepayment Line" := true;
        TempPreviewLine.Quantity := -1;
        TempPreviewLine."Qty. to Invoice" := -1;
        TempPreviewLine."Quantity (Base)" := -1;
        TempPreviewLine."Line Amount" := -SourceLine."Prepmt Amt to Deduct";
        TempPreviewLine.Amount := TempPreviewLine."Line Amount";
        TempPreviewLine."Amount Including VAT" := TempPreviewLine.Amount;
        TempPreviewLine."VAT Base Amount" := TempPreviewLine.Amount;
        TempPreviewLine."Inv. Discount Amount" := 0;
        TempPreviewLine."VAT %" := 0;
        TempPreviewLine.Insert();
        TempSyntheticLine := TempPreviewLine;
        TempSyntheticLine.Insert();
    end;

    local procedure FindPurchaseDeductionLine(
        var TempPreviewLine: Record "Purchase Line" temporary; SourceLine: Record "Purchase Line"; AccountNo: Code[20];
        var TempSyntheticLine: Record "Purchase Line" temporary)
    var
        LineNo: Integer;
    begin
        TempPreviewLine.Reset();
        if TempPreviewLine.FindLast() then
            LineNo := TempPreviewLine."Line No.";
        TempPreviewLine.SetRange("Prepayment Line", true);
        TempPreviewLine.SetRange("No.", AccountNo);
        TempPreviewLine.SetRange("Dimension Set ID", SourceLine."Dimension Set ID");
        if TempPreviewLine.FindFirst() then begin
            if TempSyntheticLine.Get(TempPreviewLine."Document Type", TempPreviewLine."Document No.", TempPreviewLine."Line No.") then begin
                TempPreviewLine."Line Amount" -= SourceLine."Prepmt Amt to Deduct";
                TempPreviewLine.Amount -= SourceLine."Prepmt Amt to Deduct";
                TempPreviewLine."VAT Base Amount" -= SourceLine."Prepmt Amt to Deduct";
                TempPreviewLine."Amount Including VAT" -= SourceLine."Prepmt Amt to Deduct";
            end;
            exit;
        end;
        TempPreviewLine := SourceLine;
        TempPreviewLine."Line No." := LineNo + 10000;
        TempPreviewLine.Type := TempPreviewLine.Type::"G/L Account";
        TempPreviewLine."No." := AccountNo;
        TempPreviewLine."Prepayment Line" := true;
        TempPreviewLine.Quantity := -1;
        TempPreviewLine."Qty. to Invoice" := -1;
        TempPreviewLine."Quantity (Base)" := -1;
        TempPreviewLine."Line Amount" := -SourceLine."Prepmt Amt to Deduct";
        TempPreviewLine.Amount := TempPreviewLine."Line Amount";
        TempPreviewLine."Amount Including VAT" := TempPreviewLine.Amount;
        TempPreviewLine."VAT Base Amount" := TempPreviewLine.Amount;
        TempPreviewLine."Inv. Discount Amount" := 0;
        TempPreviewLine."VAT %" := 0;
        TempPreviewLine."Tax To Be Expensed" := 0;
        TempPreviewLine.Insert();
        TempSyntheticLine := TempPreviewLine;
        TempSyntheticLine.Insert();
    end;

    local procedure HasPrepayment(PrepmtAmount: Decimal; InvoicedAmount: Decimal; DocumentType: Option Invoice,"Credit Memo",Statistic): Boolean
    begin
        if DocumentType = DocumentType::"Credit Memo" then
            exit(InvoicedAmount <> 0);
        exit(PrepmtAmount <> 0);
    end;

    local procedure PrepaymentAmount(PrepmtAmount: Decimal; InvoicedAmount: Decimal; DeductedAmount: Decimal; DocumentType: Option Invoice,"Credit Memo",Statistic): Decimal
    begin
        case DocumentType of
            DocumentType::Invoice:
                exit(PrepmtAmount - InvoicedAmount);
            DocumentType::"Credit Memo":
                exit(InvoicedAmount - DeductedAmount);
            else
                exit(PrepmtAmount);
        end;
    end;

    local procedure ExchangeFactor(Factor: Decimal): Decimal
    begin
        if Factor = 0 then
            exit(1);
        exit(Factor);
    end;

    [EventSubscriber(ObjectType::Table, Database::"Sales Line", 'OnAfterDeleteEvent', '', false, false)]
    local procedure DeleteSalesAllocation(var Rec: Record "Sales Line")
    begin
        if not Rec.IsTemporary() and (Rec."Document Type" = Rec."Document Type"::Order) then
            DeleteAllocation("Sales Tax Document Area"::Sales, Rec."Document No.", Rec."Line No.");
    end;

    [EventSubscriber(ObjectType::Table, Database::"Purchase Line", 'OnAfterDeleteEvent', '', false, false)]
    local procedure DeletePurchaseAllocation(var Rec: Record "Purchase Line")
    begin
        if not Rec.IsTemporary() and (Rec."Document Type" = Rec."Document Type"::Order) then
            DeleteAllocation("Sales Tax Document Area"::Purchase, Rec."Document No.", Rec."Line No.");
    end;

    local procedure DeleteAllocation(DocumentArea: Enum "Sales Tax Document Area"; OrderNo: Code[20]; LineNo: Integer)
    var
        Allocation: Record "Sales Tax Prepayment Buffer";
    begin
        Allocation.SetRange("Document Area", DocumentArea);
        Allocation.SetRange("Order No.", OrderNo);
        Allocation.SetRange("Order Line No.", LineNo);
        Allocation.DeleteAll();
    end;
}
