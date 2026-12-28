// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.GovTalk;

using System.Upgrade;

codeunit 10562 "Upgrade GovTalk Endpoint"
{
    Access = Internal;
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgTagGovTalk: Codeunit "Upg. Tag GovTalk";
        GovTalkSetupMgt: Codeunit "Gov Talk Setup";
    begin
        if UpgradeTag.HasUpgradeTag(UpgTagGovTalk.GetGovTalkSecureSubmissionDataUpgradeTag()) then
            exit;

        GovTalkSetupMgt.ResetNotAllowedEndpoints();

        UpgradeTag.SetUpgradeTag(UpgTagGovTalk.GetGovTalkSecureSubmissionDataUpgradeTag());
    end;
}
