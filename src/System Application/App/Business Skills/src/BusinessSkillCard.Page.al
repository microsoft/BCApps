// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;
using System.Security.AccessControl;

/// <summary>
/// Creates and edits canonical skill metadata and instructions.
/// The page writes through "Business Skill Impl.", because the platform table has no table triggers.
/// </summary>
page 4161 "Business Skill Card"
{
    PageType = Card;
    Caption = 'Business Skill';
    SourceTable = "Business Skill";
    DelayedInsert = true;
    Extensible = false;
    ApplicationArea = All;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata User = r;
    DataCaptionExpression = Rec.Title;
    AboutTitle = 'Maintain a business skill';
    AboutText = 'Create or edit a business skill. Specify its name, description, and instructions.';

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';
                Editable = CanMaintainSkill;

                group(NameAndDescription)
                {
                    ShowCaption = false;
                    InstructionalText = 'Copilot and agents use the name and description to find matching skills.';

                    field("Title"; Rec."Title")
                    {
                        Caption = 'Name';
                        Editable = CanMaintainSkill;
                        ShowMandatory = true;
                        ToolTip = 'Specifies a clear, descriptive name for the skill.';

                        trigger OnValidate()
                        begin
                            InitializeSkillContentEditor();
                        end;
                    }
                    field(Description; Rec.Description)
                    {
                        MultiLine = true;
                        Editable = CanMaintainSkill;
                        ShowMandatory = true;
                        ToolTip = 'Specifies what the skill does and when to use it.';

                        trigger OnValidate()
                        begin
                            InitializeSkillContentEditor();
                        end;
                    }
                }
                field("Status"; Rec."Status")
                {
                    Editable = false;
                    Style = Unfavorable;
                    StyleExpr = IsInactive;
                }
                field("Read-Only"; Rec."Read-Only")
                {
                    Importance = Additional;
                    Editable = false;
                }
                field(Version; Rec.Version)
                {
                    Importance = Additional;
                    Editable = CanEditVersion;

                    trigger OnValidate()
                    begin
                        InitializeSkillContentEditor();
                    end;
                }
                field(Groups; GroupNames)
                {
                    Caption = 'Groups';
                    ToolTip = 'Specifies the groups that the skill belongs to. A skill that belongs to no group is in General. Choose the assist button to select the groups.';
                    Editable = CanEditGroups;
                    MultiLine = true;
                    Visible = HasSavedSkill;

                    trigger OnValidate()
                    begin
                        Error(EditGroupsWithAssistEditErr);
                    end;

                    trigger OnAssistEdit()
                    var
                        SkillUI: Codeunit "Business Skill UI";
                    begin
                        if not CanEditGroups then
                            exit;
                        CurrPage.SaveRecord();
                        if SkillUI.EditSkillGroups(Rec.ID) then begin
                            LoadLogoAndGroups();
                            UpdateEditorState();
                            CurrPage.Update(false);
                        end;
                    end;
                }
                field(Logo; SkillLogo.Logo)
                {
                    Caption = 'Logo';
                    ToolTip = 'Specifies the logo of the skill, which is shown on its tile.';
                    Editable = false;
                    Importance = Additional;
                    Visible = HasSavedSkill;
                }
            }
            part(SkillContentEditor; "Business Skill Content Part")
            {
                Caption = 'Skill content';
                UpdatePropagation = Both;
            }
        }
    }

    actions
    {
        area(Processing)
        {
            action(Activate)
            {
                Caption = 'Activate';
                ToolTip = 'Set the skill to Active, making it visible to the Business Skill Service.';
                Image = Approve;
                Enabled = CanChangeState;
                Visible = HasSavedSkill and IsInactive;

                trigger OnAction()
                begin
                    ActivateSkill();
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                ToolTip = 'Stop including this skill in discovery without deleting its content.';
                Image = Cancel;
                Enabled = CanChangeState;
                Visible = not IsInactive;

                trigger OnAction()
                begin
                    CurrPage.SaveRecord();
                    SetSkillActive(false);
                    Rec.Get(Rec.ID);
                    UpdateEditorState();
                    CurrPage.SkillContentEditor.Page.RefreshSkill();
                    CurrPage.Update(false);
                end;
            }
            action(Export)
            {
                Caption = 'Export';
                ToolTip = 'Export this skill to a SKILL.md file.';
                Image = Export;
                Enabled = CanExport;
                Visible = CanExport;

                trigger OnAction()
                var
                    BusinessSkillPort: Codeunit "Business Skill Port";
                begin
                    BusinessSkillPort.ExportSkillToMarkdown(Rec.ID);
                end;
            }
            action(CopyToEdit)
            {
                Caption = 'Copy';
                ToolTip = 'Create an editable manual copy with a new skill ID and the current content, starting at version v1.0.';
                Image = Copy;
                Enabled = HasSavedSkill;
                Visible = HasSavedSkill;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                begin
                    CurrPage.SaveRecord();
                    Skill.Get(BusinessSkillImpl.CopySkill(Rec.ID));
                    Commit();
                    Page.Run(Page::"Business Skill Card", Skill);
                end;
            }
            action(UploadLogo)
            {
                Caption = 'Upload Logo';
                ToolTip = 'Upload an image file as the logo of the skill. The logo is shown on the tile of the skill.';
                Image = Import;
                Visible = HasSavedSkill;
                Enabled = CanChangeLogo;

                trigger OnAction()
                var
                    LogoImpl: Codeunit "Business Skill Logo Impl.";
                begin
                    LogoImpl.UploadSkillLogo(Rec.ID);
                    LoadLogoAndGroups();
                    CurrPage.Update(false);
                end;
            }
            action(RemoveLogo)
            {
                Caption = 'Remove Logo';
                ToolTip = 'Remove the logo of the skill.';
                Image = Delete;
                Visible = HasSavedSkill;
                Enabled = CanChangeLogo;

                trigger OnAction()
                var
                    LogoImpl: Codeunit "Business Skill Logo Impl.";
                    GroupImpl: Codeunit "Business Skill Group Impl.";
                begin
                    if not Confirm(RemoveLogoQst) then
                        exit;
                    LogoImpl.RemoveSkillLogo(Rec.ID, GroupImpl.GetModuleId());
                    LoadLogoAndGroups();
                    CurrPage.Update(false);
                end;
            }
        }
        area(Promoted)
        {
            group(Category_Process)
            {
                Caption = 'Process';

                actionref(ActivateRef; Activate) { }
                actionref(DeactivateRef; Deactivate) { }
                actionref(ExportRef; Export) { }
                actionref(CopyRef; CopyToEdit) { }
            }
        }
    }

    var
        SkillLogo: Record "Business Skill Logo";
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        GroupNames: Text;
        CanChangeLogo: Boolean;
        CanMaintainSkill: Boolean;
        HasSavedSkill: Boolean;
        IsInactive: Boolean;
        CanEditContent: Boolean;
        CanEditVersion: Boolean;
        CanExport: Boolean;
        CanChangeState: Boolean;
        CanEditGroups: Boolean;
        HasGroupContext: Boolean;
        NewSkillGroupSet: Boolean;
        GroupId: Integer;
        ActivateOnCloseQst: Label 'This skill is inactive. Do you want to activate it before closing?';
        RemoveLogoQst: Label 'Do you want to remove the logo?';
        EditGroupsWithAssistEditErr: Label 'Choose the assist button to select the groups of the skill.';

    trigger OnOpenPage()
    begin
        if NewSkillGroupSet then
            Rec.SetRange(ID, 0);
        SkillAccess.VerifyReadSkill(Rec.ID);
        Rec.SetAutoCalcFields("Skill Text");
        UpdateEditorState();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        Rec.Manual := true;
        Rec.Status := Rec.Status::Inactive;
        UpdateEditorState();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        SkillAccess.VerifyReadSkill(Rec.ID);
        UpdateEditorState();
        LoadLogoAndGroups();
        CurrPage.SkillContentEditor.Page.SetSkillId(Rec.ID, CurrPage.Editable() and CanEditContent);
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    var
        Builder: Codeunit "Business Skill Builder";
    begin
        Builder.Initialize('', Rec.Title, BusinessSkillImpl.GetContentFromBuffer(Rec))
            .SetManual(true)
            .SetDescription(Rec.Description)
            .SetContentLocked(Rec."Read-Only")
            .SetActive(Rec.Status = Rec.Status::Active);
        if Rec.Version <> '' then
            Builder.SetContentVersion(Rec.Version);
        if NewSkillGroupSet and (GroupId <> 0) then
            Builder.AddToGroupId(GroupId);
        Rec.Get(Builder.Create());
        Rec.SetRange(ID);
        UpdateEditorState();
        exit(false);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        // The UI owns an optimistic snapshot and a separate content control. Save both atomically,
        // including no-op detection, rather than issuing a second native modify of the stale buffer.
        BusinessSkillImpl.UpdateSkillRecord(Rec.ID, Rec, BusinessSkillImpl.GetContent(Rec));
        Rec.Get(Rec.ID);
        Rec.SetAutoCalcFields("Skill Text");
        CurrPage.SkillContentEditor.Page.RefreshSkill();
        exit(false);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        BusinessSkillImpl.DeleteSkill(Rec.ID);
        exit(false);
    end;

    trigger OnQueryClosePage(CloseAction: Action): Boolean
    begin
        if not CurrPage.Editable() or (Rec.ID = 0) then
            exit(true);
        CurrPage.SaveRecord();
        if (Rec.Status = Rec.Status::Inactive) and CanChangeState then
            if Confirm(ActivateOnCloseQst, false) then
                ActivateSkill();
        exit(true);
    end;

    local procedure ActivateSkill()
    begin
        CurrPage.SaveRecord();
        SetSkillActive(true);
        Rec.Get(Rec.ID);
        UpdateEditorState();
        CurrPage.SkillContentEditor.Page.RefreshSkill();
        CurrPage.Update(false);
    end;

    local procedure InitializeSkillContentEditor()
    begin
        CurrPage.SaveRecord();
        UpdateEditorState();
        CurrPage.SkillContentEditor.Page.SetSkillId(Rec.ID, CurrPage.Editable() and CanEditContent);
        CurrPage.Update(false);
    end;

    local procedure LoadLogoAndGroups()
    var
        LogoImpl: Codeunit "Business Skill Logo Impl.";
        GroupImpl: Codeunit "Business Skill Group Impl.";
    begin
        Clear(SkillLogo);
        Clear(GroupNames);
        CanChangeLogo := false;
        if Rec.ID = 0 then
            exit;
        if not SkillLogo.Get(Rec.ID) then
            Clear(SkillLogo);
        GroupNames := GroupImpl.GetGroupNamesText(Rec.ID);
        CanChangeLogo := LogoImpl.CanChangeSkillLogo(Rec.ID, GroupImpl.GetModuleId());
    end;

    local procedure UpdateEditorState()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        HasSavedSkill := Rec.ID <> 0;
        IsInactive := Rec.Status = Rec.Status::Inactive;
        if Rec.ID = 0 then
            CanMaintainSkill := true
        else
            CanMaintainSkill := BusinessSkillImpl.SkillExists(Rec.ID);
        CanMaintainSkill := CanMaintainSkill and AgentUtilities.CanCurrentUserManageBusinessSkills() and SkillAccess.CanEditSkill(Rec.ID);
        CanChangeState := HasSavedSkill and SkillAccess.CanChangeSkillState(Rec.ID, HasGroupContext, GroupId);
        CanEditGroups := HasSavedSkill and CanMaintainSkill;
        CanEditContent := CanMaintainSkill and BusinessSkillImpl.CanEditContent(Rec);
        CanEditVersion := CanEditContent;
        CanExport := HasSavedSkill;
    end;

    /// <summary>Preserves the current group for global activation authorization, not for content editing. The ID 0 means General.</summary>
    procedure SetGroupContext(NewGroupId: Integer)
    begin
        HasGroupContext := true;
        GroupId := NewGroupId;
    end;

    internal procedure SetNewSkillGroup(NewGroupId: Integer)
    begin
        SetGroupContext(NewGroupId);
        NewSkillGroupSet := true;
    end;

    local procedure SetSkillActive(Active: Boolean)
    var
        Skill: Record "Business Skill";
        SkillUI: Codeunit "Business Skill UI";
    begin
        Skill.SetRange(ID, Rec.ID);
        SkillUI.SetSkillsActive(Skill, Active, HasGroupContext, GroupId);
    end;
}
