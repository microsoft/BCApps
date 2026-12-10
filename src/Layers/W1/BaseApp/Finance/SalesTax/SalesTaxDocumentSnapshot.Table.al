// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.SalesTax;

using Microsoft.Foundation.Enums;

table 10023 "Sales Tax Document Snapshot"
{
    Access = Internal;
    Caption = 'Sales Tax Document Snapshot';
    DataClassification = CustomerContent;

    fields
    {
        field(1; "Tax Area Code"; Code[20])
        {
            Caption = 'Tax Area Code';
        }
        field(2; "Tax Jurisdiction Code"; Code[10])
        {
            Caption = 'Tax Jurisdiction Code';
        }
        field(3; "Tax %"; Decimal)
        {
            Caption = 'Tax %';
            DecimalPlaces = 0 : 5;
        }
        field(4; "Tax Base Amount"; Decimal)
        {
            Caption = 'Tax Base Amount';
        }
        field(5; "Tax Amount"; Decimal)
        {
            Caption = 'Tax Amount';
        }
        field(6; "Amount Including Tax"; Decimal)
        {
            Caption = 'Amount Including Tax';
        }
        field(7; "Line Amount"; Decimal)
        {
            Caption = 'Line Amount';
        }
        field(10; "Tax Group Code"; Code[20])
        {
            Caption = 'Tax Group Code';
        }
        field(11; Quantity; Decimal)
        {
            Caption = 'Quantity';
            DecimalPlaces = 0 : 5;
        }
        field(13; "Use Tax"; Boolean)
        {
            Caption = 'Use Tax';
        }
        field(15; "Tax Difference"; Decimal)
        {
            Caption = 'Tax Difference';
        }
        field(16; "Tax Type"; Option)
        {
            Caption = 'Tax Type';
            OptionMembers = "Sales and Use Tax","Excise Tax","Sales Tax Only","Use Tax Only";
            OptionCaption = 'Sales and Use Tax,Excise Tax,Sales Tax Only,Use Tax Only';
        }
        field(17; "Tax Liable"; Boolean)
        {
            Caption = 'Tax Liable';
        }
        field(20; "Tax Area Code for Key"; Code[20])
        {
            Caption = 'Tax Area Code for Key';
        }
        field(25; "Invoice Discount Amount"; Decimal)
        {
            Caption = 'Invoice Discount Amount';
        }
        field(200; "Document Area"; Enum "Sales Tax Document Area")
        {
            Caption = 'Document Area';
        }
        field(201; Posted; Boolean)
        {
            Caption = 'Posted';
        }
        field(202; "Document Type"; Integer)
        {
            Caption = 'Document Type';
        }
        field(203; "Document No."; Code[20])
        {
            Caption = 'Document No.';
        }
        field(204; "Entry Type"; Option)
        {
            Caption = 'Entry Type';
            OptionMembers = Document,Tax,Line,Prepayment;
            OptionCaption = 'Document,Tax,Line,Prepayment';
        }
        field(205; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
        }
        field(206; "Source Invoice No."; Code[20])
        {
            Caption = 'Source Invoice No.';
        }
        field(207; "Source Line No."; Integer)
        {
            Caption = 'Source Line No.';
        }
        field(208; "Reversed By Doc. No."; Code[20])
        {
            Caption = 'Reversed By Doc. No.';
        }
        field(209; Ready; Boolean)
        {
            Caption = 'Ready';
        }
        field(210; "Currency Code"; Code[10])
        {
            Caption = 'Currency Code';
        }
        field(211; "Currency Factor"; Decimal)
        {
            Caption = 'Currency Factor';
            DecimalPlaces = 0 : 15;
        }
        field(212; "Calculation Mode"; Enum "Sales Tax Calculation Mode")
        {
            Caption = 'Calculation Mode';
        }
        field(213; "Expense Amount FCY"; Decimal)
        {
            Caption = 'Expense Amount FCY';
        }
        field(214; "Line Type"; Integer)
        {
            Caption = 'Line Type';
        }
        field(215; "No."; Code[20])
        {
            Caption = 'No.';
        }
        field(216; "Dimension Set ID"; Integer)
        {
            Caption = 'Dimension Set ID';
        }
        field(217; "Quantity (Base)"; Decimal)
        {
            Caption = 'Quantity (Base)';
            DecimalPlaces = 0 : 5;
        }
        field(218; "VAT Calculation Type"; Enum "Tax Calculation Type")
        {
            Caption = 'VAT Calculation Type';
        }
        field(219; "VAT Identifier"; Code[20])
        {
            Caption = 'VAT Identifier';
        }
        field(220; "VAT Bus. Posting Group"; Code[20])
        {
            Caption = 'VAT Bus. Posting Group';
        }
        field(221; "VAT Prod. Posting Group"; Code[20])
        {
            Caption = 'VAT Prod. Posting Group';
        }
        field(222; "Prepayment Line"; Boolean)
        {
            Caption = 'Prepayment Line';
        }
        field(223; "Order No."; Code[20])
        {
            Caption = 'Order No.';
        }
        field(224; "Order Line No."; Integer)
        {
            Caption = 'Order Line No.';
        }
        field(225; "Prepayment Amount"; Decimal)
        {
            Caption = 'Prepayment Amount';
        }
        field(226; "Prepayment Amount LCY"; Decimal)
        {
            Caption = 'Prepayment Amount LCY';
        }
        field(227; "G/L Account No."; Code[20])
        {
            Caption = 'G/L Account No.';
        }
        field(228; "Job No."; Code[20])
        {
            Caption = 'Project No.';
        }
        field(229; "Reused By Doc. No."; Code[20])
        {
            Caption = 'Reused By Doc. No.';
        }
        field(230; Amount; Decimal)
        {
            Caption = 'Amount';
        }
        field(231; "Amount Including VAT"; Decimal)
        {
            Caption = 'Amount Including VAT';
        }
        field(232; "VAT Base Amount"; Decimal)
        {
            Caption = 'VAT Base Amount';
        }
        field(233; "VAT %"; Decimal)
        {
            Caption = 'VAT %';
            DecimalPlaces = 0 : 5;
        }
        field(234; "Prepmt. Rounding Amount LCY"; Decimal)
        {
            Caption = 'Prepmt. Rounding Amount LCY';
        }
        field(235; "Prepmt. VAT Rounding LCY"; Decimal)
        {
            Caption = 'Prepmt. VAT Rounding LCY';
        }
        field(236; "Prepayment %"; Decimal)
        {
            Caption = 'Prepayment %';
            DecimalPlaces = 0 : 5;
        }
        field(10010; "Expense/Capitalize"; Boolean)
        {
            Caption = 'Expense/Capitalize';
        }
        field(10020; "Print Order"; Integer)
        {
            Caption = 'Print Order';
        }
        field(10030; "Print Description"; Text[100])
        {
            Caption = 'Print Description';
        }
        field(10040; "Calculation Order"; Integer)
        {
            Caption = 'Calculation Order';
        }
        field(10041; "Round Tax"; Option)
        {
            Caption = 'Round Tax';
            OptionMembers = "To Nearest",Up,Down;
            OptionCaption = 'To Nearest,Up,Down';
        }
        field(10042; "Is Report-to Jurisdiction"; Boolean)
        {
            Caption = 'Is Report-to Jurisdiction';
        }
        field(10043; Positive; Boolean)
        {
            Caption = 'Positive';
        }
        field(10044; "Tax Base Amount FCY"; Decimal)
        {
            Caption = 'Tax Base Amount FCY';
        }
        field(10045; "Tax Amount FCY"; Decimal)
        {
            Caption = 'Tax Amount FCY';
        }
        field(10046; "Tax Amounts Specified"; Boolean)
        {
            Caption = 'Tax Amounts Specified';
        }
        field(10047; "Posting Account No."; Code[20])
        {
            Caption = 'Posting Account No.';
        }
        field(10048; "Tax Allocation Entry No."; Integer)
        {
            Caption = 'Tax Allocation Entry No.';
        }
        field(10049; "Recorded Tax Area Key"; Code[20])
        {
            Caption = 'Recorded Tax Area Key';
        }
    }

    keys
    {
        key(PK; Posted, "Document Area", "Document Type", "Document No.", "Entry Type", "Entry No.")
        {
            Clustered = true;
        }
    }
}
