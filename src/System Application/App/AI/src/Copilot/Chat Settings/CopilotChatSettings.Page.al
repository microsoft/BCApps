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
    AdditionalSearchTerms = 'Copilot Chat settings,Copilot settings';
    SourceTable = "Copilot Chat Env. Setting";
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

                    field(Read; ReadAlwaysOn)
                    {
                        Caption = 'Read';
                        Editable = false;
                        AboutTitle = 'Copilot capabilities';
                        AboutText = 'Choose how everyone''s Copilot behaves';
                        ToolTip = 'When switched on, Copilot''s answers can be grounded in data from this environment. Reading with Copilot may use Copilot Credits.';
                    }
                    field(EditAndAct; Rec.Edit)
                    {
                        ToolTip = 'When switched on, Copilot can create new records, update fields, delete records, or run actions within this environment. Editing with Copilot may use Copilot Credits.';
                    }
                }
                group(ContextualIntelligence)
                {
                    Caption = 'Contextual intelligence';

                    field(UseBusinessSkills; Rec."Business Skills")
                    {
                        ToolTip = 'Business skills describe how work should be done within your organization: when enabled, Copilot uses skills to guide processes and action within this environment.';
                    }
                }
                group(PauseAndAsk)
                {
                    Caption = 'Pause and ask';
                    InstructionalText = 'Control how Copilot behaves when any of these situations occur.';

                    field(DeleteRecordBehavior; Rec."Delete Records")
                    {
                        ToolTip = 'Determines Copilot''s behaviour when, as part of its task, it needs to use the Delete system action to delete one or more records. This excludes cases where Copilot triggers an action or workflow where Business Central is designed to delete records.';
                    }
                }
            }
            group(UserPermissions)
            {
                Caption = 'User permissions and entitlements';
                InstructionalText = 'For users to get the most of Copilot, they must have a Copilot license, an eligible Business Central license, and multiple permissions for the companies they work with.';
                AboutTitle = 'User access';
                AboutText = 'Check users and their Copilot Chat permissions across all companies, and choose settings for individual users that are different from the settings for this environment.';

                field(ViewUserPermissions; ViewUserPermissionsLbl)
                {
                    ShowCaption = false;
                    Editable = false;
                    ToolTip = 'Opens an overview of user access to Copilot.';

                    trigger OnDrillDown()
                    begin
                        Page.Run(Page::"Copilot Chat User Settings");
                    end;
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
            // Only the product defaults are stored here, so the record is inserted without running the change validation.
            Rec.Insert();
        end;

        SettingsEditable := CopilotChatSettingsImpl.CanManageSettings();
        // Read is always on while Microsoft Copilot is active.
        ReadAlwaysOn := true;
        CopilotChatSettingsImpl.SendPreviewNotification();
        if not CopilotChatSettingsImpl.IsChatMasterActive() then
            CopilotChatSettingsImpl.SendCopilotInactiveNotification();
    end;

    var
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        SettingsEditable: Boolean;
        ReadAlwaysOn: Boolean;
        ViewUserPermissionsLbl: Label 'Get an overview of user access to Copilot';
}
