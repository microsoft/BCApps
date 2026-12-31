// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Security.AccessControl;

/// <summary>
/// Lists the users that can administer the skills within a skill group. A group without administrators can be managed by every
/// user with the permission to manage business skills; a group with administrators only by the listed users who also have that
/// permission.
/// </summary>
table 4167 "Business Skill Group Admin"
{
    Caption = 'Business Skill Group Administrator';
    DataPerCompany = false;
    ReplicateData = false;
    DataClassification = SystemMetadata;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;
    Permissions = tabledata User = r;

    fields
    {
        /// <summary>
        /// The ID of the group, or 0 for the General group, which contains the skills that belong to no group.
        /// </summary>
        field(1; "Group ID"; Integer)
        {
            Caption = 'Group ID';
            ToolTip = 'Specifies the skill group. 0 is the General group.';
        }
        field(2; "User Security ID"; Guid)
        {
            Caption = 'User Security ID';
            ToolTip = 'Specifies the user that can administer the skills in the group.';
            DataClassification = EndUserPseudonymousIdentifiers;
            TableRelation = User."User Security ID";
        }
        field(3; "User Name"; Code[50])
        {
            Caption = 'User Name';
            ToolTip = 'Specifies the name of the user that can administer the skills in the group.';
            FieldClass = FlowField;
            CalcFormula = lookup(User."User Name" where("User Security ID" = field("User Security ID")));
            Editable = false;
        }
    }

    keys
    {
        key(PK; "Group ID", "User Security ID")
        {
            Clustered = true;
        }
    }
}
