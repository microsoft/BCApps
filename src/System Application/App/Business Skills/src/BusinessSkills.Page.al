// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>Groups-only entry point for business skills, including virtual General.</summary>
page 4160 "Business Skills"
{
    PageType = List;
    RefreshOnActivate = true;
    Caption = 'Business Skill Groups';
    SourceTable = "Business Skill List Buffer";
    SourceTableTemporary = true;
    SourceTableView = sorting(Name);
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = true;
    Extensible = true;
    ApplicationArea = All;
    UsageCategory = Lists;
    AdditionalSearchTerms = 'Business Skill, policies, workflows, skills, skill groups';
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Groups)
            {
                field(GroupName; Rec.Name)
                {
                    Caption = 'Name';
                    ToolTip = 'Specifies the group name. Open the group to manage its skills and scopes.';

                    trigger OnDrillDown()
                    begin
                        OpenGroup();
                    end;
                }
                field(GroupCode; Rec."Group Code")
                {
                    Caption = 'Code';
                }
                field(GroupDescription; Rec.Description)
                {
                    Caption = 'Description';
                    ToolTip = 'Specifies what the group is used for.';
                }
                field(GroupStatus; Rec."Status Text")
                {
                    Caption = 'Status';
                    ToolTip = 'Specifies whether the readable skills in the group are active.';
                }
                field(NoOfSkills; Rec."No. of Skills")
                {
                    Caption = 'No. of Skills';

                    trigger OnDrillDown()
                    begin
                        OpenGroup();
                    end;
                }
            }
        }
    }

    actions
    {
        area(Navigation)
        {
            action(ViewAllSkills)
            {
                Caption = 'View All Skills';
                ToolTip = 'Open all accessible skills and see the groups they belong to.';
                Image = AllLines;
                RunObject = page "Business Skill List";
            }
        }
        area(Processing)
        {
            action(NewGroup)
            {
                Caption = 'New Group';
                ToolTip = 'Create a new skill group.';
                Image = New;
                Enabled = CanCreate;
                RunObject = page "Business Skill Group Card";
                RunPageMode = Create;
            }
            action(OpenGroupCard)
            {
                Caption = 'Open';
                ToolTip = 'Open the group name, skills, and scopes.';
                Image = Edit;
                ShortcutKey = 'Return';

                trigger OnAction()
                begin
                    OpenGroup();
                end;
            }
            action(Activate)
            {
                Caption = 'Activate';
                ToolTip = 'Activate the skills in the selected groups globally.';
                Image = Approve;
                Visible = CanActivate;
                Enabled = CanManage;

                trigger OnAction()
                begin
                    SetGroupSkillsActive(true);
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                ToolTip = 'Deactivate the skills in the selected groups globally.';
                Image = Cancel;
                Visible = CanDeactivate;
                Enabled = CanManage;

                trigger OnAction()
                begin
                    SetGroupSkillsActive(false);
                end;
            }
            fileuploadaction(Import)
            {
                Caption = 'Import';
                ToolTip = 'Review and import skill files and groups.';
                Image = Import;
                Enabled = CanCreate;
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
                ToolTip = 'Export the readable skills of the selected groups, including app-owned skills, with their memberships.';
                Image = Export;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                    Port: Codeunit "Business Skill Port";
                begin
                    GetSelectedGroupSkills(Skill, false, false);
                    Port.ExportSkillsToZip(Skill);
                end;
            }
        }
        area(Promoted)
        {
            actionref(ViewAllSkillsRef; ViewAllSkills) { }
            actionref(NewGroupRef; NewGroup) { }
            actionref(OpenGroupCardRef; OpenGroupCard) { }
            actionref(ActivateRef; Activate) { }
            actionref(DeactivateRef; Deactivate) { }
            actionref(ExportRef; Export) { }
            actionref(ImportRef; Import) { }
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        CanCreate := AgentUtilities.CanCurrentUserManageBusinessSkills();
        LoadGroups();
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        LoadGroups();
        exit(Rec.Find(Which));
    end;

    trigger OnAfterGetCurrRecord()
    begin
        CanManage := SkillAccess.CanManageGroup(Rec."Group Code");
        CanActivate := Rec."No. of Active Skills" < Rec."No. of Skills";
        CanDeactivate := Rec."No. of Active Skills" > 0;
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if Rec."Group Code" = '' then
            Error(DeleteGeneralErr);
        GroupImpl.DeleteGroup(Rec."Group Code", GroupImpl.GetModuleId());
        exit(true);
    end;

    local procedure OpenGroup()
    var
        GroupCard: Page "Business Skill Group Card";
    begin
        GroupCard.SetGroup(Rec."Group Code");
        GroupCard.Run();
    end;

    local procedure SetGroupSkillsActive(Active: Boolean)
    var
        Skill: Record "Business Skill";
        SkillUI: Codeunit "Business Skill UI";
    begin
        GetSelectedGroupSkills(Skill, true, Active);
        SkillUI.SetSkillsActive(Skill, Active, false, '');
        CurrPage.Update(false);
    end;

    local procedure GetSelectedGroupSkills(var Skill: Record "Business Skill"; CheckStateAccess: Boolean; Active: Boolean)
    var
        Candidate: Record "Business Skill";
        TempSelected: Record "Business Skill List Buffer" temporary;
    begin
        TempSelected.Copy(Rec, true);
        CurrPage.SetSelectionFilter(TempSelected);
        if TempSelected.FindSet() then
            repeat
                SkillAccess.VerifyReadGroup(TempSelected."Group Code");
                if Candidate.FindSet() then
                    repeat
                        if IsInGroup(Candidate.ID, TempSelected."Group Code") and SkillAccess.CanReadSkill(Candidate.ID) then begin
                            if CheckStateAccess and ((Candidate.Status = Candidate.Status::Active) <> Active) then
                                if not SkillAccess.CanChangeSkillState(Candidate.ID, true, TempSelected."Group Code") then
                                    Error(StateChangeDeniedErr);
                            Skill.Get(Candidate.ID);
                            Skill.Mark(true);
                        end;
                    until Candidate.Next() = 0;
            until TempSelected.Next() = 0;
        Skill.MarkedOnly(true);
    end;

    local procedure IsInGroup(SkillId: BigInteger; SkillGroupCode: Code[20]): Boolean
    begin
        if SkillGroupCode = '' then
            exit(GroupImpl.IsInGeneral(SkillId));
        exit(GroupImpl.HasSkill(SkillGroupCode, SkillId));
    end;

    local procedure LoadGroups()
    var
        TempRow: Record "Business Skill List Buffer" temporary;
        SkillGroup: Record "Business Skill Group";
    begin
        TempRow.Copy(Rec, true);
        TempRow.Reset();
        TempRow.DeleteAll();
        AddGroupRow(TempRow, '', GeneralLbl, GeneralDescriptionLbl);
        if SkillGroup.FindSet() then
            repeat
                AddGroupRow(TempRow, SkillGroup.Code, SkillGroup.Name, SkillGroup.Description);
            until SkillGroup.Next() = 0;
    end;

    local procedure AddGroupRow(var TempRow: Record "Business Skill List Buffer" temporary; SkillGroupCode: Code[20]; Name: Text; Description: Text)
    var
        Skill: Record "Business Skill";
        CountText: Text;
    begin
        if not SkillAccess.CanReadGroup(SkillGroupCode) then
            exit;
        TempRow.Init();
        TempRow."Is Group" := true;
        TempRow."Group Code" := SkillGroupCode;
        TempRow.Name := CopyStr(Name, 1, MaxStrLen(TempRow.Name));
        TempRow.Description := CopyStr(Description, 1, MaxStrLen(TempRow.Description));
        if Skill.FindSet() then
            repeat
                if IsInGroup(Skill.ID, SkillGroupCode) and SkillAccess.CanReadSkill(Skill.ID) then begin
                    TempRow."No. of Skills" += 1;
                    if Skill.Status = Skill.Status::Active then
                        TempRow."No. of Active Skills" += 1;
                end;
            until Skill.Next() = 0;
        if TempRow."No. of Skills" = 1 then
            CountText := OneSkillLbl
        else
            CountText := StrSubstNo(SkillCountLbl, TempRow."No. of Skills");
        case true of
            TempRow."No. of Skills" = 0:
                TempRow."Status Text" := NoSkillsLbl;
            TempRow."No. of Active Skills" = TempRow."No. of Skills":
                TempRow."Status Text" := CopyStr(StrSubstNo(ActiveLbl, CountText), 1, MaxStrLen(TempRow."Status Text"));
            TempRow."No. of Active Skills" = 0:
                TempRow."Status Text" := CopyStr(StrSubstNo(InactiveLbl, CountText), 1, MaxStrLen(TempRow."Status Text"));
            else
                TempRow."Status Text" := CopyStr(StrSubstNo(PartlyActiveLbl, TempRow."No. of Active Skills", CountText), 1, MaxStrLen(TempRow."Status Text"));
        end;
        TempRow.Insert();
    end;

    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        CanCreate: Boolean;
        CanManage: Boolean;
        CanActivate: Boolean;
        CanDeactivate: Boolean;
        GeneralLbl: Label 'General';
        GeneralDescriptionLbl: Label 'Skills that belong to no group.';
        DeleteGeneralErr: Label 'The General group contains the skills that belong to no group and cannot be deleted.';
        StateChangeDeniedErr: Label 'You do not have permission to change the status of a skill in the selected groups.';
        NoSkillsLbl: Label 'No skills';
        OneSkillLbl: Label '1 skill';
        SkillCountLbl: Label '%1 skills', Comment = '%1 = number of skills';
        ActiveLbl: Label 'Active (%1)', Comment = '%1 = number of skills';
        InactiveLbl: Label 'Inactive (%1)', Comment = '%1 = number of skills';
        PartlyActiveLbl: Label 'Partly active (%1 of %2 active)', Comment = '%1 = active count, %2 = number of skills';
}
