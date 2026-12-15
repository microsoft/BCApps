// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// The file formats offered by the export dialog of business skills.
/// </summary>
enum 4164 "Business Skill Export Format"
{
    Access = Internal;
    Extensible = false;

    /// <summary>
    /// A zip file in the plugin layout with a folder per skill that contains its SKILL.md file.
    /// </summary>
    value(0; "Standard Folders")
    {
        Caption = 'Standard folders (<name>/SKILL.md)';
    }
    /// <summary>
    /// A zip file in the plugin layout with a Markdown file per skill.
    /// </summary>
    value(1; "Flat Files")
    {
        Caption = 'Flat files (<name>.md)';
    }
    /// <summary>
    /// One XML file with the skills, their groups and the logos of both.
    /// </summary>
    value(2; Xml)
    {
        Caption = 'XML (skills with groups and logos)';
    }
}
