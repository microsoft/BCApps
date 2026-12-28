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

    procedure DeleteCopilotChatSettings()
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        CopilotChatEnvSetting.DeleteAll();
        CopilotChatUserSetting.DeleteAll();
    end;

    // The pause-behavior enum is internal to System Application and cannot appear in this library's public signatures.
    procedure GetCopilotChatAuditDimensions(PreviousTarget: Guid; Target: Guid; PreviousEdit: Boolean; Edit: Boolean; PreviousSkills: Boolean; Skills: Boolean; PreviousDelete: Integer; DeleteRecords: Integer): Dictionary of [Text, Text]
    var
        CopilotChatSettingsAudit: Codeunit "Copilot Chat Settings Audit";
    begin
        exit(CopilotChatSettingsAudit.BuildAuditDimensions('Modified', 'User',
            Format(PreviousTarget, 0, 9), Format(Target, 0, 9),
            CopilotChatSettingsAudit.SettingsSnapshot(PreviousEdit, PreviousSkills, Enum::"Copilot Chat Pause Behavior".FromInteger(PreviousDelete)),
            CopilotChatSettingsAudit.SettingsSnapshot(Edit, Skills, Enum::"Copilot Chat Pause Behavior".FromInteger(DeleteRecords))));
    end;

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

    /// <remarks>The value is the ordinal of the internal "Copilot Chat Pause Behavior" enum.</remarks>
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

    /// <remarks>DeleteRecords is the ordinal of the internal "Copilot Chat Pause Behavior" enum.</remarks>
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

    procedure DeleteCopilotChatUserSetting(UserSecurityId: Guid)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if CopilotChatUserSetting.Get(UserSecurityId) then
            CopilotChatUserSetting.Delete();
    end;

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

    procedure InsertCopilotChatUserSettingWithTrigger(UserSecurityId: Guid)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        CopilotChatUserSetting.Init();
        CopilotChatUserSetting."User Security ID" := UserSecurityId;
        CopilotChatUserSetting.Insert(true);
    end;

    procedure InitializeCopilotChatSettings()
    var
        CopilotCapabilityInstall: Codeunit "Copilot Capability Install";
    begin
        CopilotCapabilityInstall.InitializeCopilotChatSettings();
    end;
}