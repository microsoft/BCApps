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

    procedure SetMetadata(Name: Text[250]; Description: Text[2048])
    begin
        SkillName := Name;
        SkillDescription := Description;
    end;

    procedure GetMetadata(var Name: Text[250]; var Description: Text[2048])
    begin
        Name := SkillName;
        Description := SkillDescription;
    end;

    var
        SkillName: Text[250];
        SkillDescription: Text[2048];
}
