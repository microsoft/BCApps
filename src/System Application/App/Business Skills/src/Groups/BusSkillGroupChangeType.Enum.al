// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Identifies the change reported by the skill group events of codeunit "Business Skill Group".
/// </summary>
enum 4163 "Bus. Skill Group Change Type"
{
    Access = Public;
    Extensible = false;

    /// <summary>
    /// A new group is created.
    /// </summary>
    value(0; Create)
    {
        Caption = 'Create';
    }
    /// <summary>
    /// The name or description of a group changes.
    /// </summary>
    value(1; Update)
    {
        Caption = 'Update';
    }
    /// <summary>
    /// A group is deleted together with its skill assignments and administrators. The skills themselves are not deleted.
    /// </summary>
    value(2; Delete)
    {
        Caption = 'Delete';
    }
    /// <summary>
    /// A skill is added to a group.
    /// </summary>
    value(3; "Add Skill")
    {
        Caption = 'Add Skill';
    }
    /// <summary>
    /// A skill is removed from a group.
    /// </summary>
    value(4; "Remove Skill")
    {
        Caption = 'Remove Skill';
    }
    /// <summary>
    /// The code of a group changes, possibly together with its name and description. The group keeps its ID, so the skill
    /// assignments and administrators are kept.
    /// </summary>
    value(5; Rename)
    {
        Caption = 'Rename';
    }
}
