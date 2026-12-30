// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Environment.Configuration;
using System.Security.AccessControl;

/// <summary>
/// Authorizes changes to the Microsoft Copilot settings (Read, Edit, Business skills and Delete records) and supports the settings pages.
/// The settings are stored in the platform tables "Copilot Environment Settings" and "Copilot User Settings", which the platform reads itself.
/// The settings are environment-wide (not per company). The existing Copilot Chat capability is the master switch:
/// when the organization doesn't enable it, the settings can't be changed, but the stored values are kept.
/// While the EnableCopilotChatSettingsEnforcement server setting is off, Copilot Chat is blocked and the settings can't be changed.
/// </summary>
codeunit 7791 "Copilot Chat Settings Impl."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    // Only indirect read is granted here. Writes require the caller's own permissions.
    Permissions = tabledata "Copilot Environment Settings" = r,
                  tabledata "Copilot User Settings" = r,
                  tabledata User = r;

    var
        UserNotFoundErr: Label 'The user with security ID %1 does not exist.', Comment = '%1 - the user security ID';
        UserNameNotFoundErr: Label 'The user %1 does not exist.', Comment = '%1 - the user name';
        UserRequiredErr: Label 'Choose a user.';
        UserSettingExistsErr: Label 'The user %1 already has settings. Change the existing line instead.', Comment = '%1 - the user name';
        AgentSessionErr: Label 'Agents cannot change Microsoft Copilot settings.';
        NoPermissionErr: Label 'You do not have permission to manage Microsoft Copilot settings. Ask your administrator to grant you access.';
        ChatNotActiveErr: Label 'Microsoft Copilot settings can''t be changed until an administrator activates Microsoft Copilot and agrees to its privacy notice on the Copilot & agent capabilities page.';
        SettingsDisabledErr: Label 'Microsoft Copilot settings can''t be changed because they are turned off on the server.';
        SettingsDisabledMsg: Label 'Copilot can''t work with this environment because the Microsoft Copilot settings are turned off on the server. Contact your administrator.';
        PreviewFeaturesMsg: Label 'One or more settings affect preview features.';
        SupplementalTermsLbl: Label 'Supplemental terms of use';
        CopilotInactiveMsg: Label 'Copilot can''t work with this environment until an administrator activates Microsoft Copilot and agrees to its privacy notice on the Copilot & agent capabilities page.';
        ActivateCopilotLbl: Label 'Activate Microsoft Copilot';
        SupplementalTermsLinkTok: Label 'https://go.microsoft.com/fwlink/?linkid=2227013', Locked = true;

    /// <summary>
    /// Gets the environment settings. If they have not been initialized, the product defaults are returned.
    /// </summary>
    procedure GetEnvironmentSetting(var CopilotEnvironmentSettings: Record "Copilot Environment Settings")
    begin
        CopilotEnvironmentSettings.ReadIsolation(IsolationLevel::ReadCommitted);
        if not CopilotEnvironmentSettings.Get() then
            CopilotEnvironmentSettings.Init();
    end;

    /// <summary>
    /// Initializes new user settings with the current environment settings, so that adding a user doesn't change their effective settings.
    /// </summary>
    procedure InitUserSetting(var CopilotUserSettings: Record "Copilot User Settings")
    var
        CopilotEnvironmentSettings: Record "Copilot Environment Settings";
    begin
        GetEnvironmentSetting(CopilotEnvironmentSettings);
        CopilotUserSettings.Edit := CopilotEnvironmentSettings.Edit;
        CopilotUserSettings."Business Skills" := CopilotEnvironmentSettings."Business Skills";
        CopilotUserSettings."Delete Records" := CopilotEnvironmentSettings."Delete Records";
    end;

    /// <summary>
    /// Checks whether the organization enables the existing Copilot Chat capability (the master switch): an administrator activated it and
    /// agreed to its privacy notices. A user's own privacy approval is ignored, so the result doesn't depend on the current user or company.
    /// </summary>
    procedure IsChatMasterActive(): Boolean
    var
        CopilotCapabilityImpl: Codeunit "Copilot Capability Impl";
    begin
        exit(CopilotCapabilityImpl.IsCapabilityEnabledForOrganization(Enum::"Copilot Capability"::Chat, GetChatMasterAppId()));
    end;

    /// <summary>
    /// Checks whether the Microsoft Copilot settings are turned on by the EnableCopilotChatSettingsEnforcement server setting.
    /// While they are off, the platform blocks Copilot Chat for users and personal agents, and the settings can't be changed.
    /// </summary>
    procedure IsSettingsEnabled(): Boolean
    var
        ServerSetting: Codeunit "Server Setting";
        IsEnabled: Boolean;
        IsHandled: Boolean;
    begin
        OnBeforeIsSettingsEnabled(IsEnabled, IsHandled);
        if IsHandled then
            exit(IsEnabled);
        exit(ServerSetting.GetEnableCopilotChatSettingsEnforcement());
    end;

    /// <summary>
    /// Lets tests turn the Microsoft Copilot settings on or off without changing the server configuration.
    /// </summary>
    [InternalEvent(false)]
    local procedure OnBeforeIsSettingsEnabled(var IsEnabled: Boolean; var IsHandled: Boolean)
    begin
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
        CopilotEnvironmentSettings: Record "Copilot Environment Settings";
        CopilotUserSettings: Record "Copilot User Settings";
    begin
        exit(CopilotEnvironmentSettings.WritePermission() and CopilotUserSettings.WritePermission());
    end;

    procedure CanManageSettings(): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        ActiveAgentMetadataProvider: Enum "Agent Metadata Provider";
    begin
        if AgentUtilities.IsAgentSession(ActiveAgentMetadataProvider) then
            exit(false);
        if not HasManageSettingsPermission() then
            exit(false);
        if not IsSettingsEnabled() then
            exit(false);
        exit(IsChatMasterActive());
    end;

    /// <summary>
    /// Raises an error unless the current human user may change the Copilot Chat settings.
    /// </summary>
    procedure CheckCanManageSettings()
    var
        AgentUtilities: Codeunit "Agent Utilities";
        ActiveAgentMetadataProvider: Enum "Agent Metadata Provider";
    begin
        if AgentUtilities.IsAgentSession(ActiveAgentMetadataProvider) then
            Error(AgentSessionErr);
        if not HasManageSettingsPermission() then
            Error(NoPermissionErr);
        if not IsSettingsEnabled() then
            Error(SettingsDisabledErr);
        if not IsChatMasterActive() then
            Error(ChatNotActiveErr);
    end;

    /// <summary>
    /// Checks that user settings belong to an existing user.
    /// </summary>
    procedure CheckUserSettingUser(CopilotUserSettings: Record "Copilot User Settings")
    var
        User: Record User;
    begin
        if IsNullGuid(CopilotUserSettings."User Security ID") then
            Error(UserRequiredErr);
        if not User.Get(CopilotUserSettings."User Security ID") then
            Error(UserNotFoundErr, CopilotUserSettings."User Security ID");
    end;

    /// <summary>
    /// Finds the user to add a user setting for. Raises an error when the user doesn't exist or already has a user setting.
    /// </summary>
    procedure FindUserForUserSetting(UserName: Code[50]): Guid
    var
        User: Record User;
        CopilotUserSettings: Record "Copilot User Settings";
    begin
        User.SetRange("User Name", UserName);
        User.SetLoadFields("User Security ID");
        if not User.FindFirst() then
            Error(UserNameNotFoundErr, UserName);
        if CopilotUserSettings.Get(User."User Security ID") then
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

    procedure SendSettingsDisabledNotification()
    var
        DisabledNotification: Notification;
    begin
        DisabledNotification.Id := '0c6f3c1e-4b7a-4d58-9f2e-7a1d5b3c8e94';
        DisabledNotification.Message := SettingsDisabledMsg;
        DisabledNotification.Scope := NotificationScope::LocalScope;
        DisabledNotification.Send();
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
