// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Assigns a business skill to a skill group. A skill can belong to several groups.
/// </summary>
/// <remarks>
/// Write through codeunit "Business Skill Group", which raises the change events.
/// </remarks>
table 4163 "Business Skill Group Member"
{
    Caption = 'Business Skill Group Member';
    DataPerCompany = false;
    ReplicateData = false;
    DataClassification = SystemMetadata;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;

    fields
    {
        field(3; "Group ID"; Integer)
        {
            Caption = 'Group ID';
            ToolTip = 'Specifies the skill group.';
            TableRelation = "Business Skill Group".ID;
        }
        field(2; "Skill ID"; BigInteger)
        {
            Caption = 'Skill ID';
            ToolTip = 'Specifies the skill that belongs to the group.';
        }
    }

    keys
    {
        key(PK; "Group ID", "Skill ID")
        {
            Clustered = true;
        }
        key(Skill; "Skill ID")
        {
        }
    }
}
