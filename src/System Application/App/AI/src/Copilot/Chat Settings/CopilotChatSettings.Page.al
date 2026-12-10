// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;

/// <summary>
/// Lets administrators specify the environment defaults for the Copilot Chat capabilities.
/// </summary>
page 7790 "Copilot Chat Settings"
{
    PageType = Card;
    ApplicationArea = All;
    UsageCategory = Administration;
    Caption = 'Copilot Chat Settings';
    SourceTable = "Copilot Chat Env. Setting";
    InsertAllowed = false;
    DeleteAllowed = false;
    Extensible = false;

    layout
    {
        area(Content)
        {
            group(Status)
            {
                Caption = 'Status';

                field(CopilotChatStatus; ChatStatusTxt)
                {
                    Caption = 'Copilot Chat';
                    ToolTip = 'Specifies whether Copilot Chat is available in this environment. When Copilot Chat is unavailable, all Copilot Chat capabilities are turned off for all users and the settings can''t be changed. Turn on Copilot Chat on the Copilot & agent capabilities page.';
                    Editable = false;
                    StyleExpr = ChatStatusStyle;

                    trigger OnDrillDown()
                    begin
                        Page.Run(Page::"Copilot AI Capabilities");
                    end;
                }
            }
            group(EnvironmentDefaults)
            {
                Caption = 'Environment defaults';
                InstructionalText = 'These defaults apply to all users in all companies of this environment unless a user has an individual setting. Users must still have the permissions and licenses required for the data and actions involved.';
                Editable = SettingsEditable;

                field(Read; Rec.Read)
                {
                    ToolTip = 'Specifies whether users can use Copilot Chat to read Business Central data.';
                }
                field(Edit; Rec.Edit)
                {
                    ToolTip = 'Specifies whether users can use Copilot Chat to create and modify Business Central data.';
                }
                field("Business Skills"; Rec."Business Skills")
                {
                    ToolTip = 'Specifies whether users can use business skills in Copilot Chat.';
                }
            }
        }
    }

    actions
    {
        area(Navigation)
        {
            action(UserSettings)
            {
                ApplicationArea = All;
                Caption = 'User settings';
                Image = Users;
                ToolTip = 'Specify individual Copilot Chat settings for users that override the environment defaults.';
                RunObject = page "Copilot Chat User Settings";
            }
        }
        area(Promoted)
        {
            actionref(UserSettings_Promoted; UserSettings)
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

        if not Rec.Get() then begin
            Rec.Init();
            // Only the product defaults are stored here, so the record is inserted without running the change validation.
            Rec.Insert();
        end;

        ChatMasterActive := CopilotChatSettingsImpl.IsChatMasterActive();
        SettingsEditable := CopilotChatSettingsImpl.CanManageSettings();
        if ChatMasterActive then begin
            ChatStatusTxt := AvailableTxt;
            ChatStatusStyle := Format(PageStyle::Favorable);
        end else begin
            ChatStatusTxt := UnavailableTxt;
            ChatStatusStyle := Format(PageStyle::Unfavorable);
        end;
    end;

    var
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        ChatMasterActive: Boolean;
        SettingsEditable: Boolean;
        ChatStatusTxt: Text;
        ChatStatusStyle: Text;
        AvailableTxt: Label 'Available';
        UnavailableTxt: Label 'Unavailable';
}
