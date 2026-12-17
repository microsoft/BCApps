// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.GovTalk;

using System.Upgrade;

codeunit 10588 "Upg. Tag GovTalk"
{
    Access = Internal;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetGovTalkUpgradeTag());
        PerCompanyUpgradeTags.Add(GetGovTalkSecureSubmissionDataUpgradeTag());
    end;

    internal procedure GetGovTalkUpgradeTag(): Code[250]
    begin
        exit('MS-581204-GovTalkUpgradeTag-20250710');
    end;

    internal procedure GetGovTalkSecureSubmissionDataUpgradeTag(): Code[250]
    begin
        exit('MS-GovTalkSecureSubmissionData-20261217');
    end;
}