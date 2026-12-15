// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Security.AccessControl;

codeunit 4173 "Business Skill UI"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata User = r;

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

    /// <summary>Marks the readable skills, limited to a group when there is a group context. Blank group code means General.</summary>
    procedure MarkReadableSkills(var Skill: Record "Business Skill"; HasGroupContext: Boolean; GroupCode: Code[20])
    var
        Candidate: Record "Business Skill";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        IncludeSkill: Boolean;
        CurrentSkillId: BigInteger;
    begin
        CurrentSkillId := Skill.ID;
        Skill.MarkedOnly(false);
        Skill.ClearMarks();
        if HasGroupContext then
            SkillAccess.VerifyReadGroup(GroupCode);
        if Candidate.FindSet() then
            repeat
                IncludeSkill := SkillAccess.CanReadSkill(Candidate.ID);
                if HasGroupContext then
                    if GroupCode = '' then
                        IncludeSkill := IncludeSkill and GroupImpl.IsInGeneral(Candidate.ID)
                    else
                        IncludeSkill := IncludeSkill and GroupImpl.HasSkill(GroupCode, Candidate.ID);
                if IncludeSkill then begin
                    Skill.Get(Candidate.ID);
                    Skill.Mark(true);
                end;
            until Candidate.Next() = 0;
        Skill.MarkedOnly(true);
        if CurrentSkillId <> 0 then
            if Skill.Get(CurrentSkillId) then;
    end;

    /// <summary>Returns the names of the readable groups of a skill, or General when the skill has no group.</summary>
    procedure GetGroupNames(SkillId: BigInteger) GroupNames: Text
    var
        SkillGroup: Record "Business Skill Group";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        Codes: List of [Code[20]];
        GroupCode: Code[20];
    begin
        GroupImpl.GetGroups(SkillId, Codes);
        if Codes.Count() = 0 then
            exit(GeneralLbl);
        foreach GroupCode in Codes do
            if SkillAccess.CanReadGroup(GroupCode) and SkillGroup.Get(GroupCode) then begin
                if GroupNames <> '' then
                    GroupNames += ', ';
                GroupNames += SkillGroup.Name;
            end;
    end;

    /// <summary>Fills the tile buffer with the readable skills, limited to a group when there is a group context.</summary>
    procedure LoadSkillBuffer(var TempSkillBuffer: Record "Business Skill List Buffer" temporary; HasGroupContext: Boolean; GroupCode: Code[20])
    var
        Skill: Record "Business Skill";
        TempAllSkills: Record "Business Skill List Buffer" temporary;
        LogoImpl: Codeunit "Business Skill Logo Impl.";
    begin
        TempAllSkills.Copy(TempSkillBuffer, true);
        TempAllSkills.Reset();
        TempAllSkills.DeleteAll();
        MarkReadableSkills(Skill, HasGroupContext, GroupCode);
        if Skill.FindSet() then
            repeat
                TempAllSkills.Init();
                TempAllSkills.ID := Skill.ID;
                TempAllSkills.Publisher := CopyStr(GetSkillPublisher(Skill), 1, MaxStrLen(TempAllSkills.Publisher));
                TempAllSkills.Title := Skill.Title;
                TempAllSkills.Status := Skill.Status;
                TempAllSkills.Description := Skill.Description;
                TempAllSkills.Groups := CopyStr(GetGroupNames(Skill.ID), 1, MaxStrLen(TempAllSkills.Groups));
                TempAllSkills."Read-Only" := Skill."Read-Only";
                TempAllSkills.Version := Skill.Version;
                LogoImpl.CopySkillLogo(Skill.ID, TempAllSkills);
                TempAllSkills.Insert();
            until Skill.Next() = 0;
    end;

    /// <summary>Returns the real skills of the buffer rows in the filter, for example the selection on a page.</summary>
    procedure GetBufferSkills(var TempSkillBuffer: Record "Business Skill List Buffer" temporary; var Skill: Record "Business Skill")
    begin
        Skill.Reset();
        Skill.ClearMarks();
        if TempSkillBuffer.FindSet() then
            repeat
                if Skill.Get(TempSkillBuffer.ID) then
                    Skill.Mark(true);
            until TempSkillBuffer.Next() = 0;
        Skill.MarkedOnly(true);
    end;

    /// <summary>Returns the publisher of the owning app, or the user who created a manual skill.</summary>
    procedure GetSkillPublisher(Skill: Record "Business Skill"): Text
    var
        SkillImpl: Codeunit "Business Skill Impl.";
    begin
        if Skill."Owning App Publisher" <> '' then
            exit(Skill."Owning App Publisher");
        if not IsNullGuid(Skill."Owning App ID") then
            exit(SkillImpl.GetAppPublisher(Skill."Owning App ID"));
        exit(GetUserName(Skill.SystemCreatedBy));
    end;

    /// <summary>Returns the publisher of the owning app, or the user who created a group.</summary>
    procedure GetGroupPublisher(SkillGroup: Record "Business Skill Group"): Text
    var
        SkillImpl: Codeunit "Business Skill Impl.";
    begin
        if not IsNullGuid(SkillGroup."Owning App ID") then
            exit(SkillImpl.GetAppPublisher(SkillGroup."Owning App ID"));
        exit(GetUserName(SkillGroup.SystemCreatedBy));
    end;

    local procedure GetUserName(UserSecurityId: Guid): Text
    var
        User: Record User;
    begin
        if IsNullGuid(UserSecurityId) then
            exit('');
        if User.Get(UserSecurityId) then
            exit(User."User Name");
        exit('');
    end;

    /// <summary>Creates a manual copy of a skill in the same groups and opens it.</summary>
    procedure CopyAndOpenSkill(SkillId: BigInteger; HasGroupContext: Boolean; GroupCode: Code[20])
    var
        SkillImpl: Codeunit "Business Skill Impl.";
        CopySkillId: BigInteger;
    begin
        CopySkillId := SkillImpl.CopySkill(SkillId);
        Commit();
        OpenSkill(CopySkillId, HasGroupContext, GroupCode);
    end;

    /// <summary>Lets the user pick a manageable group and adds the skills to it.</summary>
    procedure AddSkillsToGroup(var Skill: Record "Business Skill")
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        GroupList: Page "Business Skill Group List";
        GroupCode: Code[20];
    begin
        GroupList.LookupMode(true);
        if GroupList.RunModal() <> Action::LookupOK then
            exit;
        GroupCode := GroupList.GetSelectedGroupCode();
        if GroupCode = '' then
            exit;
        if Skill.FindSet() then
            repeat
                GroupImpl.AddSkill(GroupCode, Skill.ID, GroupImpl.GetModuleId());
            until Skill.Next() = 0;
    end;

    /// <summary>Deletes the skills from all groups after confirmation.</summary>
    procedure DeleteSkills(var Skill: Record "Business Skill")
    var
        SkillImpl: Codeunit "Business Skill Impl.";
    begin
        if not Confirm(DeleteSkillsQst, false) then
            exit;
        if Skill.FindSet() then
            repeat
                SkillImpl.DeleteSkill(Skill.ID);
            until Skill.Next() = 0;
    end;

    var
        GeneralLbl: Label 'General';
        DeleteSkillsQst: Label 'Delete the selected skills from all groups?';
        StateChangeDeniedErr: Label 'You do not have permission to change the status of this business skill.';
        SharedSkillStateQst: Label 'The skill %1 is used in multiple groups. Changing its status affects all groups. To remove it only from this group, use Remove from Group instead. Do you want to continue?', Comment = '%1 = skill name';
}
