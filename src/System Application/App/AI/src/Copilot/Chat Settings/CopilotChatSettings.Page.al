// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;

/// <summary>
/// Lets administrators control how Copilot works with this environment.
/// </summary>
page 7790 "Copilot Chat Settings"
{
    Caption = 'Microsoft Copilot settings';
    InstructionalText = 'Control how the Copilot pane, and other Copilot surfaces outside of Business Central, work with this environment.';
    AboutTitle = 'About Copilot';
    AboutText = 'Copilot is the AI-powered assistant that helps people across your organization unlock their creativity and automate tedious tasks. On this page, administrators control how Copilot behaves within this environment.';
    PageType = Card;
    ApplicationArea = All;
    UsageCategory = Administration;
    AdditionalSearchTerms = 'Microsoft Copilot settings,Microsoft Copilot setup,Copilot settings,Copilot Chat settings';
    SourceTable = "Copilot Environment Settings";
    InsertAllowed = false;
    DeleteAllowed = false;
    DataCaptionExpression = '';
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(Capabilities)
            {
                Caption = 'General';
                InstructionalText = 'These settings apply to Copilot for all users of this environment.';
                Editable = SettingsEditable;

                group(CoreCapabilities)
                {
                    Caption = 'Interactions';

                    field(Read; ReadAllowed)
                    {
                        Caption = 'Read';
                        Editable = false;
                        AboutTitle = 'Copilot capabilities';
                        AboutText = 'Choose how everyone''s Copilot behaves';
                        ToolTip = 'When switched on, Copilot''s answers can be grounded in data from this environment. Read is always on while Microsoft Copilot is activated. Reading with Copilot may use Copilot Credits.';
                    }
                    field(EditAndAct; Rec.Edit)
                    {
                        Caption = 'Edit (preview)';
                        ToolTip = 'When switched on, Copilot can create new records, update fields, delete records, or run actions within this environment. Editing with Copilot may use Copilot Credits.';
                    }
                }
                group(ContextualIntelligence)
                {
                    Caption = 'Contextual intelligence';

                    field(UseBusinessSkills; Rec."Business Skills")
                    {
                        Caption = 'Use business skills (preview)';
                        ToolTip = 'Business skills describe how work should be done within your organization: when enabled, Copilot uses skills to guide processes and action within this environment.';
                    }
                }
                group(PauseAndAsk)
                {
                    Caption = 'Pause and ask';
                    InstructionalText = 'Control how Copilot behaves when any of these situations occur.';

                    field(DeleteRecordBehavior; Rec."Delete Records")
                    {
                        Caption = 'Delete records';
                        ToolTip = 'Determines Copilot''s behaviour when, as part of its task, it needs to use the Delete system action to delete one or more records. This excludes cases where Copilot triggers an action or workflow where Business Central is designed to delete records.';
                    }
                }
            }
            group(UserPermissions)
            {
                Caption = 'Settings for individual users';
                InstructionalText = 'Users who aren''t listed use the settings for this environment. Add a line to choose different settings for a user, and delete the line to apply the settings for this environment again. For users to get the most of Copilot, they must also have a Copilot license, an eligible Business Central license, and permissions for the companies they work with.';
                AboutTitle = 'Settings for individual users';
                AboutText = 'Choose settings for individual users that are different from the settings for this environment, and check whether those users have an eligible Business Central license and permission to use Copilot Chat.';

                part(UserSettings; "Copilot Chat User Settings")
                {
                    ApplicationArea = All;
                    Editable = SettingsEditable;
                    ShowFilter = false;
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
        if not Rec.Get() then begin
            Rec.Init();
            // A missing record means the product defaults, which are stored the first time the page is opened.
            Rec.Insert();
        end;

        SettingsEditable := CopilotChatSettingsImpl.CanManageSettings();
        CopilotChatSettingsImpl.SendPreviewNotification();
        if not CopilotChatSettingsImpl.IsSettingsEnabled() then begin
            // While the settings are turned off on the server, Copilot Chat is blocked and the page is read-only.
            ReadAllowed := false;
            CopilotChatSettingsImpl.SendSettingsDisabledNotification();
            exit;
        end;

        // Read isn't stored: it follows whether the organization enables Microsoft Copilot.
        ReadAllowed := CopilotChatSettingsImpl.IsChatMasterActive();
        if not ReadAllowed then
            CopilotChatSettingsImpl.SendCopilotInactiveNotification();
    end;

    trigger OnModifyRecord(): Boolean
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
        exit(true);
    end;

    var
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        SettingsEditable: Boolean;
        ReadAllowed: Boolean;
}
