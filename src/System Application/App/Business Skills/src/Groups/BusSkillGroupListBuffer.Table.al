// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Holds the readable skill groups shown on the Business Skill Group List and Business Skill Group Selection pages, including the values shown on the tile.
/// </summary>
table 4165 "Bus. Skill Group List Buffer"
{
    Caption = 'Business Skill Group';
    TableType = Temporary;
    DataClassification = SystemMetadata;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;

    fields
    {
        field(9; ID; Integer)
        {
            Caption = 'ID';
            ToolTip = 'Specifies the ID of the skill group.';
        }
        field(1; "Code"; Code[20])
        {
            Caption = 'Code';
            ToolTip = 'Specifies the code of the skill group.';
        }
        field(2; Publisher; Text[250])
        {
            Caption = 'Publisher';
            ToolTip = 'Specifies the publisher of the app that owns the group, or the user who created it.';
        }
        field(3; Name; Text[100])
        {
            Caption = 'Name';
            ToolTip = 'Specifies the name of the skill group.';
        }
        field(4; "Status Text"; Text[100])
        {
            Caption = 'Status';
            ToolTip = 'Specifies whether the readable skills in the group are active, and how many there are.';
        }
        field(5; Description; Text[2048])
        {
            Caption = 'Description';
            ToolTip = 'Specifies what the skills in the group are used for.';
        }
        field(6; Logo; Media)
        {
            Caption = 'Logo';
            ToolTip = 'Specifies the logo of the skill group.';
        }
        field(7; "No. of Skills"; Integer)
        {
            Caption = 'No. of Skills';
            ToolTip = 'Specifies the number of readable skills in the group.';
        }
        field(8; "No. of Active Skills"; Integer)
        {
            Caption = 'No. of Active Skills';
            ToolTip = 'Specifies the number of readable active skills in the group.';
        }
        field(10; Selected; Boolean)
        {
            Caption = 'Selected';
            ToolTip = 'Specifies whether the skill belongs to the group.';
        }
    }

    keys
    {
        key(PK; ID)
        {
            Clustered = true;
        }
        key(GroupCode; "Code")
        {
        }
    }

    fieldgroups
    {
        fieldgroup(DropDown; "Code", Name, "Status Text")
        {
        }
        fieldgroup(Brick; Publisher, Name, "Status Text", Description, Logo)
        {
        }
    }
}
