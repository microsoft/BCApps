namespace Microsoft.Bank.StatementImport.Yodlee;

using Microsoft.Bank.BankAccount;
using System.Upgrade;

codeunit 1452 "MS - Yodlee Service Upgrade"
{
    Subtype = Upgrade;

    trigger OnUpgradePerDatabase();
    var
        AppInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(AppInfo);
        if AppInfo.DataVersion().Major() = 1 then
            NAVAPP.LOADPACKAGEDATA(DATABASE::"MS - Yodlee Data Exchange Def");
    end;

    trigger OnUpgradePerCompany();
    begin
        CleanupYodleeBankAccountLink();
        UpdateDataExchangeDefinition();
        UpdateYodleeBankSession();
        DeleteYodleeBankSessionTokens();
    end;

    procedure UpdateDataExchangeDefinition();
    var
        MSYodleeDataExchangeDef: Record "MS - Yodlee Data Exchange Def";
        MSYodleeBankServiceSetup: Record "MS - Yodlee Bank Service Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetYodleeUpdateDataExchangeDefinitionTag()) then
            exit;

        MSYodleeDataExchangeDef.ResetDataExchToDefault();

        if MSYodleeBankServiceSetup.GET() then
            if MSYodleeBankServiceSetup."Bank Feed Import Format" = '' then
                MSYodleeDataExchangeDef.UpdateMSYodleeBankServiceSetupBankStmtImportFormat();

        UpgradeTag.SetUpgradeTag(GetYodleeUpdateDataExchangeDefinitionTag());
    end;

    local procedure CleanupYodleeBankAccountLink();
    var
        MSYodleeBankAccLink: Record "MS - Yodlee Bank Acc. Link";
        BankAccount: Record "Bank Account";
    begin
        if MSYodleeBankAccLink.FIND('-') then
            repeat
                if not BankAccount.GET(MSYodleeBankAccLink."No.") then
                    MSYodleeBankAccLink.DELETE()
                else
                    if (BankAccount."Currency Code" <> '') and (MSYodleeBankAccLink."Currency Code" <> '') and (BankAccount."Currency Code" <> MSYodleeBankAccLink."Currency Code") then
                        MSYodleeBankAccLink.DELETE();
            until MSYodleeBankAccLink.NEXT() = 0;
    end;

    procedure UpdateYodleeBankSession();
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        // Session tokens are no longer stored in a table, so there is nothing to transfer.
        if UpgradeTag.HasUpgradeTag(GetYodleeUpdateBankSessionTableTag()) then
            exit;

        UpgradeTag.SetUpgradeTag(GetYodleeUpdateBankSessionTableTag());
    end;

    local procedure DeleteYodleeBankSessionTokens();
    var
#if not CLEAN30
#pragma warning disable AL0432
        MSYodleeBankSession: Record "MS - Yodlee Bank Session";
#pragma warning restore AL0432
#endif
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetYodleeDeleteBankSessionTokensTag()) then
            exit;

#if not CLEAN30
        MSYodleeBankSession.DeleteAll();
#endif

        UpgradeTag.SetUpgradeTag(GetYodleeDeleteBankSessionTokensTag());
    end;

    internal procedure GetYodleeUpdateBankSessionTableTag(): Code[250]
    begin
        exit('YodleeUpdateBankSession-20200221');
    end;

    internal procedure GetYodleeDeleteBankSessionTokensTag(): Code[250]
    begin
        exit('MS-665659-YodleeDeleteBankSessionTokens-20261217');
    end;

    internal procedure GetYodleeUpdateDataExchangeDefinitionTag(): Code[250]
    begin
        exit('YodleeUpdateDataExchangeDefinition-20200221');
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", 'OnGetPerCompanyUpgradeTags', '', false, false)]
    local procedure RegisterPerCompanyags(var PerCompanyUpgradeTags: List of [Code[250]])
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if not UpgradeTag.HasUpgradeTag(GetYodleeUpdateBankSessionTableTag()) then
            PerCompanyUpgradeTags.Add(GetYodleeUpdateBankSessionTableTag());

        if not UpgradeTag.HasUpgradeTag(GetYodleeDeleteBankSessionTokensTag()) then
            PerCompanyUpgradeTags.Add(GetYodleeDeleteBankSessionTokensTag());

        if not UpgradeTag.HasUpgradeTag(GetYodleeUpdateDataExchangeDefinitionTag()) then
            PerCompanyUpgradeTags.Add(GetYodleeUpdateDataExchangeDefinitionTag());
    end;
}

