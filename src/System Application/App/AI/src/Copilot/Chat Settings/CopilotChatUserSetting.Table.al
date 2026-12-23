// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Security.AccessControl;

/// <summary>
/// Sparse per-user overrides of the Copilot Chat environment defaults. A missing record means that the user uses the environment defaults.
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
        field(2; Read; Enum "Copilot Chat Setting Value")
        {
            Caption = 'Read';
            DataClassification = SystemMetadata;
        }
        field(3; Edit; Enum "Copilot Chat Setting Value")
        {
            Caption = 'Edit (preview)';
            DataClassification = SystemMetadata;
        }
        field(4; "Business Skills"; Enum "Copilot Chat Setting Value")
        {
            Caption = 'Use business skills (preview)';
            DataClassification = SystemMetadata;
        }
        field(5; "Delete Records"; Enum "Copilot Chat Pause Override")
        {
            Caption = 'Delete records';
            DataClassification = SystemMetadata;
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
