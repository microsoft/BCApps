// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Purchases.Document;
using Microsoft.Sales.Document;

codeunit 412 "Sales Tax Document Integration"
{
    Access = Internal;
    Permissions = TableData "Sales Line" = rim,
                  TableData "Purchase Line" = rim;

    var
        SalesTaxDocumentCalculate: Codeunit "Sales Tax Document Calculate";

    procedure AccumulateSalesLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal; TaxArea: Record "Tax Area";
        var TaxAreaLine: Record "Tax Area Line"; var TaxDetail: Record "Tax Detail"; var TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TotalPositive: Boolean;
        SalesLinePositive: Boolean;
    begin
        SalesLine.TestField("Tax Group Code");
        TempSalesTaxAmountLine.Reset();
        case TaxCountry of
            TaxCountry::US:
                // Area Code
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", SalesLine."Tax Area Code");
                    TempSalesTaxAmountLine."Tax Area Code for Key" := SalesLine."Tax Area Code";
                end;
            TaxCountry::CA:
                // Jurisdictions
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", '');
                    TempSalesTaxAmountLine."Tax Area Code for Key" := '';
                end;
        end;
        TempSalesTaxAmountLine.SetRange("Tax Group Code", SalesLine."Tax Group Code");
        DocumentLineEvents.SalesTaxFiltersSet(TempSalesTaxAmountLine);

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", SalesLine."Tax Area Code");

        TotalPositive := SalesHeader.Amount > 0;
        SalesLinePositive := SalesLine."Line Amount" > 0;
        TaxDetail.SetRange("Tax Group Code", SalesLine."Tax Group Code");
        TaxDetail.SetFilter("Effective Date", '<=%1', SalesHeader."Posting Date");

        if TaxAreaLine.FindSet() then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";

                TempSalesTaxAmountLine.SetRange(Positive, SalesLinePositive);
                TempSalesTaxAmountLine.Positive := SalesLinePositive;
                TaxDetail.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                if (TotalPositive <> SalesLinePositive) and (SalesHeader.Amount <> 0) then
                    if TaxDetail.FindLast() then
                        if TaxDetail."Maximum Amount/Qty." <> 0 then begin
                            TempSalesTaxAmountLine.SetRange(Positive, TotalPositive);
                            TempSalesTaxAmountLine.Positive := TotalPositive;
                        end;

                DocumentLineEvents.SalesTaxJurisdictionSet(TempSalesTaxAmountLine, SalesLine, TaxAreaLine);
                if not TempSalesTaxAmountLine.FindFirst() then begin
                    TempSalesTaxAmountLine.Init();
                    TempSalesTaxAmountLine."Tax Group Code" := SalesLine."Tax Group Code";
                    TempSalesTaxAmountLine."Tax Area Code" := SalesLine."Tax Area Code";
                    TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                    if TaxCountry = TaxCountry::US then begin
                        TempSalesTaxAmountLine."Round Tax" := TaxArea."Round Tax";
                        TaxJurisdiction.Get(TempSalesTaxAmountLine."Tax Jurisdiction Code");
                        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := (TempSalesTaxAmountLine."Tax Jurisdiction Code" = TaxJurisdiction."Report-to Jurisdiction");
                    end;
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, SalesLine."Line Amount" - SalesLine."Inv. Discount Amount", ExchangeFactor, false);
                    TempSalesTaxAmountLine."Line Amount" := SalesLine."Line Amount" / ExchangeFactor;
                    TempSalesTaxAmountLine."Tax Liable" := SalesLine."Tax Liable";
                    TempSalesTaxAmountLine.Quantity := SalesLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := SalesLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine."Calculation Order" := TaxAreaLine."Calculation Order";
                    DocumentLineEvents.BeforeInsertSalesTaxLine(TempSalesTaxAmountLine, SalesLine);
                    TempSalesTaxAmountLine.Insert();
                end else begin
                    TempSalesTaxAmountLine."Line Amount" := TempSalesTaxAmountLine."Line Amount" + (SalesLine."Line Amount" / ExchangeFactor);
                    TempSalesTaxAmountLine."Tax Liable" := SalesLine."Tax Liable";
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, SalesLine."Line Amount" - SalesLine."Inv. Discount Amount", ExchangeFactor, true);
                    TempSalesTaxAmountLine."Tax Amount" := 0;
                    TempSalesTaxAmountLine.Quantity := TempSalesTaxAmountLine.Quantity + SalesLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := TempSalesTaxAmountLine."Invoice Discount Amount" + SalesLine."Inv. Discount Amount";
                    DocumentLineEvents.BeforeModifySalesTaxLine(TempSalesTaxAmountLine, SalesLine);
                    TempSalesTaxAmountLine.Modify();
                end;
            until TaxAreaLine.Next() = 0;
    end;

    procedure AccumulatePurchaseLine(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header";
        TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal; TaxArea: Record "Tax Area";
        var TaxAreaLine: Record "Tax Area Line"; var TaxJurisdiction: Record "Tax Jurisdiction";
        DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TaxDetail2: Record "Tax Detail";
    begin
        PurchLine.TestField("Tax Group Code");

        TempSalesTaxAmountLine.Reset();
        case TaxCountry of
            TaxCountry::US:
                // Area Code
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", PurchLine."Tax Area Code");
                    TempSalesTaxAmountLine."Tax Area Code for Key" := PurchLine."Tax Area Code";
                end;
            TaxCountry::CA:
                // Jurisdictions
                begin
                    TempSalesTaxAmountLine.SetRange("Tax Area Code for Key", '');
                    TempSalesTaxAmountLine."Tax Area Code for Key" := '';
                end;
        end;
        TempSalesTaxAmountLine.SetRange("Tax Group Code", PurchLine."Tax Group Code");
        TempSalesTaxAmountLine.SetRange("Use Tax", PurchLine."Use Tax");
        DocumentLineEvents.PurchaseTaxFiltersSet(TempSalesTaxAmountLine);

        TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
        TaxAreaLine.SetRange("Tax Area", PurchLine."Tax Area Code");
        if TaxAreaLine.FindSet() then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                if not TempSalesTaxAmountLine.FindFirst() then begin
                    TempSalesTaxAmountLine.Init();
                    TempSalesTaxAmountLine."Tax Group Code" := PurchLine."Tax Group Code";
                    TempSalesTaxAmountLine."Tax Area Code" := PurchLine."Tax Area Code";
                    TempSalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                    if TaxCountry = TaxCountry::US then begin
                        TempSalesTaxAmountLine."Round Tax" := TaxArea."Round Tax";
                        TaxJurisdiction.Get(TempSalesTaxAmountLine."Tax Jurisdiction Code");
                        TempSalesTaxAmountLine."Is Report-to Jurisdiction" := (TempSalesTaxAmountLine."Tax Jurisdiction Code" = TaxJurisdiction."Report-to Jurisdiction");
                    end;
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, PurchLine."Line Amount" - PurchLine."Inv. Discount Amount", ExchangeFactor, false);
                    TempSalesTaxAmountLine."Line Amount" := PurchLine."Line Amount" / ExchangeFactor;
                    TempSalesTaxAmountLine."Tax Liable" := PurchLine."Tax Liable";
                    TempSalesTaxAmountLine."Use Tax" := PurchLine."Use Tax";
                    TaxDetail2.SetTaxCalculationFilters(TempSalesTaxAmountLine."Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Group Code", PurchHeader."Posting Date");
                    if TempSalesTaxAmountLine."Use Tax" then
                        TaxDetail2.SetFilter("Tax Type", '%1|%2', TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                          TempSalesTaxAmountLine."Tax Type"::"Use Tax Only")
                    else
                        TaxDetail2.SetFilter("Tax Type", '%1|%2', TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                          TempSalesTaxAmountLine."Tax Type"::"Sales Tax Only");

                    if TaxDetail2.FindLast() then
                        TempSalesTaxAmountLine."Expense/Capitalize" := TaxDetail2."Expense/Capitalize";

                    TempSalesTaxAmountLine."Calculation Order" := TaxAreaLine."Calculation Order";
                    TempSalesTaxAmountLine.Quantity := PurchLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := PurchLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine.Insert();
                end else begin
                    TempSalesTaxAmountLine."Line Amount" := TempSalesTaxAmountLine."Line Amount" + (PurchLine."Line Amount" / ExchangeFactor);
                    TempSalesTaxAmountLine."Tax Liable" := PurchLine."Tax Liable";
                    SalesTaxDocumentCalculate.SetTaxBaseAmount(
                        TempSalesTaxAmountLine, PurchLine."Line Amount" - PurchLine."Inv. Discount Amount", ExchangeFactor, true);
                    TempSalesTaxAmountLine."Tax Amount" := 0;
                    TempSalesTaxAmountLine.Quantity := TempSalesTaxAmountLine.Quantity + PurchLine."Quantity (Base)";
                    TempSalesTaxAmountLine."Invoice Discount Amount" := TempSalesTaxAmountLine."Invoice Discount Amount" + PurchLine."Inv. Discount Amount";
                    TempSalesTaxAmountLine.Modify();
                end;
            until TaxAreaLine.Next() = 0;
    end;

    procedure AllocateSalesLines(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SalesLine: Record "Sales Line"; SalesHeader: Record "Sales Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal; var TaxDetail: Record "Tax Detail"; var TaxAreaLine: Record "Tax Area Line";
        DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TempSalesTaxLine2: Record "Sales Tax Amount Line" temporary;
        TempSalesLine2: Record "Sales Line" temporary;
        TaxAmount: Decimal;
        Amount: Decimal;
        ReturnTaxAmount: Decimal;
        SkipCheckTaxAmtLinePos: Boolean;
    begin
        SalesLine.ModifyAll("VAT %", 0);

        ResetTaxAmountsInSalesLines(SalesLine, SalesHeader."Tax Area Code", TempSalesTaxAmountLine, TaxCountry);

        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                SkipCheckTaxAmtLinePos := false;
                TaxDetail.SetTaxCalculationFilters(TempSalesTaxAmountLine."Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Group Code", SalesHeader."Posting Date");
                TaxDetail.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type");
                if TaxDetail.FindLast() then
                    if TaxDetail."Maximum Amount/Qty." <> 0 then
                        SkipCheckTaxAmtLinePos := true;

                if (TempSalesTaxAmountLine."Tax Jurisdiction Code" <> TempSalesTaxLine2."Tax Jurisdiction Code") and RoundByJurisdiction then begin
                    TempSalesTaxLine2."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
                    TotalTaxAmountRounding := 0;
                end;
                if TaxCountry = TaxCountry::US then
                    SalesLine.SetRange("Tax Area Code", TempSalesTaxAmountLine."Tax Area Code");
                SalesLine.SetRange("Tax Group Code", TempSalesTaxAmountLine."Tax Group Code");
                SalesLine.SetCurrentKey(Amount);
                DocumentLineEvents.SalesLineFiltersSet(SalesLine, TempSalesTaxAmountLine);
                SalesLine.FindSet(true);
                repeat
                    if ((TaxCountry = TaxCountry::US) or
                        ((TaxCountry = TaxCountry::CA) and TaxAreaLine.Get(SalesLine."Tax Area Code", TempSalesTaxAmountLine."Tax Jurisdiction Code"))) and
                       (CheckTaxAmtLinePos(SalesLine."Line Amount" - SalesLine."Inv. Discount Amount",
                          TempSalesTaxAmountLine.Positive) or SkipCheckTaxAmtLinePos)
                    then begin
                        if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then begin
                            Amount := (SalesLine."Line Amount" - SalesLine."Inv. Discount Amount");
                            DocumentLineEvents.SalesTaxLineAmountSet(TempSalesTaxAmountLine, SalesLine, SalesHeader, Amount);
                            if TempSalesTaxAmountLine."Tax Difference" <> 0 then
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax Amount" / TempSalesTaxAmountLine."Tax Base Amount"
                            else
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax %" / 100;
                        end else
                            if (SalesLine."Quantity (Base)" = 0) or (TempSalesTaxAmountLine.Quantity = 0) then
                                TaxAmount := 0
                            else
                                TaxAmount := TempSalesTaxAmountLine."Tax Amount" * ExchangeFactor * SalesLine."Quantity (Base)" / TempSalesTaxAmountLine.Quantity;
                        if TaxAmount = 0 then
                            ReturnTaxAmount := 0
                        else begin
                            ReturnTaxAmount := Round(TaxAmount + TotalTaxAmountRounding, AmountRoundingPrecision);
                            TotalTaxAmountRounding := TaxAmount + TotalTaxAmountRounding - ReturnTaxAmount;
                        end;
                        SalesLine.Amount :=
                          SalesLine."Line Amount" - SalesLine."Inv. Discount Amount";
                        SalesLine."VAT Base Amount" := SalesLine.Amount;
                        DocumentLineEvents.SalesLineVATBaseAmountSet(SalesLine, SalesHeader);
                        if TempSalesLine2.Get(SalesLine."Document Type", SalesLine."Document No.", SalesLine."Line No.") then begin
                            TempSalesLine2."Amount Including VAT" := TempSalesLine2."Amount Including VAT" + ReturnTaxAmount;
                            TempSalesLine2.Modify();
                        end else begin
                            TempSalesLine2.Copy(SalesLine);
                            TempSalesLine2."Amount Including VAT" := SalesLine.Amount + ReturnTaxAmount;
                            TempSalesLine2.Insert();
                        end;
                        if SalesLine."Tax Liable" then
                            SalesLine."Amount Including VAT" := TempSalesLine2."Amount Including VAT"
                        else
                            SalesLine."Amount Including VAT" := SalesLine.Amount;
                        if SalesLine.Amount <> 0 then
                            SalesLine."VAT %" += TempSalesTaxAmountLine."Tax %"
                        else
                            SalesLine."VAT %" := 0;
                        SalesLine.Modify();
                    end;
                until SalesLine.Next() = 0;
            until TempSalesTaxAmountLine.Next() = 0;
        SalesLine.SetRange("Tax Area Code");
        SalesLine.SetRange("Tax Group Code");
        SalesLine.SetRange("Document Type", SalesHeader."Document Type");
        SalesLine.SetRange("Document No.", SalesHeader."No.");
        DocumentLineEvents.BeforeFindSalesLineAmounts(SalesLine, TempSalesTaxAmountLine);
        if SalesLine.FindSet(true) then
            repeat
                SalesLine."Amount Including VAT" := Round(SalesLine."Amount Including VAT", AmountRoundingPrecision);
                SalesLine.Amount :=
                  Round(SalesLine."Line Amount" - SalesLine."Inv. Discount Amount", AmountRoundingPrecision);
                SalesLine."VAT Base Amount" := SalesLine.Amount;
                DocumentLineEvents.SalesLineFinalVATBaseAmountSet(SalesLine, SalesHeader);
                if SalesLine.Quantity = 0 then
                    SalesLine.Validate("Outstanding Amount", SalesLine."Amount Including VAT")
                else
                    SalesLine.Validate(
                      "Outstanding Amount",
                      Round(
                        SalesLine."Amount Including VAT" * SalesLine."Outstanding Quantity" / SalesLine.Quantity,
                        AmountRoundingPrecision));
                if ((SalesLine."Tax Area Code" = '') and (TempSalesTaxAmountLine."Tax Area Code" <> '')) or (SalesLine."Tax Group Code" = '') then
                    SalesLine."Amount Including VAT" := SalesLine.Amount;
                SalesLine.Modify();
            until SalesLine.Next() = 0;
    end;

    procedure AllocatePurchaseLines(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; ExchangeFactor: Decimal; AmountRoundingPrecision: Decimal;
        var TotalTaxAmountRounding: Decimal; var TaxAreaLine: Record "Tax Area Line"; DocumentLineEvents: Interface "Sales Tax Document Line Events")
    var
        TempSalesTaxLine2: Record "Sales Tax Amount Line" temporary;
        TempPurchaseLine2: Record "Purchase Line" temporary;
        TempPurchaseLine3: Record "Purchase Line" temporary;
        TaxAmount: Decimal;
        ReturnTaxAmount: Decimal;
        Amount: Decimal;
        ExpenseTaxAmountRounding: Decimal;
    begin
        ExpenseTaxAmountRounding := 0;
        ResetTaxAmountsInPurchLines(PurchLine, PurchHeader."Tax Area Code", TempSalesTaxAmountLine, TaxCountry);
        PurchLine.SetPurchHeader(PurchHeader);

        TempSalesTaxAmountLine.Reset();
        // LOCKING
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                if (TempSalesTaxAmountLine."Tax Jurisdiction Code" <> TempSalesTaxLine2."Tax Jurisdiction Code") and RoundByJurisdiction then begin
                    TempSalesTaxLine2."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
                    TotalTaxAmountRounding := 0;
                    ExpenseTaxAmountRounding := 0;
                end;
                if TaxCountry = TaxCountry::US then
                    PurchLine.SetRange("Tax Area Code", TempSalesTaxAmountLine."Tax Area Code");
                PurchLine.SetRange("Tax Group Code", TempSalesTaxAmountLine."Tax Group Code");
                PurchLine.SetRange("Use Tax", TempSalesTaxAmountLine."Use Tax");
                PurchLine.SetCurrentKey(Amount);
                DocumentLineEvents.BeforeFindPurchaseLines(PurchLine, TempSalesTaxAmountLine);
                PurchLine.FindSet(true);
                repeat
                    if (TaxCountry = TaxCountry::US) or
                       ((TaxCountry = TaxCountry::CA) and TaxAreaLine.Get(PurchLine."Tax Area Code", TempSalesTaxAmountLine."Tax Jurisdiction Code"))
                    then begin
                        if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then begin
                            Amount := (PurchLine."Line Amount" - PurchLine."Inv. Discount Amount");
                            DocumentLineEvents.PurchaseTaxLineAmountSet(TempSalesTaxAmountLine, PurchLine, PurchHeader, Amount);
                            if (TempSalesTaxAmountLine."Tax Difference" <> 0) and (PurchLine."Selected Alloc. Account No." = '') then
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax Amount" / TempSalesTaxAmountLine."Tax Base Amount"
                            else
                                TaxAmount := Amount * TempSalesTaxAmountLine."Tax %" / 100;
                        end else
                            if (PurchLine."Quantity (Base)" = 0) or (TempSalesTaxAmountLine.Quantity = 0) then
                                TaxAmount := 0
                            else
                                TaxAmount := TempSalesTaxAmountLine."Tax Amount" * ExchangeFactor * PurchLine."Quantity (Base)" / TempSalesTaxAmountLine.Quantity;
                        if (PurchLine."Use Tax" or TempSalesTaxAmountLine."Expense/Capitalize") and (TaxAmount <> 0) then begin
                            ExpenseTaxAmountRounding := ExpenseTaxAmountRounding + TaxAmount;
                            if TempPurchaseLine3.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.") then begin
                                TempPurchaseLine3."Tax To Be Expensed" :=
                                  Round(
                                    TempPurchaseLine3."Tax To Be Expensed" + ExpenseTaxAmountRounding,
                                    AmountRoundingPrecision);
                                TempPurchaseLine3.Modify();
                            end else begin
                                TempPurchaseLine3.Copy(PurchLine);
                                TempPurchaseLine3."Tax To Be Expensed" :=
                                   Round(
                                    ExpenseTaxAmountRounding,
                                    AmountRoundingPrecision);
                                TempPurchaseLine3.Insert();
                            end;
                            PurchLine."Tax To Be Expensed" := TempPurchaseLine3."Tax To Be Expensed";
                            ExpenseTaxAmountRounding :=
                              ExpenseTaxAmountRounding -
                              Round(
                                ExpenseTaxAmountRounding,
                                AmountRoundingPrecision);
                        end else begin
                            if not TempPurchaseLine3.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.") then begin
                                TempPurchaseLine3.Copy(PurchLine);
                                TempPurchaseLine3."Tax To Be Expensed" := 0;
                                TempPurchaseLine3.Insert();
                            end;
                            PurchLine."Tax To Be Expensed" := TempPurchaseLine3."Tax To Be Expensed";
                        end;
                        if PurchLine."Use Tax" then
                            TaxAmount := 0;
                        if TaxAmount = 0 then
                            ReturnTaxAmount := 0
                        else begin
                            ReturnTaxAmount := Round(TaxAmount + TotalTaxAmountRounding, AmountRoundingPrecision);
                            TotalTaxAmountRounding := TaxAmount + TotalTaxAmountRounding - ReturnTaxAmount;
                        end;
                        PurchLine.Amount := PurchLine."Line Amount" - PurchLine."Inv. Discount Amount";
                        PurchLine."VAT Base Amount" := PurchLine.Amount;
                        DocumentLineEvents.PurchaseLineVATBaseAmountSet(PurchLine, PurchHeader);
                        if TempPurchaseLine2.Get(PurchLine."Document Type", PurchLine."Document No.", PurchLine."Line No.") then begin
                            TempPurchaseLine2."Amount Including VAT" := TempPurchaseLine2."Amount Including VAT" + ReturnTaxAmount;
                            TempPurchaseLine2.Modify();
                        end else begin
                            TempPurchaseLine2.Copy(PurchLine);
                            TempPurchaseLine2."Amount Including VAT" := PurchLine.Amount + ReturnTaxAmount;
                            TempPurchaseLine2.Insert();
                        end;
                        if PurchLine."Tax Liable" then
                            PurchLine."Amount Including VAT" := TempPurchaseLine2."Amount Including VAT"
                        else
                            PurchLine."Amount Including VAT" := PurchLine.Amount;
                        UpdatePurchaseLineVatPct(PurchLine, PurchHeader, DocumentLineEvents);
                        PurchLine.Modify();
                    end;
                until PurchLine.Next() = 0;
            until TempSalesTaxAmountLine.Next() = 0;
        PurchLine.SetRange("Tax Area Code");
        PurchLine.SetRange("Tax Group Code");
        PurchLine.SetRange("Use Tax");
        PurchLine.SetRange("Document Type", PurchHeader."Document Type");
        PurchLine.SetRange("Document No.", PurchHeader."No.");
        DocumentLineEvents.BeforeFindPurchaseLineAmounts(PurchLine, TempSalesTaxAmountLine);
        if PurchLine.FindSet(true) then
            repeat
                PurchLine."Amount Including VAT" := Round(PurchLine."Amount Including VAT", AmountRoundingPrecision);
                PurchLine.Amount :=
                  Round(PurchLine."Line Amount" - PurchLine."Inv. Discount Amount", AmountRoundingPrecision);
                PurchLine."VAT Base Amount" := PurchLine.Amount;
                DocumentLineEvents.PurchaseLineFinalVATBaseAmountSet(PurchLine, PurchHeader);
                if PurchLine.Quantity = 0 then
                    PurchLine.Validate("Outstanding Amount", PurchLine."Amount Including VAT")
                else
                    PurchLine.Validate(
                      "Outstanding Amount",
                      Round(
                        PurchLine."Amount Including VAT" * PurchLine."Outstanding Quantity" / PurchLine.Quantity,
                        AmountRoundingPrecision));
                if ((PurchLine."Tax Area Code" = '') and (TempSalesTaxAmountLine."Tax Area Code" <> '')) or (PurchLine."Tax Group Code" = '') then
                    PurchLine."Amount Including VAT" := PurchLine.Amount;
                if PurchLine.Amount <> 0 then
                    PurchLine.Modify();
            until PurchLine.Next() = 0;
    end;

    local procedure CheckTaxAmtLinePos(SalesLineAmt: Decimal; TaxAmtLinePos: Boolean): Boolean
    begin
        exit(
          ((SalesLineAmt > 0) and TaxAmtLinePos) or
          ((SalesLineAmt <= 0) and not TaxAmtLinePos)
          );
    end;

    local procedure ResetTaxAmountsInPurchLines(var PurchaseLine: Record "Purchase Line"; TaxAreaCode: Code[20]; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxCountry: Enum "Sales Tax Country")
    begin
        if TaxCountry = TaxCountry::US then
            PurchaseLine.SetRange("Tax Area Code", TaxAreaCode);
        if PurchaseLine.FindSet(true) then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Area Code", TaxAreaCode);
                TempSalesTaxAmountLine.SetRange("Tax Group Code", PurchaseLine."Tax Group Code");
                TempSalesTaxAmountLine.SetRange("Use Tax", PurchaseLine."Use Tax");
                if TempSalesTaxAmountLine.IsEmpty() then begin
                    PurchaseLine.Amount := PurchaseLine."Line Amount" - PurchaseLine."Inv. Discount Amount";
                    PurchaseLine."Amount Including VAT" := PurchaseLine.Amount;
                    PurchaseLine."VAT Base Amount" := PurchaseLine.Amount;
                    PurchaseLine."VAT %" := 0;
                    PurchaseLine."Tax To Be Expensed" := 0;
                    PurchaseLine.Modify();
                end;
            until PurchaseLine.Next() = 0;
    end;

    local procedure ResetTaxAmountsInSalesLines(var SalesLine: Record "Sales Line"; TaxAreaCode: Code[20]; var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; TaxCountry: Enum "Sales Tax Country")
    begin
        if TaxCountry = TaxCountry::US then
            SalesLine.SetRange("Tax Area Code", TaxAreaCode);
        if SalesLine.FindSet(true) then
            repeat
                TempSalesTaxAmountLine.SetRange("Tax Area Code", TaxAreaCode);
                TempSalesTaxAmountLine.SetRange("Tax Group Code", SalesLine."Tax Group Code");
                if TempSalesTaxAmountLine.IsEmpty() then begin
                    SalesLine.Amount := SalesLine."Line Amount" - SalesLine."Inv. Discount Amount";
                    SalesLine."Amount Including VAT" := SalesLine.Amount;
                    SalesLine."VAT Base Amount" := SalesLine.Amount;
                    SalesLine."VAT %" := 0;
                    SalesLine.Modify();
                end;
            until SalesLine.Next() = 0;
    end;

    local procedure UpdatePurchaseLineVatPct(var PurchLine: Record "Purchase Line"; PurchHeader: Record "Purchase Header"; DocumentLineEvents: Interface "Sales Tax Document Line Events")
    begin
        if PurchLine.Amount <> 0 then
            PurchLine."VAT %" := Round(100 * (PurchLine."Amount Including VAT" - PurchLine.Amount) / PurchLine.Amount, 0.00001)
        else
            PurchLine."VAT %" := 0;

        DocumentLineEvents.PurchaseLineVATPercentUpdated(PurchLine, PurchHeader);
    end;
}
