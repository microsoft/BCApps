// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

#if not CLEAN30
using Microsoft.Finance.Core;
#endif

codeunit 13519 "FI G/L Register Launcher"
{
    Access = Internal;

    trigger OnRun()
#if not CLEAN30
    var
        FICoreFeatureManagement: Codeunit "FI Core Feature Management";
#endif
    begin
#if not CLEAN30
        if not FICoreFeatureManagement.IsGLRegisterEnabled() then begin
#pragma warning disable AL0432
            Report.Run(Report::"G/L Register FI", true);
#pragma warning restore AL0432
            exit;
        end;
#endif
        Report.Run(Report::"FI G/L Register", true);
    end;
}
