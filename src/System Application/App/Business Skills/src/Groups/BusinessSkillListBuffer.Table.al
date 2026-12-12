// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Holds the rows of the Business Skills page, which shows either skills or skill groups.
/// </summary>
table 4164 "Business Skill List Buffer"
{
    Access = Internal;
    Caption = 'Business Skill List Buffer';
    TableType = Temporary;
    DataClassification = SystemMetadata;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;

    fields
    {
        field(1; "Is Group"; Boolean)
        {
            Caption = 'Is Group';
        }
        field(2; "Group Code"; Code[20])
        {
            Caption = 'Group Code';
            ToolTip = 'Specifies the code of the skill group. Skills that belong to no group are in General.';
        }
        field(3; "Skill ID"; BigInteger)
        {
            Caption = 'Skill ID';
        }
        field(10; Name; Text[250])
        {
            Caption = 'Name';
            DataClassification = CustomerContent;
        }
        field(11; Description; Text[2048])
        {
            Caption = 'Description';
            DataClassification = CustomerContent;
        }
        field(12; Status; Enum "Business Skill Status")
        {
            Caption = 'Status';
            ToolTip = 'Specifies whether the skill is active.';
        }
        field(13; "Read-Only"; Boolean)
        {
            Caption = 'Read-Only';
            ToolTip = 'Specifies whether the content of the skill can be changed.';
        }
        field(14; Version; Text[50])
        {
            Caption = 'Version';
            ToolTip = 'Specifies the version of the skill content.';
        }
        field(15; "No. of Skills"; Integer)
        {
            Caption = 'No. of Skills';
            ToolTip = 'Specifies the number of skills in the group.';
        }
        field(16; "App Owned"; Boolean)
        {
            Caption = 'App Owned';
            ToolTip = 'Specifies whether the group belongs to an app and can be changed only by that app.';
        }
        field(17; "Status Text"; Text[100])
        {
            Caption = 'Status';
            ToolTip = 'Specifies whether the skill is active, or for a group, whether its skills are active and how many skills it contains.';
        }
        field(18; "No. of Active Skills"; Integer)
        {
            Caption = 'No. of Active Skills';
            ToolTip = 'Specifies the number of active skills in the group.';
        }
    }

    keys
    {
        key(PK; "Is Group", "Group Code", "Skill ID")
        {
            Clustered = true;
        }
        key(Name; Name)
        {
        }
    }

    fieldgroups
    {
        fieldgroup(Brick; Name, "Status Text", Description)
        {
        }
    }
}
