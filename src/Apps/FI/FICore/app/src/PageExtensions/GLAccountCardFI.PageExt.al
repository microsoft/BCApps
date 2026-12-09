// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Account;

using Microsoft.Finance.GeneralLedger.Reports;
#if not CLEAN30
using Microsoft.Localization.FI;
#endif

pageextension 13513 "G/L Account Card FI" extends "G/L Account Card"
{
    actions
    {
#if not CLEAN30
#pragma warning disable AL0432
        modify("G/L Register FI")
        {
            Visible = not FeatureEnabled;
        }
#pragma warning restore AL0432
#endif
        addafter(Action1900210206)
        {
            action(FIGLRegister)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'G/L Register FI';
                Image = GLRegisters;
                RunObject = report "FI G/L Register";
                ToolTip = 'View posted general ledger entries sorted and divided by each register. You can use filters to define the fields to include in the report.';
#if not CLEAN30
                Visible = FeatureEnabled;
#endif
            }
        }
    }

#if not CLEAN30
    trigger OnOpenPage()
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
    begin
        FeatureEnabled := FICoreFeatureManagement.IsGLRegisterEnabled();
    end;

    var
        FeatureEnabled: Boolean;
#endif
}
