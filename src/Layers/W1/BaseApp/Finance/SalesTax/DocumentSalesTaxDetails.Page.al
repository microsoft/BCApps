// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

page 582 "Document Sales Tax Details"
{
    Caption = 'Sales Tax Details (LCY)';
    PageType = Card;

    layout
    {
        area(Content)
        {
            part(TaxLines; "Document Sales Tax Lines")
            {
                ApplicationArea = Basic, Suite;
            }
        }
    }

    trigger OnOpenPage()
    begin
        CurrPage.TaxLines.Page.SetLines(TempTaxLine, CurrencyCode, CurrencyFactor, AllowTaxDifference);
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        CurrPage.TaxLines.Page.GetLines(TempTaxLine);
        exit(true);
    end;

    var
        TempTaxLine: Record "Sales Tax Amount Line" temporary;
        CurrencyCode: Code[10];
        CurrencyFactor: Decimal;
        AllowTaxDifference: Boolean;

    procedure SetLines(
        var TempSourceTaxLine: Record "Sales Tax Amount Line" temporary;
        NewCurrencyCode: Code[10]; NewCurrencyFactor: Decimal; NewAllowTaxDifference: Boolean)
    begin
        CurrencyCode := NewCurrencyCode;
        CurrencyFactor := NewCurrencyFactor;
        AllowTaxDifference := NewAllowTaxDifference;
        TempTaxLine.Reset();
        TempTaxLine.DeleteAll();
        TempSourceTaxLine.Reset();
        if TempSourceTaxLine.FindSet() then
            repeat
                TempTaxLine := TempSourceTaxLine;
                TempTaxLine.Insert();
            until TempSourceTaxLine.Next() = 0;
    end;

    procedure GetLines(var TempTargetTaxLine: Record "Sales Tax Amount Line" temporary)
    begin
        TempTargetTaxLine.Reset();
        TempTargetTaxLine.DeleteAll();
        TempTaxLine.Reset();
        if TempTaxLine.FindSet() then
            repeat
                TempTargetTaxLine := TempTaxLine;
                TempTargetTaxLine.Insert();
            until TempTaxLine.Next() = 0;
    end;
}
