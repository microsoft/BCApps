// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.RoleCenters;

using Microsoft.Finance.GeneralLedger.Reports;

pageextension 13514 "Accounting Manager RC FI" extends "Accounting Manager Role Center"
{
    actions
    {
#if not CLEAN30
#pragma warning disable AL0432
        modify("G/L &Register FI")
        {
            Visible = false;
        }
#pragma warning restore AL0432
#endif
        addafter("Balance Comp. - Prev. Y&ear")
        {
            action(FIGLRegister)
            {
                ApplicationArea = Basic, Suite;
                Caption = 'G/L &Register FI';
                Image = GLRegisters;
                RunObject = codeunit "FI G/L Register Launcher";
                ToolTip = 'View posted general ledger entries sorted and divided by each register. You can use filters to define the fields to include in the report.';
            }
        }
    }
}
