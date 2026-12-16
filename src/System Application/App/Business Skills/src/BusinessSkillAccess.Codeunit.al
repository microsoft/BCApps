// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>
/// Provides access-policy extension points for skill authoring and discovery. Subscribers can restrict the default permissions.
/// A group is identified by its ID; the ID 0 identifies the virtual General group, which contains the skills that belong to no group.
/// </summary>
/// <remarks>
/// Managing a group needs the permission to manage business skills. When the group has administrators, the current user must also
/// be one of them. Editing a skill needs the permission to manage every group the skill belongs to, or General when it belongs to no
/// group.
/// </remarks>
codeunit 4172 "Business Skill Access"
{
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>Returns whether a group can be shown to the current user.</summary>
    /// <param name="GroupId">The ID of the group, or 0 for General.</param>
    /// <returns>True if the group can be shown.</returns>
    procedure CanReadGroup(GroupId: Integer): Boolean
    var
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanReadGroup(GroupId, Allowed);
        exit(Allowed);
    end;

    /// <summary>Returns whether a skill can be read by the current user.</summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <returns>True if the skill can be read.</returns>
    procedure CanReadSkill(SkillId: BigInteger): Boolean
    var
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanReadSkill(SkillId, Allowed);
        exit(Allowed);
    end;

    /// <summary>
    /// Returns whether the user can manage a group's members, scopes and administrators. Needs the permission to manage business
    /// skills and, when the group has administrators, the current user must be one of them. Native app ownership rules still apply to
    /// the definition of the group.
    /// </summary>
    /// <param name="GroupId">The ID of the group, or 0 for General.</param>
    /// <returns>True if the user can manage the group.</returns>
    procedure CanManageGroup(GroupId: Integer): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanManageGroup(GroupId, Allowed);
        exit(Allowed and AgentUtilities.CanCurrentUserManageBusinessSkills() and GroupImpl.IsAllowedByAdmins(GroupId));
    end;

    /// <summary>
    /// Returns whether authoring a skill is allowed. Needs the permission to manage every group the skill belongs to, or General when
    /// it belongs to no group. Content locking and owning-app rules are checked separately.
    /// </summary>
    /// <param name="SkillId">The ID of the skill, or 0 for a new skill.</param>
    /// <returns>True if the skill can be edited.</returns>
    procedure CanEditSkill(SkillId: BigInteger): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanEditSkill(SkillId, Allowed);
        if not (Allowed and AgentUtilities.CanCurrentUserManageBusinessSkills()) then
            exit(false);
        if SkillId = 0 then
            exit(true);
        exit(CanManageAllGroups(SkillId));
    end;

    /// <summary>
    /// Returns whether a global status change is allowed, optionally from a specific group. From a group, the skill must be in the
    /// group and the user must be able to manage the group. Without a group, the administrators of every group of the skill must allow
    /// the user.
    /// </summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="HasGroupContext">Whether the change is made from a group.</param>
    /// <param name="GroupId">The ID of the group, or 0 for General. Ignored without a group context.</param>
    /// <returns>True if the status of the skill can be changed.</returns>
    procedure CanChangeSkillState(SkillId: BigInteger; HasGroupContext: Boolean; GroupId: Integer): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        Allowed: Boolean;
    begin
        if HasGroupContext then
            if GroupId = 0 then begin
                if not GroupImpl.IsInGeneral(SkillId) then
                    exit(false);
            end else
                if not GroupImpl.HasSkill(GroupId, SkillId) then
                    exit(false);
        Allowed := true;
        OnCanChangeSkillState(SkillId, HasGroupContext, GroupId, Allowed);
        if not (Allowed and AgentUtilities.CanCurrentUserManageBusinessSkills()) then
            exit(false);
        if HasGroupContext then
            exit(CanManageGroup(GroupId));
        exit(IsAllowedByAdminsOfAllGroups(SkillId));
    end;

    internal procedure VerifyReadSkill(SkillId: BigInteger)
    begin
        if (SkillId <> 0) and not CanReadSkill(SkillId) then
            Error(SkillReadDeniedErr);
    end;

    internal procedure VerifyReadGroup(GroupId: Integer)
    begin
        if not CanReadGroup(GroupId) then
            Error(GroupReadDeniedErr);
    end;

    local procedure CanManageAllGroups(SkillId: BigInteger): Boolean
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        GroupIds: List of [Integer];
        GroupId: Integer;
    begin
        GroupImpl.GetGroups(SkillId, GroupIds);
        if GroupIds.Count() = 0 then
            exit(CanManageGroup(0));
        foreach GroupId in GroupIds do
            if not CanManageGroup(GroupId) then
                exit(false);
        exit(true);
    end;

    local procedure IsAllowedByAdminsOfAllGroups(SkillId: BigInteger): Boolean
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        GroupIds: List of [Integer];
        GroupId: Integer;
    begin
        GroupImpl.GetGroups(SkillId, GroupIds);
        if GroupIds.Count() = 0 then
            exit(GroupImpl.IsAllowedByAdmins(0));
        foreach GroupId in GroupIds do
            if not GroupImpl.IsAllowedByAdmins(GroupId) then
                exit(false);
        exit(true);
    end;

    /// <summary>Restricts group visibility.</summary>
    /// <param name="GroupId">The ID of the group, or 0 for General.</param>
    /// <param name="Allowed">Set to false to hide the group.</param>
    [IntegrationEvent(false, false)]
    local procedure OnCanReadGroup(GroupId: Integer; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts reading a skill, including its current and historical content.</summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="Allowed">Set to false to hide the skill.</param>
    [IntegrationEvent(false, false)]
    local procedure OnCanReadSkill(SkillId: BigInteger; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts management of the given group. The administrators of the group are checked in addition.</summary>
    /// <param name="GroupId">The ID of the group, or 0 for General.</param>
    /// <param name="Allowed">Set to false to deny the management of the group.</param>
    [IntegrationEvent(false, false)]
    local procedure OnCanManageGroup(GroupId: Integer; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts content and metadata authoring independently of status changes.</summary>
    /// <param name="SkillId">The ID of the skill, or 0 for a new skill.</param>
    /// <param name="Allowed">Set to false to deny editing the skill.</param>
    [IntegrationEvent(false, false)]
    local procedure OnCanEditSkill(SkillId: BigInteger; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts global activation from a group or the all-skills view.</summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="HasGroupContext">Whether the change is made from a group.</param>
    /// <param name="GroupId">The ID of the group, or 0 for General. Ignored without a group context.</param>
    /// <param name="Allowed">Set to false to deny the status change.</param>
    [IntegrationEvent(false, false)]
    local procedure OnCanChangeSkillState(SkillId: BigInteger; HasGroupContext: Boolean; GroupId: Integer; var Allowed: Boolean)
    begin
    end;

    var
        SkillReadDeniedErr: Label 'You do not have permission to read this business skill.';
        GroupReadDeniedErr: Label 'You do not have permission to read this business skill group.';
}
