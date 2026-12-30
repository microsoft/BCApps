// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Calculation;

using Microsoft.Foundation.Enums;
using Microsoft.Purchases.Document;

table 6266 "Non-Ded. VAT Group"
{
    Access = Internal;
    Caption = 'Non-Deductible VAT Group';
    DataClassification = CustomerContent;
    TableType = Temporary;

    fields
    {
        field(1; "VAT %"; Decimal)
        {
            Caption = 'VAT %';
        }
        field(2; "VAT Base"; Decimal)
        {
            Caption = 'VAT Base';
        }
        field(3; "VAT Amount"; Decimal)
        {
            Caption = 'VAT Amount';
        }
        field(4; "Amount Including VAT"; Decimal)
        {
            Caption = 'Amount Including VAT';
        }
        field(5; "VAT Identifier"; Code[20])
        {
            Caption = 'VAT Identifier';
        }
        field(6; "Line Amount"; Decimal)
        {
            Caption = 'Line Amount';
        }
        field(7; "Inv. Disc. Base Amount"; Decimal)
        {
            Caption = 'Invoice Discount Base Amount';
        }
        field(8; "Invoice Discount Amount"; Decimal)
        {
            Caption = 'Invoice Discount Amount';
        }
        field(9; "VAT Calculation Type"; Enum "Tax Calculation Type")
        {
            Caption = 'VAT Calculation Type';
        }
        field(10; "Tax Group Code"; Code[20])
        {
            Caption = 'Tax Group Code';
        }
        field(11; Quantity; Decimal)
        {
            Caption = 'Quantity';
        }
        field(12; Modified; Boolean)
        {
            Caption = 'Modified';
        }
        field(13; "Use Tax"; Boolean)
        {
            Caption = 'Use Tax';
        }
        field(14; "Calculated VAT Amount"; Decimal)
        {
            Caption = 'Calculated VAT Amount';
        }
        field(15; "VAT Difference"; Decimal)
        {
            Caption = 'VAT Difference';
        }
        field(16; Positive; Boolean)
        {
            Caption = 'Positive';
        }
        field(17; "Includes Prepayment"; Boolean)
        {
            Caption = 'Includes Prepayment';
        }
        field(18; "VAT Clause Code"; Code[20])
        {
            Caption = 'VAT Clause Code';
        }
        field(19; "Tax Category"; Code[10])
        {
            Caption = 'Tax Category';
        }
        field(100; "Document Type"; Enum "Purchase Document Type")
        {
            Caption = 'Document Type';
        }
        field(101; "Document No."; Code[20])
        {
            Caption = 'Document No.';
        }
        field(102; "Quantity Type"; Option)
        {
            Caption = 'Quantity Type';
            OptionMembers = General,Invoicing,Shipping;
        }
        field(103; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
        }
        field(104; "Source Company"; Text[30])
        {
            Caption = 'Source Company';
        }
        field(105; "Source Filters"; Text[2048])
        {
            Caption = 'Source Filters';
        }
        field(106; "Prices Including VAT"; Boolean)
        {
            Caption = 'Prices Including VAT';
        }
        field(107; "VAT Base Discount %"; Decimal)
        {
            Caption = 'VAT Base Discount %';
        }
        field(108; "Currency Factor"; Decimal)
        {
            Caption = 'Currency Factor';
        }
        field(109; "Posting Date"; Date)
        {
            Caption = 'Posting Date';
        }
        field(110; "Tax Area Code"; Code[20])
        {
            Caption = 'Tax Area Code';
        }
        field(111; "Tax Liable"; Boolean)
        {
            Caption = 'Tax Liable';
        }
        field(112; "Source Invoice Discount"; Decimal)
        {
            Caption = 'Source Invoice Discount';
        }
        field(113; "Source VAT Difference"; Decimal)
        {
            Caption = 'Source VAT Difference';
        }
        field(114; "Source Non-Ded. VAT Diff."; Decimal)
        {
            Caption = 'Source Non-Deductible VAT Difference';
        }
        field(115; "Taxable Base"; Decimal)
        {
            Caption = 'Taxable Base';
        }
        field(116; "Divided VAT Base"; Decimal)
        {
            Caption = 'Divided VAT Base';
        }
        field(117; "Divided VAT Amount"; Decimal)
        {
            Caption = 'Divided VAT Amount';
        }
        field(118; "Divided Amount Incl. VAT"; Decimal)
        {
            Caption = 'Divided Amount Including VAT';
        }
        field(119; "Divided Non-Ded. VAT Base"; Decimal)
        {
            Caption = 'Divided Non-Deductible VAT Base';
        }
        field(120; "Divided Non-Ded. VAT Amount"; Decimal)
        {
            Caption = 'Divided Non-Deductible VAT Amount';
        }
        field(121; "Divided Invoice Discount"; Decimal)
        {
            Caption = 'Divided Invoice Discount';
        }
        field(122; "Source Group Line Amount"; Decimal)
        {
            Caption = 'Source Group Line Amount';
        }
        field(123; "Source Group Quantity"; Decimal)
        {
            Caption = 'Source Group Quantity';
        }
        field(124; "Source Group VAT Base"; Decimal)
        {
            Caption = 'Source Group VAT Base';
        }
        field(125; "Source Group Amount Incl. VAT"; Decimal)
        {
            Caption = 'Source Group Amount Including VAT';
        }
        field(126; "Source Table ID"; Integer)
        {
            Caption = 'Source Table ID';
        }
        field(6200; "Non-Deductible VAT %"; Decimal)
        {
            Caption = 'Non-Deductible VAT %';
        }
        field(6201; "Non-Deductible VAT Base"; Decimal)
        {
            Caption = 'Non-Deductible VAT Base';
        }
        field(6202; "Non-Deductible VAT Amount"; Decimal)
        {
            Caption = 'Non-Deductible VAT Amount';
        }
        field(6203; "Calc. Non-Ded. VAT Amount"; Decimal)
        {
            Caption = 'Calculated Non-Deductible VAT Amount';
        }
        field(6204; "Deductible VAT Base"; Decimal)
        {
            Caption = 'Deductible VAT Base';
        }
        field(6205; "Deductible VAT Amount"; Decimal)
        {
            Caption = 'Deductible VAT Amount';
        }
        field(6206; "Non-Deductible VAT Diff."; Decimal)
        {
            Caption = 'Non-Deductible VAT Difference';
        }
        field(6250; Captured; Boolean)
        {
            Caption = 'Captured';
        }
        field(6251; "Captured Rate"; Decimal)
        {
            Caption = 'Captured Rate';
        }
    }

    keys
    {
        key(Key1; "VAT Identifier", "VAT Calculation Type", "Tax Group Code", "Use Tax", Positive, Captured, "Captured Rate")
        {
            Clustered = true;
        }
    }

    internal procedure SetEnvelopeFilter(TempVATAmountLine: Record "VAT Amount Line")
    begin
        Reset();
        SetRange("VAT Identifier", TempVATAmountLine."VAT Identifier");
        SetRange("VAT Calculation Type", TempVATAmountLine."VAT Calculation Type");
        SetRange("Tax Group Code", TempVATAmountLine."Tax Group Code");
        SetRange("Use Tax", TempVATAmountLine."Use Tax");
        SetRange(Positive, TempVATAmountLine.Positive);
    end;
}
