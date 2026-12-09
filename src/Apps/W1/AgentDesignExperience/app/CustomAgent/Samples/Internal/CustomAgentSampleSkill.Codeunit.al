// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Agents.Designer.CustomAgent;

using System.AI.BusinessSkills;

/// <summary>
/// Creates and activates the Business Skills that sample agents provide.
/// Sample agents are built for the cloud and cannot access the Business Skill table directly.
/// </summary>
codeunit 4369 "Custom Agent Sample Skill"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Business Skill" = rim;

    /// <summary>
    /// Creates the skill if it does not exist. An existing skill keeps its content and status, so user edits are preserved.
    /// </summary>
    procedure EnsureSkill(SkillCode: Code[100]; Title: Text[250]; Description: Text[2048]; Content: SecretText; ContentVersion: Text; Active: Boolean)
    var
        BusinessSkillBuilder: Codeunit "Business Skill Builder";
    begin
        if SkillExists(SkillCode) then
            exit;

        BusinessSkillBuilder.Initialize(SkillCode, Title, Content)
            .SetDescription(Description)
            .SetContentLocked(false)
            .SetActive(Active)
            .SetContentVersion(ContentVersion)
            .Create();
    end;

    /// <summary>
    /// Activates or deactivates an existing skill.
    /// </summary>
    procedure SetSkillActive(SkillCode: Code[100]; Active: Boolean)
    var
        Skill: Record "Business Skill";
        BusinessSkill: Codeunit "Business Skill";
    begin
        FilterSkill(SkillCode, Skill);
        Skill.FindFirst();
        if Active and (Skill.Status <> Skill.Status::Active) then
            BusinessSkill.Activate(Skill.ID);
        if (not Active) and (Skill.Status = Skill.Status::Active) then
            BusinessSkill.Deactivate(Skill.ID);
    end;

    procedure SkillExists(SkillCode: Code[100]): Boolean
    var
        Skill: Record "Business Skill";
    begin
        FilterSkill(SkillCode, Skill);
        exit(not Skill.IsEmpty());
    end;

    local procedure FilterSkill(SkillCode: Code[100]; var Skill: Record "Business Skill")
    var
        CurrentModule: ModuleInfo;
    begin
        NavApp.GetCurrentModuleInfo(CurrentModule);
        Skill.SetRange("Owning App ID", CurrentModule.Id);
        Skill.SetRange("Skill ID", SkillCode);
    end;
}
