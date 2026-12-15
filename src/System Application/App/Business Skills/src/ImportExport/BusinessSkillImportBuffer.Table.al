// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;
/// <summary>
/// Holds the files of an import package, the proposed action for each file and, after the import, its result.
/// </summary>
table 4161 "Business Skill Import Buffer"
{
    Access = Internal;
    TableType = Temporary;
    Caption = 'Business Skill Import';
    DataClassification = SystemMetadata;
    InherentEntitlements = X;
    InherentPermissions = X;

    fields
    {
        field(1; "Entry No."; Integer)
        {
            Caption = 'Entry No.';
        }
        field(2; Path; Text[2048])
        {
            Caption = 'File';
            ToolTip = 'Specifies the file and its path in the uploaded package.';
        }
        field(3; "Is Skill File"; Boolean)
        {
            Caption = 'Is Skill File';
        }
        field(4; "Is Xml File"; Boolean)
        {
            Caption = 'Is XML File';
        }
        field(5; "Is Valid"; Boolean)
        {
            Caption = 'Is Valid';
        }
        field(10; "Group Code"; Text[250])
        {
            Caption = 'Group Code';
        }
        field(11; "Group Name"; Text[250])
        {
            Caption = 'Group';
            ToolTip = 'Specifies the groups the skill is imported into. Groups in the skill metadata replace the group of its folder. Skills outside a group folder and without groups in their metadata are imported without a group.';
        }
        field(12; "Group Description"; Text[2048])
        {
            Caption = 'Group Description';
        }
        field(13; "Group Manifest"; Blob)
        {
            Caption = 'Group Manifest';
        }
        field(14; "Groups From Metadata"; Boolean)
        {
            Caption = 'Groups From Metadata';
        }
        field(15; "Metadata Group Codes"; Text[2048])
        {
            Caption = 'Metadata Group Codes';
        }
        field(16; "Metadata Groups"; Blob)
        {
            Caption = 'Metadata Groups';
        }
        field(17; "Group Logo"; Blob)
        {
            Caption = 'Group Logo';
        }
        field(18; "Skill Logo Path"; Text[2048])
        {
            Caption = 'Skill Logo Path';
        }
        field(19; "Skill Logo"; Blob)
        {
            Caption = 'Skill Logo';
        }
        field(20; "Skill Name"; Text[250])
        {
            Caption = 'Skill Name';
            ToolTip = 'Specifies the skill name from the front matter of the file.';
        }
        field(21; "Skill Description"; Text[2048])
        {
            Caption = 'Skill Description';
            ToolTip = 'Specifies the skill description from the front matter of the file.';
        }
        field(22; Content; Blob)
        {
            Caption = 'Content';
        }
        field(30; Action; Enum "Business Skill Import Action")
        {
            Caption = 'Action';
            ToolTip = 'Specifies whether the file is imported as a new skill, updates the existing skill with the same name, or is skipped.';

            trigger OnValidate()
            begin
                if (Action = xRec.Action) then
                    exit;
                if not "Is Skill File" or (xRec.Action = Action::"Not Supported") or (Action = Action::"Not Supported") then
                    Error(ActionNotChangeableErr);
                if (Action <> Action::Skip) and not "Is Valid" then
                    Error(InvalidFileErr, Reason);
                if (Action = Action::"Update Existing") and ("Existing Skill ID" = 0) then
                    Error(NoExistingSkillErr);
            end;
        }
        field(31; Reason; Text[2048])
        {
            Caption = 'Details';
            ToolTip = 'Specifies why the action is proposed, and any warnings about the file.';
        }
        field(32; "Existing Skill ID"; BigInteger)
        {
            Caption = 'Existing Skill ID';
        }
        field(33; "Combine Groups"; Boolean)
        {
            Caption = 'One Skill in All Groups';
            ToolTip = 'Specifies whether the skill files with this name in several groups are imported as one skill that belongs to all these groups.';
        }
        field(34; "Name Count"; Integer)
        {
            Caption = 'Name Count';
        }
        field(35; Warnings; Text[2048])
        {
            Caption = 'Warnings';
        }
        field(40; Result; Enum "Business Skill Import Result")
        {
            Caption = 'Result';
            ToolTip = 'Specifies the result of the import.';
        }
        field(41; "Result Message"; Text[2048])
        {
            Caption = 'Result Details';
            ToolTip = 'Specifies the reason for the result.';
        }
        field(42; "Imported Skill ID"; BigInteger)
        {
            Caption = 'Imported Skill ID';
        }
    }

    keys
    {
        key(PK; "Entry No.")
        {
            Clustered = true;
        }
        key(SkillName; "Skill Name")
        {
        }
        key(FileKind; "Is Skill File", "Is Xml File", "Is Valid")
        {
        }
    }

    var
        ActionNotChangeableErr: Label 'Only the action of a Markdown or XML file can be changed.';
        InvalidFileErr: Label 'The file cannot be imported: %1', Comment = '%1 = validation error';
        NoExistingSkillErr: Label 'There is no existing skill with this name to update.';
}
