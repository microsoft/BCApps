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

    /// <summary>
    /// Creates a group and returns its ID. Groups created by the module itself have no owning app; groups created by an app are
    /// owned by that app. The code must be unique among the groups with the same owning app.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    procedure CreateGroup(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048]; CallerAppId: Guid): Integer
    var
        SkillGroup: Record "Business Skill Group";
    begin
        VerifyCode(GroupCode);
        if not IsModule(CallerAppId) then
            SkillGroup."Owning App ID" := CallerAppId;
        VerifyUniqueCode(GroupCode, SkillGroup."Owning App ID", 0);
        if IsModule(CallerAppId) then
            VerifyCanManage();
        SkillGroup.Code := GroupCode;
        SkillGroup.Name := Name;
        SkillGroup.Description := Description;
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Create, CallerAppId);
        SkillGroup.Insert(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Create, CallerAppId);
        exit(SkillGroup.ID);
    end;

    /// <summary>
    /// Changes the code, name and description of a group. A changed code is reported as Rename, otherwise the change is reported as
    /// Update. Does nothing when nothing changes. The skill assignments and administrators are keyed by the ID and are kept.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    procedure UpdateGroup(GroupId: Integer; NewGroupCode: Code[20]; Name: Text[100]; Description: Text[2048]; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        ChangeType: Enum "Bus. Skill Group Change Type";
    begin
        GetGroup(GroupId, SkillGroup);
        if (SkillGroup.Code = NewGroupCode) and (SkillGroup.Name = Name) and (SkillGroup.Description = Description) then
            exit;
        ChangeType := ChangeType::Update;
        if SkillGroup.Code <> NewGroupCode then begin
            if IsGeneralGroup(SkillGroup) then
                Error(RenameGeneralErr);
            VerifyCode(NewGroupCode);
            VerifyUniqueCode(NewGroupCode, SkillGroup."Owning App ID", SkillGroup.ID);
            ChangeType := ChangeType::Rename;
        end;
        VerifyCanChangeGroup(SkillGroup, CallerAppId);
        SkillGroup.Code := NewGroupCode;
        SkillGroup.Name := Name;
        SkillGroup.Description := Description;
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, ChangeType, CallerAppId);
        SkillGroup.Modify(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, ChangeType, CallerAppId);
    end;

    /// <summary>
    /// Deletes a group with its skill assignments and administrators. The skills are not deleted.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    procedure DeleteGroup(GroupId: Integer; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        Member: Record "Business Skill Group Member";
        GroupAdmin: Record "Business Skill Group Admin";
    begin
        GetGroup(GroupId, SkillGroup);
        VerifyNotGeneralDelete(SkillGroup);
        VerifyCanChangeGroup(SkillGroup, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Delete, CallerAppId);
        Member.SetRange("Group ID", SkillGroup.ID);
        Member.DeleteAll();
        GroupAdmin.SetRange("Group ID", SkillGroup.ID);
        GroupAdmin.DeleteAll();
        SkillGroup.Delete(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, 0, "Bus. Skill Group Change Type"::Delete, CallerAppId);
    end;

    procedure GroupExists(GroupId: Integer): Boolean
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if GroupId = 0 then
            exit(false);
        exit(SkillGroup.Get(GroupId));
    end;

    /// <summary>
    /// Returns the ID of the General group, which holds the skills that belong to no other group. The group is created with its
    /// default code, name and description when it does not exist.
    /// </summary>
    procedure GetGeneralGroupId(): Integer
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if FindGeneralGroup(SkillGroup) then
            exit(SkillGroup.ID);
        SkillGroup.Init();
        SkillGroup.Code := GeneralGroupCodeTok;
        SkillGroup.Name := GeneralGroupNameLbl;
        SkillGroup.Description := GeneralGroupDescriptionLbl;
        // The table triggers reject the reserved code, so the General group is inserted without them.
        SkillGroup.Insert(false);
        MoveGeneralAdmins(SkillGroup.ID);
        exit(SkillGroup.ID);
    end;

    /// <summary>
    /// Moves the administrators that were stored for General under the ID 0, before General was stored as a group.
    /// </summary>
    local procedure MoveGeneralAdmins(GeneralGroupId: Integer)
    var
        GroupAdmin: Record "Business Skill Group Admin";
        NewGroupAdmin: Record "Business Skill Group Admin";
    begin
        GroupAdmin.SetRange("Group ID", 0);
        if GroupAdmin.FindSet() then
            repeat
                NewGroupAdmin := GroupAdmin;
                NewGroupAdmin."Group ID" := GeneralGroupId;
                if NewGroupAdmin.Insert() then;
            until GroupAdmin.Next() = 0;
        GroupAdmin.DeleteAll();
    end;

    /// <summary>
    /// Finds the General group without creating it.
    /// </summary>
    procedure FindGeneralGroup(var SkillGroup: Record "Business Skill Group"): Boolean
    var
        NoOwnerAppId: Guid;
    begin
        SkillGroup.Reset();
        SkillGroup.SetCurrentKey("Code", "Owning App ID");
        SkillGroup.SetRange("Code", GeneralGroupCodeTok);
        SkillGroup.SetRange("Owning App ID", NoOwnerAppId);
        if not SkillGroup.FindFirst() then
            exit(false);
        SkillGroup.Reset();
        exit(true);
    end;

    /// <summary>
    /// Returns whether the ID is the ID of the General group. Does not create the group.
    /// </summary>
    procedure IsGeneral(GroupId: Integer): Boolean
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if GroupId = 0 then
            exit(false);
        if not SkillGroup.Get(GroupId) then
            exit(false);
        exit(IsGeneralGroup(SkillGroup));
    end;


    /// <summary>
    /// Returns whether the group is the General group: the group with the reserved code and no owning app.
    /// </summary>
    procedure IsGeneralGroup(SkillGroup: Record "Business Skill Group"): Boolean
    begin
        exit((SkillGroup.Code = GeneralGroupCodeTok) and IsNullGuid(SkillGroup."Owning App ID"));
    end;

    procedure VerifyNotGeneralDelete(SkillGroup: Record "Business Skill Group")
    begin
        if IsGeneralGroup(SkillGroup) then
            Error(DeleteGeneralErr);
    end;

    /// <summary>
    /// Fails when a stored group is changed to the reserved code, or the General group to another code.
    /// </summary>
    procedure VerifyCodeChange(SkillGroup: Record "Business Skill Group")
    var
        StoredGroup: Record "Business Skill Group";
    begin
        if not StoredGroup.Get(SkillGroup.ID) then begin
            VerifyNotReserved(SkillGroup.Code);
            exit;
        end;
        if IsGeneralGroup(StoredGroup) then begin
            if StoredGroup.Code <> SkillGroup.Code then
                Error(RenameGeneralErr);
            exit;
        end;
        VerifyNotReserved(SkillGroup.Code);
    end;

    /// <summary>
    /// Returns the ID of the group with the code as seen by the caller, or 0 when no group matches. The group owned by the caller is
    /// preferred (for the module itself, the groups without an owning app), then the group without an owning app, and finally the
    /// only group with the code if there is exactly one.
    /// </summary>
    procedure ResolveGroupId(GroupCode: Code[20]; CallerAppId: Guid): Integer
    var
        SkillGroup: Record "Business Skill Group";
        OwnerAppId: Guid;
        NoOwnerAppId: Guid;
    begin
        if GroupCode = '' then
            exit(0);
        Clear(NoOwnerAppId);
        OwnerAppId := CallerAppId;
        if IsModule(CallerAppId) then
            OwnerAppId := NoOwnerAppId;
        SkillGroup.SetCurrentKey("Code", "Owning App ID");
        SkillGroup.SetRange("Code", GroupCode);
        SkillGroup.SetRange("Owning App ID", OwnerAppId);
        if SkillGroup.FindFirst() then
            exit(SkillGroup.ID);
        if not IsNullGuid(OwnerAppId) then begin
            SkillGroup.SetRange("Owning App ID", NoOwnerAppId);
            if SkillGroup.FindFirst() then
                exit(SkillGroup.ID);
        end;
        SkillGroup.SetRange("Owning App ID");
        if SkillGroup.Count() <> 1 then
            exit(0);
        SkillGroup.FindFirst();
        exit(SkillGroup.ID);
    end;

    /// <summary>
    /// Returns the ID of the group with the code as seen by the caller, see ResolveGroupId. Fails when the code is reserved or no
    /// group matches.
    /// </summary>
    procedure GetGroupIdByCode(GroupCode: Code[20]; CallerAppId: Guid) GroupId: Integer
    begin
        VerifyNotReserved(GroupCode);
        GroupId := ResolveGroupId(GroupCode, CallerAppId);
        if GroupId = 0 then
            Error(GroupNotFoundErr, GroupCode);
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure AddSkill(GroupId: Integer; SkillId: BigInteger; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
    begin
        GetGroup(GroupId, SkillGroup);
        if IsGeneralGroup(SkillGroup) then
            Error(AddToGeneralErr);
        Skill.Get(SkillId);
        if Member.Get(SkillGroup.ID, SkillId) then
            exit;
        VerifyCanChangeMembers(SkillGroup, Skill, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Add Skill", CallerAppId);
        Member."Group ID" := SkillGroup.ID;
        Member."Skill ID" := SkillId;
        Member.Insert(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Add Skill", CallerAppId);
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    procedure RemoveSkill(GroupId: Integer; SkillId: BigInteger; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
    begin
        if not Member.Get(GroupId, SkillId) then
            exit;
        GetGroup(GroupId, SkillGroup);
        if not Skill.Get(SkillId) then
            Skill.ID := SkillId;
        VerifyCanChangeMembers(SkillGroup, Skill, CallerAppId);
        BusinessSkillGroup.OnBeforeChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Remove Skill", CallerAppId);
        Member.Delete(true);
        BusinessSkillGroup.OnAfterChangeSkillGroup(SkillGroup, SkillId, "Bus. Skill Group Change Type"::"Remove Skill", CallerAppId);
    end;

    /// <summary>
    /// Returns whether a skill is in a group. A skill is in the General group when it belongs to no other group.
    /// </summary>
    procedure HasSkill(GroupId: Integer; SkillId: BigInteger): Boolean
    var
        Member: Record "Business Skill Group Member";
    begin
        if IsGeneral(GroupId) then
            exit(IsInGeneral(SkillId));
        exit(Member.Get(GroupId, SkillId));
    end;

    /// <summary>
    /// Gets the IDs of the groups a skill belongs to. An empty list means that the skill belongs to General.
    /// </summary>
    procedure GetGroups(SkillId: BigInteger; var GroupIds: List of [Integer])
    var
        Member: Record "Business Skill Group Member";
    begin
        Clear(GroupIds);
        Member.SetCurrentKey("Skill ID");
        Member.SetRange("Skill ID", SkillId);
        if Member.FindSet() then
            repeat
                GroupIds.Add(Member."Group ID");
            until Member.Next() = 0;
    end;

    /// <summary>
    /// Gets the codes of the groups a skill belongs to, in code order. A code is returned once, even when the skill is in several
    /// groups with that code.
    /// </summary>
    procedure GetGroupCodes(SkillId: BigInteger; var GroupCodes: List of [Code[20]])
    var
        SkillGroup: Record "Business Skill Group";
        GroupIds: List of [Integer];
    begin
        Clear(GroupCodes);
        GetGroups(SkillId, GroupIds);
        if GroupIds.Count() = 0 then
            exit;
        SkillGroup.SetCurrentKey("Code", "Owning App ID");
        if SkillGroup.FindSet() then
            repeat
                if GroupIds.Contains(SkillGroup.ID) and not GroupCodes.Contains(SkillGroup.Code) then
                    GroupCodes.Add(SkillGroup.Code);
            until SkillGroup.Next() = 0;
    end;

    /// <summary>
    /// Gets the IDs of the skills in a group. For the General group these are the skills that belong to no other group.
    /// </summary>
    procedure GetSkills(GroupId: Integer; var SkillIds: List of [BigInteger])
    var
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
    begin
        Clear(SkillIds);
        if IsGeneral(GroupId) then begin
            Skill.SetLoadFields(ID);
            if Skill.FindSet() then
                repeat
                    if IsInGeneral(Skill.ID) then
                        SkillIds.Add(Skill.ID);
                until Skill.Next() = 0;
            exit;
        end;
        Member.SetRange("Group ID", GroupId);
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
        GroupIds: List of [Integer];
        GroupId: Integer;
        LineBreak: Text[2];
    begin
        GetGroups(SkillId, GroupIds);
        if GroupIds.Count() = 0 then
            exit(GetGroupCaption(GetGeneralGroupId()));
        LineBreak[1] := 13;
        LineBreak[2] := 10;
        foreach GroupId in GroupIds do
            if SkillAccess.CanReadGroup(GroupId) and SkillGroup.Get(GroupId) then begin
                if Names <> '' then
                    Names += LineBreak;
                Names += GetGroupCaption(SkillGroup);
            end;
    end;

    /// <summary>
    /// Returns the name of the group, or its code when the group has no name.
    /// </summary>
    procedure GetGroupCaption(SkillGroup: Record "Business Skill Group"): Text
    begin
        if SkillGroup.Name <> '' then
            exit(SkillGroup.Name);
        exit(SkillGroup.Code);
    end;

    /// <summary>
    /// Returns the caption of a group, or an empty text when the group does not exist.
    /// </summary>
    procedure GetGroupCaption(GroupId: Integer): Text
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if SkillGroup.Get(GroupId) then
            exit(GetGroupCaption(SkillGroup));
        exit('');
    end;

    /// <summary>
    /// Returns whether the skill belongs to no other group and is therefore in General.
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
    /// Returns the ID of the group for a code found in imported files, see ResolveGroupId, and creates the group if no group
    /// matches. A group created by the module itself has no owning app.
    /// </summary>
    procedure EnsureGroup(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048]; CallerAppId: Guid): Integer
    var
        GroupId: Integer;
    begin
        GroupId := ResolveGroupId(GroupCode, CallerAppId);
        if GroupId <> 0 then
            exit(GroupId);
        if Name = '' then
            Name := GroupCode;
        exit(CreateGroup(GroupCode, Name, Description, CallerAppId));
    end;

    /// <summary>
    /// Adds the copy of a skill to the groups of its source.
    /// </summary>
    procedure CopyGroups(SourceSkillId: BigInteger; TargetSkillId: BigInteger; CallerAppId: Guid)
    var
        GroupIds: List of [Integer];
        GroupId: Integer;
    begin
        GetGroups(SourceSkillId, GroupIds);
        foreach GroupId in GroupIds do
            AddSkill(GroupId, TargetSkillId, CallerAppId);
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
    /// other groups need the permission to manage business skills and, when the group has administrators, the current user must be
    /// one of them.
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
        if not AgentUtilities.CanCurrentUserManageBusinessSkills() then begin
            ChangeError := ManageNotAllowedErr;
            exit(false);
        end;
        if not IsAllowedByAdmins(SkillGroup.ID) then begin
            ChangeError := StrSubstNo(NotGroupAdminErr, SkillGroup.Code);
            exit(false);
        end;
        exit(true);
    end;

    /// <summary>
    /// Returns whether the administrators of a group allow the current user to manage it: true when the group has no administrators
    /// or the current user is one of them.
    /// </summary>
    procedure IsAllowedByAdmins(GroupId: Integer): Boolean
    var
        GroupAdmin: Record "Business Skill Group Admin";
    begin
        if not HasAdmins(GroupId) then
            exit(true);
        exit(GroupAdmin.Get(GroupId, UserSecurityId()));
    end;

    procedure HasAdmins(GroupId: Integer): Boolean
    var
        GroupAdmin: Record "Business Skill Group Admin";
    begin
        GroupAdmin.SetRange("Group ID", GroupId);
        exit(not GroupAdmin.IsEmpty());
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
    procedure CanChangeGroupLogo(GroupId: Integer; CallerAppId: Guid): Boolean
    var
        SkillGroup: Record "Business Skill Group";
        SkillAccess: Codeunit "Business Skill Access";
    begin
        if (GroupId = 0) or not SkillGroup.Get(GroupId) then
            exit(false);
        if not IsModule(CallerAppId) and IsAppOwned(SkillGroup) then
            exit(SkillGroup."Owning App ID" = CallerAppId);
        exit(SkillAccess.CanReadGroup(GroupId) and SkillAccess.CanManageGroup(GroupId));
    end;

    procedure VerifyCanChangeGroupLogo(GroupId: Integer; CallerAppId: Guid)
    begin
        if not CanChangeGroupLogo(GroupId, CallerAppId) then
            Error(ChangeGroupLogoDeniedErr);
    end;

    procedure SetGroupLogo(GroupId: Integer; LogoInStream: InStream; FileName: Text; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        VerifyCanChangeGroupLogo(GroupId, CallerAppId);
        SkillGroup.Get(GroupId);
        SkillGroup.Logo.ImportStream(LogoInStream, FileName);
        SkillGroup.Modify();
    end;

    procedure RemoveGroupLogo(GroupId: Integer; CallerAppId: Guid)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        VerifyCanChangeGroupLogo(GroupId, CallerAppId);
        SkillGroup.Get(GroupId);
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
    /// An app can always add its own skills to groups and its own groups; other changes need the permission to manage business skills
    /// and, when the group has administrators, the current user must be one of them.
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
        if not IsAllowedByAdmins(SkillGroup.ID) then
            Error(NotGroupAdminErr, SkillGroup.Code);
    end;

    local procedure VerifyCanManage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        if not AgentUtilities.CanCurrentUserManageBusinessSkills() then
            Error(ManageNotAllowedErr);
    end;

    /// <summary>
    /// Fails when the code is blank, reserved for the General group or contains characters other than letters, digits, hyphens and
    /// underscores.
    /// </summary>
    procedure VerifyCode(GroupCode: Code[20])
    begin
        if GroupCode = '' then
            Error(GroupCodeRequiredErr);
        VerifyNotReserved(GroupCode);
        VerifyValidCode(GroupCode);
    end;

    /// <summary>
    /// Fails when another group with the same owning app has the code.
    /// </summary>
    local procedure VerifyUniqueCode(GroupCode: Code[20]; OwningAppId: Guid; ExceptGroupId: Integer)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        SkillGroup.SetCurrentKey("Code", "Owning App ID");
        SkillGroup.SetRange("Code", GroupCode);
        SkillGroup.SetRange("Owning App ID", OwningAppId);
        SkillGroup.SetFilter(ID, '<>%1', ExceptGroupId);
        if not SkillGroup.IsEmpty() then
            Error(GroupExistsErr, GroupCode);
    end;

    /// <summary>
    /// Returns whether the code is reserved for the General group, which contains the skills that belong to no other group.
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

    local procedure GetGroup(GroupId: Integer; var SkillGroup: Record "Business Skill Group")
    begin
        if (GroupId = 0) or not SkillGroup.Get(GroupId) then
            Error(GroupIdNotFoundErr, GroupId);
    end;

    var
        BusinessSkillGroup: Codeunit "Business Skill Group";
        GroupCodeRequiredErr: Label 'Specify a code for the skill group.';
        GeneralGroupCodeTok: Label 'GENERAL', Locked = true;
        GeneralGroupNameLbl: Label 'General';
        GeneralGroupDescriptionLbl: Label 'The skills that belong to no other group.';
        DeleteGeneralErr: Label 'The General group holds the skills that belong to no other group and cannot be deleted.';
        RenameGeneralErr: Label 'The code of the General group cannot be changed.';
        AddToGeneralErr: Label 'Skills cannot be added to the General group. A skill is in the General group when it belongs to no other group.';
        ReservedGroupCodeErr: Label 'The code %1 is reserved for the General group, which contains the skills that belong to no other group. Use another code.', Comment = '%1 = group code';
        InvalidGroupCodeErr: Label 'The code %1 is not valid. Use only letters, digits, hyphens and underscores.', Comment = '%1 = group code';
        GroupExistsErr: Label 'The skill group %1 already exists.', Comment = '%1 = group code';
        GroupNotFoundErr: Label 'The skill group %1 does not exist.', Comment = '%1 = group code';
        GroupIdNotFoundErr: Label 'The skill group with ID %1 does not exist.', Comment = '%1 = group ID';
        GroupOwnedByAppErr: Label 'The skill group %1 belongs to the %2 app and can be changed only by that app.', Comment = '%1 = group code, %2 = app name';
        ManageNotAllowedErr: Label 'You do not have permission to manage business skills.';
        NotGroupAdminErr: Label 'You are not an administrator of the skill group %1. Only its administrators can manage it.', Comment = '%1 = group code';
        ChangeGroupLogoDeniedErr: Label 'You do not have permission to change the logo of this business skill group.';
}
