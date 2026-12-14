// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

codeunit 4173 "Business Skill UI"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    procedure SetSkillsActive(var Skill: Record "Business Skill"; Active: Boolean; HasGroupContext: Boolean; GroupCode: Code[20]): Boolean
    var
        Member: Record "Business Skill Group Member";
        SkillAccess: Codeunit "Business Skill Access";
        SkillImpl: Codeunit "Business Skill Impl.";
    begin
        // Confirm the entire selection before changing any skill, so Cancel does not partially apply it.
        if Skill.FindSet() then
            repeat
                if NeedsStateChange(Skill, Active) then begin
                    SkillAccess.VerifyReadSkill(Skill.ID);
                    if not SkillAccess.CanChangeSkillState(Skill.ID, HasGroupContext, GroupCode) then
                        Error(StateChangeDeniedErr);
                    Member.SetRange("Skill ID", Skill.ID);
                    if Member.Count() > 1 then
                        if not Confirm(SharedSkillStateQst, false, Skill.Title) then
                            exit(false);
                end;
            until Skill.Next() = 0;
        if Skill.FindSet() then
            repeat
                if NeedsStateChange(Skill, Active) then
                    if Active then
                        SkillImpl.ActivateSkill(Skill.ID)
                    else
                        SkillImpl.DeactivateSkill(Skill.ID);
            until Skill.Next() = 0;
        exit(true);
    end;

    local procedure NeedsStateChange(Skill: Record "Business Skill"; Active: Boolean): Boolean
    begin
        exit((Skill.Status = Skill.Status::Active) <> Active);
    end;

    procedure OpenSkill(SkillId: BigInteger; HasGroupContext: Boolean; GroupCode: Code[20])
    var
        Skill: Record "Business Skill";
        SkillAccess: Codeunit "Business Skill Access";
        SkillCard: Page "Business Skill Card";
    begin
        SkillAccess.VerifyReadSkill(SkillId);
        Skill.Get(SkillId);
        SkillCard.SetRecord(Skill);
        if HasGroupContext then
            SkillCard.SetGroupContext(GroupCode);
        SkillCard.Run();
    end;

    var
        StateChangeDeniedErr: Label 'You do not have permission to change the status of this business skill.';
        SharedSkillStateQst: Label 'The skill %1 is used in multiple groups. Changing its status affects all groups. To remove it only from this group, use Remove from Group instead. Do you want to continue?', Comment = '%1 = skill name';
}
