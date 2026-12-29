// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Finance.VAT.Registration;

using System.Environment;
using System.Upgrade;

codeunit 104064 "Upg. VAT Reg. No. Srv Config"
{
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
    begin
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            exit;

        UpgradeSecureServiceEndpoint();
    end;

    local procedure UpgradeSecureServiceEndpoint()
    var
        VATRegNoSrvConfig: Record "VAT Reg. No. Srv Config";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetSecureServiceEndpointUpgradeTag()) then
            exit;

        VATRegNoSrvConfig.UpgradeServiceEndpointToSecureEUVIESUrl();

        UpgradeTag.SetUpgradeTag(GetSecureServiceEndpointUpgradeTag());
    end;

    local procedure GetSecureServiceEndpointUpgradeTag(): Code[250]
    begin
        exit('MS-666905-VATRegServiceEndpointHttps-20261229');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure OnGetPerCompanyUpgradeTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetSecureServiceEndpointUpgradeTag());
    end;
}
