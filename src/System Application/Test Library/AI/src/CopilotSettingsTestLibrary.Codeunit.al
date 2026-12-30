// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.TestLibraries.AI;

using System.AI;

codeunit 132934 "Copilot Settings Test Library"
{
    EventSubscriberInstance = Manual;
    Permissions = tabledata "Copilot Settings" = rimd,
                  tabledata "Copilot Environment Settings" = rimd,
                  tabledata "Copilot User Settings" = rimd;

    var
        CopilotSettings: Record "Copilot Settings";
        SettingsEnabled: Boolean;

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
    /// Sets whether the Microsoft Copilot settings are turned on, instead of reading the EnableCopilotChatSettingsEnforcement server setting.
    /// Takes effect while this instance is bound with BindSubscription.
    /// </summary>
    /// <param name="Enabled">Whether the settings are turned on.</param>
    procedure SetCopilotChatSettingsEnabled(Enabled: Boolean)
    begin
        SettingsEnabled := Enabled;
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Copilot Chat Settings Impl.", 'OnBeforeIsSettingsEnabled', '', false, false)]
    local procedure HandleOnBeforeIsSettingsEnabled(var IsEnabled: Boolean; var IsHandled: Boolean)
    begin
        IsEnabled := SettingsEnabled;
        IsHandled := true;
    end;

    /// <summary>
    /// Removes the environment settings and all settings for individual users.
    /// </summary>
    procedure DeleteCopilotChatSettings()
    var
        CopilotEnvironmentSettings: Record "Copilot Environment Settings";
        CopilotUserSettings: Record "Copilot User Settings";
    begin
        CopilotEnvironmentSettings.DeleteAll();
        CopilotUserSettings.DeleteAll();
    end;

    /// <summary>
    /// Creates or updates the environment's Edit and Business Skills settings.
    /// </summary>
    /// <param name="Edit">Whether editing is enabled for the environment.</param>
    /// <param name="BusinessSkills">Whether business skills are enabled for the environment.</param>
    /// <remarks>Preserves the existing Delete Records setting, or uses the product default when creating the record.</remarks>
    procedure SetCopilotChatEnvironmentDefaults(Edit: Boolean; BusinessSkills: Boolean)
    var
        CopilotEnvironmentSettings: Record "Copilot Environment Settings";
    begin
        if not CopilotEnvironmentSettings.Get() then begin
            CopilotEnvironmentSettings.Init();
            CopilotEnvironmentSettings.Insert();
        end;
        CopilotEnvironmentSettings.Edit := Edit;
        CopilotEnvironmentSettings."Business Skills" := BusinessSkills;
        CopilotEnvironmentSettings.Modify();
    end;

    /// <summary>
    /// Creates or updates the environment's Delete Records setting.
    /// </summary>
    /// <param name="DeleteRecords">What Copilot does when it needs to delete records.</param>
    /// <remarks>Preserves the existing Edit and Business Skills settings, or uses product defaults when creating the record.</remarks>
    procedure SetCopilotChatEnvironmentDeleteRecords(DeleteRecords: Enum "Copilot Delete Rec. Behavior")
    var
        CopilotEnvironmentSettings: Record "Copilot Environment Settings";
    begin
        if not CopilotEnvironmentSettings.Get() then begin
            CopilotEnvironmentSettings.Init();
            CopilotEnvironmentSettings.Insert();
        end;
        CopilotEnvironmentSettings."Delete Records" := DeleteRecords;
        CopilotEnvironmentSettings.Modify();
    end;

    /// <summary>
    /// Creates or replaces the settings for an individual user.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user.</param>
    /// <param name="Edit">Whether editing is enabled for the user.</param>
    /// <param name="BusinessSkills">Whether business skills are enabled for the user.</param>
    /// <param name="DeleteRecords">What Copilot does for the user when it needs to delete records.</param>
    procedure SetCopilotChatUserSetting(UserSecurityId: Guid; Edit: Boolean; BusinessSkills: Boolean; DeleteRecords: Enum "Copilot Delete Rec. Behavior")
    var
        CopilotUserSettings: Record "Copilot User Settings";
    begin
        if not CopilotUserSettings.Get(UserSecurityId) then begin
            CopilotUserSettings.Init();
            CopilotUserSettings."User Security ID" := UserSecurityId;
            CopilotUserSettings.Insert();
        end;
        CopilotUserSettings.Edit := Edit;
        CopilotUserSettings."Business Skills" := BusinessSkills;
        CopilotUserSettings."Delete Records" := DeleteRecords;
        CopilotUserSettings.Modify();
    end;

    /// <summary>
    /// Removes the settings for an individual user if they exist.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user.</param>
    procedure DeleteCopilotChatUserSetting(UserSecurityId: Guid)
    var
        CopilotUserSettings: Record "Copilot User Settings";
    begin
        if CopilotUserSettings.Get(UserSecurityId) then
            CopilotUserSettings.Delete();
    end;

    /// <summary>
    /// Reads the stored settings for an individual user.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user.</param>
    /// <param name="Edit">Receives the stored Edit value when the user has settings; otherwise unchanged.</param>
    /// <param name="BusinessSkills">Receives the stored Business Skills value when the user has settings; otherwise unchanged.</param>
    /// <param name="DeleteRecords">Receives the stored Delete Records value when the user has settings; otherwise unchanged.</param>
    /// <returns>True when the user has settings; false when the user uses the environment settings.</returns>
    procedure GetCopilotChatUserSetting(UserSecurityId: Guid; var Edit: Boolean; var BusinessSkills: Boolean; var DeleteRecords: Enum "Copilot Delete Rec. Behavior"): Boolean
    var
        CopilotUserSettings: Record "Copilot User Settings";
    begin
        if not CopilotUserSettings.Get(UserSecurityId) then
            exit(false);
        Edit := CopilotUserSettings.Edit;
        BusinessSkills := CopilotUserSettings."Business Skills";
        DeleteRecords := CopilotUserSettings."Delete Records";
        exit(true);
    end;

    /// <summary>
    /// Reads the stored environment settings without creating a missing record.
    /// </summary>
    /// <param name="Edit">Receives the stored Edit value when the record exists; otherwise unchanged.</param>
    /// <param name="BusinessSkills">Receives the stored Business Skills value when the record exists; otherwise unchanged.</param>
    /// <param name="DeleteRecords">Receives the stored Delete Records value when the record exists; otherwise unchanged.</param>
    /// <returns>True when environment settings are stored; false when the record is missing.</returns>
    procedure GetCopilotChatEnvironmentDefaults(var Edit: Boolean; var BusinessSkills: Boolean; var DeleteRecords: Enum "Copilot Delete Rec. Behavior"): Boolean
    var
        CopilotEnvironmentSettings: Record "Copilot Environment Settings";
    begin
        if not CopilotEnvironmentSettings.Get() then
            exit(false);
        Edit := CopilotEnvironmentSettings.Edit;
        BusinessSkills := CopilotEnvironmentSettings."Business Skills";
        DeleteRecords := CopilotEnvironmentSettings."Delete Records";
        exit(true);
    end;
}