// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Creates and edits a business skill group. The page writes through "Business Skill Group Impl." so that ownership is checked
/// and the group events are raised. A new group is created as soon as its code is entered, so that its skills, administrators and
/// actions are available right away.
/// </summary>
page 4164 "Business Skill Group Card"
{
    PageType = Card;
    Caption = 'Business Skill Group';
    SourceTable = "Business Skill Group";
    SourceTableTemporary = true;
    DelayedInsert = true;
    DataCaptionExpression = GetCardCaption();
    Extensible = true;
    ApplicationArea = All;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            group(General)
            {
                Caption = 'General';

                field("Code"; Rec.Code)
                {
                    Editable = CanEdit;
                    ShowMandatory = true;
                    ToolTip = 'Specifies the code of the skill group. Use letters, digits, hyphens and underscores. The group folder of an export is the code in lower case.';

                    trigger OnValidate()
                    begin
                        ValidateGroupCode();
                    end;
                }
                field(Name; Rec.Name)
                {
                    Editable = CanEdit;
                }
                field(Description; Rec.Description)
                {
                    Editable = CanEdit;
                    MultiLine = true;
                }
                field(Logo; Rec.Logo)
                {
                    Editable = false;
                    Importance = Additional;
                    Visible = HasGroup and not IsGeneral;
                }
            }
            part(Skills; "Business Skill List Part")
            {
                ApplicationArea = All;
                Visible = HasGroup;
                UpdatePropagation = Both;
            }
            group(Scopes)
            {
                Caption = 'Scopes';
                Visible = HasGroup;
            }
            part(Administration; "Business Skill Group Admins")
            {
                ApplicationArea = All;
                Caption = 'Administration';
                Visible = HasGroup;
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
                ToolTip = 'Activate all skills in the group. Skills that also belong to other groups are activated in all their groups.';
                Image = Approve;
                Visible = HasGroup;
                Enabled = CanManage;

                trigger OnAction()
                begin
                    SetGroupActive(true);
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                ToolTip = 'Deactivate all skills in the group. Skills that also belong to other groups are deactivated in all their groups.';
                Image = Cancel;
                Visible = HasGroup;
                Enabled = CanManage;

                trigger OnAction()
                begin
                    SetGroupActive(false);
                end;
            }
            action(ExportGroup)
            {
                Caption = 'Export Group';
                ToolTip = 'Export all skills of the group that you can read, including app-owned skills, to a zip file in the plugin layout or to an XML file.';
                Image = Export;
                Visible = HasGroup;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                    BusinessSkillPort: Codeunit "Business Skill Port";
                begin
                    CurrPage.Skills.Page.GetAllSkills(Skill);
                    BusinessSkillPort.ExportSkillsInteractive(Skill);
                end;
            }
            action(UploadLogo)
            {
                Caption = 'Upload Logo';
                ToolTip = 'Upload an image file as the logo of the group. The logo is shown on the tile of the group.';
                Image = Import;
                Visible = HasGroup and not IsGeneral;
                Enabled = CanChangeLogo;

                trigger OnAction()
                var
                    LogoImpl: Codeunit "Business Skill Logo Impl.";
                begin
                    LogoImpl.UploadGroupLogo(GroupId);
                    RefreshLogo();
                end;
            }
            action(RemoveLogo)
            {
                Caption = 'Remove Logo';
                ToolTip = 'Remove the logo of the group.';
                Image = Delete;
                Visible = HasGroup and not IsGeneral;
                Enabled = CanChangeLogo;

                trigger OnAction()
                begin
                    if not Confirm(RemoveLogoQst) then
                        exit;
                    BusinessSkillGroupImpl.RemoveGroupLogo(GroupId, BusinessSkillGroupImpl.GetModuleId());
                    RefreshLogo();
                end;
            }
        }
        area(Navigation)
        {
            group(ScopeActions)
            {
                Caption = 'Scopes';
            }
        }
    }

    trigger OnOpenPage()
    begin
        if not HasGroup and (Rec.ID <> 0) then
            SetGroup(Rec.ID);
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateState();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        GroupId := 0;
        IsGeneral := false;
        HasGroup := false;
        UpdateState();
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    begin
        GroupId := BusinessSkillGroupImpl.CreateGroup(Rec.Code, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        Rec.ID := GroupId;
        HasGroup := true;
        UpdateState();
        exit(true);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        if not HasGroup or IsGeneral then
            exit(false);
        BusinessSkillGroupImpl.UpdateGroup(GroupId, Rec.Code, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        exit(true);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if IsGeneral then
            Error(DeleteGeneralErr);
        if GroupId <> 0 then
            BusinessSkillGroupImpl.DeleteGroup(GroupId, BusinessSkillGroupImpl.GetModuleId());
        exit(true);
    end;

    /// <summary>Opens a persisted group, or the virtual General group when the ID is 0.</summary>
    /// <param name="NewGroupId">The ID of the group, or 0 for General.</param>
    procedure SetGroup(NewGroupId: Integer)
    var
        SkillGroup: Record "Business Skill Group";
    begin
        SkillAccess.VerifyReadGroup(NewGroupId);
        Rec.Reset();
        Rec.DeleteAll();
        IsGeneral := NewGroupId = 0;
        if IsGeneral then begin
            Rec.Init();
            Rec.Name := GeneralLbl;
        end else begin
            SkillGroup.Get(NewGroupId);
            Rec := SkillGroup;
        end;
        Rec.Insert();
        GroupId := NewGroupId;
        HasGroup := true;
    end;

    /// <summary>Returns the ID of the group shown on the card, or 0 for General or a group that is not created yet.</summary>
    /// <returns>The ID of the group.</returns>
    procedure GetGroupId(): Integer
    begin
        exit(GroupId);
    end;

    /// <summary>
    /// Creates a new group as soon as its code is entered, so that the parts and actions of the group become available without
    /// closing the card. A changed code of an existing group is saved through the group API when the record is modified.
    /// </summary>
    local procedure ValidateGroupCode()
    begin
        if IsGeneral then
            exit;
        BusinessSkillGroupImpl.VerifyCode(Rec.Code);
        if HasGroup then
            exit;
        CurrPage.SaveRecord();
        CurrPage.Update(false);
    end;

    local procedure GetCardCaption(): Text
    begin
        if IsGeneral then
            exit(GeneralLbl);
        if Rec.Name <> '' then
            exit(Rec.Name);
        exit(Rec.Code);
    end;

    local procedure UpdateState()
    var
        SkillGroup: Record "Business Skill Group";
        ChangeError: Text;
    begin
        HasGroup := IsGeneral or (GroupId <> 0);
        if not HasGroup then begin
            CanEdit := true;
            CanManage := false;
            CanChangeLogo := false;
            exit;
        end;
        CanManage := SkillAccess.CanManageGroup(GroupId);
        CanEdit := false;
        CanChangeLogo := false;
        if not IsGeneral and SkillGroup.Get(GroupId) then begin
            CanEdit := CanManage and BusinessSkillGroupImpl.CanChangeGroup(SkillGroup, BusinessSkillGroupImpl.GetModuleId(), ChangeError);
            CanChangeLogo := BusinessSkillGroupImpl.CanChangeGroupLogo(GroupId, BusinessSkillGroupImpl.GetModuleId());
        end;
        CurrPage.Skills.Page.SetGroup(GroupId);
        CurrPage.Administration.Page.SetGroup(GroupId);
    end;

    local procedure SetGroupActive(Active: Boolean)
    var
        SkillUI: Codeunit "Business Skill UI";
        GroupIds: List of [Integer];
    begin
        GroupIds.Add(GroupId);
        SkillUI.SetGroupsActive(GroupIds, Active);
        CurrPage.Update(false);
    end;

    local procedure RefreshLogo()
    var
        SkillGroup: Record "Business Skill Group";
    begin
        SkillGroup.Get(GroupId);
        Rec.Logo := SkillGroup.Logo;
        Rec.Modify();
        CurrPage.Update(false);
    end;

    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        GroupId: Integer;
        CanEdit: Boolean;
        CanManage: Boolean;
        HasGroup: Boolean;
        IsGeneral: Boolean;
        CanChangeLogo: Boolean;
        GeneralLbl: Label 'General';
        DeleteGeneralErr: Label 'The virtual General group cannot be deleted.';
        RemoveLogoQst: Label 'Do you want to remove the logo?';
}
