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

                field("Code"; Rec.Code)
                {
                    Editable = IsNew;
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
        area(FactBoxes)
        {
            part(GroupLogo; "Business Skill Group Logo Part")
            {
                ApplicationArea = All;
                Visible = HasGroup and not IsGeneral;
                SubPageLink = Code = field(Code);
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
                ToolTip = 'Export all skills of the group that you can read, including app-owned skills, to a zip file.';
                Image = Export;
                Visible = HasGroup;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                    BusinessSkillPort: Codeunit "Business Skill Port";
                begin
                    CurrPage.Skills.Page.GetAllSkills(Skill);
                    BusinessSkillPort.ExportSkillsToZip(Skill);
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
            CanEdit := CanEdit and SkillAccess.CanManageGroup(Rec.Code);
        if HasGroup then
            CurrPage.Skills.Page.SetGroup(Rec.Code);
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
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
        CurrPage.Skills.Page.SetGroup(Rec.Code);
        exit(true);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        BusinessSkillGroupImpl.UpdateGroup(Rec.Code, Rec.Name, Rec.Description, BusinessSkillGroupImpl.GetModuleId());
        exit(true);
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if IsGeneral then
            Error(DeleteGeneralErr);
        BusinessSkillGroupImpl.DeleteGroup(Rec.Code, BusinessSkillGroupImpl.GetModuleId());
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
        HasGroup := true;
        IsNew := false;
    end;

    var
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        IsNew: Boolean;
        CanEdit: Boolean;
        HasGroup: Boolean;
        IsGeneral: Boolean;
        GeneralLbl: Label 'General';
        DeleteGeneralErr: Label 'The virtual General group cannot be deleted.';
}
