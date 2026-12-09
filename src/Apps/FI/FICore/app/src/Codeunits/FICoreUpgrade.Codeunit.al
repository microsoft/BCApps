// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Localization.FI;

codeunit 13522 "FI Core Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    begin
#if CLEAN30
        UpgradeGLRegister();
#endif
    end;

#if CLEAN30
    local procedure UpgradeGLRegister()
    var
        FICoreUpgradeTags: Codeunit "FI Core Upgrade Tags";
    begin
        FICoreUpgradeTags.SetUpgradeTag(FICoreUpgradeTags.GetGLRegisterUpgradeTag());
    end;
#endif
}
