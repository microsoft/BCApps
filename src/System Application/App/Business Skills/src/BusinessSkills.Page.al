// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>
/// Lists the readable skills with their groups and opens the skill card for creation and editing.
/// The page writes through "Business Skill Impl.", because the platform table has no table triggers.
/// </summary>
page 4160 "Business Skills"
{
    PageType = List;
    RefreshOnActivate = true;
    Caption = 'Business Skills';
    SourceTable = "Business Skill List Buffer";
    SourceTableTemporary = true;
    SourceTableView = sorting(Title);
    Editable = false;
    DeleteAllowed = true;
    Extensible = true;
    ApplicationArea = All;
    UsageCategory = Lists;
    AdditionalSearchTerms = 'Business Skill, policies, workflows, skills';
    InherentEntitlements = X;
    InherentPermissions = X;
    AboutTitle = 'About business skills';
    AboutText = 'Manage existing business skills or create your own custom skills to guide how **Copilot and agents** work in Business Central. Use skill groups to control where the skills are used.';

    layout
    {
        area(Content)
        {
            repeater(Skills)
            {
                field(ID; Rec.ID)
                {
                    Visible = false;
                }
                field(Publisher; Rec.Publisher)
                {
                    Visible = false;
                }
                field(Title; Rec.Title)
                {
                    Caption = 'Name';
                    ToolTip = 'Specifies the name shown when Copilot or an agent uses this skill.';

                    trigger OnDrillDown()
                    begin
                        SkillUI.OpenSkill(Rec.ID, false, '');
                    end;
                }
                field(Description; Rec.Description)
                {
                    ToolTip = 'Specifies what the skill does.';
                }
                field(Status; Rec.Status)
                {
                    ToolTip = 'Specifies whether the skill is active in all its groups.';
                }
                field(Groups; Rec.Groups)
                {
                    ToolTip = 'Specifies the groups that contain the skill. Skills that belong to no group are in General.';
                }
                field("Read-Only"; Rec."Read-Only") { }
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
        area(Navigation)
        {
            action(SkillGroups)
            {
                Caption = 'Skill Groups';
                ToolTip = 'Open the skill groups, which control where the skills are used.';
                Image = Group;
                RunObject = page "Business Skill Group List";
            }
        }
        area(Processing)
        {
            action(Open)
            {
                Caption = 'Open';
                ToolTip = 'Open the skill card.';
                Image = Edit;
                Enabled = HasSkill;
                Scope = Repeater;
                ShortcutKey = 'Return';

                trigger OnAction()
                begin
                    SkillUI.OpenSkill(Rec.ID, false, '');
                end;
            }
            action(NewSkill)
            {
                Caption = 'New';
                ToolTip = 'Create a business skill.';
                Image = New;
                Enabled = CanManage;
                RunObject = page "Business Skill Card";
                RunPageMode = Create;
            }
            action(Activate)
            {
                Caption = 'Activate';
                ToolTip = 'Activate the selected skills in all their groups.';
                Image = Approve;
                Enabled = HasSkill;

                trigger OnAction()
                begin
                    SetSelectedSkillsActive(true);
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                ToolTip = 'Deactivate the selected skills in all their groups. To remove a skill only from one group, use Remove from Group on the group.';
                Image = Cancel;
                Enabled = HasSkill;

                trigger OnAction()
                begin
                    SetSelectedSkillsActive(false);
                end;
            }
            action(CopyToEdit)
            {
                Caption = 'Copy';
                ToolTip = 'Create an editable manual copy in the same groups, with a new skill ID and the current content, starting at version v1.0.';
                Image = Copy;
                Enabled = HasSkill and CanManage;

                trigger OnAction()
                begin
                    SkillUI.CopyAndOpenSkill(Rec.ID, false, '');
                    CurrPage.Update(false);
                end;
            }
            action(AddToGroup)
            {
                Caption = 'Add to Group';
                ToolTip = 'Add the selected skills to a group.';
                Image = Add;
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
                ToolTip = 'Review and import skill files. Groups are taken from the imported metadata and folder layout.';
                Image = Import;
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
                ToolTip = 'Export the selected skills, including app-owned skills, and their groups to a zip file in the plugin layout or to an XML file.';
                Image = Export;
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
        }
        area(Promoted)
        {
            actionref(NewSkillRef; NewSkill) { }
            actionref(SkillGroupsRef; SkillGroups) { }
            group(Activation)
            {
                Caption = 'Activate';
                ShowAs = SplitButton;

                actionref(ActivateRef; Activate) { }
                actionref(DeactivateRef; Deactivate) { }
            }
            group(ExportImport)
            {
                Caption = 'Export';
                ShowAs = SplitButton;

                actionref(ExportRef; Export) { }
                actionref(ImportRef; Import) { }
            }
            actionref(CopyRef; CopyToEdit) { }
            actionref(AddToGroupRef; AddToGroup) { }
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        CanManage := AgentUtilities.CanCurrentUserManageBusinessSkills();
        SkillUI.LoadSkillBuffer(Rec, false, '');
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        // Reload on every find, so skills created, imported or copied while the page is open are shown.
        SkillUI.LoadSkillBuffer(Rec, false, '');
        exit(Rec.Find(Which));
    end;

    trigger OnAfterGetCurrRecord()
    begin
        HasSkill := Rec.ID <> 0;
    end;

    trigger OnDeleteRecord(): Boolean
    var
        SkillImpl: Codeunit "Business Skill Impl.";
    begin
        SkillImpl.DeleteSkill(Rec.ID);
        exit(true);
    end;

    /// <summary>Returns the selected readable skills, for example when the page is used as a lookup.</summary>
    procedure GetSelectedSkills(var Skill: Record "Business Skill")
    var
        TempSelectedSkill: Record "Business Skill List Buffer" temporary;
    begin
        TempSelectedSkill.Copy(Rec, true);
        CurrPage.SetSelectionFilter(TempSelectedSkill);
        SkillUI.GetBufferSkills(TempSelectedSkill, Skill);
    end;
    local procedure SetSelectedSkillsActive(Active: Boolean)
    var
        SelectedSkill: Record "Business Skill";
    begin
        GetSelectedSkills(SelectedSkill);
        SkillUI.SetSkillsActive(SelectedSkill, Active, false, '');
        CurrPage.Update(false);
    end;

    var
        SkillUI: Codeunit "Business Skill UI";
        HasSkill: Boolean;
        CanManage: Boolean;
}
