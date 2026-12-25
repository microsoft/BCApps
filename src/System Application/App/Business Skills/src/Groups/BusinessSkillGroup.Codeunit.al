// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Creates business skill groups and assigns skills to them. A skill can belong to several groups; skills that belong to no other
/// group are in the General group. The General group has the reserved code GENERAL, is created when it is missing and cannot be
/// deleted, renamed or given skills explicitly. Use GetGeneralGroupId to get its ID.
/// </summary>
/// <remarks>
/// A group is identified by its ID, which never changes. The code of a group is unique per owning app: the groups of an app are
/// unique among that app's groups, and groups created from the Business Skills pages or by importing files, which have no owning
/// app, are unique among themselves. The procedures that take a group code find the group as seen by the calling app: the group
/// owned by the calling app, then the group without an owning app, and finally the only group with the code if there is exactly
/// one. Use GetId to get the ID of that group.
/// A group created by an app is owned by that app; while the app is installed, only the app can change or delete the group.
/// Groups created from the Business Skills pages or by importing files have no owning app and require the permission to manage
/// business skills. When a group has administrators, only the administrators can manage it. An app can add its own skills to any
/// group and change the skills of its own groups; other skill assignments need the permission to manage business skills. Adding a
/// skill that is already in the group, or removing one that is not, does nothing and raises no events.
/// </remarks>
codeunit 4170 "Business Skill Group"
{
    Access = Public;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Creates a skill group owned by the calling app.
    /// </summary>
    /// <param name="GroupCode">The code of the new group. Fails if the calling app already has a group with this code, the code is
    /// GENERAL or the code contains characters other than letters, digits, hyphens and underscores.</param>
    /// <param name="Name">The name of the group.</param>
    /// <param name="Description">What the skills in the group are used for.</param>
    /// <returns>The ID of the new group.</returns>
    procedure Create(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048]): Integer
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        exit(BusinessSkillGroupImpl.CreateGroup(GroupCode, Name, Description, CallerModule.Id));
    end;

    /// <summary>
    /// Changes the name and description of a skill group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="Name">The new name of the group.</param>
    /// <param name="Description">The new description of the group.</param>
    procedure Update(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048])
    var
        SkillGroup: Record "Business Skill Group";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        SkillGroup.Get(BusinessSkillGroupImpl.GetGroupIdByCode(GroupCode, CallerModule.Id));
        BusinessSkillGroupImpl.UpdateGroup(SkillGroup.ID, SkillGroup.Code, Name, Description, CallerModule.Id);
    end;

    /// <summary>
    /// Changes the code of a skill group. The group keeps its ID, skills and administrators.
    /// </summary>
    /// <param name="GroupCode">The current code of the group.</param>
    /// <param name="NewGroupCode">The new code. Fails if another group with the same owning app has this code, the code is GENERAL or
    /// the code contains characters other than letters, digits, hyphens and underscores.</param>
    procedure Rename(GroupCode: Code[20]; NewGroupCode: Code[20])
    var
        SkillGroup: Record "Business Skill Group";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        SkillGroup.Get(BusinessSkillGroupImpl.GetGroupIdByCode(GroupCode, CallerModule.Id));
        BusinessSkillGroupImpl.UpdateGroup(SkillGroup.ID, NewGroupCode, SkillGroup.Name, SkillGroup.Description, CallerModule.Id);
    end;

    /// <summary>
    /// Deletes a skill group with its skill assignments and administrators. The skills are not deleted; skills left without a group
    /// belong to General.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    procedure Delete(GroupCode: Code[20])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.DeleteGroup(BusinessSkillGroupImpl.GetGroupIdByCode(GroupCode, CallerModule.Id), CallerModule.Id);
    end;

    /// <summary>
    /// Sets the logo that is shown on the tile of a group. Only the owning app can change the logo of an app-owned group; other groups need the permission to manage them.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="LogoInStream">The image.</param>
    /// <param name="FileName">The file name of the image.</param>
    procedure SetLogo(GroupCode: Code[20]; LogoInStream: InStream; FileName: Text)
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.SetGroupLogo(BusinessSkillGroupImpl.GetGroupIdByCode(GroupCode, CallerModule.Id), LogoInStream, FileName, CallerModule.Id);
    end;

    /// <summary>
    /// Removes the logo of a group. Only the owning app can change the logo of an app-owned group; other groups need the permission to manage them.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    procedure RemoveLogo(GroupCode: Code[20])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.RemoveGroupLogo(BusinessSkillGroupImpl.GetGroupIdByCode(GroupCode, CallerModule.Id), CallerModule.Id);
    end;

    /// <summary>
    /// Returns whether a skill group with the code exists for the calling app: a group owned by the calling app, a group without an
    /// owning app, or the only group with the code. GENERAL always exists.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <returns>True if the group exists.</returns>
    procedure Exists(GroupCode: Code[20]): Boolean
    var
        CallerModule: ModuleInfo;
    begin
        if BusinessSkillGroupImpl.IsReservedCode(GroupCode) then
            exit(true);
        NavApp.GetCallerModuleInfo(CallerModule);
        exit(BusinessSkillGroupImpl.ResolveGroupId(GroupCode, CallerModule.Id) <> 0);
    end;

    /// <summary>
    /// Returns the ID of the skill group with the code as seen by the calling app: the group owned by the calling app, then the group
    /// without an owning app, and finally the only group with the code if there is exactly one. GENERAL returns the General group,
    /// which is created when it is missing.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <returns>The ID of the group, or 0 if no group matches.</returns>
    procedure GetId(GroupCode: Code[20]): Integer
    var
        CallerModule: ModuleInfo;
    begin
        if BusinessSkillGroupImpl.IsReservedCode(GroupCode) then
            exit(BusinessSkillGroupImpl.GetGeneralGroupId());
        NavApp.GetCallerModuleInfo(CallerModule);
        exit(BusinessSkillGroupImpl.ResolveGroupId(GroupCode, CallerModule.Id));
    end;

    /// <summary>
    /// Returns the ID of the General group, which holds the skills that belong to no other group. Creates the group when it is missing.
    /// </summary>
    /// <returns>The ID of the General group.</returns>
    procedure GetGeneralGroupId(): Integer
    begin
        exit(BusinessSkillGroupImpl.GetGeneralGroupId());
    end;

    /// <summary>
    /// Adds a skill to a skill group. Does nothing if the skill is already in the group.
    /// </summary>
    /// <param name="GroupCode">The code of an existing group.</param>
    /// <param name="SkillId">The ID of an existing skill.</param>
    procedure AddSkill(GroupCode: Code[20]; SkillId: BigInteger)
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.AddSkill(BusinessSkillGroupImpl.GetGroupIdByCode(GroupCode, CallerModule.Id), SkillId, CallerModule.Id);
    end;

    /// <summary>
    /// Removes a skill from a skill group. Does nothing if the group does not exist or the skill is not in the group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="SkillId">The ID of the skill.</param>
    procedure RemoveSkill(GroupCode: Code[20]; SkillId: BigInteger)
    var
        CallerModule: ModuleInfo;
        GroupId: Integer;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        GroupId := BusinessSkillGroupImpl.ResolveGroupId(GroupCode, CallerModule.Id);
        if GroupId = 0 then
            exit;
        BusinessSkillGroupImpl.RemoveSkill(GroupId, SkillId, CallerModule.Id);
    end;

    /// <summary>
    /// Returns whether a skill is in a skill group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <returns>True if the group exists and the skill is in the group.</returns>
    procedure HasSkill(GroupCode: Code[20]; SkillId: BigInteger): Boolean
    var
        CallerModule: ModuleInfo;
        GroupId: Integer;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        GroupId := BusinessSkillGroupImpl.ResolveGroupId(GroupCode, CallerModule.Id);
        if GroupId = 0 then
            exit(false);
        exit(BusinessSkillGroupImpl.HasSkill(GroupId, SkillId));
    end;

    /// <summary>
    /// Gets the codes of the groups a skill belongs to. An empty list means that the skill belongs to General.
    /// </summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="GroupCodes">The codes of the groups, in code order. A code is returned once, even when the skill is in several
    /// groups with that code.</param>
    procedure GetGroups(SkillId: BigInteger; var GroupCodes: List of [Code[20]])
    begin
        BusinessSkillGroupImpl.GetGroupCodes(SkillId, GroupCodes);
    end;

    /// <summary>
    /// Gets the IDs of the groups a skill belongs to. An empty list means that the skill belongs to General.
    /// </summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="GroupIds">The IDs of the groups.</param>
    procedure GetGroupIds(SkillId: BigInteger; var GroupIds: List of [Integer])
    begin
        BusinessSkillGroupImpl.GetGroups(SkillId, GroupIds);
    end;

    /// <summary>
    /// Gets the skills in a skill group. For GENERAL these are the skills that belong to no other group. The list is empty if the group
    /// does not exist.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="SkillIds">The IDs of the skills.</param>
    procedure GetSkills(GroupCode: Code[20]; var SkillIds: List of [BigInteger])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.GetSkills(BusinessSkillGroupImpl.ResolveGroupId(GroupCode, CallerModule.Id), SkillIds);
    end;

    /// <summary>
    /// Raised synchronously before a skill group is created, updated, renamed or deleted, or a skill is added to or removed from a
    /// group through this codeunit, the Business Skills pages or the import of files, after the module's own validation and before
    /// the change is written. Raise an error to reject the change; the error propagates to the caller. Not raised for changes that do
    /// nothing or for direct table writes.
    /// </summary>
    /// <param name="SkillGroup">The pending state of the group. For Create it is not yet inserted and has no ID. For Update and Rename
    /// it has the new values; get the stored group by its ID for the values before the change. For Delete, Add Skill and Remove Skill it
    /// is the stored group.</param>
    /// <param name="SkillId">The skill that is added or removed, or 0 for changes to the group itself.</param>
    /// <param name="ChangeType">The kind of change. A change of the code is reported as Rename, also when the name or description
    /// changes at the same time.</param>
    /// <param name="CallerAppId">The app that called the public entry point, or the Business Skills module itself for its own pages
    /// and the import of files.</param>
    [IntegrationEvent(false, false)]
    procedure OnBeforeChangeSkillGroup(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)
    begin
    end;

    /// <summary>
    /// Raised after a skill group is created, updated, renamed or deleted, or a skill is added to or removed from a group, in the same
    /// transaction as the change. Use it to add dependent data, such as default rules for a new group. Key dependent data by the ID of
    /// the group, which does not change when the group is renamed.
    /// </summary>
    /// <param name="SkillGroup">The group after the change. For Delete it is the deleted group.</param>
    /// <param name="SkillId">The skill that was added or removed, or 0 for changes to the group itself.</param>
    /// <param name="ChangeType">The kind of change.</param>
    /// <param name="CallerAppId">The app that called the public entry point, or the Business Skills module itself for its own pages
    /// and the import of files.</param>
    [IntegrationEvent(false, false)]
    procedure OnAfterChangeSkillGroup(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)
    begin
    end;

    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
}
