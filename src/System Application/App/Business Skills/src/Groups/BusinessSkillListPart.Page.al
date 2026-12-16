// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>Skills of a group, with the same authoring actions as the Business Skills list.</summary>
page 4167 "Business Skill List Part"
{
    PageType = ListPart;
    SourceTable = "Business Skill";
    Caption = 'Skills';
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = false;
    Extensible = true;
    ApplicationArea = All;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Skills)
            {
                field(Title; Rec.Title)
                {
                    Caption = 'Name';
                    ToolTip = 'Specifies the name of the skill.';
                    StyleExpr = StatusStyle;

                    trigger OnDrillDown()
                    begin
                        SkillUI.OpenSkill(Rec.ID, HasGroupContext, GroupId);
                    end;
                }
                field(Description; Rec.Description)
                {
                    ToolTip = 'Specifies what the skill does.';
                }
                field(Status; Rec.Status)
                {
                    ToolTip = 'Specifies whether the skill is active in all its groups.';
                    StyleExpr = StatusStyle;
                }
                field(Groups; GroupNames)
                {
                    Caption = 'Groups';
                    ToolTip = 'Specifies the accessible groups that contain the skill.';
                }
                field(Version; Rec.Version)
                {
                    Visible = false;
                    ToolTip = 'Specifies the version of the skill content.';
                }
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(NewSkill)
            {
                Caption = 'New';
                Image = New;
                ToolTip = 'Create a manual skill and add it to this group.';
                Enabled = CanManage;

                trigger OnAction()
                var
                    SkillCard: Page "Business Skill Card";
                begin
                    SkillCard.SetNewSkillGroup(GroupId);
                    SkillCard.Run();
                end;
            }
            action(OpenSkillCard)
            {
                Caption = 'Open';
                Image = Edit;
                ToolTip = 'Open the existing skill card.';
                Enabled = HasSkill;
                ShortcutKey = 'Return';

                trigger OnAction()
                begin
                    SkillUI.OpenSkill(Rec.ID, HasGroupContext, GroupId);
                end;
            }
            action(Activate)
            {
                Caption = 'Activate';
                Image = Approve;
                ToolTip = 'Activate the selected skills in all their groups.';
                Visible = CanActivate;
                Enabled = CanChangeState;

                trigger OnAction()
                begin
                    SetSelectedSkillsActive(true);
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                Image = Cancel;
                ToolTip = 'Deactivate the selected skills in all their groups. Use Remove from Group to remove only this membership.';
                Visible = CanDeactivate;
                Enabled = CanChangeState;

                trigger OnAction()
                begin
                    SetSelectedSkillsActive(false);
                end;
            }
            action(CopyToEdit)
            {
                Caption = 'Copy';
                Image = Copy;
                ToolTip = 'Create a manual copy of the skill in the same groups.';
                Enabled = HasSkill and CanManage;

                trigger OnAction()
                begin
                    SkillUI.CopyAndOpenSkill(Rec.ID, HasGroupContext, GroupId);
                end;
            }
            action(AddExistingSkill)
            {
                Caption = 'Add Existing Skill';
                Image = Add;
                ToolTip = 'Add an existing readable skill to this group without copying it.';
                Visible = NamedGroup;
                Enabled = CanManage;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                    SkillList: Page "Business Skills";
                begin
                    SkillList.LookupMode(true);
                    if SkillList.RunModal() <> Action::LookupOK then
                        exit;
                    SkillList.GetSelectedSkills(SelectedSkill);
                    if SelectedSkill.FindSet() then
                        repeat
                            SkillAccess.VerifyReadSkill(SelectedSkill.ID);
                            GroupImpl.AddSkill(GroupId, SelectedSkill.ID, GroupImpl.GetModuleId());
                        until SelectedSkill.Next() = 0;
                    CurrPage.Update(false);
                end;
            }
            action(RemoveFromGroup)
            {
                Caption = 'Remove from Group';
                Image = RemoveLine;
                ToolTip = 'Remove the selected memberships without deleting or deactivating the skills.';
                Visible = NamedGroup;
                Enabled = HasSkill and CanManage;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                begin
                    GetSelectedSkills(SelectedSkill);
                    if SelectedSkill.FindSet() then
                        repeat
                            GroupImpl.RemoveSkill(GroupId, SelectedSkill.ID, GroupImpl.GetModuleId());
                        until SelectedSkill.Next() = 0;
                    CurrPage.Update(false);
                end;
            }
            action(AddToGroup)
            {
                Caption = 'Add to Group';
                Image = Add;
                ToolTip = 'Add the selected skills to another group.';
                Enabled = HasSkill and CanManage;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                begin
                    GetSelectedSkills(SelectedSkill);
                    SkillUI.AddSkillsToGroup(SelectedSkill);
                    CurrPage.Update(false);
                end;
            }
            fileuploadaction(Import)
            {
                Caption = 'Import';
                Image = Import;
                ToolTip = 'Review and import skill files. Groups are taken from the imported metadata and folder layout.';
                Enabled = CanManage;
                AllowMultipleFiles = true;
                AllowedFileExtensions = '.zip', '.md', '.xml';

                trigger OnAction(Files: List of [FileUpload])
                var
                    Port: Codeunit "Business Skill Port";
                begin
                    Port.ImportSkills(Files);
                    CurrPage.Update(false);
                end;
            }
            action(Export)
            {
                Caption = 'Export';
                Image = Export;
                ToolTip = 'Export the selected skills, including app-owned skills, and their groups to a zip file in the plugin layout or to an XML file.';
                Enabled = HasSkill;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                    Port: Codeunit "Business Skill Port";
                begin
                    GetSelectedSkills(SelectedSkill);
                    Port.ExportSkillsInteractive(SelectedSkill);
                end;
            }
            action(DeleteSkill)
            {
                Caption = 'Delete Skill';
                Image = Delete;
                ToolTip = 'Delete the inactive skill from all groups. Use Remove from Group to keep the skill.';
                Enabled = HasSkill and CanEdit;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                begin
                    GetSelectedSkills(SelectedSkill);
                    SkillUI.DeleteSkills(SelectedSkill);
                    CurrPage.Update(false);
                end;
            }
        }
    }

    trigger OnOpenPage()
    begin
        LoadSkills();
        UpdateActionState();
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        LoadSkills();
        exit(Rec.Find(Which));
    end;

    trigger OnAfterGetRecord()
    begin
        GroupNames := SkillUI.GetGroupNames(Rec.ID);
        // Inactive skills are shown in red, so it is visible that the agents don't use them.
        if Rec.Status = Rec.Status::Inactive then
            StatusStyle := Format(PageStyle::Unfavorable)
        else
            StatusStyle := Format(PageStyle::Standard);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateActionState();
    end;

    /// <summary>Limits the part to the given group. The General group shows the skills that belong to no other group.</summary>
    procedure SetGroup(NewGroupId: Integer)
    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        if HasGroupContext and (GroupId = NewGroupId) then
            exit;
        HasGroupContext := true;
        GroupId := NewGroupId;
        NamedGroup := (GroupId <> 0) and not GroupImpl.IsGeneral(GroupId);
        LoadSkills();
        UpdateActionState();
        CurrPage.Update(false);
    end;

    /// <summary>Returns the selected readable skills for a lookup or export.</summary>
    procedure GetSelectedSkills(var Skill: Record "Business Skill")
    begin
        Skill.Copy(Rec);
        CurrPage.SetSelectionFilter(Skill);
    end;

    /// <summary>Returns all readable skills shown in the part, for example to export a whole group.</summary>
    procedure GetAllSkills(var Skill: Record "Business Skill")
    begin
        LoadSkills();
        Skill.Copy(Rec);
    end;

    local procedure LoadSkills()
    begin
        SkillUI.MarkReadableSkills(Rec, HasGroupContext, GroupId);
    end;

    local procedure UpdateActionState()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        HasSkill := (Rec.ID <> 0) and Rec.Mark();
        CanManage := AgentUtilities.CanCurrentUserManageBusinessSkills();
        if HasGroupContext then
            CanManage := CanManage and SkillAccess.CanManageGroup(GroupId);
        CanEdit := HasSkill and SkillAccess.CanEditSkill(Rec.ID);
        CanChangeState := HasSkill and SkillAccess.CanChangeSkillState(Rec.ID, HasGroupContext, GroupId);
        CanActivate := HasSkill and (Rec.Status = Rec.Status::Inactive);
        CanDeactivate := HasSkill and (Rec.Status = Rec.Status::Active);
    end;

    local procedure SetSelectedSkillsActive(Active: Boolean)
    var
        SelectedSkill: Record "Business Skill";
    begin
        GetSelectedSkills(SelectedSkill);
        SkillUI.SetSkillsActive(SelectedSkill, Active, HasGroupContext, GroupId);
        CurrPage.Update(false);
    end;

    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        SkillUI: Codeunit "Business Skill UI";
        HasGroupContext: Boolean;
        NamedGroup: Boolean;
        GroupId: Integer;
        GroupNames: Text;
        StatusStyle: Text;
        HasSkill: Boolean;
        CanManage: Boolean;
        CanEdit: Boolean;
        CanChangeState: Boolean;
        CanActivate: Boolean;
        CanDeactivate: Boolean;
}
