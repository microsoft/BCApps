// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.Core;

using System.Upgrade;

codeunit 13523 "FI Core Upgrade Tags"
{
    Access = Internal;

    procedure GetCompanyDocumentsUpgradeTag(): Code[250]
    begin
        exit('MS-FICompanyLegalDocuments-20261219');
    end;

    procedure GetGLRegisterUpgradeTag(): Code[250]
    begin
        exit('MS-FIGLRegisterUpgradeTag-20261208');
    end;

    procedure SetUpgradeTag(UpgradeTagCode: Code[250])
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if not UpgradeTag.HasUpgradeTag(UpgradeTagCode) then
            UpgradeTag.SetUpgradeTag(UpgradeTagCode);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", OnGetPerCompanyUpgradeTags, '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetGLRegisterUpgradeTag());
        PerCompanyUpgradeTags.Add(GetCompanyDocumentsUpgradeTag());
    end;
}
