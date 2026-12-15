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
                InstructionalText = 'The zip formats use the standard plugin layout with a folder per group. XML keeps everything in one file, including the groups and the logos.';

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
                }
            }
        }
    }

    internal procedure SetSkillCount(NewSkillCount: Integer)
    begin
        SkillCount := NewSkillCount;
    end;

    internal procedure GetFormat(): Enum "Business Skill Export Format"
    begin
        exit(ExportFormat);
    end;

    var
        ExportFormat: Enum "Business Skill Export Format";
        SkillCount: Integer;
}
