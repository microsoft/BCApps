// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Lists the business skill groups to pick from.
/// </summary>
page 4166 "Business Skill Group List"
{
    PageType = List;
    Caption = 'Business Skill Groups';
    SourceTable = "Business Skill Group";
    Editable = false;
    CardPageId = "Business Skill Group Card";
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Groups)
            {
                field("Code"; Rec.Code) { }
                field(Name; Rec.Name) { }
                field(Description; Rec.Description) { }
                field("No. of Skills"; Rec."No. of Skills") { }
            }

        }
    }

    trigger OnOpenPage()
    var
        SkillAccess: Codeunit "Business Skill Access";
    begin
        if Rec.FindSet() then
            repeat
                Rec.Mark(SkillAccess.CanReadGroup(Rec.Code) and SkillAccess.CanManageGroup(Rec.Code));
            until Rec.Next() = 0;
        Rec.MarkedOnly(true);
    end;
}
