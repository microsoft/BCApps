#if not CLEAN28
#pragma warning disable AA0247
codeunit 104150 "UPG GB"
{
    Subtype = Upgrade;
    ObsoleteReason = 'This codeunit is no longer needed.';
    ObsoleteState = Pending;
    ObsoleteTag = '28.0';

    trigger OnRun()
    begin
    end;

    trigger OnUpgradePerCompany()
    var
        HybridDeployment: Codeunit "Hybrid Deployment";
    begin
        if not HybridDeployment.VerifyCanStartUpgrade(CompanyName()) then
            exit;

        UpgradeIntrastatSetup();
#if not CLEAN27
        SecureGovTalkSubmissionData();
#endif
    end;

    local procedure UpgradeIntrastatSetup()
    var
        IntrastatSetup: Record "Intrastat Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetUpdateIntrastatSetupTag()) then
            exit;

        if not IntrastatSetup.Get() then
            exit;

        IntrastatSetup."Company VAT No. on File" := IntrastatSetup."Company VAT No. on File"::"VAT Reg. No. Without EU Country Code";
        IntrastatSetup.Modify();

        UpgradeTag.SetUpgradeTag(UpgradeTagDefCountry.GetUpdateIntrastatSetupTag());
    end;
#if not CLEAN27

    local procedure SecureGovTalkSubmissionData()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
        UpgradeTagDefCountry: Codeunit "Upgrade Tag Def - Country";
#pragma warning disable AL0432
        GovTalkMessageManagement: Codeunit GovTalkMessageManagement;
        GovTalkSetupMgt: Codeunit "GovTalk Setup";
#pragma warning restore AL0432
    begin
        if UpgradeTag.HasUpgradeTag(UpgradeTagDefCountry.GetGovTalkSecureSubmissionDataTag()) then
            exit;

        GovTalkMessageManagement.RemoveSenderCredentialsFromArchive();
        GovTalkSetupMgt.ResetNotAllowedEndpoints();

        UpgradeTag.SetUpgradeTag(UpgradeTagDefCountry.GetGovTalkSecureSubmissionDataTag());
    end;
#endif
}
#endif

