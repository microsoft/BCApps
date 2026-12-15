// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// The optional logo of a business skill, shown on the skill tile.
/// </summary>
/// <remarks>
/// Write through codeunit "Business Skill Logo Impl.", which checks that the caller can edit the skill.
/// </remarks>
table 4166 "Business Skill Logo"
{
    Access = Internal;
    Caption = 'Business Skill Logo';
    DataPerCompany = false;
    ReplicateData = false;
    DataClassification = CustomerContent;
    InherentPermissions = RIMDX;
    InherentEntitlements = RIMDX;

    fields
    {
        field(1; "Skill ID"; BigInteger)
        {
            Caption = 'Skill ID';
            DataClassification = SystemMetadata;
        }
        field(2; Logo; Media)
        {
            Caption = 'Logo';
            ToolTip = 'Specifies the logo of the skill.';
        }
    }

    keys
    {
        key(PK; "Skill ID")
        {
            Clustered = true;
        }
    }
}
