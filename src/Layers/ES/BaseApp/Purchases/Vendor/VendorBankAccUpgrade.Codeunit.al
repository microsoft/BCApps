// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Purchases.Vendor;

#if not CLEANSCHEMA33
using Microsoft.Purchases.Document;
using Microsoft.Purchases.History;
#endif
using Microsoft.Purchases.Setup;
using Microsoft.Upgrade;
using System.Environment;
using System.Upgrade;

codeunit 1388 "Vendor Bank Acc. Upgrade"
{
    Access = Internal;
    Subtype = Upgrade;
    Permissions =
#if not CLEANSCHEMA33
                  tabledata "Purchase Header" = rm,
                  tabledata "Purch. Rcpt. Header" = rm,
                  tabledata "Purch. Inv. Header" = rm,
                  tabledata "Purch. Cr. Memo Hdr." = rm,
#endif
                  tabledata "Purchases & Payables Setup" = rm;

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
#if not CLEANSCHEMA33
        CopyAccount(Database::"Purchase Header", 7000001);
        CopyAccount(Database::"Purch. Rcpt. Header", 7000001);
        CopyAccount(Database::"Purch. Inv. Header", 7000001);
        CopyAccount(Database::"Purch. Cr. Memo Hdr.", 7000001);
#endif
    end;

#if not CLEANSCHEMA33
    local procedure CopyAccount(TableId: Integer; LocalFieldNo: Integer)
    var
        Transfer: DataTransfer;
#if not CLEAN30
        Document: RecordRef;
        LocalAccount: FieldRef;
        NewAccount: FieldRef;
#endif
    begin
#if not CLEAN30
        // Feature Management runs outside the upgrade context required by DataTransfer.
        if GetExecutionContext() <> ExecutionContext::Upgrade then begin
            Document.Open(TableId);
            LocalAccount := Document.Field(LocalFieldNo);
            LocalAccount.SetFilter('<>%1', '');
            if Document.FindSet(true) then
                repeat
                    NewAccount := Document.Field(288);
                    NewAccount.Value := Document.Field(LocalFieldNo).Value;
                    Document.Modify();
                until Document.Next() = 0;
            Document.Close();
            exit;
        end;
#endif
        Transfer.SetTables(TableId, TableId);
        Transfer.AddFieldValue(LocalFieldNo, 288);
        Transfer.AddSourceFilter(LocalFieldNo, '<>%1', '');
        Transfer.UpdateAuditFields := false;
        Transfer.CopyFields();
    end;
#endif
}
