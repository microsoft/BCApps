// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Identifies the change reported by the OnBeforeChangeSkill event of codeunit "Business Skill".
/// </summary>
enum 4160 "Business Skill Change Type"
{
    Access = Public;
    Extensible = false;

    /// <summary>
    /// A new skill is about to be inserted. The pending record has no skill ID yet.
    /// </summary>
    value(0; Create)
    {
        Caption = 'Create';
    }
    /// <summary>
    /// A new skill is about to be inserted from an imported file. The pending record has no skill ID yet.
    /// </summary>
    value(1; Import)
    {
        Caption = 'Import';
    }
    /// <summary>
    /// The pending record is the source skill that is about to be copied. A Create change follows for the new copy.
    /// </summary>
    value(2; Copy)
    {
        Caption = 'Copy';
    }
    /// <summary>
    /// A saved skill is about to be modified without changing its content.
    /// </summary>
    value(3; Update)
    {
        Caption = 'Update';
    }
    /// <summary>
    /// A saved skill is about to be modified, and its content changes.
    /// </summary>
    value(4; "Update Content")
    {
        Caption = 'Update Content';
    }
    /// <summary>
    /// A saved skill is about to be activated.
    /// </summary>
    value(5; Activate)
    {
        Caption = 'Activate';
    }
    /// <summary>
    /// A saved skill is about to be deactivated.
    /// </summary>
    value(6; Deactivate)
    {
        Caption = 'Deactivate';
    }
    /// <summary>
    /// A saved skill is about to be deleted.
    /// </summary>
    value(7; Delete)
    {
        Caption = 'Delete';
    }
}
