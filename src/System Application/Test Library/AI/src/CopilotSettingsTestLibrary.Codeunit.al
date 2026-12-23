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

    procedure SetCopilotChatEnvironmentDefaults(Read: Boolean; Edit: Boolean; BusinessSkills: Boolean)
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
    begin
        if not CopilotChatEnvSetting.Get() then begin
            CopilotChatEnvSetting.Init();
            CopilotChatEnvSetting.Insert();
        end;
        CopilotChatEnvSetting.Read := Read;
        CopilotChatEnvSetting.Edit := Edit;
        CopilotChatEnvSetting."Business Skills" := BusinessSkills;
        CopilotChatEnvSetting.Modify();
    end;

    /// <remarks>The values are the ordinals of the "Copilot Chat Setting Value" enum: 0 = Use environment default, 1 = On, 2 = Off.</remarks>
    procedure SetCopilotChatUserSetting(UserSecurityId: Guid; Read: Integer; Edit: Integer; BusinessSkills: Integer)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if not CopilotChatUserSetting.Get(UserSecurityId) then begin
            CopilotChatUserSetting.Init();
            CopilotChatUserSetting."User Security ID" := UserSecurityId;
            CopilotChatUserSetting.Insert();
        end;
        CopilotChatUserSetting.Read := Enum::"Copilot Chat Setting Value".FromInteger(Read);
        CopilotChatUserSetting.Edit := Enum::"Copilot Chat Setting Value".FromInteger(Edit);
        CopilotChatUserSetting."Business Skills" := Enum::"Copilot Chat Setting Value".FromInteger(BusinessSkills);
        CopilotChatUserSetting.Modify();
    end;

    /// <remarks>The value is the ordinal of the "Copilot Chat Pause Behavior" enum: 0 = Always pause and ask, 1 = Proceed without asking, 2 = Blocked.</remarks>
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

    /// <remarks>The value is the ordinal of the "Copilot Chat Pause Override" enum: 0 = Use environment default, 1 = Blocked, 2 = Always pause and ask, 3 = Proceed without asking.</remarks>
    procedure SetCopilotChatUserDeleteRecords(UserSecurityId: Guid; DeleteRecords: Integer)
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if not CopilotChatUserSetting.Get(UserSecurityId) then begin
            CopilotChatUserSetting.Init();
            CopilotChatUserSetting."User Security ID" := UserSecurityId;
            CopilotChatUserSetting.Insert();
        end;
        CopilotChatUserSetting."Delete Records" := Enum::"Copilot Chat Pause Override".FromInteger(DeleteRecords);
        CopilotChatUserSetting.Modify();
    end;

    procedure GetCopilotChatUserSetting(UserSecurityId: Guid; var Read: Integer; var Edit: Integer; var BusinessSkills: Integer): Boolean
    var
        CopilotChatUserSetting: Record "Copilot Chat User Setting";
    begin
        if not CopilotChatUserSetting.Get(UserSecurityId) then
            exit(false);
        Read := CopilotChatUserSetting.Read.AsInteger();
        Edit := CopilotChatUserSetting.Edit.AsInteger();
        BusinessSkills := CopilotChatUserSetting."Business Skills".AsInteger();
        exit(true);
    end;

    procedure GetCopilotChatEnvironmentDefaults(var Read: Boolean; var Edit: Boolean; var BusinessSkills: Boolean): Boolean
    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
    begin
        if not CopilotChatEnvSetting.Get() then
            exit(false);
        Read := CopilotChatEnvSetting.Read;
        Edit := CopilotChatEnvSetting.Edit;
        BusinessSkills := CopilotChatEnvSetting."Business Skills";
        exit(true);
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