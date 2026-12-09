// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

#if CLEAN30
codeunit 13522 "Upgrade FI G/L Register"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    var
        FIGLRegisterUpgradeTag: Codeunit "FI G/L Register Upgrade Tag";
    begin
        FIGLRegisterUpgradeTag.SetUpgradeTag();
    end;
}
#endif
