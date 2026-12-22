// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.ExpenseAgent;
using System.Agents;
using System.Environment.Configuration;
using System.Privacy;
using System.Upgrade;

codeunit 6978 "Upgrade Expense Agent Setup"
{
    Access = Internal;
    Subtype = Upgrade;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Expense Agent Setup" = rm,
                  tabledata "Privacy Notice" = rd,
                  tabledata "Privacy Notice Approval" = rd;

    var
        LegacyPrivacyNoticeIdTok: Label 'Anthropic', Locked = true;

    trigger OnUpgradePerDatabase()
    var
        InstallExpenseAgentSetup: Codeunit "Install Expense Agent Setup";
    begin
        UpgradeRemoveLegacyPrivacyNotice();
        // Registered on every upgrade (not gated by an upgrade tag) so environments provisioned
        // through the app-sync/upgrade path still get the capability registered, and existing
        // preview registrations are moved to generally available. ModifyCapability reactivates
        // the capability only when its availability changes.
        InstallExpenseAgentSetup.RegisterCapability();
    end;

    trigger OnUpgradePerCompany()
    begin
        UpgradeClearStaleCopyCompanyState();
        UpgradeEnableCommunicationDefault();
        UpgradeDisableAntiCorruptionStatement();
        UpgradeMigratePostedExpRepLineCanceled();
        UpgradeMigrateExpenseUserUnlimitedApproval();
        UpgradeAllowInterimApproversDefault();
        UpgradeEnableApprovalsDefault();
        UpgradeExpenseVendorNoSeries();
    end;

    local procedure UpgradeClearStaleCopyCompanyState()
    var
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetClearStaleCopyCompanyStateUpgradeTag()) then
            exit;

        ClearStaleCopyCompanyStateIfNeeded();
        UpgradeTag.SetUpgradeTag(GetClearStaleCopyCompanyStateUpgradeTag());
    end;

    /// <summary>
    /// Migrates existing setups to the outgoing-communication model introduced with the
    /// "Enable Communication" master toggle and the no-reply-only send rule:
    /// 1. When no no-reply account is set but a main email account is, copy the main
    ///    account into the no-reply fields (previously outgoing emails fell back to the
    ///    main account; that fallback has been removed).
    /// 2. When the agent was enabled or a notification flag was already on (open-report
    ///    or approval), enable the new master toggle so those emails keep being sent.
    /// </summary>
    local procedure UpgradeEnableCommunicationDefault()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
        Modified: Boolean;
    begin
        if UpgradeTag.HasUpgradeTag(GetEnableCommunicationDefaultUpgradeTag()) then
            exit;

        if ExpenseAgentSetup.Get() then begin
            // 1. Preserve the previous "fall back to the main account" behavior by promoting the main email account to the no-reply account when unset.
            if IsNullGuid(ExpenseAgentSetup."Noreply Email Account ID") and not IsNullGuid(ExpenseAgentSetup."Email Account ID") then begin
                ExpenseAgentSetup."Noreply Email Account ID" := ExpenseAgentSetup."Email Account ID";
                ExpenseAgentSetup."Noreply Email Connector" := ExpenseAgentSetup."Email Connector";
                ExpenseAgentSetup."Noreply Email Address" := ExpenseAgentSetup."Email Address";
                Modified := true;
            end;

            // 2. Turn on the master toggle when the agent was enabled or an outgoing
            //    notification was already on, so previously-working outgoing emails
            //    (welcome, reimbursement, approval, reminders) keep being sent.
            if ExpenseAgentSetup."Enable Agent" or ExpenseAgentSetup."Enable Open Report Notif." or ExpenseAgentSetup."Enable Approval Notif." then
                if not ExpenseAgentSetup."Enable Communication" then begin
                    ExpenseAgentSetup."Enable Communication" := true;
                    Modified := true;
                end;

            if Modified then
                ExpenseAgentSetup.Modify();
        end;

        UpgradeTag.SetUpgradeTag(GetEnableCommunicationDefaultUpgradeTag());
    end;

    local procedure UpgradeRemoveLegacyPrivacyNotice()
    var
        PrivacyNotice: Record "Privacy Notice";
        PrivacyNoticeApproval: Record "Privacy Notice Approval";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasDatabaseUpgradeTag(GetRemoveLegacyPrivacyNoticeUpgradeTag()) then
            exit;

        PrivacyNoticeApproval.SetRange(ID, LegacyPrivacyNoticeIdTok);
        if PrivacyNoticeApproval.FindSet() then
            repeat
                if not PrivacyNoticeApproval.Delete() then
                    exit;
            until PrivacyNoticeApproval.Next() = 0;

        if PrivacyNotice.Get(LegacyPrivacyNoticeIdTok) then
            if not PrivacyNotice.Delete() then
                exit;

        UpgradeTag.SetDatabaseUpgradeTag(GetRemoveLegacyPrivacyNoticeUpgradeTag());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", OnGetPerCompanyUpgradeTags, '', false, false)]
    local procedure RegisterPerCompanyUpgradeTags(var PerCompanyUpgradeTags: List of [Code[250]])
    begin
        PerCompanyUpgradeTags.Add(GetClearStaleCopyCompanyStateUpgradeTag());
        PerCompanyUpgradeTags.Add(GetEnableCommunicationDefaultUpgradeTag());
        PerCompanyUpgradeTags.Add(GetDisableAntiCorruptionStatementUpgradeTag());
        PerCompanyUpgradeTags.Add(GetMigratePostedExpRepLineCanceledTag());
        PerCompanyUpgradeTags.Add(GetMigrateExpenseUserUnlimitedApprovalTag());
        PerCompanyUpgradeTags.Add(GetAllowInterimApproversDefaultUpgradeTag());
        PerCompanyUpgradeTags.Add(GetEnableApprovalsDefaultUpgradeTag());
        PerCompanyUpgradeTags.Add(GetExpenseVendorNoSeriesUpgradeTag());
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Upgrade Tag", OnGetPerDatabaseUpgradeTags, '', false, false)]
    local procedure RegisterPerDatabaseUpgradeTags(var PerDatabaseUpgradeTags: List of [Code[250]])
    begin
        PerDatabaseUpgradeTags.Add(GetRemoveLegacyPrivacyNoticeUpgradeTag());
    end;

    /// <summary>
    /// Detects per-company Expense Agent state left over from a Copy Company performed on an
    /// earlier app version that did not wipe the source company's agent reference. The Agent
    /// record is system-wide and its user settings hold the company in which the agent was
    /// originally provisioned; when that company differs from the current company, the local
    /// Expense Agent Setup row is a stale copy and the agent does not really exist here. Wipe
    /// the per-company state so the user can reconfigure a fresh agent in this company.
    /// </summary>
    local procedure ClearStaleCopyCompanyStateIfNeeded()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        Agent: Record Agent;
        TempUserSettings: Record "User Settings" temporary;
        AgentCU: Codeunit Agent;
        InstallExpenseAgentSetup: Codeunit "Install Expense Agent Setup";
    begin
        if not ExpenseAgentSetup.Get() then
            exit;

        if IsNullGuid(ExpenseAgentSetup."User Security ID") then
            exit;

        if not Agent.Get(ExpenseAgentSetup."User Security ID") then
            exit;

        AgentCU.GetUserSettings(Agent."User Security ID", TempUserSettings);
        if TempUserSettings.Company = '' then
            exit;
        if TempUserSettings.Company = CopyStr(CompanyName(), 1, MaxStrLen(TempUserSettings.Company)) then
            exit;

        InstallExpenseAgentSetup.ClearPerCompanyAgentState('');
    end;

    local procedure UpgradeMigratePostedExpRepLineCanceled()
    var
        PostedExpenseReportLine: Record "Posted Expense Report Line";
        PostedExpenseReportHeader: Record "Posted Expense Report Header";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetMigratePostedExpRepLineCanceledTag()) then
            exit;

        PostedExpenseReportHeader.SetLoadFields(Canceled);
        PostedExpenseReportLine.SetLoadFields("Document No.", "Is Canceled");
#pragma warning disable AL0432
        PostedExpenseReportLine.SetRange(Canceled, true);
#pragma warning restore AL0432
        if PostedExpenseReportLine.FindSet() then
            repeat
                if PostedExpenseReportHeader.Get(PostedExpenseReportLine."Document No.") and PostedExpenseReportHeader.Canceled then begin
                    PostedExpenseReportLine."Is Canceled" := true;
                    PostedExpenseReportLine.Modify();
                end;
            until PostedExpenseReportLine.Next() = 0;

        UpgradeTag.SetUpgradeTag(GetMigratePostedExpRepLineCanceledTag());
    end;

    local procedure UpgradeMigrateExpenseUserUnlimitedApproval()
    var
        ExpenseUser: Record "Expense User";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetMigrateExpenseUserUnlimitedApprovalTag()) then
            exit;

        ExpenseUser.SetLoadFields("Can Approve", "Unlimited Approval");
        ExpenseUser.SetRange("Can Approve", true);
        ExpenseUser.SetRange("Unlimited Approval", false);
        if ExpenseUser.FindSet() then
            repeat
                ExpenseUser."Unlimited Approval" := true;
                ExpenseUser.Modify();
            until ExpenseUser.Next() = 0;

        UpgradeTag.SetUpgradeTag(GetMigrateExpenseUserUnlimitedApprovalTag());
    end;

    local procedure UpgradeAllowInterimApproversDefault()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetAllowInterimApproversDefaultUpgradeTag()) then
            exit;

        if ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup."Allow Interim Approvers" := true;
            ExpenseAgentSetup.Modify();
        end;

        UpgradeTag.SetUpgradeTag(GetAllowInterimApproversDefaultUpgradeTag());
    end;

    local procedure UpgradeEnableApprovalsDefault()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetEnableApprovalsDefaultUpgradeTag()) then
            exit;

        if ExpenseAgentSetup.Get() then begin
            ExpenseAgentSetup."Enable Approvals" := true;
            ExpenseAgentSetup.Modify();
        end;

        UpgradeTag.SetUpgradeTag(GetEnableApprovalsDefaultUpgradeTag());
    end;

    internal procedure UpgradeExpenseVendorNoSeries()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetExpenseVendorNoSeriesUpgradeTag()) then
            exit;

        if ExpenseAgentSetup.Get() then
            ExpenseAgentSetup.EnsureExpenseVendorNoSeries();

        UpgradeTag.SetUpgradeTag(GetExpenseVendorNoSeriesUpgradeTag());
    end;

    internal procedure UpgradeDisableAntiCorruptionStatement()
    var
        ExpenseAgentSetup: Record "Expense Agent Setup";
        UpgradeTag: Codeunit "Upgrade Tag";
    begin
        if UpgradeTag.HasUpgradeTag(GetDisableAntiCorruptionStatementUpgradeTag()) then
            exit;

        if ExpenseAgentSetup.Get() and ExpenseAgentSetup."Enable Anti-Corp. Statement" then begin
            ExpenseAgentSetup."Enable Anti-Corp. Statement" := false;
            ExpenseAgentSetup.Modify();
        end;

        UpgradeTag.SetUpgradeTag(GetDisableAntiCorruptionStatementUpgradeTag());
    end;

    internal procedure GetExpenseVendorNoSeriesUpgradeTag(): Code[250]
    begin
        exit('MS-658051-ExpenseVendorNoSeries-20261105');
    end;

    local procedure GetRemoveLegacyPrivacyNoticeUpgradeTag(): Code[250]
    begin
        exit('MS-646070-RemoveLegacyPrivacyNotice-20260818');
    end;

    local procedure GetClearStaleCopyCompanyStateUpgradeTag(): Code[250]
    begin
        exit('MS-ExpenseAgent-ClearStaleCopyCompanyState-20260507');
    end;

    local procedure GetEnableCommunicationDefaultUpgradeTag(): Code[250]
    begin
        exit('MS-636970-EnableCommunicationDefault-20260701');
    end;

    internal procedure GetDisableAntiCorruptionStatementUpgradeTag(): Code[250]
    begin
        exit('MS-651044-DisableAntiCorruptionStatement-20261215');
    end;

    local procedure GetMigratePostedExpRepLineCanceledTag(): Code[250]
    begin
        exit('MS-647233-MigratePostedExpRepLineCanceled-20260820');
    end;

    local procedure GetMigrateExpenseUserUnlimitedApprovalTag(): Code[250]
    begin
        exit('MS-640938-MigrateExpenseUserUnlimitedApproval-20260925');
    end;

    local procedure GetAllowInterimApproversDefaultUpgradeTag(): Code[250]
    begin
        exit('MS-ExpenseAgent-AllowInterimApproversDefault-20261009');
    end;

    local procedure GetEnableApprovalsDefaultUpgradeTag(): Code[250]
    begin
        exit('MS-649594-EnableApprovalsDefault-20261222');
    end;
}
