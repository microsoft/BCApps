// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

using Microsoft.Purchases.Setup;
using Microsoft.Upgrade;
using System.Environment;
using System.Upgrade;

codeunit 1388 "Vendor Bank Acc. Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;
    Permissions = tabledata "Purchases & Payables Setup" = rm;

    trigger OnUpgradePerCompany()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
        CurrentModuleInfo: ModuleInfo;
    begin
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            exit;
        NavApp.GetCurrentModuleInfo(CurrentModuleInfo);
        if CurrentModuleInfo.AppVersion().Major() >= 33 then
            UpdateData();
    end;

    procedure UpdateData()
    var
        PurchasesPayablesSetup: Record "Purchases & Payables Setup";
        VendorBankAccountMgt: Codeunit "Vendor Bank Account Mgt.";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefinitions: Codeunit "Upgrade Tag Definitions";
        CountryDefault: Enum "Default Vendor Bank Account";
        Tag: Code[250];
    begin
        Tag := UpgradeTagDefinitions.GetInvoiceSpecificVendorBankAccountUpgradeTag();
        if UpgradeTag.HasUpgradeTag(Tag) then
            exit;

        CountryDefault := VendorBankAccountMgt.GetCountryDefaultVendorBankAccount();
        if PurchasesPayablesSetup.Get() then
            if PurchasesPayablesSetup."Default Vendor Bank Account" <> CountryDefault then begin
                PurchasesPayablesSetup."Default Vendor Bank Account" := CountryDefault;
                PurchasesPayablesSetup.Modify();
            end;
        MigrateLocalFields();
        UpgradeTag.SetUpgradeTag(Tag);
    end;

    local procedure MigrateLocalFields()
    begin
    end;
}
