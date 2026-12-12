// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Environment;
using System.Security.AccessControl;

/// <summary>
/// Stores, authorizes and resolves the Copilot Chat settings (Read, Edit and Business skills).
/// The settings are environment-wide (not per company). The existing Copilot Chat capability is the master switch:
/// when it is not active, all settings resolve to denied, but the stored values are kept.
/// </summary>
codeunit 7791 "Copilot Chat Settings Impl."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    // Only indirect read is granted here. Writes require the caller's own permissions (Copilot Chat - Admin permission set).
    Permissions = tabledata "Copilot Chat Env. Setting" = r,
                  tabledata "Copilot Chat User Setting" = r,
                  tabledata User = r;

    var
        VersionTok: Label 'version', Locked = true;
        ReadTok: Label 'read', Locked = true;
        EditTok: Label 'edit', Locked = true;
        BusinessSkillsTok: Label 'businessSkills', Locked = true;
        DecisionTok: Label 'decision', Locked = true;
        ReasonTok: Label 'reason', Locked = true;
        AllowedTok: Label 'allowed', Locked = true;
        DeniedTok: Label 'denied', Locked = true;
        DefaultReasonTok: Label 'default', Locked = true;
        OverrideReasonTok: Label 'override', Locked = true;
        MasterOffReasonTok: Label 'masterOff', Locked = true;
        EmptyUserSecurityIdErr: Label 'A user security ID must be specified.';
        UserNotFoundErr: Label 'The user with security ID %1 does not exist.', Comment = '%1 - the user security ID';
        NotSaaSErr: Label 'Copilot Chat settings are only available in Business Central online.';
        AgentSessionErr: Label 'Agents cannot change Copilot Chat settings.';
        NoPermissionErr: Label 'You do not have permission to manage Copilot Chat settings. Ask your administrator to assign you the COPILOT CHAT - ADMIN permission set.';
        ChatNotActiveErr: Label 'Copilot Chat is not active in this environment. Copilot Chat settings can''t be changed while Copilot Chat is turned off.';
        AllowedTxt: Label 'Allowed';
        DeniedTxt: Label 'Denied';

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
        GetUserSetting(UserSecurityId, CopilotChatUserSetting);

        Settings.Add(VersionTok, 1);
        Settings.Add(ReadTok, BuildDecision(MasterActive, CopilotChatEnvSetting.Read, CopilotChatUserSetting.Read));
        Settings.Add(EditTok, BuildDecision(MasterActive, CopilotChatEnvSetting.Edit, CopilotChatUserSetting.Edit));
        Settings.Add(BusinessSkillsTok, BuildDecision(MasterActive, CopilotChatEnvSetting."Business Skills", CopilotChatUserSetting."Business Skills"));
        Settings.WriteTo(Result);
        exit(Result);
    end;

    /// <summary>
    /// Resolves a single setting. An explicit user override wins over the environment default in either direction.
    /// </summary>
    procedure ResolveSetting(MasterActive: Boolean; EnvironmentDefault: Boolean; UserOverride: Enum "Copilot Chat Setting Value"; var IsOverride: Boolean): Boolean
    begin
        IsOverride := UserOverride <> UserOverride::"Use environment default";
        if not MasterActive then
            exit(false);

        case UserOverride of
            UserOverride::On:
                exit(true);
            UserOverride::Off:
                exit(false);
            else
                exit(EnvironmentDefault);
        end;
    end;

    procedure GetEffectiveSettingText(MasterActive: Boolean; EnvironmentDefault: Boolean; UserOverride: Enum "Copilot Chat Setting Value"): Text
    var
        IsOverride: Boolean;
    begin
        if ResolveSetting(MasterActive, EnvironmentDefault, UserOverride, IsOverride) then
            exit(AllowedTxt);
        exit(DeniedTxt);
    end;

    /// <summary>
    /// Gets the environment defaults. If they have not been initialized, the product defaults (all On) are returned.
    /// </summary>
    procedure GetEnvironmentSetting(var CopilotChatEnvSetting: Record "Copilot Chat Env. Setting")
    begin
        CopilotChatEnvSetting.ReadIsolation(IsolationLevel::ReadCommitted);
        if not CopilotChatEnvSetting.Get() then
            CopilotChatEnvSetting.Init();
    end;

    local procedure GetUserSetting(UserSecurityId: Guid; var CopilotChatUserSetting: Record "Copilot Chat User Setting")
    begin
        CopilotChatUserSetting.ReadIsolation(IsolationLevel::ReadCommitted);
        if not CopilotChatUserSetting.Get(UserSecurityId) then begin
            CopilotChatUserSetting.Init();
            CopilotChatUserSetting."User Security ID" := UserSecurityId;
        end;
    end;

    local procedure BuildDecision(MasterActive: Boolean; EnvironmentDefault: Boolean; UserOverride: Enum "Copilot Chat Setting Value"): JsonObject
    var
        Decision: JsonObject;
        IsOverride: Boolean;
    begin
        if ResolveSetting(MasterActive, EnvironmentDefault, UserOverride, IsOverride) then
            Decision.Add(DecisionTok, AllowedTok)
        else
            Decision.Add(DecisionTok, DeniedTok);

        if not MasterActive then
            Decision.Add(ReasonTok, MasterOffReasonTok)
        else
            if IsOverride then
                Decision.Add(ReasonTok, OverrideReasonTok)
            else
                Decision.Add(ReasonTok, DefaultReasonTok);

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
            Error(NotSaaSErr);
        if AgentUtilities.IsAgentSession(ActiveAgentMetadataProvider) then
            Error(AgentSessionErr);
        if not HasManageSettingsPermission() then
            Error(NoPermissionErr);
        if not IsChatMasterActive() then
            Error(ChatNotActiveErr);
    end;

    /// <summary>
    /// Adds user settings that use the environment defaults for the selected users. Existing user settings are not changed.
    /// </summary>
    procedure AddUserSettings(var User: Record User)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        CheckCanManageSettings();
        if not User.FindSet() then
            exit;

        repeat
            if not CopilotChatUserSetting.Get(User."User Security ID") then begin
                CopilotChatUserSetting.Init();
                CopilotChatUserSetting."User Security ID" := User."User Security ID";
                CopilotChatUserSetting.Insert(true);
            end;
        until User.Next() = 0;
    end;

    procedure CheckCanOpenSettings()
    var
        EnvironmentInformation: Codeunit "Environment Information";
    begin
        if not EnvironmentInformation.IsSaaSInfrastructure() then
            Error(NotSaaSErr);
        if not HasManageSettingsPermission() then
            Error(NoPermissionErr);
    end;
}
