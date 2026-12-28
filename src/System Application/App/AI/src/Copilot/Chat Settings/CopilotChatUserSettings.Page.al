// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Security.AccessControl;

/// <summary>
/// Shows the users that have settings different from the settings for this environment, with their access to Copilot.
/// Users who aren't listed use the settings for this environment.
/// </summary>
page 7791 "Copilot Chat User Settings"
{
    Caption = 'Overview of user access to Copilot';
    AboutTitle = 'Settings for individual users';
    AboutText = 'Users who aren''t listed use the settings for this environment. Add a line to choose different settings for a user, and delete the line to apply the settings for this environment again.';
    PageType = List;
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = "Copilot Chat User Setting";
    DelayedInsert = true;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Users)
            {
                field(EligibleBusinessCentralLicense; HasEligibleBusinessCentralLicense)
                {
                    Caption = 'Eligible Business Central license';
                    ToolTip = 'Indicates whether the user has an eligible Business Central license. Team Member and Device user licenses are not eligible.';
                    Editable = false;
                }
                field("User Name"; UserName)
                {
                    Caption = 'User Name';
                    ToolTip = 'Specifies the user that the settings apply to. Users who aren''t listed use the settings for this environment.';
                    TableRelation = User."User Name";
                    Editable = IsNewLine;
                    ShowMandatory = true;

                    trigger OnValidate()
                    begin
                        Rec."User Security ID" := CopilotChatSettingsImpl.FindUserForUserSetting(UserName);
                        Rec.CalcFields("User Name", "Full Name");
                        UserName := Rec."User Name";
                        LoadUserAccess();
                    end;
                }
                field("Full Name"; Rec."Full Name")
                {
                    ToolTip = 'Specifies the full name of the user.';
                }
                field(ChatPermission; HasCopilotChatPermission)
                {
                    Caption = 'Has permission to Copilot Chat';
                    ToolTip = 'Indicates that this user has a permission set that allows using the Copilot pane in one or more companies.';
                    Editable = false;
                }
                field(EditAndAct; Rec.Edit)
                {
                    ToolTip = 'Specifies whether Copilot can create new records, update fields, delete records, or run actions within this environment for this user.';

                    trigger OnValidate()
                    begin
                        UpdateEffectiveSettings();
                    end;
                }
                field(UseBusinessSkills; Rec."Business Skills")
                {
                    ToolTip = 'Specifies whether Copilot uses business skills to guide processes and action within this environment for this user.';

                    trigger OnValidate()
                    begin
                        UpdateEffectiveSettings();
                    end;
                }
                field(DeleteRecordBehavior; Rec."Delete Records")
                {
                    ToolTip = 'Determines Copilot''s behaviour for this user when, as part of its task, it needs to use the Delete system action to delete one or more records.';

                    trigger OnValidate()
                    begin
                        UpdateEffectiveSettings();
                    end;
                }
                field(HasRead; CanRead)
                {
                    Caption = 'Has read permission';
                    ToolTip = 'Indicates that this user can use Copilot to read data in this environment. Read is always on while Microsoft Copilot is activated.';
                    Editable = false;
                }
                field(HasEdit; CanEdit)
                {
                    Caption = 'Has edit permission';
                    ToolTip = 'Indicates that this user has permission to use Copilot to edit and act in this environment, in one or more companies.';
                    Editable = false;
                }
                field(HasBusinessSkills; CanUseBusinessSkills)
                {
                    Caption = 'Has business skills permission';
                    ToolTip = 'Indicates that Copilot uses business skills for this user, based on the settings for the user and whether Microsoft Copilot is activated.';
                    Editable = false;
                }
                field(EffectiveDeleteRecords; EffectiveDeleteRecords)
                {
                    Caption = 'Delete records behavior';
                    ToolTip = 'Specifies how Copilot behaves for this user when it needs to delete records, based on the settings for the user and whether Microsoft Copilot is activated. Deleting records is blocked when the user can''t edit with Copilot.';
                    Editable = false;
                }
            }
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        AgentUtilities.BlockPageFromBeingOpenedByAgent();
        CopilotChatSettingsImpl.CheckCanOpenSettings();

        ChatMasterActive := CopilotChatSettingsImpl.IsChatMasterActive();
        CopilotChatSettingsImpl.GetEnvironmentSetting(CopilotChatEnvSetting);
        if not CopilotChatSettingsImpl.CanManageSettings() then
            CurrPage.Editable(false);
        Rec.SetAutoCalcFields("User Name", "Full Name");
        if not ChatMasterActive then
            CopilotChatSettingsImpl.SendCopilotInactiveNotification();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        CopilotChatSettingsImpl.InitUserSetting(Rec);
        Clear(UserName);
        IsNewLine := true;
        LoadUserAccess();
    end;

    trigger OnAfterGetRecord()
    begin
        UserName := Rec."User Name";
        LoadUserAccess();
    end;

    trigger OnAfterGetCurrRecord()
    var
        StoredUserSetting: Record "Copilot Chat User Setting";
    begin
        IsNewLine := not StoredUserSetting.Get(Rec."User Security ID");
        UserName := Rec."User Name";
        LoadUserAccess();
    end;

    local procedure LoadUserAccess()
    var
        User: Record User;
    begin
        HasEligibleBusinessCentralLicense := false;
        HasCopilotChatPermission := false;
        if not IsNullGuid(Rec."User Security ID") then begin
            if not EligibleLicenses.Get(Rec."User Security ID", HasEligibleBusinessCentralLicense) then begin
                if User.Get(Rec."User Security ID") then
                    HasEligibleBusinessCentralLicense := CopilotChatUserAccess.HasEligibleBusinessCentralLicense(User);
                EligibleLicenses.Add(Rec."User Security ID", HasEligibleBusinessCentralLicense);
            end;
            if not ChatPermissions.Get(Rec."User Security ID", HasCopilotChatPermission) then begin
                HasCopilotChatPermission := CopilotChatUserAccess.HasCopilotChatPermission(Rec."User Security ID");
                ChatPermissions.Add(Rec."User Security ID", HasCopilotChatPermission);
            end;
        end;

        UpdateEffectiveSettings();
    end;

    local procedure UpdateEffectiveSettings()
    var
        UserChatMasterActive: Boolean;
    begin
        // A user's own privacy notice approval can only make Copilot available when the environment-level check doesn't.
        UserChatMasterActive := ChatMasterActive;
        if not UserChatMasterActive and not IsNullGuid(Rec."User Security ID") then
            UserChatMasterActive := CopilotChatSettingsImpl.IsChatMasterActive(Rec."User Security ID");

        // Every listed user has a user setting, so the values of the line apply.
        CanRead := UserChatMasterActive;
        CanEdit := CopilotChatSettingsImpl.ResolveSetting(UserChatMasterActive, true, CopilotChatEnvSetting.Edit, Rec.Edit);
        CanUseBusinessSkills := CopilotChatSettingsImpl.ResolveSetting(UserChatMasterActive, true, CopilotChatEnvSetting."Business Skills", Rec."Business Skills");
        EffectiveDeleteRecords := CopilotChatSettingsImpl.ResolveDeleteRecords(UserChatMasterActive, CanEdit, true, CopilotChatEnvSetting."Delete Records", Rec."Delete Records");
    end;

    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        CopilotChatUserAccess: Codeunit "Copilot Chat User Access";
        EligibleLicenses: Dictionary of [Guid, Boolean];
        ChatPermissions: Dictionary of [Guid, Boolean];
        EffectiveDeleteRecords: Enum "Copilot Chat Pause Behavior";
        UserName: Code[50];
        ChatMasterActive: Boolean;
        IsNewLine: Boolean;
        HasEligibleBusinessCentralLicense: Boolean;
        HasCopilotChatPermission: Boolean;
        CanRead: Boolean;
        CanEdit: Boolean;
        CanUseBusinessSkills: Boolean;
}
