// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Provides business skill lifecycle operations, protected content reads, and revision-aware updates.
/// </summary>
codeunit 4160 "Business Skill"
{
    Access = Public;
    InherentEntitlements = X;
    InherentPermissions = X;

    /// <summary>
    /// Loads and returns the stored instructions of the skill.
    /// </summary>
    procedure GetContent(var BusinessSkill: Record "Business Skill"): SecretText
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
    begin
        exit(BusinessSkillImpl.GetContent(BusinessSkill));
    end;

    /// <summary>
    /// Returns the content already loaded or assigned on the record buffer without reloading it.
    /// </summary>
    internal procedure GetContentFromBuffer(var BusinessSkill: Record "Business Skill"): SecretText
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        SkillAccess: Codeunit "Business Skill Access";
    begin
        SkillAccess.VerifyReadSkill(BusinessSkill.ID);
        exit(BusinessSkillImpl.GetContentFromBuffer(BusinessSkill));
    end;

    /// <summary>
    /// Raised after normal creation, history and builder group assignments, before the transaction commits.
    /// Import uses OnAfterImportSkill instead, once its final memberships and metadata are available.
    /// </summary>
    [IntegrationEvent(false, false)]
    procedure OnAfterCreateSkill(SkillId: BigInteger; CallerAppId: Guid)
    begin
    end;

    /// <summary>
    /// Activates a skill after validating its name and content.
    /// </summary>
    procedure Activate(SkillId: BigInteger)
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillImpl.SetCallerAppId(CallerModule.Id);
        BusinessSkillImpl.ActivateSkill(SkillId);
    end;

    /// <summary>
    /// Deactivates a skill without changing its content.
    /// </summary>
    procedure Deactivate(SkillId: BigInteger)
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillImpl.SetCallerAppId(CallerModule.Id);
        BusinessSkillImpl.DeactivateSkill(SkillId);
    end;

    /// <summary>
    /// Deletes an inactive skill and its manual history subject to owning-app and management-permission checks.
    /// </summary>
    procedure Delete(SkillId: BigInteger)
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillImpl.DeleteSkill(SkillId, CallerModule.Id);
    end;

    /// <summary>
    /// Returns whether the supplied skill is active and available to consumers.
    /// </summary>
    procedure IsAvailable(BusinessSkill: Record "Business Skill"): Boolean
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
    begin
        exit(BusinessSkillImpl.IsSkillAvailable(BusinessSkill));
    end;

    /// <summary>
    /// Sets the logo that is shown on the tile of a skill. Only the owning app can change the logo of an app-owned skill; other skills need the permission to edit them.
    /// </summary>
    /// <param name="SkillId">The ID of the skill.</param>
    /// <param name="LogoInStream">The image.</param>
    /// <param name="FileName">The file name of the image.</param>
    procedure SetLogo(SkillId: BigInteger; LogoInStream: InStream; FileName: Text)
    var
        BusinessSkillLogoImpl: Codeunit "Business Skill Logo Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillLogoImpl.SetSkillLogo(SkillId, LogoInStream, FileName, CallerModule.Id);
    end;

    /// <summary>
    /// Removes the logo of a skill. Only the owning app can change the logo of an app-owned skill; other skills need the permission to edit them.
    /// </summary>
    /// <param name="SkillId">The ID of the skill.</param>
    procedure RemoveLogo(SkillId: BigInteger)
    var
        BusinessSkillLogoImpl: Codeunit "Business Skill Logo Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillLogoImpl.RemoveSkillLogo(SkillId, CallerModule.Id);
    end;

    /// <summary>
    /// Opens the business skills that a user or an agent can use. Extensions that limit skills per user handle OnOpenSkillAccess
    /// to show their settings; otherwise, the list of business skills opens.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user or the agent. Empty when the user or agent is not created yet.</param>
    procedure OpenSkillAccess(UserSecurityId: Guid)
    var
        Handled: Boolean;
    begin
        OnOpenSkillAccess(UserSecurityId, Handled);
        if not Handled then
            Page.Run(Page::"Business Skills");
    end;

    /// <summary>
    /// Raised to open the skill access settings of a user or an agent. Set Handled after opening them.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user or the agent.</param>
    /// <param name="Handled">Whether a subscriber opened the settings.</param>
    [IntegrationEvent(false, false)]
    local procedure OnOpenSkillAccess(UserSecurityId: Guid; var Handled: Boolean)
    begin
    end;

    /// <summary>
    /// Returns whether a user or an agent can use business skills. Extensions that limit skills per user handle OnIsUsingSkills;
    /// otherwise, true is returned.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user or the agent. Empty when the user or agent is not created yet.</param>
    /// <returns>True if the user or the agent can use business skills, false otherwise.</returns>
    procedure IsUsingSkills(UserSecurityId: Guid): Boolean
    var
        IsUsing: Boolean;
        Handled: Boolean;
    begin
        IsUsing := true;
        OnIsUsingSkills(UserSecurityId, IsUsing, Handled);
        exit(IsUsing);
    end;

    /// <summary>
    /// Raised to determine whether a user or an agent can use business skills. Set IsUsing and Handled.
    /// </summary>
    /// <param name="UserSecurityId">The security ID of the user or the agent.</param>
    /// <param name="IsUsing">Whether the user or the agent can use business skills. True by default.</param>
    /// <param name="Handled">Whether a subscriber determined the value.</param>
    [IntegrationEvent(false, false)]
    local procedure OnIsUsingSkills(UserSecurityId: Guid; var IsUsing: Boolean; var Handled: Boolean)
    begin
    end;

    /// <summary>
    /// Updates manual content only if the expected identity and revision still match, without committing.
    /// Changed content automatically advances the version and appends history. Identical content does not write.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    internal procedure SetNewContentAndUpdateVersion(SkillId: BigInteger; Content: SecretText; ExpectedSystemId: Guid; ExpectedRevision: BigInteger)
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillImpl.SetCallerAppId(CallerModule.Id);
        BusinessSkillImpl.SetContent(SkillId, Content, ExpectedSystemId, ExpectedRevision);
    end;

    /// <summary>
    /// Updates the calling app's skill identified by its code, preserving its status and other metadata.
    /// Changed content requires a nonblank version different from the saved version. Version-only changes fail.
    /// Identical content and version do not write. App-owned content does not create history.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    procedure SetNewContentAndUpdateVersion(SkillCode: Code[100]; Content: SecretText; ContentVersion: Text[50])
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillImpl.SetNewContentAndUpdateVersion(CallerModule.Id, SkillCode, Content, ContentVersion);
    end;

    /// <summary>
    /// Updates the calling app's skill name and description without changing its content, version, history, status or lock.
    /// Normal table and management permissions apply. Identical metadata does not write.
    /// </summary>
    [CommitBehavior(CommitBehavior::Ignore)]
    procedure UpdateMetadata(SkillCode: Code[100]; Name: Text[250]; Description: Text[2048])
    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        CallerModule: ModuleInfo;
    begin
        NavApp.GetCallerModuleInfo(CallerModule);
        BusinessSkillImpl.UpdateMetadata(CallerModule.Id, SkillCode, Name, Description);
    end;

    /// <summary>
    /// Raised synchronously before a skill is created, imported, copied, updated, activated, deactivated or deleted through
    /// the Business Skills module, after its own validation and before the change is written. Raise an error to reject the change;
    /// the error propagates to the caller. Not raised for no-op updates or for direct table writes that bypass the module.
    /// </summary>
    /// <param name="Skill">The pending state of the skill. For Create and Import it is not yet inserted and has no skill ID.
    /// For Copy it is the source skill. For Delete it is the stored skill. Otherwise it carries the new values of the stored skill.</param>
    /// <param name="ChangeType">The kind of change.</param>
    /// <param name="CallerAppId">The app that called the public entry point, or the Business Skills module itself for its own pages.</param>
    [IntegrationEvent(false, false)]
    procedure OnBeforeChangeSkill(Skill: Record "Business Skill"; ChangeType: Enum "Business Skill Change Type"; CallerAppId: Guid)
    begin
    end;

    /// <summary>
    /// Raised after a skill is created or updated from an imported file and its content history is recorded, in the same transaction
    /// and before the file's import commits. Each file is imported in its own transaction, so an error rolls back only that file,
    /// which is then reported as failed while the other files continue.
    /// </summary>
    /// <param name="SkillId">The ID of the new or updated skill.</param>
    /// <param name="SkillSystemId">The SystemId of the new or updated skill.</param>
    /// <param name="Metadata">The complete parsed YAML front matter of a Markdown file, or the Metadata element of an XML skill.
    /// Empty when the file has none.</param>
    /// <param name="Groups">The skill groups the skill was added to, from the plugin folders of a zip file or the businesscentral.groups
    /// metadata of the file; missing groups are created first. Each element is an object with the keys code, name, description and
    /// manifest, where manifest is the complete plugin.json object or an empty object. Empty when the skill was added to no group.</param>
    [IntegrationEvent(false, false)]
    procedure OnAfterImportSkill(SkillId: BigInteger; SkillSystemId: Guid; Metadata: JsonObject; Groups: JsonArray)
    begin
    end;

    /// <summary>
    /// Raised for each skill that is exported, so subscribers can contribute metadata that is written to the skill's XML Metadata
    /// element or to the front matter of its SKILL.md file, and returned to OnAfterImportSkill on import. The keys name, description,
    /// version, content and metadata are reserved for the core skill fields and cannot be added.
    /// </summary>
    /// <param name="SkillId">The ID of the exported skill.</param>
    /// <param name="SkillSystemId">The SystemId of the exported skill.</param>
    /// <param name="Metadata">The metadata to add to the exported skill.</param>
    [IntegrationEvent(false, false)]
    procedure OnExportSkillMetadata(SkillId: BigInteger; SkillSystemId: Guid; var Metadata: JsonObject)
    begin
    end;

    /// <summary>
    /// Raised after a skill and its content history are deleted through the Business Skills module, in the same transaction.
    /// Not raised for direct table deletes that bypass the module.
    /// </summary>
    /// <param name="SkillId">The ID of the deleted skill.</param>
    /// <param name="SkillSystemId">The SystemId of the deleted skill.</param>
    [IntegrationEvent(false, false)]
    procedure OnAfterDeleteSkill(SkillId: BigInteger; SkillSystemId: Guid)
    begin
    end;
}
