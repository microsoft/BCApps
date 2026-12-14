// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>Shows all accessible skills and their memberships using the same actions as the group card.</summary>
page 4168 "Business Skill List"
{
    PageType = ListPlus;
    Caption = 'All Business Skills';
    Extensible = true;
    ApplicationArea = All;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            part(Skills; "Business Skill List Part")
            {
                ApplicationArea = All;
            }
        }
    }

    /// <summary>Returns the selected readable skills when used as a lookup.</summary>
    procedure GetSelectedSkills(var Skill: Record "Business Skill")
    begin
        CurrPage.Skills.Page.GetSelectedSkills(Skill);
    end;
}
