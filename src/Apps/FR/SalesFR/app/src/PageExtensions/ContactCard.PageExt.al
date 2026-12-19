// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Sales.SalesFR;

using Microsoft.CRM.Contact;
using Microsoft.Foundation.Registration;

pageextension 10812 "Contact Card" extends "Contact Card"
{
    layout
    {
        addafter("APE Code")
        {

            field("SIREN No. FR"; Rec."SIREN No. FR")
            {
                ApplicationArea = Basic, Suite;
                ToolTip = 'Specifies the SIREN No. for the contact.';
#if not CLEAN30
                Visible = SalesFRFeatureEnabled and not GlobalRegistrationNumbersEnabled;
#else
                Visible = not GlobalRegistrationNumbersEnabled;
#endif
            }
        }
#if not CLEAN30
#pragma warning disable AL0432
        modify("SIREN No.")
        {
            Visible = not SalesFRFeatureEnabled and not GlobalRegistrationNumbersEnabled;
        }
#pragma warning restore AL0432
#endif
    }

    var
        GlobalRegistrationNumbersEnabled: Boolean;
#if not CLEAN30
        SalesFRFeatureEnabled: Boolean;
#endif

#pragma warning disable AL0432
    trigger OnOpenPage()
    var
        RegistrationNoFeature: Codeunit "Registration No. Feature";
#if not CLEAN30
        SalesFR: Codeunit "Sales FR";
#endif
    begin
        GlobalRegistrationNumbersEnabled := RegistrationNoFeature.IsEnabled();
#if not CLEAN30
        SalesFRFeatureEnabled := SalesFR.IsEnabled();
#endif
    end;
#pragma warning restore AL0432
}
