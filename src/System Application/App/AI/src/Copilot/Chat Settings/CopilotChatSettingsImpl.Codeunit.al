// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Environment;
using System.Security.AccessControl;

/// <summary>
/// Stores, authorizes and resolves the Microsoft Copilot settings (Read, Edit, Business skills and Delete records).
/// The settings are environment-wide (not per company). The existing Copilot Chat capability is the master switch:
/// when it is not active, all settings resolve to denied, but the stored values are kept.
/// </summary>
codeunit 7791 "Copilot Chat Settings Impl."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    // Only indirect read is granted here. Writes require the caller's own permissions.
    Permissions = tabledata "Copilot Chat Env. Setting" = r,
                  tabledata "Copilot Chat User Setting" = r,
                  tabledata User = r;

    var
        VersionTok: Label 'version', Locked = true;
        ReadTok: Label 'read', Locked = true;
        EditTok: Label 'edit', Locked = true;
        BusinessSkillsTok: Label 'businessSkills', Locked = true;
        DeleteRecordsTok: Label 'deleteRecords', Locked = true;
        DecisionTok: Label 'decision', Locked = true;
        ReasonTok: Label 'reason', Locked = true;
        AllowedTok: Label 'allowed', Locked = true;
        AskTok: Label 'ask', Locked = true;
        DeniedTok: Label 'denied', Locked = true;
        DefaultReasonTok: Label 'default', Locked = true;
        OverrideReasonTok: Label 'override', Locked = true;
        MasterOffReasonTok: Label 'masterOff', Locked = true;
        EditDeniedReasonTok: Label 'editDenied', Locked = true;
        EmptyUserSecurityIdErr: Label 'A user security ID must be specified.';
        UserNotFoundErr: Label 'The user with security ID %1 does not exist.', Comment = '%1 - the user security ID';
        UserNameNotFoundErr: Label 'The user %1 does not exist.', Comment = '%1 - the user name';
        UserRequiredErr: Label 'Choose a user.';
        UserSettingExistsErr: Label 'The user %1 already has settings. Change the existing line instead.', Comment = '%1 - the user name';
        NotSaaSErr: Label 'Microsoft Copilot settings are only available in %1 online.', Comment = '%1 = Short product name';
        AgentSessionErr: Label 'Agents cannot change Microsoft Copilot settings.';
        NoPermissionErr: Label 'You do not have permission to manage Microsoft Copilot settings. Ask your administrator to grant you access.';
        ChatNotActiveErr: Label 'Microsoft Copilot is deactivated in this environment. Microsoft Copilot settings can''t be changed while Microsoft Copilot is deactivated.';
        PreviewFeaturesMsg: Label 'One or more settings affect preview features.';
        SupplementalTermsLbl: Label 'Supplemental terms of use';
        CopilotInactiveMsg: Label 'The Copilot pane will not show on this environment because Microsoft Copilot is deactivated in the Copilot & agent capabilities page.';
        ActivateCopilotLbl: Label 'Activate Microsoft Copilot';
        SupplementalTermsLinkTok: Label 'https://go.microsoft.com/fwlink/?linkid=2227013', Locked = true;

    /// <summary>
    /// Resolves the effective Copilot Chat settings for a user and returns them as a version 1 JSON document.
    /// Raises an error for a genuine failure (for example an unknown user); it never returns a default on failure.
    /// </summary>
    procedure GetSettingsJson(UserSecurityId: Guid): Text
    var
        User: Record User;
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
        Settings: JsonObject;
        MasterActive: Boolean;
        HasUserSetting: Boolean;
        Result: Text;
    begin
        if IsNullGuid(UserSecurityId) then
            Error(EmptyUserSecurityIdErr);

        User.ReadIsolation(IsolationLevel::ReadCommitted);
        User.SetLoadFields("User Security ID");
        if not User.Get(UserSecurityId) then
            Error(UserNotFoundErr, UserSecurityId);

        MasterActive := IsChatMasterActive(UserSecurityId);
        GetEnvironmentSetting(CopilotChatEnvSetting);
        HasUserSetting := GetUserSetting(UserSecurityId, CopilotChatUserSetting);

        Settings.Add(VersionTok, 1);
        Settings.Add(ReadTok, BuildDecision(MasterActive, MasterActive, false));
        Settings.Add(EditTok, BuildDecision(MasterActive, ResolveSetting(MasterActive, HasUserSetting, CopilotChatEnvSetting.Edit, CopilotChatUserSetting.Edit), HasUserSetting));
        Settings.Add(BusinessSkillsTok, BuildDecision(MasterActive, ResolveSetting(MasterActive, HasUserSetting, CopilotChatEnvSetting."Business Skills", CopilotChatUserSetting."Business Skills"), HasUserSetting));
        Settings.Add(DeleteRecordsTok, BuildPauseDecision(MasterActive, HasUserSetting, CopilotChatEnvSetting, CopilotChatUserSetting));
        Settings.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// Resolves a single setting. A user with a user setting uses its value; any other user uses the environment default.
    /// </summary>
    procedure ResolveSetting(MasterActive: Boolean; HasUserSetting: Boolean; EnvironmentValue: Boolean; UserValue: Boolean): Boolean
    begin
        if not MasterActive then
            exit(false);
        if HasUserSetting then
            exit(UserValue);
        exit(EnvironmentValue);
    end;

    /// <summary>
    /// Resolves the Delete records setting. Deleting records requires Edit, so it is blocked when Copilot is deactivated or Edit is denied.
    /// Otherwise a user with a user setting uses its value; any other user uses the environment default.
    /// </summary>
    procedure ResolveDeleteRecords(MasterActive: Boolean; EditAllowed: Boolean; HasUserSetting: Boolean; EnvironmentValue: Enum "Copilot Chat Pause Behavior"; UserValue: Enum "Copilot Chat Pause Behavior"): Enum "Copilot Chat Pause Behavior"
    begin
        if not (MasterActive and EditAllowed) then
            exit(Enum::"Copilot Chat Pause Behavior"::Blocked);
        if HasUserSetting then
            exit(UserValue);
        exit(EnvironmentValue);
    end;

    /// <summary>
    /// Gets the environment defaults. If they have not been initialized, the product defaults are returned.
    /// </summary>
    procedure GetEnvironmentSetting(var CopilotChatEnvSetting: Record "Copilot Chat Env. Setting")
    begin
        CopilotChatEnvSetting.ReadIsolation(IsolationLevel::ReadCommitted);
        if not CopilotChatEnvSetting.Get() then
            CopilotChatEnvSetting.Init();
    end;

    /// <summary>
    /// Gets the user setting. Returns false when the user has no user setting and uses the environment defaults.
    /// </summary>
    procedure GetUserSetting(UserSecurityId: Guid; var CopilotChatUserSetting: Record "Copilot Chat User Setting"): Boolean
    begin
        CopilotChatUserSetting.ReadIsolation(IsolationLevel::ReadCommitted);
        exit(CopilotChatUserSetting.Get(UserSecurityId));
    end;

    /// <summary>
    /// Initializes a new user setting with the current environment defaults, so that adding a user doesn't change their effective settings.
    /// </summary>
    procedure InitUserSetting(var CopilotChatUserSetting: Record "Copilot Chat User Setting")
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
    begin
        GetEnvironmentSetting(CopilotChatEnvSetting);
        CopilotChatUserSetting.Edit := CopilotChatEnvSetting.Edit;
        CopilotChatUserSetting."Business Skills" := CopilotChatEnvSetting."Business Skills";
        CopilotChatUserSetting."Delete Records" := CopilotChatEnvSetting."Delete Records";
    end;

    local procedure BuildDecision(MasterActive: Boolean; Allowed: Boolean; HasUserSetting: Boolean): JsonObject
    var
        Decision: JsonObject;
    begin
        if Allowed then
            Decision.Add(DecisionTok, AllowedTok)
        else
            Decision.Add(DecisionTok, DeniedTok);

        case true of
            not MasterActive:
                Decision.Add(ReasonTok, MasterOffReasonTok);
            HasUserSetting:
                Decision.Add(ReasonTok, OverrideReasonTok);
            else
                Decision.Add(ReasonTok, DefaultReasonTok);
        end;

        exit(Decision);
    end;

    local procedure BuildPauseDecision(MasterActive: Boolean; HasUserSetting: Boolean; CopilotChatEnvSetting: Record "Copilot Chat Env. Setting"; CopilotChatUserSetting: Record "Copilot Chat User Setting"): JsonObject
    var
        Decision: JsonObject;
        EditAllowed: Boolean;
    begin
        EditAllowed := ResolveSetting(MasterActive, HasUserSetting, CopilotChatEnvSetting.Edit, CopilotChatUserSetting.Edit);
        case ResolveDeleteRecords(MasterActive, EditAllowed, HasUserSetting, CopilotChatEnvSetting."Delete Records", CopilotChatUserSetting."Delete Records") of
            Enum::"Copilot Chat Pause Behavior"::"Proceed Without Asking":
                Decision.Add(DecisionTok, AllowedTok);
            Enum::"Copilot Chat Pause Behavior"::"Always Ask":
                Decision.Add(DecisionTok, AskTok);
            else
                Decision.Add(DecisionTok, DeniedTok);
        end;

        case true of
            not MasterActive:
                Decision.Add(ReasonTok, MasterOffReasonTok);
            not EditAllowed:
                Decision.Add(ReasonTok, EditDeniedReasonTok);
            HasUserSetting:
                Decision.Add(ReasonTok, OverrideReasonTok);
            else
                Decision.Add(ReasonTok, DefaultReasonTok);
        end;

        exit(Decision);
    end;

    /// <summary>
    /// Checks whether the existing Copilot Chat capability (the master switch) is active at the environment level.
    /// Only organization-level privacy decisions are considered, so the result doesn't depend on the current user or company.
    /// </summary>
    procedure IsChatMasterActive(): Boolean
    var
        EmptyGuid: Guid;
    begin
        exit(IsChatMasterActive(EmptyGuid));
    end;

    /// <summary>
    /// Checks whether the existing Copilot Chat capability (the master switch) is active for the specified user, using the existing
    /// capability status, tenant block list and privacy notice checks. The result doesn't depend on the current session user or company.
    /// </summary>
    procedure IsChatMasterActive(UserSecurityId: Guid): Boolean
    var
        CopilotCapabilityImpl: Codeunit "Copilot Capability Impl";
    begin
        exit(CopilotCapabilityImpl.IsCapabilityEnabledForUser(Enum::"Copilot Capability"::Chat, GetChatMasterAppId(), UserSecurityId));
    end;

    procedure GetChatMasterAppId(): Guid
    var
        ModuleInfo: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(ModuleInfo);
        exit(ModuleInfo.Id());
    end;

    procedure HasManageSettingsPermission(): Boolean
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        exit(CopilotChatEnvSetting.WritePermission() and CopilotChatUserSetting.WritePermission());
    end;

    procedure CanManageSettings(): Boolean
    var
        EnvironmentInformation: Codeunit "Environment Information";
        AgentUtilities: Codeunit "Agent Utilities";
        ActiveAgentMetadataProvider: Enum "Agent Metadata Provider";
    begin
        if not EnvironmentInformation.IsSaaSInfrastructure() then
            exit(false);
        if AgentUtilities.IsAgentSession(ActiveAgentMetadataProvider) then
            exit(false);
        if not HasManageSettingsPermission() then
            exit(false);
        exit(IsChatMasterActive());
    end;

    /// <summary>
    /// Raises an error unless the current human user may change the Copilot Chat settings.
    /// </summary>
    procedure CheckCanManageSettings()
    var
        EnvironmentInformation: Codeunit "Environment Information";
        AgentUtilities: Codeunit "Agent Utilities";
        ActiveAgentMetadataProvider: Enum "Agent Metadata Provider";
    begin
        if not EnvironmentInformation.IsSaaSInfrastructure() then
            Error(NotSaaSErr, ProductName.Short());
        if AgentUtilities.IsAgentSession(ActiveAgentMetadataProvider) then
            Error(AgentSessionErr);
        if not HasManageSettingsPermission() then
            Error(NoPermissionErr);
        if not IsChatMasterActive() then
            Error(ChatNotActiveErr);
    end;

    /// <summary>
    /// Checks that a user setting belongs to an existing user.
    /// </summary>
    procedure CheckUserSettingUser(CopilotChatUserSetting: Record "Copilot Chat User Setting")
    var
        User: Record User;
    begin
        if IsNullGuid(CopilotChatUserSetting."User Security ID") then
            Error(UserRequiredErr);
        if not User.Get(CopilotChatUserSetting."User Security ID") then
            Error(UserNotFoundErr, CopilotChatUserSetting."User Security ID");
    end;

    /// <summary>
    /// Finds the user to add a user setting for. Raises an error when the user doesn't exist or already has a user setting.
    /// </summary>
    procedure FindUserForUserSetting(UserName: Code[50]): Guid
    var
        User: Record User;
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        User.SetRange("User Name", UserName);
        User.SetLoadFields("User Security ID");
        if not User.FindFirst() then
            Error(UserNameNotFoundErr, UserName);
        if CopilotChatUserSetting.Get(User."User Security ID") then
            Error(UserSettingExistsErr, UserName);
        exit(User."User Security ID");
    end;

    procedure CheckCanOpenSettings()
    begin
        if not HasManageSettingsPermission() then
            Error(NoPermissionErr);
    end;

    procedure SendPreviewNotification()
    var
        PreviewNotification: Notification;
    begin
        PreviewNotification.Id := '5d6a2f1e-8c3b-4f0a-9e7d-2b1c4a6f8e30';
        PreviewNotification.Message := PreviewFeaturesMsg;
        PreviewNotification.Scope := NotificationScope::LocalScope;
        PreviewNotification.AddAction(SupplementalTermsLbl, Codeunit::"Copilot Chat Settings Impl.", 'OpenSupplementalTerms');
        PreviewNotification.Send();
    end;

    procedure SendCopilotInactiveNotification()
    var
        InactiveNotification: Notification;
    begin
        InactiveNotification.Id := 'b03ba986-a39a-48a7-a27e-5962d57bcf13';
        InactiveNotification.Message := CopilotInactiveMsg;
        InactiveNotification.Scope := NotificationScope::LocalScope;
        InactiveNotification.AddAction(ActivateCopilotLbl, Codeunit::"Copilot Chat Settings Impl.", 'OpenCopilotCapabilities');
        InactiveNotification.Send();
    end;

    procedure OpenSupplementalTerms(PreviewNotification: Notification)
    begin
        Hyperlink(SupplementalTermsLinkTok);
    end;

    procedure OpenCopilotCapabilities(InactiveNotification: Notification)
    begin
        Page.Run(Page::"Copilot AI Capabilities");
    end;
}
