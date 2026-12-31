// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.QualityManagement.Installation;

using Microsoft.QualityManagement.Configuration;
using System.Upgrade;

/// <summary>
/// Upgrade codeunit.
/// </summary>
codeunit 20499 "Qlty. Upgrade"
{
    Subtype = Upgrade;

    trigger OnUpgradePerCompany()
    begin
        UpgradeWhseReceiptToTransferConfig();
    end;

    /// <summary>
    /// Adds the warehouse receipt to transfer line source configuration, shipped after the first release, to companies that do not have it.
    /// </summary>
    local procedure UpgradeWhseReceiptToTransferConfig()
    var
        QltyAutoConfigure: Codeunit "Qlty. Auto Configure";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetWhseReceiptToTransferConfigUpgradeTag()) then
            exit;

        QltyAutoConfigure.EnsureWhseReceiptToTransferConfigExists();

        UpgradeTag.SetUpgradeTag(GetWhseReceiptToTransferConfigUpgradeTag());
    end;

    local procedure GetWhseReceiptToTransferConfigUpgradeTag(): Code[250]
    begin
        exit('MS-9977-QltyWhseReceiptToTransferConfig-20261215');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetWhseReceiptToTransferConfigUpgradeTag());
    end;
}
