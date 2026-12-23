// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Security.AccessControl;

/// <summary>
/// Shows the users of this environment with their access to Copilot, and lets administrators choose settings for individual users
/// that are different from the settings for this environment.
/// </summary>
page 7791 "Copilot Chat User Settings"
{
    Caption = 'Overview of user access to Copilot';
    PageType = List;
    ApplicationArea = All;
    UsageCategory = None;
    SourceTable = User;
    SourceTableTemporary = true;
    SourceTableView = sorting("User Name");
    InsertAllowed = false;
    DeleteAllowed = false;
    Extensible = false;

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
                field("User Name"; Rec."User Name")
                {
                    ToolTip = 'Specifies the name that the user must enter when signing in.';
                    Editable = false;
                }
                field("Full Name"; Rec."Full Name")
                {
                    ToolTip = 'Specifies the full name of the user.';
                    Editable = false;
                }
                field(ChatPermission; HasCopilotChatPermission)
                {
                    Caption = 'Has permission to Copilot Chat';
                    ToolTip = 'Indicates that this user has a permission set that allows using the Copilot pane in one or more companies.';
                    Editable = false;
                }
                field(Read; UserSetting.Read)
                {
                    Caption = 'Read';
                    ToolTip = 'Specifies whether Copilot''s answers can be grounded in data from this environment for this user. Choose Use environment default to apply the setting for this environment.';
                    Editable = SettingsEditable;

                    trigger OnValidate()
                    begin
                        SaveUserSetting(UserSetting.FieldNo(Read));
                    end;
                }
                field(EditAndAct; UserSetting.Edit)
                {
                    Caption = 'Edit (preview)';
                    ToolTip = 'Specifies whether Copilot can create new records, update fields, delete records, or run actions within this environment for this user. Choose Use environment default to apply the setting for this environment.';
                    Editable = SettingsEditable;

                    trigger OnValidate()
                    begin
                        SaveUserSetting(UserSetting.FieldNo(Edit));
                    end;
                }
                field(UseBusinessSkills; UserSetting."Business Skills")
                {
                    Caption = 'Use business skills (preview)';
                    ToolTip = 'Specifies whether Copilot uses business skills to guide processes and action within this environment for this user. Choose Use environment default to apply the setting for this environment.';
                    Editable = SettingsEditable;

                    trigger OnValidate()
                    begin
                        SaveUserSetting(UserSetting.FieldNo("Business Skills"));
                    end;
                }
                field(DeleteRecordBehavior; UserSetting."Delete Records")
                {
                    Caption = 'Delete records';
                    ToolTip = 'Determines Copilot''s behaviour for this user when, as part of its task, it needs to use the Delete system action to delete one or more records. Choose Use environment default to apply the setting for this environment.';
                    Editable = SettingsEditable;

                    trigger OnValidate()
                    begin
                        SaveUserSetting(UserSetting.FieldNo("Delete Records"));
                    end;
                }
                field(HasRead; CanRead)
                {
                    Caption = 'Has read permission';
                    ToolTip = 'Indicates that this user can use Copilot to read data in this environment, based on the settings for this environment, the settings for the user, and whether Microsoft Copilot is activated.';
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
                    ToolTip = 'Indicates that Copilot uses business skills for this user, based on the settings for this environment, the settings for the user, and whether Microsoft Copilot is activated.';
                    Editable = false;
                }
                field(EffectiveDeleteRecords; EffectiveDeleteRecords)
                {
                    Caption = 'Delete records behavior';
                    ToolTip = 'Specifies how Copilot behaves for this user when it needs to delete records, based on the settings for this environment, the settings for the user, and whether Microsoft Copilot is activated. Deleting records is blocked when the user can''t edit with Copilot.';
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
        SettingsEditable := CopilotChatSettingsImpl.CanManageSettings();
        CopilotChatSettingsImpl.GetEnvironmentSetting(CopilotChatEnvSetting);
        CopilotChatUserAccess.LoadUsers(Rec);
        if not ChatMasterActive then
            CopilotChatSettingsImpl.SendCopilotInactiveNotification();
    end;

    trigger OnAfterGetRecord()
    begin
        LoadUserAccess();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        LoadUserAccess();
    end;

    local procedure LoadUserAccess()
    begin
        if not EligibleLicenses.Get(Rec."User Security ID", HasEligibleBusinessCentralLicense) then begin
            HasEligibleBusinessCentralLicense := CopilotChatUserAccess.HasEligibleBusinessCentralLicense(Rec);
            EligibleLicenses.Add(Rec."User Security ID", HasEligibleBusinessCentralLicense);
        end;
        if not ChatPermissions.Get(Rec."User Security ID", HasCopilotChatPermission) then begin
            HasCopilotChatPermission := CopilotChatUserAccess.HasCopilotChatPermission(Rec."User Security ID");
            ChatPermissions.Add(Rec."User Security ID", HasCopilotChatPermission);
        end;

        CopilotChatSettingsImpl.GetUserSetting(Rec."User Security ID", UserSetting);
        UpdateEffectiveSettings();
    end;

    local procedure SaveUserSetting(EditedFieldNo: Integer)
    var
        StoredUserSetting: Record "Copilot Chat User Setting";
    begin
        // UserSetting is shared by all rows, so only the edited value is applied on top of what is stored for the current user.
        CopilotChatSettingsImpl.GetUserSetting(Rec."User Security ID", StoredUserSetting);
        case EditedFieldNo of
            UserSetting.FieldNo(Read):
                StoredUserSetting.Read := UserSetting.Read;
            UserSetting.FieldNo(Edit):
                StoredUserSetting.Edit := UserSetting.Edit;
            UserSetting.FieldNo("Business Skills"):
                StoredUserSetting."Business Skills" := UserSetting."Business Skills";
            UserSetting.FieldNo("Delete Records"):
                StoredUserSetting."Delete Records" := UserSetting."Delete Records";
        end;
        StoredUserSetting."User Security ID" := Rec."User Security ID";
        CopilotChatSettingsImpl.SaveUserSetting(StoredUserSetting);
        UserSetting := StoredUserSetting;
        UpdateEffectiveSettings();
    end;

    local procedure UpdateEffectiveSettings()
    var
        UserChatMasterActive: Boolean;
        IsOverride: Boolean;
    begin
        // A user's own privacy notice approval can only make Copilot available when the environment-level check doesn't.
        UserChatMasterActive := ChatMasterActive;
        if not UserChatMasterActive then
            UserChatMasterActive := CopilotChatSettingsImpl.IsChatMasterActive(Rec."User Security ID");

        CanRead := CopilotChatSettingsImpl.ResolveSetting(UserChatMasterActive, CopilotChatEnvSetting.Read, UserSetting.Read, IsOverride);
        CanEdit := CopilotChatSettingsImpl.ResolveSetting(UserChatMasterActive, CopilotChatEnvSetting.Edit, UserSetting.Edit, IsOverride);
        CanUseBusinessSkills := CopilotChatSettingsImpl.ResolveSetting(UserChatMasterActive, CopilotChatEnvSetting."Business Skills", UserSetting."Business Skills", IsOverride);
        EffectiveDeleteRecords := CopilotChatSettingsImpl.ResolveDeleteRecords(UserChatMasterActive, CanEdit, CopilotChatEnvSetting."Delete Records", UserSetting."Delete Records", IsOverride);
    end;

    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        UserSetting: Record "Copilot Chat User Setting";
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        CopilotChatUserAccess: Codeunit "Copilot Chat User Access";
        EligibleLicenses: Dictionary of [Guid, Boolean];
        ChatPermissions: Dictionary of [Guid, Boolean];
        EffectiveDeleteRecords: Enum "Copilot Chat Pause Behavior";
        ChatMasterActive: Boolean;
        SettingsEditable: Boolean;
        HasEligibleBusinessCentralLicense: Boolean;
        HasCopilotChatPermission: Boolean;
        CanRead: Boolean;
        CanEdit: Boolean;
        CanUseBusinessSkills: Boolean;
}
