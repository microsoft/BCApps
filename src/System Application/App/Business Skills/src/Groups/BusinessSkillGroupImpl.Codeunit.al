// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

codeunit 4171 "Business Skill Group Impl."
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure CreateGroup(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048]; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if GroupCode = '' then
            Error(GroupCodeRequiredErr);
        VerifyNotReserved(GroupCode);
        VerifyValidCode(GroupCode);
        if SkillGroup.Get(GroupCode) then
            Error(GroupExistsErr, GroupCode);
        if IsModule(CallerAppId) then
            VerifyCanManage()
        else
            SkillGroup."Owning App ID" := CallerAppId;
        SkillGroup.Code := GroupCode;
        SkillGroup.Name := Name;
        SkillGroup.Description := Description;
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Create, CallerAppId);
        SkillGroup.Insert(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Create, CallerAppId);
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure UpdateGroup(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048]; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        GetGroup(GroupCode, SkillGroup);
        if (SkillGroup.Name = Name) and (SkillGroup.Description = Description) then
            exit;
        VerifyCanChangeGroup(SkillGroup, CallerAppId);
        SkillGroup.Name := Name;
        SkillGroup.Description := Description;
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Update, CallerAppId);
        SkillGroup.Modify(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Update, CallerAppId);
    end;

    /// <summary>
    /// Changes the code of a group. The skill assignments follow the new code through the table relation of the member table.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    procedure RenameGroup(GroupCode: Code[20]; NewGroupCode: Code[20]; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        ExistingGroup: Record "Business Skill Group";
    begin
        if GroupCode = NewGroupCode then
            exit;
        if NewGroupCode = '' then
            Error(GroupCodeRequiredErr);
        GetGroup(GroupCode, SkillGroup);
        VerifyNotReserved(NewGroupCode);
        VerifyValidCode(NewGroupCode);
        if ExistingGroup.Get(NewGroupCode) then
            Error(GroupExistsErr, NewGroupCode);
        VerifyCanChangeGroup(SkillGroup, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Rename, CallerAppId);
        SkillGroup.Rename(NewGroupCode);
        BusinessSkillGroup.OnAfterRenameSkillGroup(SkillGroup, GroupCode, CallerAppId);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Rename, CallerAppId);
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure DeleteGroup(GroupCode: Code[20]; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        Member: Record "Business Skill Group Member";
    begin
        GetGroup(GroupCode, SkillGroup);
        VerifyCanChangeGroup(SkillGroup, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Delete, CallerAppId);
        Member.SetRange("Group Code", SkillGroup.Code);
        Member.DeleteAll();
        SkillGroup.Delete(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Delete, CallerAppId);
    end;

    procedure GroupExists(GroupCode: Code[20]): Boolean
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if GroupCode = '' then
            exit(false);
        exit(SkillGroup.Get(GroupCode));
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure AddSkill(GroupCode: Code[20]; SkillId: BigInteger; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
    begin
        VerifyNotReserved(GroupCode);
        GetGroup(GroupCode, SkillGroup);
        Skill.Get(SkillId);
        if Member.Get(SkillGroup.Code, SkillId) then
            exit;
        VerifyCanChangeMembers(SkillGroup, Skill, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Add Skill", CallerAppId);
        Member."Group Code" := SkillGroup.Code;
        Member."Skill ID" := SkillId;
        Member.Insert(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Add Skill", CallerAppId);
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure RemoveSkill(GroupCode: Code[20]; SkillId: BigInteger; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
    begin
        if not Member.Get(GroupCode, SkillId) then
            exit;
        GetGroup(GroupCode, SkillGroup);
        if not Skill.Get(SkillId) then
            Skill.ID := SkillId;
        VerifyCanChangeMembers(SkillGroup, Skill, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Remove Skill", CallerAppId);
        Member.Delete(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Remove Skill", CallerAppId);
    end;

    procedure HasSkill(GroupCode: Code[20]; SkillId: BigInteger): Boolean
    var
        Member: Record "Business Skill Group Member";
    begin
        exit(Member.Get(GroupCode, SkillId));
    end;

    procedure GetGroups(SkillId: BigInteger; var GroupCodes: List of [Code[20]])
    var
        Member: Record "Business Skill Group Member";
    begin
        Clear(GroupCodes);
        Member.SetCurrentKey("Skill ID");
        Member.SetRange("Skill ID", SkillId);
        if Member.FindSet() then
            repeat
                GroupCodes.Add(Member."Group Code");
            until Member.Next() = 0;
    end;

    procedure GetSkills(GroupCode: Code[20]; var SkillIds: List of [BigInteger])
    var
        Member: Record "Business Skill Group Member";
    begin
        Clear(SkillIds);
        Member.SetRange("Group Code", GroupCode);
        if Member.FindSet() then
            repeat
                SkillIds.Add(Member."Skill ID");
            until Member.Next() = 0;
    end;

    /// <summary>
    /// Returns the names of the readable groups of a skill, one per line, or General when the skill belongs to no group.
    /// </summary>
    procedure GetGroupNamesText(SkillId: BigInteger) Names: Text
    var
        SkillGroup: Record "Business Skill Group";
        SkillAccess: Codeunit "Business Skill Access";
        GroupCodes: List of [Code[20]];
        GroupCode: Code[20];
        LineBreak: Text[2];
    begin
        GetGroups(SkillId, GroupCodes);
        if GroupCodes.Count() = 0 then
            exit(GeneralGroupNameLbl);
        LineBreak[1] := 13;
        LineBreak[2] := 10;
        foreach GroupCode in GroupCodes do
            if SkillAccess.CanReadGroup(GroupCode) and SkillGroup.Get(GroupCode) then begin
                if Names <> '' then
                    Names += LineBreak;
                if SkillGroup.Name <> '' then
                    Names += SkillGroup.Name
                else
                    Names += SkillGroup.Code;
            end;
    end;

    /// <summary>
    /// Returns whether the skill belongs to no group and is therefore shown in General.
    /// </summary>
    procedure IsInGeneral(SkillId: BigInteger): Boolean
    var
        Member: Record "Business Skill Group Member";
    begin
        Member.SetCurrentKey("Skill ID");
        Member.SetRange("Skill ID", SkillId);
        exit(Member.IsEmpty());
    end;

    /// <summary>
    /// Creates the group if it does not exist yet, for groups found in imported files.
    /// </summary>
    procedure EnsureGroup(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048]; CallerAppId: Guid)
    begin
        if GroupExists(GroupCode) then
            exit;
        if Name = '' then
            Name := GroupCode;
        CreateGroup(GroupCode, Name, Description, CallerAppId);
    end;

    /// <summary>
    /// Adds the copy of a skill to the groups of its source.
    /// </summary>
    procedure CopyGroups(SourceSkillId: BigInteger; TargetSkillId: BigInteger; CallerAppId: Guid)
    var
        GroupCodes: List of [Code[20]];
        GroupCode: Code[20];
    begin
        GetGroups(SourceSkillId, GroupCodes);
        foreach GroupCode in GroupCodes do
            AddSkill(GroupCode, TargetSkillId, CallerAppId);
    end;

    /// <summary>
    /// Removes the assignments of a deleted skill. OnAfterDeleteSkill is raised for the skill itself.
    /// </summary>
    procedure DeleteSkillAssignments(SkillId: BigInteger)
    var
        Member: Record "Business Skill Group Member";
    begin
        Member.SetCurrentKey("Skill ID");
        Member.SetRange("Skill ID", SkillId);
        Member.DeleteAll();
    end;

    /// <summary>
    /// Returns whether the caller may change or delete the group: a group of an installed app can be changed only by that app;
    /// other groups need the permission to manage business skills.
    /// </summary>
    procedure CanChangeGroup(SkillGroup: Record "Business Skill Group"; CallerAppId: Guid; var ChangeError: Text): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        OwningModule: ModuleInfo;
    begin
        Clear(ChangeError);
        if not IsNullGuid(SkillGroup."Owning App ID") then
            if NavApp.GetModuleInfo(SkillGroup."Owning App ID", OwningModule) then begin
                if CallerAppId = SkillGroup."Owning App ID" then
                    exit(true);
                ChangeError := StrSubstNo(GroupOwnedByAppErr, SkillGroup.Code, OwningModule.Name);
                exit(false);
            end;
        if AgentUtilities.CanCurrentUserManageBusinessSkills() then
            exit(true);
        ChangeError := ManageNotAllowedErr;
        exit(false);
    end;

    procedure IsAppOwned(SkillGroup: Record "Business Skill Group"): Boolean
    var
        OwningModule: ModuleInfo;
    begin
        if IsNullGuid(SkillGroup."Owning App ID") then
            exit(false);
        exit(NavApp.GetModuleInfo(SkillGroup."Owning App ID", OwningModule));
    end;

    procedure GetModuleId(): Guid
    var
        CurrentModule: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        exit(CurrentModule.Id);
    end;

    procedure IsModule(CallerAppId: Guid): Boolean
    begin
        exit(CallerAppId = GetModuleId());
    end;

    /// <summary>
    /// Returns whether the caller may change the logo of a group. Only the owning app can change the logo of an app-owned group;
    /// other groups need the permission to manage them. The logo is presentation only, so it does not raise the group change events.
    /// </summary>
    procedure CanChangeGroupLogo(GroupCode: Code[20]; CallerAppId: Guid): Boolean
    var
        SkillGroup: Record "Business Skill Group";
        SkillAccess: Codeunit "Business Skill Access";
    begin
        if not SkillGroup.Get(GroupCode) then
            exit(false);
        if not IsModule(CallerAppId) and IsAppOwned(SkillGroup) then
            exit(SkillGroup."Owning App ID" = CallerAppId);
        exit(SkillAccess.CanReadGroup(GroupCode) and SkillAccess.CanManageGroup(GroupCode));
    end;

    procedure VerifyCanChangeGroupLogo(GroupCode: Code[20]; CallerAppId: Guid)
    begin
        if not CanChangeGroupLogo(GroupCode, CallerAppId) then
            Error(ChangeGroupLogoDeniedErr);
    end;

    procedure SetGroupLogo(GroupCode: Code[20]; LogoInStream: InStream; FileName: Text; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        VerifyCanChangeGroupLogo(GroupCode, CallerAppId);
        SkillGroup.Get(GroupCode);
        SkillGroup.Logo.ImportStream(LogoInStream, FileName);
        SkillGroup.Modify();
    end;

    procedure RemoveGroupLogo(GroupCode: Code[20]; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        VerifyCanChangeGroupLogo(GroupCode, CallerAppId);
        SkillGroup.Get(GroupCode);
        Clear(SkillGroup.Logo);
        SkillGroup.Modify();
    end;

    local procedure VerifyCanChangeGroup(SkillGroup: Record "Business Skill Group"; CallerAppId: Guid)
    var
        ChangeError: Text;
    begin
        if not CanChangeGroup(SkillGroup, CallerAppId, ChangeError) then
            Error(ChangeError);
    end;

    /// <summary>
    /// An app can always add its own skills to groups and its own groups; other changes need the permission to manage business skills.
    /// </summary>
    local procedure VerifyCanChangeMembers(SkillGroup: Record "Business Skill Group"; Skill: Record "Business Skill"; CallerAppId: Guid)
    begin
        if not IsModule(CallerAppId) then begin
            if IsAppOwned(SkillGroup) and (CallerAppId = SkillGroup."Owning App ID") then
                exit;
            if not Skill.Manual and not IsNullGuid(Skill."Owning App ID") and (CallerAppId = Skill."Owning App ID") then
                exit;
        end;
        VerifyCanManage();
    end;

    local procedure VerifyCanManage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        if not AgentUtilities.CanCurrentUserManageBusinessSkills() then
            Error(ManageNotAllowedErr);
    end;

    /// <summary>
    /// Returns whether the code is reserved for the General group, which contains the skills without a group and is not stored.
    /// </summary>
    procedure IsReservedCode(GroupCode: Code[20]): Boolean
    begin
        exit(GroupCode = GeneralGroupCodeTok);
    end;

    procedure VerifyNotReserved(GroupCode: Code[20])
    begin
        if IsReservedCode(GroupCode) then
            Error(ReservedGroupCodeErr, GroupCode);
    end;

    /// <summary>
    /// Returns whether the code contains only letters, digits, hyphens and underscores. The group folder of an export is the code in
    /// lower case.
    /// </summary>
    procedure IsValidCode(GroupCode: Code[20]): Boolean
    var
        Position: Integer;
    begin
        if GroupCode = '' then
            exit(false);
        for Position := 1 to StrLen(GroupCode) do
            if not IsCodeCharacter(GroupCode[Position]) then
                exit(false);
        exit(true);
    end;

    local procedure IsCodeCharacter(Character: Char): Boolean
    begin
        exit(((Character >= 'A') and (Character <= 'Z')) or ((Character >= '0') and (Character <= '9')) or (Character = '-') or (Character = '_'));
    end;

    /// <summary>
    /// Returns the folder name of a group in an export: the code in lower case.
    /// </summary>
    procedure ToGroupFolder(GroupCode: Text): Text
    begin
        exit(LowerCase(ToGroupCode(GroupCode)));
    end;

    procedure VerifyValidCode(GroupCode: Code[20])
    begin
        if not IsValidCode(GroupCode) then
            Error(InvalidGroupCodeErr, GroupCode);
    end;

    /// <summary>
    /// Converts text from an imported file, such as a folder name or a group code, to a valid group code. Letters, digits, hyphens and
    /// underscores are kept; other characters become single hyphens, and hyphens at the start or end are removed.
    /// </summary>
    procedure ToGroupCode(Value: Text): Code[20]
    var
        Result: TextBuilder;
        Position: Integer;
        Character: Char;
        PendingHyphen: Boolean;
    begin
        Value := UpperCase(Value.Trim());
        for Position := 1 to StrLen(Value) do begin
            Character := Value[Position];
            if IsCodeCharacter(Character) and (Character <> '-') then begin
                if PendingHyphen and (Result.Length() > 0) then
                    Result.Append('-');
                PendingHyphen := false;
                Result.Append(Format(Character));
            end else
                PendingHyphen := true;
        end;
        exit(CopyStr(CopyStr(Result.ToText(), 1, 20).TrimEnd('-'), 1, 20));
    end;

    local procedure GetGroup(GroupCode: Code[20]; var SkillGroup: Record "Business Skill Group")
    begin
        if not SkillGroup.Get(GroupCode) then
            Error(GroupNotFoundErr, GroupCode);
    end;

    var
        BusinessSkillGroup: Codeunit "Business Skill Group";
        GroupCodeRequiredErr: Label 'Specify a code for the skill group.';
        GeneralGroupCodeTok: Label 'GENERAL', Locked = true;
        GeneralGroupNameLbl: Label 'General';
        ReservedGroupCodeErr: Label 'The code %1 is reserved for the General group, which contains the skills that belong to no group. Use another code.', Comment = '%1 = group code';
        InvalidGroupCodeErr: Label 'The code %1 is not valid. Use only letters, digits, hyphens and underscores.', Comment = '%1 = group code';
        GroupExistsErr: Label 'The skill group %1 already exists.', Comment = '%1 = group code';
        GroupNotFoundErr: Label 'The skill group %1 does not exist.', Comment = '%1 = group code';
        GroupOwnedByAppErr: Label 'The skill group %1 belongs to the %2 app and can be changed only by that app.', Comment = '%1 = group code, %2 = app name';
        ManageNotAllowedErr: Label 'You do not have permission to manage business skills.';
        ChangeGroupLogoDeniedErr: Label 'You do not have permission to change the logo of this business skill group.';
}
