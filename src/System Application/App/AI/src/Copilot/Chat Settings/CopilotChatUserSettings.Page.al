// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Security.AccessControl;
using System.Security.User;

/// <summary>
/// Lets administrators specify individual Copilot Chat settings that override the environment defaults for specific users.
/// </summary>
page 7791 "Copilot Chat User Settings"
{
    PageType = List;
    ApplicationArea = All;
    Caption = 'Copilot Chat User Settings';
    SourceTable = "Copilot Chat User Setting";
    InsertAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            group(ChatUnavailable)
            {
                ShowCaption = false;
                Visible = not ChatMasterActive;
                InstructionalText = 'Copilot Chat is unavailable in this environment, so all Copilot Chat capabilities are turned off for all users. The settings are kept and can be changed when Copilot Chat is available.';
            }
            repeater(Users)
            {
                field("User Name"; Rec."User Name")
                {
                    ToolTip = 'Specifies the name of the user.';
                    Editable = false;
                }
                field("Full Name"; Rec."Full Name")
                {
                    ToolTip = 'Specifies the full name of the user.';
                    Editable = false;
                }
                field(License; LicenseTxt)
                {
                    Caption = 'License';
                    ToolTip = 'Specifies whether the user has a license that includes Copilot Chat. The license can''t be determined automatically. Choose the value to learn how to check it manually.';
                    Editable = false;

                    trigger OnDrillDown()
                    begin
                        Hyperlink(CheckLicenseDocLinkLbl);
                    end;
                }
                field(Read; Rec.Read)
                {
                    ToolTip = 'Specifies whether the user can use Copilot Chat to read Business Central data. Use environment default means that the environment default applies.';
                    Editable = SettingsEditable;
                }
                field(EffectiveRead; EffectiveReadTxt)
                {
                    Caption = 'Effective Read';
                    ToolTip = 'Specifies whether reading data with Copilot Chat is currently allowed for the user, based on the environment default, the user setting and whether Copilot Chat is available.';
                    Editable = false;
                }
                field(Edit; Rec.Edit)
                {
                    ToolTip = 'Specifies whether the user can use Copilot Chat to create and modify Business Central data. Use environment default means that the environment default applies.';
                    Editable = SettingsEditable;
                }
                field(EffectiveEdit; EffectiveEditTxt)
                {
                    Caption = 'Effective Edit';
                    ToolTip = 'Specifies whether creating and modifying data with Copilot Chat is currently allowed for the user, based on the environment default, the user setting and whether Copilot Chat is available.';
                    Editable = false;
                }
                field("Business Skills"; Rec."Business Skills")
                {
                    ToolTip = 'Specifies whether the user can use business skills in Copilot Chat. Use environment default means that the environment default applies.';
                    Editable = SettingsEditable;
                }
                field(EffectiveBusinessSkills; EffectiveBusinessSkillsTxt)
                {
                    Caption = 'Effective Business skills';
                    ToolTip = 'Specifies whether business skills in Copilot Chat are currently allowed for the user, based on the environment default, the user setting and whether Copilot Chat is available.';
                    Editable = false;
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(AddUsers)
            {
                ApplicationArea = All;
                Caption = 'Add users';
                Image = AddAction;
                ToolTip = 'Select users who need settings that are different from the environment defaults.';
                Enabled = SettingsEditable;

                trigger OnAction()
                var
                    User: Record User;
                    UserSelection: Codeunit "User Selection";
                begin
                    if not UserSelection.Open(User) then
                        exit;
                    CopilotChatSettingsImpl.AddUserSettings(User);
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            actionref(AddUsers_Promoted; AddUsers)
            {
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
        CurrPage.Editable(SettingsEditable);
    end;

    trigger OnAfterGetRecord()
    begin
        UpdateEffectiveSettings();
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        exit(SettingsEditable);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateEffectiveSettings();
    end;

    local procedure UpdateEffectiveSettings()
    var
        UserChatMasterActive: Boolean;
    begin
        LicenseTxt := UnableToDetermineTxt;
        // A user's own privacy notice approval can only make Copilot Chat available when the environment-level check doesn't.
        UserChatMasterActive := ChatMasterActive;
        if not UserChatMasterActive then
            UserChatMasterActive := CopilotChatSettingsImpl.IsChatMasterActive(Rec."User Security ID");
        EffectiveReadTxt := CopilotChatSettingsImpl.GetEffectiveSettingText(UserChatMasterActive, CopilotChatEnvSetting.Read, Rec.Read);
        EffectiveEditTxt := CopilotChatSettingsImpl.GetEffectiveSettingText(UserChatMasterActive, CopilotChatEnvSetting.Edit, Rec.Edit);
        EffectiveBusinessSkillsTxt := CopilotChatSettingsImpl.GetEffectiveSettingText(UserChatMasterActive, CopilotChatEnvSetting."Business Skills", Rec."Business Skills");
    end;

    var
        CopilotChatEnvSetting: Record "Copilot Chat Env. Setting";
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        ChatMasterActive: Boolean;
        SettingsEditable: Boolean;
        LicenseTxt: Text;
        EffectiveReadTxt: Text;
        EffectiveEditTxt: Text;
        EffectiveBusinessSkillsTxt: Text;
        UnableToDetermineTxt: Label 'Unable to determine';
        CheckLicenseDocLinkLbl: Label 'https://learn.microsoft.com/dynamics365/business-central/dev-itpro/administration/licensing', Locked = true;
}
