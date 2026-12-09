// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

table 10020 "Sales Tax Prepayment Buffer"
{
    Access = Internal;
    Caption = 'Sales Tax Prepayment Buffer';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Document Area"; Enum "Sales Tax Document Area")
        {
            Caption = 'Document Area';
        }
        field(2; "Order No."; Code[20])
        {
            Caption = 'Order No.';
        }
        field(3; "Order Line No."; Integer)
        {
            Caption = 'Order Line No.';
        }
        field(4; "Tax Area Code"; Code[20])
        {
            Caption = 'Tax Area Code';
            TableRelation = "Tax Area";
        }
        field(5; "Tax Area Code for Key"; Code[20])
        {
            Caption = 'Tax Area Code for Key';
        }
        field(6; "Tax Jurisdiction Code"; Code[10])
        {
            Caption = 'Tax Jurisdiction Code';
            TableRelation = "Tax Jurisdiction";
        }
        field(7; "Tax Group Code"; Code[20])
        {
            Caption = 'Tax Group Code';
            TableRelation = "Tax Group";
        }
        field(8; "Expense/Capitalize"; Boolean)
        {
            Caption = 'Expense/Capitalize';
        }
        field(9; "Use Tax"; Boolean)
        {
            Caption = 'Use Tax';
        }
        field(10; "Tax %"; Decimal)
        {
            Caption = 'Tax %';
            DecimalPlaces = 0 : 5;
        }
        field(11; "Tax Amount"; Decimal)
        {
            Caption = 'Tax Amount';
        }
        field(12; "Tax Amount FCY"; Decimal)
        {
            Caption = 'Tax Amount FCY';
        }
        field(13; "Tax Base Amount"; Decimal)
        {
            Caption = 'Tax Base Amount';
        }
        field(14; "Tax Base Amount FCY"; Decimal)
        {
            Caption = 'Tax Base Amount FCY';
        }
        field(15; "Deducted Tax Amount"; Decimal)
        {
            Caption = 'Deducted Tax Amount';
        }
        field(16; "Deducted Tax Amount FCY"; Decimal)
        {
            Caption = 'Deducted Tax Amount FCY';
        }
        field(17; "Deducted Tax Base Amount"; Decimal)
        {
            Caption = 'Deducted Tax Base Amount';
        }
        field(18; "Deducted Tax Base Amount FCY"; Decimal)
        {
            Caption = 'Deducted Tax Base Amount FCY';
        }
        field(19; "G/L Account No."; Code[20])
        {
            Caption = 'G/L Account No.';
        }
        field(20; "Dimension Set ID"; Integer)
        {
            Caption = 'Dimension Set ID';
        }
        field(21; "Job No."; Code[20])
        {
            Caption = 'Project No.';
        }
    }

    keys
    {
        key(PK; "Document Area", "Order No.", "Order Line No.", "Tax Area Code for Key", "Tax Jurisdiction Code", "Tax Group Code", "Expense/Capitalize", "Use Tax")
        {
            Clustered = true;
        }
    }
}
