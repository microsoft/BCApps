// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Lets the user choose the file format before business skills are exported.
/// </summary>
page 4168 "Business Skill Export Dialog"
{
    PageType = StandardDialog;
    Caption = 'Export Business Skills';
    ApplicationArea = All;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(General)
            {
                ShowCaption = false;

                field(SkillCount; SkillCount)
                {
                    Caption = 'Skills';
                    ToolTip = 'Specifies the number of skills to export.';
                    Editable = false;
                }
                field(Format; ExportFormat)
                {
                    Caption = 'Format';
                    ToolTip = 'Specifies the file format of the export.';

                    trigger OnValidate()
                    begin
                        UpdateFormatDescription();
                    end;
                }
            }
            group(FormatInfo)
            {
                ShowCaption = false;

                field(FormatDescription; FormatDescription)
                {
                    ShowCaption = false;
                    Editable = false;
                    MultiLine = true;
                    ToolTip = 'Specifies what the selected format contains.';
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        UpdateFormatDescription();
    end;

    internal procedure SetSkillCount(NewSkillCount: Integer)
    begin
        SkillCount := NewSkillCount;
    end;

    internal procedure GetFormat(): Enum "Business Skill Export Format"
    begin
        exit(ExportFormat);
    end;

    local procedure UpdateFormatDescription()
    begin
        case ExportFormat of
            ExportFormat::"Standard Folders":
                FormatDescription := StandardFoldersTxt;
            ExportFormat::"Flat Files":
                FormatDescription := FlatFilesTxt;
            ExportFormat::Xml:
                FormatDescription := XmlTxt;
        end;
    end;

    var
        ExportFormat: Enum "Business Skill Export Format";
        SkillCount: Integer;
        FormatDescription: Text;
        StandardFoldersTxt: Label 'A zip file in the standard plugin layout. Each group gets a folder with a .claude-plugin/plugin.json manifest and a skills folder, where each skill has its own folder with a SKILL.md file. Skills without a group are written to the root of the zip file. Logos are added as logo files next to the group or skill, and the group of each skill is kept in its front matter. Use this format with other tools that read plugins.';
        FlatFilesTxt: Label 'A zip file in the standard plugin layout, where each skill is a single Markdown file named after the skill instead of a folder with a SKILL.md file. Groups still get their own folders with a manifest, and logos are added next to the files. Use this format to review or edit the skills as plain files.';
        XmlTxt: Label 'One XML file with all the skills, their groups and the logos of both, stored as Base64 text. Use this format to move business skills between environments, because importing it restores the groups as well as the skills.';
}
