// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using System.Upgrade;

codeunit 20570 "Subc. Upgrade Tag Def. Ext."
{
    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetSubcontractingUpgradeTag());
        PerCompanyUpgradeTags.Add(GetReqWkshTemplateTypeUpgradeTag());
        PerCompanyUpgradeTags.Add(GetReqWkshTemplatePageUpgradeTag());
        PerCompanyUpgradeTags.Add(GetManualSetupCategoryUpgradeTag());
    end;

    internal procedure GetSubcontractingUpgradeTag(): Code[250]
    begin
        exit('MS-406123-Subcontracting-20260601');
    end;

    internal procedure GetReqWkshTemplateTypeUpgradeTag(): Code[250]
    begin
        exit('MS-644283-SubcReqWkshTemplTypeRenumber-20260803');
    end;

    internal procedure GetReqWkshTemplatePageUpgradeTag(): Code[250]
    begin
        exit('MS-647022-SubcReqWkshTemplPage-20261109');
    end;

    internal procedure GetManualSetupCategoryUpgradeTag(): Code[250]
    begin
        exit('MS-574064-SubcManualSetupCategory-20261216');
    end;
}
