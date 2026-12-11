// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

codeunit 403 "Sales Tax Document Calculate"
{
    Access = Internal;

    var
        MissingTaxAreaValuesErr: Label '%1 in %2 %3 must be filled in with unique values when %4 is %5.', Comment = '%1 = Calculation Order field caption, %2 = Tax Area table caption, %3 = Tax Area code, %4 = Calculate Tax on Tax field caption, %5 = Calculation order violation';

    procedure AccumulateLine(
        var SalesTaxAmountLine: Record "Sales Tax Amount Line"; TaxCountry: Enum "Sales Tax Country"; ExchangeFactor: Decimal;
        TaxAreaCode: Code[20]; TaxGroupCode: Code[20]; LineType: Integer; LineAmount: Decimal; VATBaseAmount: Decimal; LineQuantity: Decimal; PostingDate: Date; TaxLiable: Boolean; UseTax: Boolean;
        DocumentArea: Enum "Sales Tax Document Area"; var TaxDetail: Record "Tax Detail")
    var
        TaxArea: Record "Tax Area";
        TaxAreaLine: Record "Tax Area Line";
        TaxJurisdiction: Record "Tax Jurisdiction";
    begin
        SalesTaxAmountLine.Reset();
        if (LineType <> 0) and (TaxAreaCode <> '') then begin
            TaxAreaLine.SetCurrentKey("Tax Area", "Calculation Order");
            TaxAreaLine.SetRange("Tax Area", TaxAreaCode);
            TaxAreaLine.FindSet();
            repeat
                case TaxCountry of
                    TaxCountry::US:
                        SalesTaxAmountLine.SetRange("Tax Area Code for Key", TaxAreaCode);
                    TaxCountry::CA:
                        SalesTaxAmountLine.SetRange("Tax Area Code for Key", '');
                end;
                SalesTaxAmountLine.SetRange("Tax Group Code", TaxGroupCode);
                SalesTaxAmountLine.SetRange("Tax Jurisdiction Code", TaxAreaLine."Tax Jurisdiction Code");
                if DocumentArea = DocumentArea::"Posted Purchase" then
                    SalesTaxAmountLine.SetRange("Use Tax", UseTax);
                if not SalesTaxAmountLine.FindFirst() then begin
                    SalesTaxAmountLine.Init();
                    case TaxCountry of
                        TaxCountry::US:
                            SalesTaxAmountLine."Tax Area Code for Key" := TaxAreaCode;
                        TaxCountry::CA:
                            SalesTaxAmountLine."Tax Area Code for Key" := '';
                    end;
                    SalesTaxAmountLine."Tax Group Code" := TaxGroupCode;
                    SalesTaxAmountLine."Tax Area Code" := TaxAreaCode;
                    SalesTaxAmountLine."Tax Jurisdiction Code" := TaxAreaLine."Tax Jurisdiction Code";
                    if TaxCountry = TaxCountry::US then begin
                        if SalesTaxAmountLine."Tax Area Code" <> TaxArea.Code then
                            TaxArea.Get(SalesTaxAmountLine."Tax Area Code");
                        SalesTaxAmountLine."Round Tax" := TaxArea."Round Tax";
                        if SalesTaxAmountLine."Tax Jurisdiction Code" <> TaxJurisdiction.Code then
                            TaxJurisdiction.Get(SalesTaxAmountLine."Tax Jurisdiction Code");
                        SalesTaxAmountLine."Is Report-to Jurisdiction" :=
                          (SalesTaxAmountLine."Tax Jurisdiction Code" = TaxJurisdiction."Report-to Jurisdiction");
                    end;
                    SalesTaxAmountLine."Line Amount" := LineAmount / ExchangeFactor;
                    SetTaxBaseAmount(SalesTaxAmountLine, VATBaseAmount, ExchangeFactor, false);
                    SalesTaxAmountLine.Quantity := LineQuantity;
                    SalesTaxAmountLine."Tax Liable" := TaxLiable;

                    case DocumentArea of
                        DocumentArea::"Posted Sale",
                        DocumentArea::"Posted Service":
                            SalesTaxAmountLine.Positive := LineAmount > 0;
                        DocumentArea::"Posted Purchase":
                            begin
                                SalesTaxAmountLine."Use Tax" := UseTax;
                                TaxDetail.SetTaxCalculationFilters(
                                    SalesTaxAmountLine."Tax Jurisdiction Code", SalesTaxAmountLine."Tax Group Code", PostingDate);
                                TaxDetail.SetFilter("Tax Type", '%1|%2', SalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                                    SalesTaxAmountLine."Tax Type"::"Sales Tax Only");
                                if TaxDetail.FindLast() then
                                    SalesTaxAmountLine."Expense/Capitalize" := TaxDetail."Expense/Capitalize";
                            end;
                    end;

                    SalesTaxAmountLine."Calculation Order" := TaxAreaLine."Calculation Order";
                    SalesTaxAmountLine.Insert();
                end else begin
                    SalesTaxAmountLine."Line Amount" := SalesTaxAmountLine."Line Amount" + (LineAmount / ExchangeFactor);
                    SetTaxBaseAmount(SalesTaxAmountLine, VATBaseAmount, ExchangeFactor, true);
                    SalesTaxAmountLine.Quantity := SalesTaxAmountLine.Quantity + LineQuantity;
                    if TaxLiable then
                        SalesTaxAmountLine."Tax Liable" := TaxLiable;
                    SalesTaxAmountLine.Modify();
                end;
            until TaxAreaLine.Next() = 0;
        end;
    end;

    procedure SetTaxBaseAmount(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; Value: Decimal; ExchangeFactor: Decimal; Increment: Boolean)
    begin
        if Increment then
            SalesTaxAmountLine."Tax Base Amount FCY" += Value
        else
            SalesTaxAmountLine."Tax Base Amount FCY" := Value;
        SalesTaxAmountLine."Tax Base Amount" := SalesTaxAmountLine."Tax Base Amount FCY" / ExchangeFactor;
    end;

    procedure Calculate(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var TempTaxAmountDifference: Record "Sales Tax Amount Difference" temporary;
        var TaxDetail: Record "Tax Detail"; Date: Date; AmountRoundingPrecision: Decimal; ExchangeFactor: Decimal; TaxAreaCode: Code[20];
        var LastCalculationOrder: Integer; var TaxOnTaxCalculated: Boolean; var CalculationOrderViolation: Boolean; DocumentEvents: Interface "Sales Tax Document Events")
    var
        TempSalesTaxAmountLine2: Record "Sales Tax Amount Line" temporary;
        TaxDetail2: Record "Tax Detail";
        TaxArea: Record "Tax Area";
        TaxAreaLine: Record "Tax Area Line";
        AddedTaxAmount: Decimal;
        TotalTaxAmount: Decimal;
        MaxAmount: Decimal;
        TaxBaseAmt: Decimal;
        LastTaxAreaCode: Code[20];
        LastTaxGroupCode: Code[20];
        LastPositive: Boolean;
        RoundTax: Option "To Nearest",Up,Down;
    begin
        AddedTaxAmount := 0;
        TotalTaxAmount := 0;
        LastPositive := false;

        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax");
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                TaxDetail.SetTaxCalculationFilters(TempSalesTaxAmountLine."Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Group Code", Date);
                TaxDetail.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type"::"Excise Tax");
                if TaxDetail.FindLast() then begin
                    TempSalesTaxAmountLine."Tax Type" := TempSalesTaxAmountLine."Tax Type"::"Excise Tax";
                    TempSalesTaxAmountLine.Insert();
                    TempSalesTaxAmountLine."Tax Type" := TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax";
                end;
            until TempSalesTaxAmountLine.Next() = 0;
        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet(true) then
            repeat
                TempTaxAmountDifference.Reset();
                TempTaxAmountDifference.SetRange("Tax Area Code", TempSalesTaxAmountLine."Tax Area Code for Key");
                TempTaxAmountDifference.SetRange("Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Jurisdiction Code");
                TempTaxAmountDifference.SetRange("Tax Group Code", TempSalesTaxAmountLine."Tax Group Code");
                TempTaxAmountDifference.SetRange("Expense/Capitalize", TempSalesTaxAmountLine."Expense/Capitalize");
                TempTaxAmountDifference.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type");
                TempTaxAmountDifference.SetRange("Use Tax", TempSalesTaxAmountLine."Use Tax");
                TempTaxAmountDifference.SetRange(Positive, TempSalesTaxAmountLine.Positive);
                if TempTaxAmountDifference.FindFirst() then begin
                    TempSalesTaxAmountLine."Tax Difference" := TempTaxAmountDifference."Tax Difference";
                    DocumentEvents.BeforeApplyStoredDifference(TempSalesTaxAmountLine);
                    TempSalesTaxAmountLine.Modify();
                end;
            until TempSalesTaxAmountLine.Next() = 0;
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.SetCurrentKey("Tax Area Code for Key", "Tax Group Code", "Tax Type", "Calculation Order");
        if TempSalesTaxAmountLine.FindLast() then begin
            LastTaxAreaCode := TempSalesTaxAmountLine."Tax Area Code for Key";
            LastCalculationOrder := -9999;
            LastTaxGroupCode := TempSalesTaxAmountLine."Tax Group Code";
            RoundTax := TempSalesTaxAmountLine."Round Tax";
            repeat
                if (LastTaxAreaCode <> TempSalesTaxAmountLine."Tax Area Code for Key") or
                   (LastTaxGroupCode <> TempSalesTaxAmountLine."Tax Group Code")
                then begin
                    RoundTaxAmount(TempSalesTaxAmountLine2, RoundTax, TotalTaxAmount, LastTaxAreaCode, LastTaxGroupCode);
                    LastTaxAreaCode := TempSalesTaxAmountLine."Tax Area Code for Key";
                    LastTaxGroupCode := TempSalesTaxAmountLine."Tax Group Code";
                    TaxOnTaxCalculated := false;
                    LastCalculationOrder := -9999;
                    CalculationOrderViolation := false;
                    TotalTaxAmount := 0;
                    RoundTax := TempSalesTaxAmountLine."Round Tax";
                end;
                if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then
                    TaxBaseAmt := TempSalesTaxAmountLine."Tax Base Amount"
                else
                    TaxBaseAmt := TempSalesTaxAmountLine.Quantity;
                if (LastCalculationOrder = TempSalesTaxAmountLine."Calculation Order") and (LastPositive = TempSalesTaxAmountLine.Positive) then
                    CalculationOrderViolation := true;
                LastCalculationOrder := TempSalesTaxAmountLine."Calculation Order";
                LastPositive := TempSalesTaxAmountLine.Positive;

                TaxDetail2.SetTaxCalculationFilters(TempSalesTaxAmountLine."Tax Jurisdiction Code", TempSalesTaxAmountLine."Tax Group Code", Date);
                TaxDetail2.SetRange("Tax Type", TempSalesTaxAmountLine."Tax Type");
                if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then
                    if TempSalesTaxAmountLine."Use Tax" then
                        TaxDetail2.SetFilter("Tax Type", '%1|%2', TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                          TempSalesTaxAmountLine."Tax Type"::"Use Tax Only")
                    else
                        TaxDetail2.SetFilter("Tax Type", '%1|%2', TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax",
                          TempSalesTaxAmountLine."Tax Type"::"Sales Tax Only");
                if TaxDetail2.FindLast() then begin
                    TaxOnTaxCalculated := TaxOnTaxCalculated or TaxDetail2."Calculate Tax on Tax";
                    if TaxDetail2."Calculate Tax on Tax" and (TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax") then
                        TaxBaseAmt := TempSalesTaxAmountLine."Tax Base Amount" + TotalTaxAmount;
                    if TempSalesTaxAmountLine."Tax Liable" then begin
                        if (Abs(TaxBaseAmt) <= TaxDetail2."Maximum Amount/Qty.") or
                           (TaxDetail2."Maximum Amount/Qty." = 0)
                        then begin
                            if (TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax") and
                               (TempSalesTaxAmountLine."Tax Base Amount FCY" <> TempSalesTaxAmountLine."Tax Base Amount")
                            then begin
                                AddedTaxAmount := Round((TempSalesTaxAmountLine."Tax Base Amount FCY" * TaxDetail2."Tax Below Maximum") / 100, AmountRoundingPrecision);
                                AddedTaxAmount := 100 * AddedTaxAmount / ExchangeFactor;
                            end else
                                AddedTaxAmount := TaxBaseAmt * TaxDetail2."Tax Below Maximum"
                        end
                        else begin
                            if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then
                                MaxAmount := TaxBaseAmt / Abs(TempSalesTaxAmountLine."Tax Base Amount") * TaxDetail2."Maximum Amount/Qty."
                            else
                                MaxAmount := TempSalesTaxAmountLine.Quantity / Abs(TempSalesTaxAmountLine.Quantity) * TaxDetail2."Maximum Amount/Qty.";
                            AddedTaxAmount :=
                              (MaxAmount * TaxDetail2."Tax Below Maximum") +
                              ((TaxBaseAmt - MaxAmount) * TaxDetail2."Tax Above Maximum");
                            DocumentEvents.AfterCalculateMaximum(TempSalesTaxAmountLine, TaxDetail2, MaxAmount, AddedTaxAmount, TaxBaseAmt);
                        end;
                        if TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Sales and Use Tax" then
                            AddedTaxAmount := AddedTaxAmount / 100.0;
                    end else
                        AddedTaxAmount := 0;
                    TempSalesTaxAmountLine."Tax Amount" := TempSalesTaxAmountLine."Tax Amount" + AddedTaxAmount;
                    TotalTaxAmount := TotalTaxAmount + AddedTaxAmount;
                end;
                ApplyTaxDifference(TempSalesTaxAmountLine, TotalTaxAmount, DocumentEvents);
                TempSalesTaxAmountLine."Amount Including Tax" := TempSalesTaxAmountLine."Tax Amount" + TempSalesTaxAmountLine."Tax Base Amount";
                if TaxOnTaxCalculated and CalculationOrderViolation then
                    Error(
                        MissingTaxAreaValuesErr, TaxAreaLine.FieldCaption("Calculation Order"), TaxArea.TableCaption(), TaxAreaCode,
                        TaxDetail.FieldCaption("Calculate Tax on Tax"), CalculationOrderViolation);
                DocumentEvents.BeforeCopyCalculatedLine(TempSalesTaxAmountLine, TaxBaseAmt, AddedTaxAmount, TotalTaxAmount);
                TempSalesTaxAmountLine2.Copy(TempSalesTaxAmountLine);
                if (TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Excise Tax") and not TaxDetail2."Calculate Tax on Tax" then
                    TempSalesTaxAmountLine2."Tax %" := 0
                else
                    if TempSalesTaxAmountLine."Tax Base Amount" <> 0 then
                        TempSalesTaxAmountLine2."Tax %" := 100 * (TempSalesTaxAmountLine."Amount Including Tax" - TempSalesTaxAmountLine."Tax Base Amount") / TempSalesTaxAmountLine."Tax Base Amount"
                    else
                        if (TempSalesTaxAmountLine."Tax %" = 0) and TempSalesTaxAmountLine."Tax Liable" then
                            TempSalesTaxAmountLine2."Tax %" := TaxDetail2."Tax Below Maximum"
                        else
                            TempSalesTaxAmountLine2."Tax %" := TempSalesTaxAmountLine."Tax %";
                DocumentEvents.BeforeInsertCalculatedLine(TempSalesTaxAmountLine2, TempSalesTaxAmountLine);
                TempSalesTaxAmountLine2.Insert();
            until TempSalesTaxAmountLine.Next(-1) = 0;
            RoundTaxAmount(TempSalesTaxAmountLine2, RoundTax, TotalTaxAmount, LastTaxAreaCode, LastTaxGroupCode);
        end;
        TempSalesTaxAmountLine.DeleteAll();
        TempSalesTaxAmountLine2.Reset();
        if TempSalesTaxAmountLine2.FindSet() then
            repeat
                TempSalesTaxAmountLine.Copy(TempSalesTaxAmountLine2);
                TempSalesTaxAmountLine.Insert();
            until TempSalesTaxAmountLine2.Next() = 0;
    end;

    local procedure ApplyTaxDifference(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; var TotalTaxAmount: Decimal; DocumentEvents: Interface "Sales Tax Document Events")
    var
        IsHandled: Boolean;
    begin
        IsHandled := false;
        DocumentEvents.BeforeApplyTaxDifference(SalesTaxAmountLine, IsHandled);
        if IsHandled then
            exit;

        SalesTaxAmountLine."Tax Amount" := SalesTaxAmountLine."Tax Amount" + SalesTaxAmountLine."Tax Difference";
        TotalTaxAmount := TotalTaxAmount + SalesTaxAmountLine."Tax Difference";
    end;

    procedure Summarize(
        var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; var SummarizedSalesTaxAmtLine: Record "Sales Tax Amount Line";
        TaxCountry: Enum "Sales Tax Country"; RoundByJurisdiction: Boolean; AmountRoundingPrecision: Decimal; var TaxArea: Record "Tax Area")
    var
        TaxJurisdiction: Record "Tax Jurisdiction";
        RemTaxAmt: Decimal;
        PrevTaxJurisdictionCode: Code[10];
    begin
        RemTaxAmt := 0;
        PrevTaxJurisdictionCode := '';
        TempSalesTaxAmountLine.Reset();
        SummarizedSalesTaxAmtLine.DeleteAll();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                Clear(SummarizedSalesTaxAmtLine);
                case TaxCountry of
                    TaxCountry::US:
                        begin
                            SummarizedSalesTaxAmtLine."Tax Area Code for Key" := TempSalesTaxAmountLine."Tax Area Code for Key";
                            if TaxArea.Code <> SummarizedSalesTaxAmtLine."Tax Area Code for Key" then
                                TaxArea.Get(SummarizedSalesTaxAmtLine."Tax Area Code for Key");
                            SummarizedSalesTaxAmtLine."Print Description" := TaxArea.Description;
                        end;
                    TaxCountry::CA:
                        begin
                            SummarizedSalesTaxAmtLine."Tax Jurisdiction Code" := TempSalesTaxAmountLine."Tax Jurisdiction Code";
                            if TaxJurisdiction.Code <> SummarizedSalesTaxAmtLine."Tax Jurisdiction Code" then
                                TaxJurisdiction.Get(SummarizedSalesTaxAmtLine."Tax Jurisdiction Code");
                            SummarizedSalesTaxAmtLine."Print Order" := TaxJurisdiction."Print Order";
                            SummarizedSalesTaxAmtLine."Print Description" := TaxJurisdiction."Print Description";
                            if StrPos(SummarizedSalesTaxAmtLine."Print Description", '%1') <> 0 then
                                SummarizedSalesTaxAmtLine."Tax %" := TempSalesTaxAmountLine."Tax %";
                        end;
                end;
                if not SummarizedSalesTaxAmtLine.Find('=') then
                    SummarizedSalesTaxAmtLine.Insert();
                if (TempSalesTaxAmountLine."Tax Difference" <> 0) or
                   (TempSalesTaxAmountLine."Tax Type" = TempSalesTaxAmountLine."Tax Type"::"Excise Tax")
                then
                    SummarizedSalesTaxAmtLine."Tax Amount" += TempSalesTaxAmountLine."Tax Amount"
                else
                    SummarizedSalesTaxAmtLine."Tax Amount" += TempSalesTaxAmountLine."Tax Base Amount FCY" * TempSalesTaxAmountLine."Tax %" / 100;
                SummarizedSalesTaxAmtLine.Modify();
            until TempSalesTaxAmountLine.Next() = 0;

        SummarizedSalesTaxAmtLine.SetRange("Tax Amount", 0);
        SummarizedSalesTaxAmtLine.DeleteAll();
        SummarizedSalesTaxAmtLine.SetRange("Tax Amount");

        if SummarizedSalesTaxAmtLine.FindSet() then
            repeat
                if (SummarizedSalesTaxAmtLine."Tax Jurisdiction Code" <> PrevTaxJurisdictionCode) and RoundByJurisdiction then begin
                    PrevTaxJurisdictionCode := SummarizedSalesTaxAmtLine."Tax Jurisdiction Code";
                    RemTaxAmt := 0;
                end;
                if TaxCountry = TaxCountry::CA then
                    SummarizedSalesTaxAmtLine."Tax Amount" := Round(SummarizedSalesTaxAmtLine."Tax Amount", AmountRoundingPrecision)
                else begin
                    SummarizedSalesTaxAmtLine."Tax Amount" += RemTaxAmt;
                    RemTaxAmt := SummarizedSalesTaxAmtLine."Tax Amount" - Round(SummarizedSalesTaxAmtLine."Tax Amount", AmountRoundingPrecision);
                    SummarizedSalesTaxAmtLine."Tax Amount" -= RemTaxAmt;
                end;
                SummarizedSalesTaxAmtLine.Modify();
            until SummarizedSalesTaxAmtLine.Next() = 0;

        SummarizedSalesTaxAmtLine.SetRange("Tax Amount", 0);
        SummarizedSalesTaxAmtLine.DeleteAll();
        SummarizedSalesTaxAmtLine.SetRange("Tax Amount");
    end;

    procedure RoundTaxAmount(var SalesTaxAmountLine: Record "Sales Tax Amount Line"; RoundTax: Option "To Nearest",Up,Down; TotalTaxAmount: Decimal; TaxAreaCode: Code[20]; TaxGroupCode: Code[20])
    var
        RoundedAmount: Decimal;
        RoundingError: Decimal;
    begin
        if (RoundTax = RoundTax::"To Nearest") or (TotalTaxAmount = 0) then
            exit;
        RoundedAmount := 0;
        case RoundTax of
            RoundTax::Up:
                RoundedAmount := Round(TotalTaxAmount, 0.01, '>');
            RoundTax::Down:
                RoundedAmount := Round(TotalTaxAmount, 0.01, '<');
        end;
        RoundingError := RoundedAmount - TotalTaxAmount;
        SalesTaxAmountLine.Reset();
        SalesTaxAmountLine.SetRange("Tax Area Code for Key", TaxAreaCode);
        SalesTaxAmountLine.SetRange("Tax Group Code", TaxGroupCode);
        SalesTaxAmountLine.SetRange("Is Report-to Jurisdiction", true);
        if SalesTaxAmountLine.FindFirst() then begin
            SalesTaxAmountLine.Delete();
            SalesTaxAmountLine."Tax Amount" := SalesTaxAmountLine."Tax Amount" + RoundingError;
            SalesTaxAmountLine."Amount Including Tax" := SalesTaxAmountLine."Tax Amount" + SalesTaxAmountLine."Tax Base Amount";
            if SalesTaxAmountLine."Tax Type" = SalesTaxAmountLine."Tax Type"::"Excise Tax" then
                SalesTaxAmountLine."Tax %" := 0
            else
                if SalesTaxAmountLine."Tax Base Amount" <> 0 then
                    SalesTaxAmountLine."Tax %" := 100 * (SalesTaxAmountLine."Amount Including Tax" - SalesTaxAmountLine."Tax Base Amount") / SalesTaxAmountLine."Tax Base Amount";
            SalesTaxAmountLine.Insert();
        end;
    end;
}
