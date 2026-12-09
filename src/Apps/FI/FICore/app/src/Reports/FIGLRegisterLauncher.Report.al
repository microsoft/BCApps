// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

report 13525 "FI G/L Register Launcher"
{
    ApplicationArea = Basic, Suite;
    Caption = 'G/L Register FI';
    ProcessingOnly = true;
    UsageCategory = None;
    UseRequestPage = false;

    trigger OnPreReport()
    var
        FIGLRegisterLauncher: Codeunit "FI G/L Register Launcher";
    begin
        FIGLRegisterLauncher.Run();
    end;
}
