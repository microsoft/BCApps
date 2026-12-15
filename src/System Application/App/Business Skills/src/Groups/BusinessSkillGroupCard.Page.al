// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Creates and edits a business skill group. The page writes through "Business Skill Group Impl." so that ownership is checked
/// and the group events are raised.
/// </summary>
page 4164 "Business Skill Group Card"
{
    PageType = Card;
    Caption = 'Business Skill Group';
    SourceTable = "Business Skill Group";
    SourceTableTemporary = true;
    DelayedInsert = true;
    DataCaptionFields = "Code", Name;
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

                field("Code"; GroupCode)
                {
                    Caption = 'Code';
                    Editable = CanEdit;
                    NotBlank = true;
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
        }
    }

    actions
    {
        area(Processing)
        {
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
                    LogoImpl.UploadGroupLogo(StoredCode);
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
                    BusinessSkillGroupImpl.RemoveGroupLogo(StoredCode, BusinessSkillGroupImpl.GetModuleId());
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
        if Rec.Code <> '' then
            SetGroup(Rec.Code);
    end;

    trigger OnAfterGetCurrRecord()
    var
        ChangeError: Text;
    begin
        IsNew := not HasGroup;
        CanEdit := not IsGeneral and (IsNew or BusinessSkillGroupImpl.CanChangeGroup(Rec, BusinessSkillGroupImpl.GetModuleId(), ChangeError));
        if HasGroup then
            CanEdit := CanEdit and SkillAccess.CanManageGroup(StoredCode);
        CanChangeLogo := HasGroup and not IsGeneral and BusinessSkillGroupImpl.CanChangeGroupLogo(StoredCode, BusinessSkillGroupImpl.GetModuleId());
        if HasGroup then
            CurrPage.Skills.Page.SetGroup(StoredCode);
        GroupCode := GetGroupCode();
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        GroupCode := '';
        IsGeneral := false;
        IsNew := true;
        CanEdit := true;
        HasGroup := false;
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    begin
        BusinessSkillGroupImpl.CreateGroup(Rec.Code, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        HasGroup := true;
        IsNew := false;
        StoredCode := Rec.Code;
        CurrPage.Skills.Page.SetGroup(Rec.Code);
        exit(true);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        BusinessSkillGroupImpl.UpdateGroup(StoredCode, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        exit(true);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if IsGeneral then
            Error(DeleteGeneralErr);
        BusinessSkillGroupImpl.DeleteGroup(StoredCode, BusinessSkillGroupImpl.GetModuleId());
        exit(true);
    end;

    /// <summary>Opens a persisted group, or the virtual General group when the code is blank.</summary>
    procedure SetGroup(GroupCode: Code[20])
    var
        SkillGroup: Record "Business Skill Group";
    begin
        SkillAccess.VerifyReadGroup(GroupCode);
        Rec.Reset();
        Rec.DeleteAll();
        IsGeneral := GroupCode = '';
        if IsGeneral then begin
            Rec.Init();
            Rec.Code := '';
            Rec.Name := GeneralLbl;
        end else begin
            SkillGroup.Get(GroupCode);
            Rec := SkillGroup;
        end;
        Rec.Insert();
        StoredCode := Rec.Code;
        HasGroup := true;
        IsNew := false;
    end;

    /// <summary>Returns the current code of the group, which changes when the group is renamed on the card.</summary>
    procedure GetGroupCode(): Code[20]
    begin
        if HasGroup then
            exit(StoredCode);
        exit(Rec.Code);
    end;

    /// <summary>
    /// The code control is bound to a variable so that changing the code of an existing group renames it through the
    /// group API. The key of the temporary record stays unchanged, because the page keeps its position by that key.
    /// </summary>
    local procedure ValidateGroupCode()
    begin
        BusinessSkillGroupImpl.VerifyValidCode(GroupCode);
        if IsNew then begin
            Rec.Code := GroupCode;
            exit;
        end;
        if IsGeneral or (StoredCode = GroupCode) then
            exit;
        BusinessSkillGroupImpl.RenameGroup(StoredCode, GroupCode, BusinessSkillGroupImpl.GetModuleId());
        StoredCode := GroupCode;
        CurrPage.Skills.Page.SetGroup(GroupCode);
    end;

    local procedure RefreshLogo()
    var
        SkillGroup: Record "Business Skill Group";
    begin
        SkillGroup.Get(StoredCode);
        Rec.Logo := SkillGroup.Logo;
        Rec.Modify();
        CurrPage.Update(false);
    end;

    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        IsNew: Boolean;
        CanEdit: Boolean;
        HasGroup: Boolean;
        IsGeneral: Boolean;
        CanChangeLogo: Boolean;
        StoredCode: Code[20];
        GroupCode: Code[20];
        GeneralLbl: Label 'General';
        DeleteGeneralErr: Label 'The virtual General group cannot be deleted.';
        RemoveLogoQst: Label 'Do you want to remove the logo?';
}
