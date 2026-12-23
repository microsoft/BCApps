// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

/// <summary>
/// Environment-wide defaults for the Copilot Chat settings. The table holds a single record that applies to all companies.
/// </summary>
table 7790 "Copilot Chat Env. Setting"
{
    Access = Internal;
    Caption = 'Copilot Chat Environment Setting';
    DataPerCompany = false;
    ReplicateData = false;
    InherentEntitlements = RIMDX;
    InherentPermissions = X;

    fields
    {
        field(1; "Primary Key"; Code[10])
        {
            Caption = 'Primary Key';
            DataClassification = SystemMetadata;
        }
        field(2; Read; Boolean)
        {
            Caption = 'Read';
            DataClassification = SystemMetadata;
            InitValue = true;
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
    }

    keys
    {
        key(Key1; "Primary Key")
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
