// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

page 4164 "Business Skill Import Dialog"
{
    PageType = StandardDialog;
    Caption = 'Import Business Skill';
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            field(Name; SkillName)
            {
                ApplicationArea = All;
                Caption = 'Name';
                ToolTip = 'Specifies a clear, descriptive name for the skill.';
            }
            field(Description; SkillDescription)
            {
                ApplicationArea = All;
                Caption = 'Description';
                ToolTip = 'Specifies what the skill does and when to use it.';
                MultiLine = true;
            }
        }
    }

    internal procedure SetMetadata(NewSkillName: Text[250]; NewSkillDescription: Text[2048])
    begin
        SkillName := NewSkillName;
        SkillDescription := NewSkillDescription;
    end;

    internal procedure GetMetadata(var NewSkillName: Text[250]; var NewSkillDescription: Text[2048])
    begin
        NewSkillName := SkillName;
        NewSkillDescription := SkillDescription;
    end;

    var
        SkillName: Text[250];
        SkillDescription: Text[2048];
}
