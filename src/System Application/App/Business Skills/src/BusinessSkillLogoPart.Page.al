// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Shows and changes the logo of a skill, which appears on its tile.
/// </summary>
page 4168 "Business Skill Logo Part"
{
    Caption = 'Logo';
    PageType = CardPart;
    SourceTable = "Business Skill Logo";
    InsertAllowed = false;
    DeleteAllowed = false;
    ModifyAllowed = false;
    LinksAllowed = false;
    Extensible = false;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            field(Logo; Rec.Logo)
            {
                ApplicationArea = All;
                ShowCaption = false;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(ImportLogo)
            {
                ApplicationArea = All;
                Caption = 'Import';
                ToolTip = 'Import an image file as the logo of the skill.';
                Image = Import;
                Enabled = CanChangeLogo;

                trigger OnAction()
                begin
                    LogoImpl.UploadSkillLogo(SkillId);
                    CurrPage.Update(false);
                end;
            }
            action(RemoveLogo)
            {
                ApplicationArea = All;
                Caption = 'Remove';
                ToolTip = 'Remove the logo of the skill.';
                Image = Delete;
                Enabled = CanChangeLogo;

                trigger OnAction()
                var
                    GroupImpl: Codeunit "Business Skill Group Impl.";
                begin
                    if not Confirm(RemoveLogoQst) then
                        exit;
                    LogoImpl.RemoveSkillLogo(SkillId, GroupImpl.GetModuleId());
                    CurrPage.Update(false);
                end;
            }
        }
    }

    trigger OnFindRecord(Which: Text): Boolean
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        if Rec.GetFilter("Skill ID") <> '' then
            Evaluate(SkillId, Rec.GetFilter("Skill ID"));
        CanChangeLogo := (SkillId <> 0) and LogoImpl.CanChangeSkillLogo(SkillId, GroupImpl.GetModuleId());
        exit(Rec.Find(Which));
    end;

    var
        LogoImpl: Codeunit "Business Skill Logo Impl.";
        SkillId: BigInteger;
        CanChangeLogo: Boolean;
        RemoveLogoQst: Label 'Do you want to remove the logo?';
}
