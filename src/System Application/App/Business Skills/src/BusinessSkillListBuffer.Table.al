// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Holds the readable skills shown on the Business Skills page, including the values shown on the tile.
/// </summary>
table 4164 "Business Skill List Buffer"
{
    Caption = 'Business Skill';
    TableType = Temporary;
    DataClassification = SystemMetadata;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;

    fields
    {
        field(1; ID; BigInteger)
        {
            Caption = 'ID';
            ToolTip = 'Specifies the ID of the skill.';
        }
        field(2; Publisher; Text[250])
        {
            Caption = 'Publisher';
            ToolTip = 'Specifies the publisher of the app that owns the skill, or the user who created it.';
        }
        field(3; Title; Text[250])
        {
            Caption = 'Name';
            ToolTip = 'Specifies the name of the skill.';
        }
        field(4; Status; Enum "Business Skill Status")
        {
            Caption = 'Status';
            ToolTip = 'Specifies whether the skill is active.';
        }
        field(5; Description; Text[2048])
        {
            Caption = 'Description';
            ToolTip = 'Specifies what the skill is used for.';
        }
        field(6; Logo; Media)
        {
            Caption = 'Logo';
            ToolTip = 'Specifies the logo of the skill.';
        }
        field(7; Groups; Text[2048])
        {
            Caption = 'Groups';
            ToolTip = 'Specifies the groups of the skill. Skills without a group are in General.';
        }
        field(8; "Read-Only"; Boolean)
        {
            Caption = 'Read-Only';
            ToolTip = 'Specifies whether the skill content can be changed.';
        }
        field(9; Version; Text[50])
        {
            Caption = 'Version';
            ToolTip = 'Specifies the version of the skill content.';
        }
    }

    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
        key(Title; Title)
        {
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; Title, Status, Description)
        {
        }
        fieldgroup(Brick; Publisher, Title, Status, Description, Logo)
        {
        }
    }
}
