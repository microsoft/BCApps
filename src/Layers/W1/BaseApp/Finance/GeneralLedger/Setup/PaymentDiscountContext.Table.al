// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

table 358 "Payment Discount Context"
{
    Access = Internal;
    Caption = 'Payment Discount Context';
    DataClassification = CustomerContent;

    fields
    {
        field(1; ID; Guid)
        {
            Caption = 'ID';
            Editable = false;
            ToolTip = 'Specifies the identifier of the captured payment discount context.';
        }
        field(2; Method; Enum "Payment Discount Method")
        {
            Caption = 'Method';
            Editable = false;
            ToolTip = 'Specifies the captured payment discount calculation method.';
        }
        field(3; Combination; Enum "Discount Combination")
        {
            Caption = 'Combination';
            Editable = false;
            ToolTip = 'Specifies the captured combination of line, invoice, and payment discounts.';
        }
        field(4; "Pmt. Disc. Excl. VAT"; Boolean)
        {
            Caption = 'Pmt. Disc. Excl. VAT';
            Editable = false;
            ToolTip = 'Specifies whether the captured setup calculates payment discounts excluding VAT.';
        }
        field(5; "Adjust for Payment Disc."; Boolean)
        {
            Caption = 'Adjust for Payment Disc.';
            Editable = false;
            ToolTip = 'Specifies whether the captured setup adjusts VAT for payment discounts.';
        }
        field(6; "VAT Tolerance %"; Decimal)
        {
            Caption = 'VAT Tolerance %';
            DecimalPlaces = 0 : 5;
            Editable = false;
            MaxValue = 100;
            MinValue = 0;
            ToolTip = 'Specifies the VAT tolerance percentage captured for payment discount calculations.';
        }
        field(7; "Global Calculation Selected"; Boolean)
        {
            Caption = 'Global Calculation Selected';
            Editable = false;
            ToolTip = 'Specifies whether the document was initialized from an explicitly configured global payment discount setup instead of the effective legacy setup.';
        }
    }

    keys
    {
        key(Key1; ID)
        {
            Clustered = true;
        }
    }
}
