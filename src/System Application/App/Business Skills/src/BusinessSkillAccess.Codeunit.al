// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>
/// Provides access-policy extension points for skill authoring and discovery. Subscribers can restrict the default permissions.
/// A blank group code identifies the virtual General group.
/// </summary>
codeunit 4172 "Business Skill Access"
{
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>Returns whether a group can be shown to the current user.</summary>
    procedure CanReadGroup(GroupCode: Code[20]): Boolean
    var
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanReadGroup(GroupCode, Allowed);
        exit(Allowed);
    end;

    /// <summary>Returns whether a skill can be read by the current user.</summary>
    procedure CanReadSkill(SkillId: BigInteger): Boolean
    var
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanReadSkill(SkillId, Allowed);
        exit(Allowed);
    end;

    /// <summary>Returns whether the user can manage a group's members and scopes. Native app ownership rules still apply to its definition.</summary>
    procedure CanManageGroup(GroupCode: Code[20]): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanManageGroup(GroupCode, Allowed);
        exit(Allowed and AgentUtilities.CanCurrentUserManageBusinessSkills());
    end;

    /// <summary>Returns whether authoring a skill is allowed. Content locking and owning-app rules are checked separately.</summary>
    procedure CanEditSkill(SkillId: BigInteger): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        Allowed: Boolean;
    begin
        Allowed := true;
        OnCanEditSkill(SkillId, Allowed);
        exit(Allowed and AgentUtilities.CanCurrentUserManageBusinessSkills());
    end;

    /// <summary>Returns whether a global status change is allowed, optionally from a specific group.</summary>
    procedure CanChangeSkillState(SkillId: BigInteger; HasGroupContext: Boolean; GroupCode: Code[20]): Boolean
    var
        AgentUtilities: Codeunit "Agent Utilities";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        Allowed: Boolean;
    begin
        if HasGroupContext then
            if GroupCode = '' then begin
                if not GroupImpl.IsInGeneral(SkillId) then
                    exit(false);
            end else
                if not GroupImpl.HasSkill(GroupCode, SkillId) then
                    exit(false);
        Allowed := true;
        OnCanChangeSkillState(SkillId, HasGroupContext, GroupCode, Allowed);
        exit(Allowed and AgentUtilities.CanCurrentUserManageBusinessSkills());
    end;

    internal procedure VerifyReadSkill(SkillId: BigInteger)
    begin
        if (SkillId <> 0) and not CanReadSkill(SkillId) then
            Error(SkillReadDeniedErr);
    end;

    internal procedure VerifyReadGroup(GroupCode: Code[20])
    begin
        if not CanReadGroup(GroupCode) then
            Error(GroupReadDeniedErr);
    end;

    /// <summary>Restricts group visibility. Blank means General.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnCanReadGroup(GroupCode: Code[20]; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts reading a skill, including its current and historical content.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnCanReadSkill(SkillId: BigInteger; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts management of the given group.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnCanManageGroup(GroupCode: Code[20]; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts content and metadata authoring independently of status changes.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnCanEditSkill(SkillId: BigInteger; var Allowed: Boolean)
    begin
    end;

    /// <summary>Restricts global activation from a group or the all-skills view.</summary>
    [IntegrationEvent(false, false)]
    local procedure OnCanChangeSkillState(SkillId: BigInteger; HasGroupContext: Boolean; GroupCode: Code[20]; var Allowed: Boolean)
    begin
    end;

    var
        SkillReadDeniedErr: Label 'You do not have permission to read this business skill.';
        GroupReadDeniedErr: Label 'You do not have permission to read this business skill group.';
}
