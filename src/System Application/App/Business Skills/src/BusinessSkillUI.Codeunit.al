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

    procedure SetSkillsActive(var Skill: Record "Business Skill"; Active: Boolean; HasGroupContext: Boolean; GroupId: Integer): Boolean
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
                    if not SkillAccess.CanChangeSkillState(Skill.ID, HasGroupContext, GroupId) then
                        Error(StateChangeDeniedErr);
                    Member.SetRange("Skill ID", Skill.ID);
                    if Member.Count() > 1 then
                        if not ConfirmSharedSkillState(Skill.Title, Active) then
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

    local procedure ConfirmSharedSkillState(SkillTitle: Text; Active: Boolean): Boolean
    begin
        if Active then
            exit(Confirm(StrSubstNo(SharedSkillActivateQst, SkillTitle), false));
        exit(Confirm(StrSubstNo(SharedSkillDeactivateQst, SkillTitle), false));
    end;

    local procedure NeedsStateChange(Skill: Record "Business Skill"; Active: Boolean): Boolean
    begin
        exit((Skill.Status = Skill.Status::Active) <> Active);
    end;

    procedure OpenSkill(SkillId: BigInteger; HasGroupContext: Boolean; GroupId: Integer)
    var
        Skill: Record "Business Skill";
        SkillAccess: Codeunit "Business Skill Access";
        SkillCard: Page "Business Skill Card";
    begin
        SkillAccess.VerifyReadSkill(SkillId);
        Skill.Get(SkillId);
        SkillCard.SetRecord(Skill);
        if HasGroupContext then
            SkillCard.SetGroupContext(GroupId);
        SkillCard.Run();
    end;

    /// <summary>Marks the readable skills, limited to a group when there is a group context. The group ID 0 means General.</summary>
    procedure MarkReadableSkills(var Skill: Record "Business Skill"; HasGroupContext: Boolean; GroupId: Integer)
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
        // A part refreshes after its group is deleted or its access changes, so an unreadable group shows no skills instead of an error.
        if HasGroupContext then
            if not SkillAccess.CanReadGroup(GroupId) then begin
                Skill.MarkedOnly(true);
                exit;
            end;
        if Candidate.FindSet() then
            repeat
                IncludeSkill := SkillAccess.CanReadSkill(Candidate.ID);
                if HasGroupContext then
                    if GroupId = 0 then
                        IncludeSkill := IncludeSkill and GroupImpl.IsInGeneral(Candidate.ID)
                    else
                        IncludeSkill := IncludeSkill and GroupImpl.HasSkill(GroupId, Candidate.ID);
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
        GroupIds: List of [Integer];
        GroupId: Integer;
    begin
        GroupImpl.GetGroups(SkillId, GroupIds);
        if GroupIds.Count() = 0 then
            exit(GeneralLbl);
        foreach GroupId in GroupIds do
            if SkillAccess.CanReadGroup(GroupId) and SkillGroup.Get(GroupId) then begin
                if GroupNames <> '' then
                    GroupNames += ', ';
                GroupNames += SkillGroup.Name;
            end;
    end;

    /// <summary>Fills the tile buffer with the readable skills, limited to a group when there is a group context.</summary>
    procedure LoadSkillBuffer(var TempSkillBuffer: Record "Business Skill List Buffer" temporary; HasGroupContext: Boolean; GroupId: Integer)
    var
        Skill: Record "Business Skill";
        TempAllSkills: Record "Business Skill List Buffer" temporary;
        LogoImpl: Codeunit "Business Skill Logo Impl.";
    begin
        TempAllSkills.Copy(TempSkillBuffer, true);
        TempAllSkills.Reset();
        TempAllSkills.DeleteAll();
        MarkReadableSkills(Skill, HasGroupContext, GroupId);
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
    procedure CopyAndOpenSkill(SkillId: BigInteger; HasGroupContext: Boolean; GroupId: Integer)
    var
        SkillImpl: Codeunit "Business Skill Impl.";
        CopySkillId: BigInteger;
    begin
        CopySkillId := SkillImpl.CopySkill(SkillId);
        Commit();
        OpenSkill(CopySkillId, HasGroupContext, GroupId);
    end;

    /// <summary>Lets the user pick a manageable group and adds the skills to it.</summary>
    procedure AddSkillsToGroup(var Skill: Record "Business Skill")
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        GroupList: Page "Business Skill Group List";
        GroupId: Integer;
    begin
        GroupList.LookupMode(true);
        if GroupList.RunModal() <> Action::LookupOK then
            exit;
        GroupId := GroupList.GetSelectedGroupId();
        if GroupId = 0 then
            exit;
        if Skill.FindSet() then
            repeat
                GroupImpl.AddSkill(GroupId, Skill.ID, GroupImpl.GetModuleId());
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

    /// <summary>
    /// Activates or deactivates all skills in the groups after confirmation. The group ID 0 means General, which contains the
    /// skills without a group. Skills that the user cannot read or whose status the user cannot change from the group are skipped,
    /// and the number of skipped skills is shown.
    /// </summary>
    /// <returns>True if the change was confirmed.</returns>
    procedure SetGroupsActive(GroupIds: List of [Integer]; Active: Boolean): Boolean
    var
        Skill: Record "Business Skill";
        SkillAccess: Codeunit "Business Skill Access";
        SkillImpl: Codeunit "Business Skill Impl.";
        SkillIds: List of [BigInteger];
        ChangeSkillIds: List of [BigInteger];
        SkippedSkillIds: List of [BigInteger];
        GroupId: Integer;
        SkillId: BigInteger;
        NoOfSharedSkills: Integer;
    begin
        foreach GroupId in GroupIds do begin
            SkillAccess.VerifyReadGroup(GroupId);
            GetGroupSkillIds(GroupId, SkillIds);
            foreach SkillId in SkillIds do
                if Skill.Get(SkillId) and NeedsStateChange(Skill, Active) and not ChangeSkillIds.Contains(SkillId) then
                    if SkillAccess.CanReadSkill(SkillId) and SkillAccess.CanChangeSkillState(SkillId, true, GroupId) then begin
                        ChangeSkillIds.Add(SkillId);
                        if SkippedSkillIds.Contains(SkillId) then
                            SkippedSkillIds.Remove(SkillId);
                    end else
                        if not SkippedSkillIds.Contains(SkillId) then
                            SkippedSkillIds.Add(SkillId);
        end;

        if ChangeSkillIds.Count() = 0 then begin
            if SkippedSkillIds.Count() > 0 then
                Message(SkippedSkillsMsg, SkippedSkillIds.Count())
            else
                if Active then
                    Message(NothingToActivateMsg)
                else
                    Message(NothingToDeactivateMsg);
            exit(false);
        end;

        foreach SkillId in ChangeSkillIds do
            if BelongsToOtherGroups(SkillId, GroupIds) then
                NoOfSharedSkills += 1;
        if not ConfirmGroupsActive(GroupIds, Active, ChangeSkillIds.Count(), NoOfSharedSkills) then
            exit(false);

        foreach SkillId in ChangeSkillIds do
            if Active then
                SkillImpl.ActivateSkill(SkillId)
            else
                SkillImpl.DeactivateSkill(SkillId);

        if SkippedSkillIds.Count() > 0 then
            Message(SkippedSkillsMsg, SkippedSkillIds.Count());
        exit(true);
    end;

    local procedure ConfirmGroupsActive(GroupIds: List of [Integer]; Active: Boolean; NoOfSkills: Integer; NoOfSharedSkills: Integer): Boolean
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        if NoOfSharedSkills > 0 then
            exit(Confirm(StrSubstNo(SharedGroupSkillsQst, NoOfSharedSkills), false));
        if GroupIds.Count() = 1 then
            if Active then
                exit(Confirm(StrSubstNo(ActivateGroupQst, NoOfSkills, GroupImpl.GetGroupCaption(GroupIds.Get(1))), true))
            else
                exit(Confirm(StrSubstNo(DeactivateGroupQst, NoOfSkills, GroupImpl.GetGroupCaption(GroupIds.Get(1))), true));
        if Active then
            exit(Confirm(StrSubstNo(ActivateGroupsQst, NoOfSkills), true));
        exit(Confirm(StrSubstNo(DeactivateGroupsQst, NoOfSkills), true));
    end;

    /// <summary>Gets the IDs of the skills in a group, or of the skills without a group for the ID 0 (General).</summary>
    procedure GetGroupSkillIds(GroupId: Integer; var SkillIds: List of [BigInteger])
    var
        Skill: Record "Business Skill";
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        if GroupId <> 0 then begin
            GroupImpl.GetSkills(GroupId, SkillIds);
            exit;
        end;
        Clear(SkillIds);
        if Skill.FindSet() then
            repeat
                if GroupImpl.IsInGeneral(Skill.ID) then
                    SkillIds.Add(Skill.ID);
            until Skill.Next() = 0;
    end;

    local procedure BelongsToOtherGroups(SkillId: BigInteger; GroupIds: List of [Integer]): Boolean
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillGroupIds: List of [Integer];
        SkillGroupId: Integer;
    begin
        GroupImpl.GetGroups(SkillId, SkillGroupIds);
        foreach SkillGroupId in SkillGroupIds do
            if not GroupIds.Contains(SkillGroupId) then
                exit(true);
        exit(false);
    end;

    /// <summary>
    /// Lets the user select the groups of a skill and applies the changes when the user chooses OK. Only the groups that the user
    /// can manage can be changed.
    /// </summary>
    /// <returns>True if the user chose OK.</returns>
    procedure EditSkillGroups(SkillId: BigInteger): Boolean
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        GroupSelection: Page "Business Skill Group Selection";
        CurrentGroupIds: List of [Integer];
        SelectedGroupIds: List of [Integer];
        GroupId: Integer;
    begin
        SkillAccess.VerifyReadSkill(SkillId);
        GroupSelection.SetSkill(SkillId);
        if GroupSelection.RunModal() <> Action::OK then
            exit(false);
        GroupSelection.GetSelectedGroups(SelectedGroupIds);
        GroupImpl.GetGroups(SkillId, CurrentGroupIds);
        foreach GroupId in CurrentGroupIds do
            if not SelectedGroupIds.Contains(GroupId) and SkillAccess.CanReadGroup(GroupId) then
                GroupImpl.RemoveSkill(GroupId, SkillId, GroupImpl.GetModuleId());
        foreach GroupId in SelectedGroupIds do
            if not CurrentGroupIds.Contains(GroupId) then
                GroupImpl.AddSkill(GroupId, SkillId, GroupImpl.GetModuleId());
        exit(true);
    end;

    var
        GeneralLbl: Label 'General';
        DeleteSkillsQst: Label 'Delete the selected skills from all groups?';
        StateChangeDeniedErr: Label 'You do not have permission to change the status of this business skill.';
        SharedSkillActivateQst: Label 'The skill %1 belongs to several groups. It will be activated in all of them. Do you want to continue?', Comment = '%1 = skill name';
        SharedSkillDeactivateQst: Label 'The skill %1 belongs to several groups. It will be deactivated in all of them. Do you want to continue?', Comment = '%1 = skill name';
        SharedGroupSkillsQst: Label '%1 of the skills in this group also belong to other groups. Activating or deactivating them changes them in all their groups. Do you want to continue?', Comment = '%1 = number of skills';
        ActivateGroupQst: Label 'Do you want to activate all %1 skills in the group %2?', Comment = '%1 = number of skills, %2 = group name';
        DeactivateGroupQst: Label 'Do you want to deactivate all %1 skills in the group %2?', Comment = '%1 = number of skills, %2 = group name';
        ActivateGroupsQst: Label 'Do you want to activate all %1 skills in the selected groups?', Comment = '%1 = number of skills';
        DeactivateGroupsQst: Label 'Do you want to deactivate all %1 skills in the selected groups?', Comment = '%1 = number of skills';
        SkippedSkillsMsg: Label '%1 skills were not changed, because you do not have permission to change their status.', Comment = '%1 = number of skills';
        NothingToActivateMsg: Label 'All skills in the group are already active.';
        NothingToDeactivateMsg: Label 'All skills in the group are already inactive.';
}
