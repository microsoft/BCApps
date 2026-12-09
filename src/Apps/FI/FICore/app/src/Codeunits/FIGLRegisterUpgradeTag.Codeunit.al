// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.GeneralLedger.Reports;

using System.Upgrade;

codeunit 13523 "FI G/L Register Upgrade Tag"
{
    Access = Internal;

    procedure GetUpgradeTag(): Code[250]
    begin
        exit('MS-FIGLRegisterUpgradeTag-20261208');
    end;

    procedure SetUpgradeTag()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if not UpgradeTag.HasUpgradeTag(GetUpgradeTag()) then
            UpgradeTag.SetUpgradeTag(GetUpgradeTag());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", OnGetPerCompanyUpgradeTags, '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetUpgradeTag());
    end;
}
