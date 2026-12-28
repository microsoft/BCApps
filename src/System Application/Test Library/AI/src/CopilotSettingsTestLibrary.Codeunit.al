// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.TestLibraries.AI;

using System.AI;

codeunit 132934 "Copilot Settings Test Library"
{
    Permissions = tabledata "Copilot Settings" = rimd,
                  tabledata "Copilot Chat Env. Setting" = rimd,
                  tabledata "Copilot Chat User Setting" = rimd;

    var
        CopilotSettings: Record "Copilot Settings";

    procedure FindFirst(): Boolean
    begin
        CopilotSettings.SetAutoCalcFields("App Publisher");
        exit(CopilotSettings.FindFirst());
    end;

    procedure GetCapability(): Enum "Copilot Capability"
    begin
        exit(CopilotSettings."Capability");
    end;

    /// <summary>
    /// Gets the display name for a Copilot capability and app.
    /// </summary>
    /// <param name="Capability">The Copilot capability.</param>
    /// <param name="AppId">The application ID that registered the capability.</param>
    /// <returns>The display name of the Copilot capability.</returns>
    procedure GetCapabilityDisplayName(Capability: Enum "Copilot Capability"; AppId: Guid): Text
    var
        TempCopilotSettings: Record "Copilot Settings" temporary;
    begin
        TempCopilotSettings.Capability := Capability;
        TempCopilotSettings."App Id" := AppId;
        exit(TempCopilotSettings.GetCapabilityDisplayName());
    end;

    procedure GetAppId(): Guid
    begin
        exit(CopilotSettings."App ID");
    end;

    procedure GetAvailability(): Enum "Copilot Availability"
    begin
        exit(CopilotSettings."Availability");
    end;

    procedure GetStatus(): Enum "Copilot Status"
    begin
        exit(CopilotSettings."Status");
    end;

    procedure GetLearnMoreUrl(): Text
    begin
        exit(CopilotSettings."Learn More URL");
    end;

    procedure GetPublisher(): Text
    begin
        exit(CopilotSettings."App Publisher");
    end;

    procedure GetBillingType(): Enum "Copilot Billing Type"
    begin
        exit(CopilotSettings."Billing Type");
    end;

    procedure IsEmpty(): Boolean
    begin
        exit(CopilotSettings.IsEmpty());
    end;

    procedure Reset()
    begin
        CopilotSettings.Reset();
    end;

    procedure DeleteAll()
    begin
        CopilotSettings.DeleteAll();
    end;

    /// <summary>
    /// Registers the Copilot Chat capability with the given status. Required privacy notices must be approved separately.
    /// </summary>
    /// <param name="Status">The status to apply to the capability registered by System Application.</param>
    procedure SetCopilotChatStatus(Status: Enum "Copilot Status")
    var
        ChatCopilotSettings: Record "Copilot Settings";
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
    begin
        if not ChatCopilotSettings.Get(Enum::"Copilot Capability"::Chat, CopilotChatSettingsImpl.GetChatMasterAppId()) then begin
            ChatCopilotSettings.Init();
            ChatCopilotSettings.Capability := Enum::"Copilot Capability"::Chat;
            ChatCopilotSettings."App Id" := CopilotChatSettingsImpl.GetChatMasterAppId();
            ChatCopilotSettings.Status := Status;
            ChatCopilotSettings.Insert();
        end else begin
            ChatCopilotSettings.Status := Status;
            ChatCopilotSettings.Modify();
        end;
    end;

    /// <summary>
    /// Removes all environment and per-user Chat settings without running table validation triggers.
    /// </summary>
    procedure DeleteCopilotChatSettings()
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        CopilotChatEnvSetting.DeleteAll();
        CopilotChatUserSetting.DeleteAll();
    end;

    /// <summary>
    /// Builds the audit dimensions for a per-user settings change without emitting an audit event.
    /// </summary>
    /// <param name="PreviousTarget">The user security ID that owned the override before the change.</param>
    /// <param name="Target">The user security ID that owns the override after the change.</param>
    /// <param name="PreviousEdit">The previous Edit value.</param>
    /// <param name="Edit">The new Edit value.</param>
    /// <param name="PreviousSkills">The previous Business Skills value.</param>
    /// <param name="Skills">The new Business Skills value.</param>
    /// <param name="PreviousDelete">The previous ordinal of the internal Copilot Chat Pause Behavior enum.</param>
    /// <param name="DeleteRecords">The new ordinal of the internal Copilot Chat Pause Behavior enum.</param>
    /// <returns>The actor, operation, targets and previous and new settings used by the audit pipeline.</returns>
    /// <remarks>The internal pause-behavior enum cannot appear in public test-library signatures; pass its named members converted with AsInteger().</remarks>
    procedure GetCopilotChatAuditDimensions(PreviousTarget: Guid; Target: Guid; PreviousEdit: Boolean; Edit: Boolean; PreviousSkills: Boolean; Skills: Boolean; PreviousDelete: Integer; DeleteRecords: Integer): Dictionary of [Text, Text]
    var
        CopilotChatSettingsAudit: Codeunit "Copilot Chat Settings Audit";
    begin
        exit(CopilotChatSettingsAudit.BuildAuditDimensions('Modified', 'User',
            Format(PreviousTarget, 0, 9), Format(Target, 0, 9),
            CopilotChatSettingsAudit.SettingsSnapshot(PreviousEdit, PreviousSkills, Enum::"Copilot Chat Pause Behavior".FromInteger(PreviousDelete)),
            CopilotChatSettingsAudit.SettingsSnapshot(Edit, Skills, Enum::"Copilot Chat Pause Behavior".FromInteger(DeleteRecords))));
    end;

    /// <summary>
    /// Creates or updates the environment's Edit and Business Skills defaults without running table validation triggers.
    /// </summary>
    /// <param name="Edit">Whether editing is enabled by default.</param>
    /// <param name="BusinessSkills">Whether business skills are enabled by default.</param>
    /// <remarks>Preserves the existing Delete Records setting, or uses the product default when creating the record.</remarks>
    procedure SetCopilotChatEnvironmentDefaults(Edit: Boolean; BusinessSkills: Boolean)
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
    begin
        if not CopilotChatEnvSetting.Get() then begin
            CopilotChatEnvSetting.Init();
            CopilotChatEnvSetting.Insert();
        end;
        CopilotChatEnvSetting.Edit := Edit;
        CopilotChatEnvSetting."Business Skills" := BusinessSkills;
        CopilotChatEnvSetting.Modify();
    end;

    /// <summary>
    /// Creates or updates the environment's Delete Records default without running table validation triggers.
    /// </summary>
    /// <param name="DeleteRecords">A named member of the internal Copilot Chat Pause Behavior enum converted with AsInteger().</param>
    /// <remarks>Preserves the existing Edit and Business Skills settings, or uses product defaults when creating the record.</remarks>
    procedure SetCopilotChatEnvironmentDeleteRecords(DeleteRecords: Integer)
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
    begin
        if not CopilotChatEnvSetting.Get() then begin
            CopilotChatEnvSetting.Init();
            CopilotChatEnvSetting.Insert();
        end;
        CopilotChatEnvSetting."Delete Records" := Enum::"Copilot Chat Pause Behavior".FromInteger(DeleteRecords);
        CopilotChatEnvSetting.Modify();
    end;

    /// <summary>
    /// Creates or replaces a user's Chat setting values without running table validation triggers.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user whose override is being prepared.</param>
    /// <param name="Edit">Whether editing is enabled for the user.</param>
    /// <param name="BusinessSkills">Whether business skills are enabled for the user.</param>
    /// <param name="DeleteRecords">A named member of the internal Copilot Chat Pause Behavior enum converted with AsInteger().</param>
    procedure SetCopilotChatUserSetting(UserSecurityId: Guid; Edit: Boolean; BusinessSkills: Boolean; DeleteRecords: Integer)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if not CopilotChatUserSetting.Get(UserSecurityId) then begin
            CopilotChatUserSetting.Init();
            CopilotChatUserSetting."User Security ID" := UserSecurityId;
            CopilotChatUserSetting.Insert();
        end;
        CopilotChatUserSetting.Edit := Edit;
        CopilotChatUserSetting."Business Skills" := BusinessSkills;
        CopilotChatUserSetting."Delete Records" := Enum::"Copilot Chat Pause Behavior".FromInteger(DeleteRecords);
        CopilotChatUserSetting.Modify();
    end;

    /// <summary>
    /// Removes a user's Chat override if it exists, without running table validation triggers.
    /// </summary>
    /// <param name="UserSecurityId">The security ID identifying the override to remove.</param>
    procedure DeleteCopilotChatUserSetting(UserSecurityId: Guid)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if CopilotChatUserSetting.Get(UserSecurityId) then
            CopilotChatUserSetting.Delete();
    end;

    /// <summary>
    /// Reads the user's stored override rather than resolving effective settings.
    /// </summary>
    /// <param name="UserSecurityId">The security ID identifying the override to read.</param>
    /// <param name="Edit">Receives the stored Edit value when the override exists; otherwise unchanged.</param>
    /// <param name="BusinessSkills">Receives the stored Business Skills value when the override exists; otherwise unchanged.</param>
    /// <param name="DeleteRecords">Receives the stored pause-behavior enum ordinal when the override exists; otherwise unchanged.</param>
    /// <returns>True when an override exists; false when the user inherits environment defaults.</returns>
    procedure GetCopilotChatUserSetting(UserSecurityId: Guid; var Edit: Boolean; var BusinessSkills: Boolean; var DeleteRecords: Integer): Boolean
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if not CopilotChatUserSetting.Get(UserSecurityId) then
            exit(false);
        Edit := CopilotChatUserSetting.Edit;
        BusinessSkills := CopilotChatUserSetting."Business Skills";
        DeleteRecords := CopilotChatUserSetting."Delete Records".AsInteger();
        exit(true);
    end;

    /// <summary>
    /// Reads the stored environment defaults without creating a missing record.
    /// </summary>
    /// <param name="Edit">Receives the stored Edit default when the record exists; otherwise unchanged.</param>
    /// <param name="BusinessSkills">Receives the stored Business Skills default when the record exists; otherwise unchanged.</param>
    /// <param name="DeleteRecords">Receives the stored pause-behavior enum ordinal when the record exists; otherwise unchanged.</param>
    /// <returns>True when environment defaults are stored; false when the record is missing.</returns>
    procedure GetCopilotChatEnvironmentDefaults(var Edit: Boolean; var BusinessSkills: Boolean; var DeleteRecords: Integer): Boolean
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
    begin
        if not CopilotChatEnvSetting.Get() then
            exit(false);
        Edit := CopilotChatEnvSetting.Edit;
        BusinessSkills := CopilotChatEnvSetting."Business Skills";
        DeleteRecords := CopilotChatEnvSetting."Delete Records".AsInteger();
        exit(true);
    end;

    /// <summary>
    /// Initializes a user setting in memory from environment defaults without inserting it.
    /// </summary>
    /// <param name="Edit">Receives the Edit value that a new user setting starts with.</param>
    /// <param name="BusinessSkills">Receives the Business Skills value that a new user setting starts with.</param>
    /// <param name="DeleteRecords">Receives the initial pause-behavior enum ordinal.</param>
    /// <remarks>Uses product defaults when no environment setting is stored.</remarks>
    procedure GetNewCopilotChatUserSettingValues(var Edit: Boolean; var BusinessSkills: Boolean; var DeleteRecords: Integer)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
    begin
        CopilotChatUserSetting.Init();
        CopilotChatSettingsImpl.InitUserSetting(CopilotChatUserSetting);
        Edit := CopilotChatUserSetting.Edit;
        BusinessSkills := CopilotChatUserSetting."Business Skills";
        DeleteRecords := CopilotChatUserSetting."Delete Records".AsInteger();
    end;

    /// <summary>
    /// Inserts a user override through the protected write path, including authorization and user validation.
    /// </summary>
    /// <param name="UserSecurityId">The nonempty security ID of an existing user without a stored override.</param>
    /// <remarks>Raises an error when management is not allowed, the user is invalid, or an override already exists.</remarks>
    procedure InsertCopilotChatUserSettingWithTrigger(UserSecurityId: Guid)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        CopilotChatUserSetting.Init();
        CopilotChatUserSetting."User Security ID" := UserSecurityId;
        CopilotChatUserSetting.Insert(true);
    end;

    /// <summary>
    /// Runs install/upgrade initialization, creating missing environment defaults while preserving stored settings.
    /// </summary>
    procedure InitializeCopilotChatSettings()
    var
        CopilotCapabilityInstall: Codeunit "Copilot Capability Install";
    begin
        CopilotCapabilityInstall.InitializeCopilotChatSettings();
    end;
}