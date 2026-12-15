// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Creates business skill groups and assigns skills to them. A skill can belong to several groups; skills that belong to no group
/// are shown in the General group, which is not stored. The code GENERAL is reserved for it and cannot be used for a group.
/// </summary>
/// <remarks>
/// A group created by an app is owned by that app; while the app is installed, only the app can change or delete the group.
/// Groups created from the Business Skills pages or by importing files have no owning app and require the permission to manage
/// business skills. An app can add its own skills to any group and change the skills of its own groups; other skill assignments
/// need the permission to manage business skills. Adding a skill that is already in the group, or removing one that is not,
/// does nothing and raises no events.
/// </remarks>
codeunit 4170 "Business Skill Group"
{
    Access = Public;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Creates a skill group owned by the calling app.
    /// </summary>
    /// <param name="GroupCode">The code of the new group. Fails if a group with this code exists, the code is GENERAL or the code does
    /// not follow the plugin naming standard: letters, digits and single hyphens that do not start or end the code.</param>
    /// <param name="Name">The name of the group.</param>
    /// <param name="Description">What the skills in the group are used for.</param>
    procedure Create(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.CreateGroup(GroupCode, Name, Description, CallerModule.Id);
    end;

    /// <summary>
    /// Changes the name and description of a skill group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="Name">The new name of the group.</param>
    /// <param name="Description">The new description of the group.</param>
    procedure Update(GroupCode: Code[20]; Name: Text[100]; Description: Text[2048])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.UpdateGroup(GroupCode, Name, Description, CallerModule.Id);
    end;

    /// <summary>
    /// Changes the code of a skill group. The skills of the group keep their assignment under the new code.
    /// </summary>
    /// <param name="GroupCode">The current code of the group.</param>
    /// <param name="NewGroupCode">The new code. Fails if a group with this code exists, the code is GENERAL or the code does not
    /// follow the plugin naming standard.</param>
    procedure Rename(GroupCode: Code[20]; NewGroupCode: Code[20])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.RenameGroup(GroupCode, NewGroupCode, CallerModule.Id);
    end;

    /// <summary>
    /// Deletes a skill group and its skill assignments. The skills are not deleted; skills left without a group belong to General.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    procedure Delete(GroupCode: Code[20])
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.DeleteGroup(GroupCode, CallerModule.Id);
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
        BusinessSkillGroupImpl.SetGroupLogo(GroupCode, LogoInStream, FileName, CallerModule.Id);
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
        BusinessSkillGroupImpl.RemoveGroupLogo(GroupCode, CallerModule.Id);
    end;

    /// <summary>
    /// Returns whether a skill group exists.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <returns>True if the group exists.</returns>
    procedure Exists(GroupCode: Code[20]): Boolean
    begin
        exit(BusinessSkillGroupImpl.GroupExists(GroupCode));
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
        BusinessSkillGroupImpl.AddSkill(GroupCode, SkillId, CallerModule.Id);
    end;

    /// <summary>
    /// Removes a skill from a skill group. Does nothing if the skill is not in the group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="SkillId">The ID of the skill.</param>
    procedure RemoveSkill(GroupCode: Code[20]; SkillId: BigInteger)
    var
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillGroupImpl.RemoveSkill(GroupCode, SkillId, CallerModule.Id);
    end;

    /// <summary>
    /// Returns whether a skill is in a skill group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <returns>True if the skill is in the group.</returns>
    procedure HasSkill(GroupCode: Code[20]; SkillId: BigInteger): Boolean
    begin
        exit(BusinessSkillGroupImpl.HasSkill(GroupCode, SkillId));
    end;

    /// <summary>
    /// Gets the groups a skill belongs to. An empty list means that the skill belongs to General.
    /// </summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="GroupCodes">The codes of the groups, in code order.</param>
    procedure GetGroups(SkillId: BigInteger; var GroupCodes: List of [Code[20]])
    begin
        BusinessSkillGroupImpl.GetGroups(SkillId, GroupCodes);
    end;

    /// <summary>
    /// Gets the skills in a skill group.
    /// </summary>
    /// <param name="GroupCode">The code of the group.</param>
    /// <param name="SkillIds">The IDs of the skills.</param>
    procedure GetSkills(GroupCode: Code[20]; var SkillIds: List of [BigInteger])
    begin
        BusinessSkillGroupImpl.GetSkills(GroupCode, SkillIds);
    end;

    /// <summary>
    /// Raised synchronously before a skill group is created, updated or deleted, or a skill is added to or removed from a group
    /// through this codeunit, the Business Skills pages or the import of files, after the module's own validation and before the
    /// change is written. Raise an error to reject the change; the error propagates to the caller. Not raised for changes that do
    /// nothing or for direct table writes.
    /// </summary>
    /// <param name="SkillGroup">The pending state of the group. For Create it is not yet inserted. For Rename, Delete, Add Skill and
    /// Remove Skill it is the stored group; for Rename it still has the old code.</param>
    /// <param name="SkillId">The skill that is added or removed, or 0 for changes to the group itself.</param>
    /// <param name="ChangeType">The kind of change.</param>
    /// <param name="CallerAppId">The app that called the public entry point, or the Business Skills module itself for its own pages
    /// and the import of files.</param>
    [IntegrationEvent(false, false)]
    procedure OnBeforeChangeSkillGroup(SkillGroup: Record "Business Skill Group"; SkillId: BigInteger; ChangeType: Enum "Bus. Skill Group Change Type"; CallerAppId: Guid)
    begin
    end;

    /// <summary>
    /// Raised after a skill group is created, updated or deleted, or a skill is added to or removed from a group, in the same
    /// transaction as the change. Use it to add dependent data, such as default rules for a new group.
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

    /// <summary>
    /// Raised after the code of a skill group changes, in the same transaction and before OnAfterChangeSkillGroup with the change type
    /// Rename. Use it to move dependent data that is keyed by the group code.
    /// </summary>
    /// <param name="SkillGroup">The group with its new code.</param>
    /// <param name="OldGroupCode">The code of the group before the change.</param>
    /// <param name="CallerAppId">The app that called the public entry point, or the Business Skills module itself for its own pages.</param>
    [IntegrationEvent(false, false)]
    procedure OnAfterRenameSkillGroup(SkillGroup: Record "Business Skill Group"; OldGroupCode: Code[20]; CallerAppId: Guid)
    begin
    end;

    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
}
