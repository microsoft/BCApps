// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Security.AccessControl;

/// <summary>
/// Per-user Copilot Chat settings. A user without a record uses the environment defaults; a user with a record uses the values of the record.
/// Deleting the record makes the user use the environment defaults again.
/// </summary>
table 7791 "Copilot Chat User Setting"
{
    Access = Internal;
    Caption = 'Copilot Chat User Setting';
    DataPerCompany = false;
    ReplicateData = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = X;

    fields
    {
        field(1; "User Security ID"; Guid)
        {
            Caption = 'User Security ID';
            DataClassification = EndUserPseudonymousIdentifiers;
            TableRelation = User."User Security ID";
        }
        field(3; Edit; Boolean)
        {
            Caption = 'Edit (preview)';
            DataClassification = SystemMetadata;
            InitValue = true;
        }
        field(4; "Business Skills"; Boolean)
        {
            Caption = 'Use business skills (preview)';
            DataClassification = SystemMetadata;
            InitValue = true;
        }
        field(5; "Delete Records"; Enum "Copilot Chat Pause Behavior")
        {
            Caption = 'Delete records';
            DataClassification = SystemMetadata;
            InitValue = "Always Ask";
        }
        field(10; "User Name"; Code[50])
        {
            Caption = 'User Name';
            FieldClass = FlowField;
            CalcFormula = lookup(User."User Name" where("User Security ID" = field("User Security ID")));
            Editable = false;
        }
        field(11; "Full Name"; Text[80])
        {
            Caption = 'Full Name';
            FieldClass = FlowField;
            CalcFormula = lookup(User."Full Name" where("User Security ID" = field("User Security ID")));
            Editable = false;
        }
    }

    keys
    {
        key(Key1; "User Security ID")
        {
            Clustered = true;
        }
    }

    trigger OnInsert()
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
        CopilotChatSettingsImpl.CheckUserSettingUser(Rec);
    end;

    trigger OnModify()
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
    end;

    trigger OnDelete()
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
    end;

    trigger OnRename()
    begin
        CopilotChatSettingsImpl.CheckCanManageSettings();
    end;

    var
        CopilotChatSettingsImpl: Codeunit "Copilot Chat Settings Impl.";
}
