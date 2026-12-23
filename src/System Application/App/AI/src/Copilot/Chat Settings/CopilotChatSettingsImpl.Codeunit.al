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
    // Only indirect read is granted here. Writes require the caller's own permissions (Copilot Chat - Admin permission set).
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
        NotSaaSErr: Label 'Microsoft Copilot settings are only available in Business Central online.';
        AgentSessionErr: Label 'Agents cannot change Microsoft Copilot settings.';
        NoPermissionErr: Label 'You do not have permission to manage Microsoft Copilot settings. Ask your administrator to assign you the COPILOT CHAT - ADMIN permission set.';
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
        EditAllowed: Boolean;
        IsOverride: Boolean;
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
        EditAllowed := ResolveSetting(MasterActive, CopilotChatEnvSetting.Edit, CopilotChatUserSetting.Edit, IsOverride);

        Settings.Add(VersionTok, 1);
        Settings.Add(ReadTok, BuildDecision(MasterActive, CopilotChatEnvSetting.Read, CopilotChatUserSetting.Read));
        Settings.Add(EditTok, BuildDecision(MasterActive, CopilotChatEnvSetting.Edit, CopilotChatUserSetting.Edit));
        Settings.Add(BusinessSkillsTok, BuildDecision(MasterActive, CopilotChatEnvSetting."Business Skills", CopilotChatUserSetting."Business Skills"));
        Settings.Add(DeleteRecordsTok, BuildPauseDecision(MasterActive, EditAllowed, CopilotChatEnvSetting."Delete Records", CopilotChatUserSetting."Delete Records"));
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

    /// <summary>
    /// Resolves the Delete records setting. Deleting records requires Edit, so it is blocked when Copilot is deactivated or Edit is denied.
    /// Otherwise an explicit user override wins over the environment default.
    /// </summary>
    procedure ResolveDeleteRecords(MasterActive: Boolean; EditAllowed: Boolean; EnvironmentDefault: Enum "Copilot Chat Pause Behavior"; UserOverride: Enum "Copilot Chat Pause Override"; var IsOverride: Boolean): Enum "Copilot Chat Pause Behavior"
    begin
        IsOverride := UserOverride <> UserOverride::"Use environment default";
        if not (MasterActive and EditAllowed) then
            exit(Enum::"Copilot Chat Pause Behavior"::Blocked);

        case UserOverride of
            UserOverride::Blocked:
                exit(Enum::"Copilot Chat Pause Behavior"::Blocked);
            UserOverride::"Always Ask":
                exit(Enum::"Copilot Chat Pause Behavior"::"Always Ask");
            UserOverride::"Proceed Without Asking":
                exit(Enum::"Copilot Chat Pause Behavior"::"Proceed Without Asking");
            else
                exit(EnvironmentDefault);
        end;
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

    procedure GetUserSetting(UserSecurityId: Guid; var CopilotChatUserSetting: Record "Copilot Chat User Setting")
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

    local procedure BuildPauseDecision(MasterActive: Boolean; EditAllowed: Boolean; EnvironmentDefault: Enum "Copilot Chat Pause Behavior"; UserOverride: Enum "Copilot Chat Pause Override"): JsonObject
    var
        Decision: JsonObject;
        IsOverride: Boolean;
    begin
        case ResolveDeleteRecords(MasterActive, EditAllowed, EnvironmentDefault, UserOverride, IsOverride) of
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
            IsOverride:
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
            Error(NotSaaSErr);
        if AgentUtilities.IsAgentSession(ActiveAgentMetadataProvider) then
            Error(AgentSessionErr);
        if not HasManageSettingsPermission() then
            Error(NoPermissionErr);
        if not IsChatMasterActive() then
            Error(ChatNotActiveErr);
    end;

    /// <summary>
    /// Saves the overrides of a user. Only users with at least one override are stored; a user who uses all environment defaults has no record.
    /// </summary>
    procedure SaveUserSetting(var NewCopilotChatUserSetting: Record "Copilot Chat User Setting")
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
        User: Record User;
        Exists: Boolean;
    begin
        CheckCanManageSettings();
        if not User.Get(NewCopilotChatUserSetting."User Security ID") then
            Error(UserNotFoundErr, NewCopilotChatUserSetting."User Security ID");

        CopilotChatUserSetting.LockTable();
        Exists := CopilotChatUserSetting.Get(NewCopilotChatUserSetting."User Security ID");
        if not HasOverride(NewCopilotChatUserSetting) then begin
            if Exists then
                CopilotChatUserSetting.Delete(true);
            exit;
        end;

        if not Exists then begin
            CopilotChatUserSetting.Init();
            CopilotChatUserSetting."User Security ID" := NewCopilotChatUserSetting."User Security ID";
            CopilotChatUserSetting.Insert(true);
        end;
        CopilotChatUserSetting.Read := NewCopilotChatUserSetting.Read;
        CopilotChatUserSetting.Edit := NewCopilotChatUserSetting.Edit;
        CopilotChatUserSetting."Business Skills" := NewCopilotChatUserSetting."Business Skills";
        CopilotChatUserSetting."Delete Records" := NewCopilotChatUserSetting."Delete Records";
        CopilotChatUserSetting.Modify(true);
    end;

    local procedure HasOverride(CopilotChatUserSetting: Record "Copilot Chat User Setting"): Boolean
    begin
        exit(
            (CopilotChatUserSetting.Read <> CopilotChatUserSetting.Read::"Use environment default") or
            (CopilotChatUserSetting.Edit <> CopilotChatUserSetting.Edit::"Use environment default") or
            (CopilotChatUserSetting."Business Skills" <> CopilotChatUserSetting."Business Skills"::"Use environment default") or
            (CopilotChatUserSetting."Delete Records" <> CopilotChatUserSetting."Delete Records"::"Use environment default"));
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
