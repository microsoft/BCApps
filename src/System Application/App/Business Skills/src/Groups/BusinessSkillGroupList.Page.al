// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>
/// Lists the readable business skill groups and opens the group card with the skills and scopes of a group.
/// When used as a lookup, only the groups that the user can manage are shown.
/// </summary>
page 4166 "Business Skill Group List"
{
    PageType = List;
    RefreshOnActivate = true;
    Caption = 'Business Skill Groups';
    SourceTable = "Business Skill Group";
    Editable = false;
    InsertAllowed = false;
    ModifyAllowed = false;
    DeleteAllowed = true;
    Extensible = true;
    ApplicationArea = All;
    UsageCategory = Lists;
    AdditionalSearchTerms = 'business skill groups, skill groups, skill scopes';
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Groups)
            {
                field("Code"; Rec.Code)
                {
                    trigger OnDrillDown()
                    begin
                        OpenGroup(Rec.Code);
                    end;
                }
                field(Name; Rec.Name)
                {
                    trigger OnDrillDown()
                    begin
                        OpenGroup(Rec.Code);
                    end;
                }
                field(Description; Rec.Description) { }
                field(GroupStatus; StatusText)
                {
                    Caption = 'Status';
                    ToolTip = 'Specifies whether the readable skills in the group are active.';
                }
                field(NoOfSkills; NoOfSkills)
                {
                    Caption = 'No. of Skills';
                    ToolTip = 'Specifies the number of readable skills in the group.';
                    BlankZero = true;

                    trigger OnDrillDown()
                    begin
                        OpenGroup(Rec.Code);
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
                ToolTip = 'Open all readable skills and see the groups they belong to.';
                Image = AllLines;
                RunObject = page "Business Skills";
            }
            action(GeneralGroup)
            {
                Caption = 'General';
                ToolTip = 'Open the skills that belong to no group.';
                Image = List;

                trigger OnAction()
                begin
                    OpenGroup('');
                end;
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
                Enabled = HasGroup;
                ShortcutKey = 'Return';

                trigger OnAction()
                begin
                    OpenGroup(Rec.Code);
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
            action(Export)
            {
                Caption = 'Export';
                ToolTip = 'Export the readable skills of the selected groups, including app-owned skills, with their memberships.';
                Image = Export;
                Enabled = HasGroup;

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
            actionref(GeneralGroupRef; GeneralGroup) { }
            actionref(ActivateRef; Activate) { }
            actionref(DeactivateRef; Deactivate) { }
            actionref(ExportRef; Export) { }
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        ManageableOnly := CurrPage.LookupMode();
        CanCreate := AgentUtilities.CanCurrentUserManageBusinessSkills();
        MarkReadableGroups();
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        // Re-mark on every find, so groups created while the page is open are shown.
        MarkReadableGroups();
        exit(Rec.Find(Which));
    end;

    trigger OnAfterGetRecord()
    var
        NoOfActiveSkills: Integer;
    begin
        CountSkills(Rec.Code, NoOfSkills, NoOfActiveSkills);
        StatusText := GetStatusText(NoOfSkills, NoOfActiveSkills);
    end;

    trigger OnAfterGetCurrRecord()
    var
        CurrNoOfSkills: Integer;
        CurrNoOfActiveSkills: Integer;
    begin
        HasGroup := Rec.Code <> '';
        CanManage := HasGroup and SkillAccess.CanManageGroup(Rec.Code);
        if HasGroup then
            CountSkills(Rec.Code, CurrNoOfSkills, CurrNoOfActiveSkills);
        CanActivate := CurrNoOfActiveSkills < CurrNoOfSkills;
        CanDeactivate := CurrNoOfActiveSkills > 0;
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        GroupImpl.DeleteGroup(Rec.Code, GroupImpl.GetModuleId());
        exit(false);
    end;

    local procedure OpenGroup(GroupCode: Code[20])
    var
        GroupCard: Page "Business Skill Group Card";
    begin
        GroupCard.SetGroup(GroupCode);
        GroupCard.Run();
    end;

    local procedure MarkReadableGroups()
    var
        SkillGroup: Record "Business Skill Group";
        CurrentGroupCode: Code[20];
    begin
        CurrentGroupCode := Rec.Code;
        Rec.MarkedOnly(false);
        Rec.ClearMarks();
        if SkillGroup.FindSet() then
            repeat
                if SkillAccess.CanReadGroup(SkillGroup.Code) and (not ManageableOnly or SkillAccess.CanManageGroup(SkillGroup.Code)) then begin
                    Rec.Get(SkillGroup.Code);
                    Rec.Mark(true);
                end;
            until SkillGroup.Next() = 0;
        Rec.MarkedOnly(true);
        if CurrentGroupCode <> '' then
            if Rec.Get(CurrentGroupCode) then;
    end;

    local procedure CountSkills(GroupCode: Code[20]; var NoOfGroupSkills: Integer; var NoOfActiveSkills: Integer)
    var
        Skill: Record "Business Skill";
        SkillIds: List of [BigInteger];
        SkillId: BigInteger;
    begin
        NoOfGroupSkills := 0;
        NoOfActiveSkills := 0;
        GroupImpl.GetSkills(GroupCode, SkillIds);
        foreach SkillId in SkillIds do
            if Skill.Get(SkillId) and SkillAccess.CanReadSkill(SkillId) then begin
                NoOfGroupSkills += 1;
                if Skill.Status = Skill.Status::Active then
                    NoOfActiveSkills += 1;
            end;
    end;

    local procedure GetStatusText(NoOfGroupSkills: Integer; NoOfActiveSkills: Integer): Text
    var
        CountText: Text;
    begin
        if NoOfGroupSkills = 0 then
            exit(NoSkillsLbl);
        if NoOfGroupSkills = 1 then
            CountText := OneSkillLbl
        else
            CountText := StrSubstNo(SkillCountLbl, NoOfGroupSkills);
        case NoOfActiveSkills of
            NoOfGroupSkills:
                exit(StrSubstNo(ActiveLbl, CountText));
            0:
                exit(StrSubstNo(InactiveLbl, CountText));
            else
                exit(StrSubstNo(PartlyActiveLbl, NoOfActiveSkills, CountText));
        end;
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
        SelectedGroup: Record "Business Skill Group";
        SkillIds: List of [BigInteger];
        SkillId: BigInteger;
    begin
        SelectedGroup.Copy(Rec);
        CurrPage.SetSelectionFilter(SelectedGroup);
        if SelectedGroup.FindSet() then
            repeat
                SkillAccess.VerifyReadGroup(SelectedGroup.Code);
                GroupImpl.GetSkills(SelectedGroup.Code, SkillIds);
                foreach SkillId in SkillIds do
                    if Skill.Get(SkillId) and SkillAccess.CanReadSkill(SkillId) then begin
                        if CheckStateAccess and ((Skill.Status = Skill.Status::Active) <> Active) then
                            if not SkillAccess.CanChangeSkillState(SkillId, true, SelectedGroup.Code) then
                                Error(StateChangeDeniedErr);
                        Skill.Mark(true);
                    end;
            until SelectedGroup.Next() = 0;
        Skill.MarkedOnly(true);
    end;

    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        StatusText: Text;
        NoOfSkills: Integer;
        ManageableOnly: Boolean;
        HasGroup: Boolean;
        CanCreate: Boolean;
        CanManage: Boolean;
        CanActivate: Boolean;
        CanDeactivate: Boolean;
        StateChangeDeniedErr: Label 'You do not have permission to change the status of a skill in the selected groups.';
        NoSkillsLbl: Label 'No skills';
        OneSkillLbl: Label '1 skill';
        SkillCountLbl: Label '%1 skills', Comment = '%1 = number of skills';
        ActiveLbl: Label 'Active (%1)', Comment = '%1 = number of skills';
        InactiveLbl: Label 'Inactive (%1)', Comment = '%1 = number of skills';
        PartlyActiveLbl: Label 'Partly active (%1 of %2 active)', Comment = '%1 = active count, %2 = number of skills';
}
