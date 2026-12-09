// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

codeunit 13519 "FI G/L Register Launcher"
{
    trigger OnRun()
#if not CLEAN30
    var
        FIGLRegisterFeature: Codeunit "FI G/L Register Feature";
#endif
    begin
#if not CLEAN30
        if not FIGLRegisterFeature.IsEnabled() then begin
#pragma warning disable AL0432
            Report.Run(Report::"G/L Register FI", true);
#pragma warning restore AL0432
            exit;
        end;
#endif
        Report.Run(Report::"FI G/L Register", true);
    end;
}
