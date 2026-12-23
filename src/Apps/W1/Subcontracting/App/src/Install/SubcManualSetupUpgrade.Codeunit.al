// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Subcontracting;

using Microsoft.Manufacturing.Setup;
using System.Environment.Configuration;
using System.Upgrade;

codeunit 20581 "Subc. Manual Setup Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    var
        GuidedExperience: Codeunit "Guided Experience";
        SubcUpgradeTagDefExt: Codeunit "Subc. Upgrade Tag Def. Ext.";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(SubcUpgradeTagDefExt.GetManualSetupCategoryUpgradeTag()) then
            exit;

        GuidedExperience.ChangeManualSetupCategory(Page::"Manufacturing Setup", "Manual Setup Category"::Uncategorized, "Manual Setup Category"::Manufacturing);
        UpgradeTag.SetUpgradeTag(SubcUpgradeTagDefExt.GetManualSetupCategoryUpgradeTag());
    end;
}
