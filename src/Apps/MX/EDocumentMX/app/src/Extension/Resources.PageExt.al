// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.EServices.EDocument.Interfactura;

using Microsoft.Projects.Resources.Resource;

pageextension 3354 Resources extends "Resource Card"
{
    layout
    {
        addlast(content)
        {
            group("Electronic Document")
            {
                Caption = 'Electronic Document';
                Visible = MXFeatureEnabled;

                field("SAT Classification Code"; Rec."SAT Classification Code")
                {
                    ApplicationArea = All;
                    ToolTip = 'Specifies the classification code required for reporting to the Mexican tax authorities (SAT).';
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        MXEDocumentFeature: Codeunit "MX E-Document Feature";
    begin
        MXFeatureEnabled := MXEDocumentFeature.IsEnabled();
    end;

    var
        MXFeatureEnabled: Boolean;
}
