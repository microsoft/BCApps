// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Setup;

tableextension 10880 "Payment Discount Context ES" extends "Payment Discount Context"
{
    fields
    {
        field(10701; "Payment Discount Type ES"; Option)
        {
            Caption = 'Payment Discount Type ES';
            DataClassification = CustomerContent;
            Editable = false;
            OptionCaption = 'Full Amount,Pmt. Disc. Excl. VAT,Adjust for Payment Disc.,Calc. Pmt. Disc. on Lines';
            OptionMembers = "Full Amount","Pmt. Disc. Excl. VAT","Adjust for Payment Disc.","Calc. Pmt. Disc. on Lines";
            ToolTip = 'Specifies the original Spanish payment discount type, independently of the global VAT settings.';
        }
        field(10702; "Discount Calculation ES"; Option)
        {
            Caption = 'Discount Calculation ES';
            DataClassification = CustomerContent;
            Editable = false;
            OptionCaption = ' ,Line Disc. + Inv. Disc. + Payment Disc.,Line Disc. + Inv. Disc. * Payment Disc.,Line Disc. * Inv. Disc. + Payment Disc.,Line Disc. * Inv. Disc. * Payment Disc.';
            OptionMembers = " ","Line Disc. + Inv. Disc. + Payment Disc.","Line Disc. + Inv. Disc. * Payment Disc.","Line Disc. * Inv. Disc. + Payment Disc.","Line Disc. * Inv. Disc. * Payment Disc.";
            ToolTip = 'Specifies the original Spanish discount calculation option, including its legacy blank value.';
        }
        field(10703; "Legacy Setup Captured ES"; Boolean)
        {
            Caption = 'Legacy Setup Captured ES';
            DataClassification = CustomerContent;
            Editable = false;
            ToolTip = 'Specifies whether the original Spanish discount options were captured explicitly.';
        }
    }
}
