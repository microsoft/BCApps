// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Finance.Currency;

page 581 "Document Sales Tax Lines"
{
    Caption = 'Sales Tax Details (LCY)';
    PageType = ListPart;
    SourceTable = "Sales Tax Amount Line";
    SourceTableTemporary = true;
    InsertAllowed = false;
    DeleteAllowed = false;

    layout
    {
        area(Content)
        {
            repeater(Lines)
            {
                field("Tax Area Code"; Rec."Tax Area Code")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the tax area used for the calculation.';
                }
                field("Tax Jurisdiction Code"; Rec."Tax Jurisdiction Code")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the tax jurisdiction. A blank jurisdiction identifies invoice rounding.';
                }
                field("Tax Group Code"; Rec."Tax Group Code")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies the tax group used for the calculation.';
                }
                field("Tax %"; Rec."Tax %")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the effective tax percentage.';
                }
                field("Tax Base Amount"; Rec."Tax Base Amount")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the tax base in local currency.';
                }
                field("Use Tax"; Rec."Use Tax")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies whether the tax is payable to the tax authority instead of the vendor.';
                }
                field("Expense/Capitalize"; Rec."Expense/Capitalize")
                {
                    ApplicationArea = Basic, Suite;
                    Editable = false;
                    ToolTip = 'Specifies whether the tax is included in the cost of the purchase.';
                }
                field("Tax Amount"; Rec."Tax Amount")
                {
                    ApplicationArea = Basic, Suite;
                    DecimalPlaces = 2 : 5;
                    Editable = TaxAmountEditable;
                    ToolTip = 'Specifies the tax in local currency. Changes are saved as tax differences for this jurisdiction.';

                    trigger OnValidate()
                    begin
                        CheckTaxDifferences();
                        Rec."Amount Including Tax" := Rec."Tax Base Amount" + Rec."Tax Amount";
                        Rec.Modified := true;
                        Rec.Modify();
                        CurrPage.Update(false);
                    end;
                }
                field("Tax Difference"; Rec."Tax Difference")
                {
                    ApplicationArea = Basic, Suite;
                    ToolTip = 'Specifies the manual adjustment in local currency.';
                }
            }
        }
    }

    trigger OnAfterGetRecord()
    begin
        TaxAmountEditable := AllowTaxDifference and (Rec."Tax Jurisdiction Code" <> '');
    end;

    trigger OnModifyRecord(): Boolean
    begin
        Rec.Modify();
        CurrPage.Update(false);
        exit(false);
    end;

    var
        AllowTaxDifference: Boolean;
        TaxAmountEditable: Boolean;
        MaxTaxDifference: Decimal;
        TaxDifferenceLimitErr: Label 'The total tax difference must not exceed %1 in local currency.', Comment = '%1 = maximum tax difference in LCY';
        MissingCurrencyFactorErr: Label 'Specify a nonzero currency factor for the document before calculating sales tax.';

    procedure SetLines(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary; CurrencyCode: Code[10]; CurrencyFactor: Decimal; NewAllowTaxDifference: Boolean)
    var
        Currency: Record Currency;
    begin
        AllowTaxDifference := NewAllowTaxDifference;
        Currency.Initialize(CurrencyCode);
        MaxTaxDifference := Currency."Max. VAT Difference Allowed";
        if CurrencyCode <> '' then begin
            if CurrencyFactor = 0 then
                Error(MissingCurrencyFactorErr);
            MaxTaxDifference /= CurrencyFactor;
        end;
        Rec.Reset();
        Rec.DeleteAll();
        TempSalesTaxAmountLine.Reset();
        if TempSalesTaxAmountLine.FindSet() then
            repeat
                Rec := TempSalesTaxAmountLine;
                Rec.Insert();
            until TempSalesTaxAmountLine.Next() = 0;
        CurrPage.Update(false);
    end;

    procedure GetLines(var TempSalesTaxAmountLine: Record "Sales Tax Amount Line" temporary)
    var
        TempSourceLine: Record "Sales Tax Amount Line" temporary;
    begin
        TempSalesTaxAmountLine.Reset();
        TempSalesTaxAmountLine.DeleteAll();
        TempSourceLine.Copy(Rec, true);
        TempSourceLine.Reset();
        if TempSourceLine.FindSet() then
            repeat
                TempSalesTaxAmountLine := TempSourceLine;
                TempSalesTaxAmountLine.Insert();
            until TempSourceLine.Next() = 0;
    end;

    local procedure CheckTaxDifferences()
    var
        TempSourceLine: Record "Sales Tax Amount Line" temporary;
        TotalDifference: Decimal;
    begin
        if not AllowTaxDifference or (Rec."Tax Jurisdiction Code" = '') then
            Rec.TestField("Tax Difference", 0);
        TotalDifference := Abs(Rec."Tax Difference");
        TempSourceLine.Copy(Rec, true);
        TempSourceLine.Reset();
        if TempSourceLine.FindSet() then
            repeat
                if TempSourceLine.RecordId <> Rec.RecordId then
                    TotalDifference += Abs(TempSourceLine."Tax Difference");
            until TempSourceLine.Next() = 0;
        if TotalDifference > MaxTaxDifference then
            Error(TaxDifferenceLimitErr, MaxTaxDifference);
    end;
}
