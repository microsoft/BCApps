// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Agents;
using System.Security.AccessControl;
using System.Security.User;

/// <summary>
/// Lists the users that have settings different from the settings for this environment, with their access to Copilot.
/// Users who aren't listed use the settings for this environment.
/// </summary>
page 7791 "Copilot Chat User Settings"
{
    Caption = 'Settings for individual users';
    PageType = ListPart;
    ApplicationArea = All;
    SourceTable = "Copilot User Settings";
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
                field("User Name"; UserName)
                {
                    Caption = 'User Name';
                    ToolTip = 'Specifies the user that the settings apply to. Users who aren''t listed use the settings for this environment.';
                    Editable = IsNewLine;
                    ShowMandatory = true;

                    trigger OnLookup(var Text: Text): Boolean
                    var
                        User: Record User;
                        UserSelection: Codeunit "User Selection";
                    begin
                        if not UserSelection.Open(User) then
                            exit(false);
                        if not User.FindFirst() then
                            exit(false);
                        Text := User."User Name";
                        exit(true);
                    end;

                    trigger OnValidate()
                    begin
                        Rec."User Security ID" := CopilotChatSettingsImpl.FindUserForUserSetting(UserName);
                        LoadUser();
                        LoadUserAccess();
                    end;
                }
                field("Full Name"; FullName)
                {
                    Caption = 'Full Name';
                    ToolTip = 'Specifies the full name of the user.';
                    Editable = false;
                }
                field(EditAndAct; Rec.Edit)
                {
                    Caption = 'Edit (preview)';
                    ToolTip = 'Specifies whether Copilot can create new records, update fields, delete records, or run actions within this environment for this user.';
                }
                field(UseBusinessSkills; Rec."Business Skills")
                {
                    Caption = 'Use business skills (preview)';
                    ToolTip = 'Specifies whether Copilot uses business skills to guide processes and action within this environment for this user.';
                }
                field(DeleteRecordBehavior; Rec."Delete Records")
                {
                    Caption = 'Delete records';
                    ToolTip = 'Determines Copilot''s behaviour for this user when, as part of its task, it needs to use the Delete system action to delete one or more records.';
                }
                field(EligibleBusinessCentralLicense; HasEligibleBusinessCentralLicense)
                {
                    Caption = 'Eligible Business Central license';
                    ToolTip = 'Indicates whether the user has an eligible Business Central license. Team Member and Device user licenses are not eligible.';
                    Editable = false;
                }
                field(ChatPermission; HasCopilotChatPermission)
                {
                    Caption = 'Has permission to Copilot Chat';
                    ToolTip = 'Indicates that this user has a permission set that allows using the Copilot pane in one or more companies.';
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
        if not CopilotChatSettingsImpl.CanManageSettings() then
            CurrPage.Editable(false);
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        CopilotChatSettingsImpl.InitUserSetting(Rec);
        IsNewLine := true;
        LoadUser();
        LoadUserAccess();
    end;

    trigger OnAfterGetRecord()
    begin
        LoadUser();
        LoadUserAccess();
    end;

    trigger OnAfterGetCurrRecord()
    var
        StoredUserSettings: Record "Copilot User Settings";
    begin
        IsNewLine := not StoredUserSettings.Get(Rec."User Security ID");
        LoadUser();
        LoadUserAccess();
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
        CopilotChatSettingsImpl.CheckUserSettingUser(Rec);
        exit(true);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
        exit(true);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
        exit(true);
    end;

    local procedure LoadUser()
    var
        User: Record User;
    begin
        Clear(UserName);
        Clear(FullName);
        if IsNullGuid(Rec."User Security ID") then
            exit;

        User.SetLoadFields("User Name", "Full Name");
        if not User.Get(Rec."User Security ID") then
            exit;
        UserName := User."User Name";
        FullName := User."Full Name";
    end;

    local procedure LoadUserAccess()
    var
        User: Record User;
    begin
        HasEligibleBusinessCentralLicense := false;
        HasCopilotChatPermission := false;
        if IsNullGuid(Rec."User Security ID") then
            exit;

        if not EligibleLicenses.Get(Rec."User Security ID", HasEligibleBusinessCentralLicense) then begin
            User.SetLoadFields("License Type");
            if User.Get(Rec."User Security ID") then
                HasEligibleBusinessCentralLicense := CopilotChatUserAccess.HasEligibleBusinessCentralLicense(User);
            EligibleLicenses.Add(Rec."User Security ID", HasEligibleBusinessCentralLicense);
        end;
        if not ChatPermissions.Get(Rec."User Security ID", HasCopilotChatPermission) then begin
            HasCopilotChatPermission := CopilotChatUserAccess.HasCopilotChatPermission(Rec."User Security ID");
            ChatPermissions.Add(Rec."User Security ID", HasCopilotChatPermission);
        end;
    end;

    var
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
        CopilotChatUserAccess: Codeunit "Copilot Chat User Access";
        EligibleLicenses: Dictionary of [Guid, Boolean];
        ChatPermissions: Dictionary of [Guid, Boolean];
        UserName: Code[50];
        FullName: Text[80];
        IsNewLine: Boolean;
        HasEligibleBusinessCentralLicense: Boolean;
        HasCopilotChatPermission: Boolean;
}
