// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Company;

using Microsoft.Finance.Core;

pageextension 13544 "Company Information FI" extends "Company Information"
{
    layout
    {
        addafter("Contact Person")
        {
#if not CLEAN30
#pragma warning disable AL0801
#endif
            field(RegisteredHomeCityFI; Rec."Registered Home City")
#if not CLEAN30
#pragma warning restore AL0801
#endif
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Registered Home City';
                ToolTip = 'Specifies the registered home city for the company.';
                Visible = CompanyDocumentsEnabled;
            }
        }
        addafter("VAT Registration No.")
        {
#if not CLEAN30
#pragma warning disable AL0801
#endif
            field(BusinessIdentityCodeFI; Rec."Business Identity Code")
#if not CLEAN30
#pragma warning restore AL0801
#endif
            {
                ApplicationArea = Basic, Suite;
                Caption = 'Business Identity Code';
                ToolTip = 'Specifies the company''s business identity code. This code can be used as a qualifier for Finnish payments.';
                Visible = CompanyDocumentsEnabled;
            }
        }
    }

    trigger OnOpenPage()
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        CompanyDocumentsEnabled := FICoreFeatureManagement.IsCompanyDocumentsEnabled();
    end;

    var
        CompanyDocumentsEnabled: Boolean;
}
