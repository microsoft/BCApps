// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace Microsoft.Agent.PayablesAgent;

using System.Agents;
using System.Azure.Identity;
using System.Email;
using System.Environment;
using System.Environment.Configuration;

// Applies configuration and version-specific mailbox monitoring together; editable proposals may be invalid until applied.
codeunit 3343 "PA Setup"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Payables Agent Setup" = RIMD, tabledata Agent = R,
                  tabledata "Payables Agent Company Setup" = d, tabledata "Payables Agent Vendor Setup" = d;

    var
        PayablesAgentSetupRecord: Record "Payables Agent Setup";
        DraftBasedSetupStore: Codeunit "PA Draft Based Setup Store";
        PAV1V2Flag: Codeunit "PA V1V2 Flag";
        IsV2: Boolean;
        AgentUserNameLbl: Label 'Payables Agent', Comment = 'User name of the agent.', Locked = true;
        PayablesAgentProfileTok: Label 'Payables Agent', Locked = true;
        PayablesAgentV2ProfileTok: Label 'Payables Agent Profile', Locked = true;
        PayablesAgentPermissionSetTok: Label 'Payables Ag. - Run', Locked = true;
        PayablesAgentV2PermissionSetTok: Label 'Payables Agent - Run', Locked = true;
        MonitoringNotSupportedErr: Label 'Email monitoring is not available for this version of the Payables Agent.';
        MailboxRequiredErr: Label 'Select a mailbox before enabling email monitoring.';
        ConsentRequiredErr: Label 'Email monitoring requires privacy consent.';
        ReviewPolicyRequiredErr: Label 'Select an email review policy before enabling email monitoring.';
        EnabledAgentRequiredErr: Label 'Email monitoring requires an enabled Payables Agent.';
        MailboxUnavailableErr: Label 'The selected Microsoft 365 mailbox is no longer available.';

    internal procedure LoadOrCreateSetup()
    begin
        if LoadSetup(true) then;
    end;

    local procedure LoadSetup(CreateIfMissing: Boolean): Boolean
    var
        Exists: Boolean;
    begin
        Clear(PayablesAgentSetupRecord);
        Clear(DraftBasedSetupStore);
        IsV2 := PAV1V2Flag.IsV2Active();
        if CreateIfMissing then begin
            PayablesAgentSetupRecord.GetOrCreateSetup();
            Exists := true;
        end else
            Exists := PayablesAgentSetupRecord.TryGetSetup();
        if not IsV2 then
            DraftBasedSetupStore.LoadStored();
        exit(Exists);
    end;

    internal procedure LoadStoredOrDefaults()
    begin
        if LoadSetup(false) then;
    end;

    // A read-only lookup: neither the stored setup nor this editable proposal is changed.
    internal procedure TryFindAgent(var Agent: Record Agent): Boolean
    begin
        if TryGetStoredAgent(Agent) then
            exit(true);
        Agent.SetRange("User Name", AgentUserName());
        if not Agent.FindFirst() then
            exit(false);
        if CanAgentAccessCurrentCompany(Agent."User Security ID") then
            exit(true);
        Clear(Agent);
        exit(false);
    end;

    local procedure CanAgentAccessCurrentCompany(AgentUserSecurityId: Guid): Boolean
    var
        TempCompany: Record Company temporary;
        UserSettings: Codeunit "User Settings";
    begin
        UserSettings.GetAllowedCompaniesForUser(AgentUserSecurityId, TempCompany);
        TempCompany.SetRange(Name, CompanyName());
        exit(not TempCompany.IsEmpty());
    end;

    internal procedure TryGetStoredAgent(var Agent: Record Agent): Boolean
    var
        StoredSetup: Record "Payables Agent Setup";
    begin
        Clear(Agent);
        if not StoredSetup.TryGetSetup() then
            exit(false);
        exit(Agent.Get(StoredSetup."User Security Id"));
    end;

    // Explicitly repairs the persisted agent association without overwriting an editable proposal.
    internal procedure FindAgentAndReconcileSetup(var Agent: Record Agent): Boolean
    var
        StoredSetup: Record "Payables Agent Setup";
        AgentUserId: Guid;
        Found: Boolean;
    begin
        StoredSetup.GetOrCreateSetup();
        Found := TryFindAgent(Agent);
        if Found then
            AgentUserId := Agent."User Security ID";
        SaveUserSecurityId(AgentUserId);
        exit(Found);
    end;

    internal procedure IsStoredAgentEnabled(): Boolean
    var
        Agent: Record Agent;
    begin
        if not TryGetStoredAgent(Agent) then
            exit(false);
        exit(Agent.State = Agent.State::Enabled);
    end;

    internal procedure AgentUserName(): Code[50]
    begin
        exit(CopyStr(AgentUserNameLbl + ' - ' + CompanyName(), 1, 50));
    end;

    internal procedure GetPageRecord(): Record "Payables Agent Setup"
    var
        PageRecord: Record "Payables Agent Setup";
    begin
        // Project logical settings only, without storage system fields or obsolete storage references.
        PageRecord.Id := PayablesAgentSetupRecord.Id;
        PageRecord."Monitor Outlook" := PayablesAgentSetupRecord."Monitor Outlook";
        PageRecord."Email Review Policy" := PayablesAgentSetupRecord."Email Review Policy";
        PageRecord."User Security Id" := PayablesAgentSetupRecord."User Security Id";
        PageRecord."Last Activated" := PayablesAgentSetupRecord."Last Activated";
        PageRecord."Applied Instr. Config Hash" := PayablesAgentSetupRecord."Applied Instr. Config Hash";
        PageRecord."Email Account Id" := GetEmailAccountId();
        PageRecord."Email Folder" := GetEmailFolder();
        PageRecord."Email Folder Id" := GetEmailFolderId();
        PageRecord."Email Monitoring Consent" := GetEmailMonitoringConsent();
        PageRecord."Last Sync At" := GetLastSyncAt();
        exit(PageRecord);
    end;

    // Clears an editable proposal without persisting it. Evaluation cleanup applies this before deleting setup.
    internal procedure ResetProposal()
    begin
        Clear(PayablesAgentSetupRecord);
        Clear(DraftBasedSetupStore);
        IsV2 := PAV1V2Flag.IsV2Active();
        if not IsV2 then
            DraftBasedSetupStore.ResetProposal();
    end;

    internal procedure GetMonitorOutlook(): Boolean
    begin
        exit(PayablesAgentSetupRecord."Monitor Outlook");
    end;

    internal procedure SetMonitorOutlook(Value: Boolean)
    begin
        PayablesAgentSetupRecord."Monitor Outlook" := Value;
    end;

    internal procedure GetEmailReviewPolicy(): Enum "PA Email Review Policy"
    begin
        exit(PayablesAgentSetupRecord."Email Review Policy");
    end;

    internal procedure SetEmailReviewPolicy(Value: Enum "PA Email Review Policy")
    begin
        PayablesAgentSetupRecord."Email Review Policy" := Value;
    end;

    internal procedure SetMailboxSelection(AccountId: Guid; FolderName: Text[2048]; FolderId: Text[2048])
    begin
        IsV2 := PAV1V2Flag.IsV2Active();
        PayablesAgentSetupRecord."Email Account Id" := AccountId;
        PayablesAgentSetupRecord."Email Folder" := FolderName;
        PayablesAgentSetupRecord."Email Folder Id" := FolderId;
        if not IsV2 then
            DraftBasedSetupStore.SetMailboxSelection(AccountId, FolderName, FolderId);
    end;

    internal procedure GetEmailAccountId(): Guid
    begin
        if not IsV2 and DraftBasedSetupStore.HasMailboxProposal() then
            exit(DraftBasedSetupStore.GetEmailAccountId());
        exit(PayablesAgentSetupRecord."Email Account Id");
    end;

    internal procedure GetEmailFolder(): Text[2048]
    begin
        if not IsV2 and DraftBasedSetupStore.HasMailboxProposal() then
            exit(DraftBasedSetupStore.GetEmailFolder());
        exit(PayablesAgentSetupRecord."Email Folder");
    end;

    internal procedure GetEmailFolderId(): Text[2048]
    begin
        if not IsV2 and DraftBasedSetupStore.HasMailboxProposal() then
            exit(DraftBasedSetupStore.GetEmailFolderId());
        exit(PayablesAgentSetupRecord."Email Folder Id");
    end;

    internal procedure GetEmailMonitoringConsent(): Boolean
    begin
        if not IsV2 and DraftBasedSetupStore.HasMailboxProposal() then
            exit(DraftBasedSetupStore.GetEmailMonitoringConsent());
        exit(PayablesAgentSetupRecord."Email Monitoring Consent");
    end;

    internal procedure SetEmailMonitoringConsent(Value: Boolean)
    begin
        PayablesAgentSetupRecord."Email Monitoring Consent" := Value;
        if not IsV2 then
            DraftBasedSetupStore.SetEmailMonitoringConsent(Value);
    end;

    internal procedure GetLastSyncAt(): DateTime
    begin
        if not IsV2 and DraftBasedSetupStore.HasMailboxProposal() then
            exit(DraftBasedSetupStore.GetLastSyncAt());
        exit(PayablesAgentSetupRecord."Last Sync At");
    end;

    internal procedure GetUserSecurityId(): Guid
    begin
        exit(PayablesAgentSetupRecord."User Security Id");
    end;

    internal procedure SetUserSecurityId(Value: Guid)
    begin
        PayablesAgentSetupRecord."User Security Id" := Value;
    end;

    internal procedure GetLastActivated(): DateTime
    begin
        exit(PayablesAgentSetupRecord."Last Activated");
    end;

    internal procedure SetLastActivated(Value: DateTime)
    begin
        PayablesAgentSetupRecord."Last Activated" := Value;
    end;

    internal procedure GetAppliedInstrConfigHash(): Text[64]
    begin
        exit(PayablesAgentSetupRecord."Applied Instr. Config Hash");
    end;

    internal procedure SetAppliedInstrConfigHash(Value: Text[64])
    begin
        PayablesAgentSetupRecord."Applied Instr. Config Hash" := Value;
    end;

    internal procedure GetAgentProfile(): Text[30]
    begin
        if IsV2 then
            exit(PayablesAgentV2ProfileTok);
        exit(PayablesAgentProfileTok);
    end;

    internal procedure GetAgentPermissionSet(): Code[20]
    begin
        if IsV2 then
            exit(PayablesAgentV2PermissionSetTok);
        exit(PayablesAgentPermissionSetTok);
    end;

    internal procedure SupportsEmailMonitoring(): Boolean
    begin
        exit(not PAV1V2Flag.IsV2Active());
    end;

    internal procedure SupportsDraftReview(): Boolean
    begin
        exit(not PAV1V2Flag.IsV2Active());
    end;

    internal procedure SupportsAdditionalFields(): Boolean
    begin
        exit(not IsV2);
    end;

    internal procedure PrepareForApply(Enabling: Boolean)
    begin
        IsV2 := PAV1V2Flag.IsV2Active();
        if not Enabling then
            SetMonitorOutlook(false);
        if not GetMonitorOutlook() then
            exit;
        if not SupportsEmailMonitoring() then
            Error(MonitoringNotSupportedErr);
        if GetEmailReviewPolicy() = "PA Email Review Policy"::Unset then
            Error(ReviewPolicyRequiredErr);
        if IsNullGuid(GetEmailAccountId()) then
            Error(MailboxRequiredErr);
    end;

    // No Commit: configuration and persisted state participate in the caller's transaction.
    internal procedure ApplySetup(Enabling: Boolean)
    var
        StoredSetup: Record "Payables Agent Setup";
        Agent: Record Agent;
        TempEmailAccount: Record "Email Account" temporary;
        EmailAccount: Codeunit "Email Account";
    begin
        PrepareForApply(Enabling);
        if GetMonitorOutlook() then begin
            if not GetEmailMonitoringConsent() then
                Error(ConsentRequiredErr);
            if not Agent.Get(GetUserSecurityId()) then
                Error(EnabledAgentRequiredErr);
            if Agent.State <> Agent.State::Enabled then
                Error(EnabledAgentRequiredErr);
            EmailAccount.GetAllAccounts(false, TempEmailAccount);
            if not TempEmailAccount.Get(GetEmailAccountId(), "Email Connector"::"Microsoft 365") then
                Error(MailboxUnavailableErr);
        end;
        if not IsV2 then
            DraftBasedSetupStore.Synchronize(Enabling, GetMonitorOutlook(), GetEmailAccountId(), GetEmailFolder(), GetEmailFolderId(), GetEmailMonitoringConsent())
        else
            DraftBasedSetupStore.DisableMonitoring(); // Stop any remaining old importer when monitoring is off after a version switch.

        StoredSetup.GetOrCreateSetup();
        StoredSetup."Monitor Outlook" := PayablesAgentSetupRecord."Monitor Outlook";
        StoredSetup."Email Review Policy" := PayablesAgentSetupRecord."Email Review Policy";
        StoredSetup."Email Account Id" := GetEmailAccountId();
        StoredSetup."Email Folder" := GetEmailFolder();
        StoredSetup."Email Folder Id" := GetEmailFolderId();
        StoredSetup."Email Monitoring Consent" := GetEmailMonitoringConsent();
        StoredSetup."User Security Id" := PayablesAgentSetupRecord."User Security Id";
        StoredSetup."Last Activated" := PayablesAgentSetupRecord."Last Activated";
        StoredSetup."Applied Instr. Config Hash" := PayablesAgentSetupRecord."Applied Instr. Config Hash";
        StoredSetup."Last Sync At" := GetLastSyncAt();
        StoredSetup.Modify();
        LoadOrCreateSetup();
    end;

    internal procedure SaveUserSecurityId(UserSecurityId: Guid)
    var
        StoredSetup: Record "Payables Agent Setup";
    begin
        StoredSetup.GetOrCreateSetup();
        if StoredSetup."User Security Id" = UserSecurityId then
            exit;
        StoredSetup."User Security Id" := UserSecurityId;
        StoredSetup.Modify();
    end;

    internal procedure SaveAppliedInstrConfigHash(AppliedInstrConfigHash: Text[64])
    var
        StoredSetup: Record "Payables Agent Setup";
    begin
        StoredSetup.GetOrCreateSetup();
        if StoredSetup."Applied Instr. Config Hash" = AppliedInstrConfigHash then
            exit;
        StoredSetup."Applied Instr. Config Hash" := AppliedInstrConfigHash;
        StoredSetup.Modify();
    end;

    internal procedure CanConfigureAgent(): Boolean
    var
        StoredAgent: Record Agent;
        AgentAccess: Codeunit "PA Agent Access";
        AgentPermissions: Codeunit "Agent System Permissions";
        AzureADGraphUser: Codeunit "Azure AD Graph User";
    begin
        if AgentAccess.IsAgentView() then
            exit(false);
        if AzureADGraphUser.IsUserDelegatedAdmin() or AzureADGraphUser.IsUserDelegatedHelpdesk() then
            exit(false);
        if TryFindAgent(StoredAgent) then
            exit(AgentPermissions.CurrentUserCanManageAgent(StoredAgent."User Security ID"));
        exit(AgentAccess.AllowCreateNewAgent());
    end;

    internal procedure OpenConfiguration()
    var
        StoredAgent: Record Agent;
        AgentSetup: Codeunit "Agent Setup";
    begin
        if not CanConfigureAgent() then
            exit;
        if TryFindAgent(StoredAgent) then
            AgentSetup.OpenSetupPage(StoredAgent."User Security ID")
        else
            Page.RunModal(Page::"Payables Agent Setup");
    end;

    internal procedure DeleteSetup(TargetCompanyName: Text[30])
    var
        StoredSetup: Record "Payables Agent Setup";
        CompanySetup: Record "Payables Agent Company Setup";
        VendorSetup: Record "Payables Agent Vendor Setup";
    begin
        StoredSetup.ChangeCompany(TargetCompanyName);
        StoredSetup.DeleteAll();
        CompanySetup.ChangeCompany(TargetCompanyName);
        CompanySetup.DeleteAll();
        VendorSetup.ChangeCompany(TargetCompanyName);
        VendorSetup.DeleteAll();
    end;

}
