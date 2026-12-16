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
    SourceTable = "Bus. Skill Group List Buffer";
    SourceTableTemporary = true;
    SourceTableView = sorting("Code");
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
                        OpenGroup(Rec.ID);
                    end;
                }
                field(Publisher; Rec.Publisher)
                {
                    Visible = false;
                }
                field(Name; Rec.Name)
                {
                    trigger OnDrillDown()
                    begin
                        OpenGroup(Rec.ID);
                    end;
                }
                field(Description; Rec.Description) { }
                field(GroupStatus; Rec."Status Text") { }
                field(NoOfSkills; Rec."No. of Skills")
                {
                    BlankZero = true;

                    trigger OnDrillDown()
                    begin
                        OpenGroup(Rec.ID);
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
                    OpenGroup(0);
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
                    OpenGroup(Rec.ID);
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
                    GetSelectedGroupSkills(Skill);
                    Port.ExportSkillsInteractive(Skill);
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
        LoadGroups();
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        // Reload on every find, so groups created or changed while the page is open are shown.
        LoadGroups();
        exit(Rec.Find(Which));
    end;

    trigger OnAfterGetCurrRecord()
    begin
        HasGroup := Rec.Code <> '';
        CanManage := HasGroup and SkillAccess.CanManageGroup(Rec.ID);
        CanActivate := Rec."No. of Active Skills" < Rec."No. of Skills";
        CanDeactivate := Rec."No. of Active Skills" > 0;
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if Rec.ID = 0 then
            Error(DeleteGeneralErr);
        GroupImpl.DeleteGroup(Rec.ID, GroupImpl.GetModuleId());
        exit(true);
    end;

    /// <summary>Returns the ID of the selected group, for example when the page is used as a lookup.</summary>
    procedure GetSelectedGroupId(): Integer
    begin
        exit(Rec.ID);
    end;

    local procedure OpenGroup(GroupId: Integer)
    var
        GroupCard: Page "Business Skill Group Card";
    begin
        GroupCard.SetGroup(GroupId);
        GroupCard.Run();
    end;

    local procedure LoadGroups()
    var
        SkillGroup: Record "Business Skill Group";
        TempAllGroups: Record "Bus. Skill Group List Buffer" temporary;
        SkillUI: Codeunit "Business Skill UI";
    begin
        TempAllGroups.Copy(Rec, true);
        TempAllGroups.Reset();
        TempAllGroups.DeleteAll();
        // General is not stored, so it is always added to the list. It can't be chosen in a lookup, because skills join it by
        // leaving all groups.
        if not ManageableOnly and SkillAccess.CanReadGroup(0) then begin
            TempAllGroups.Init();
            TempAllGroups.ID := 0;
            TempAllGroups.Code := GroupImpl.GetGeneralGroupCode();
            TempAllGroups.Name := GeneralLbl;
            TempAllGroups.Description := GeneralDescriptionLbl;
            CountSkills(0, TempAllGroups."No. of Skills", TempAllGroups."No. of Active Skills");
            TempAllGroups."Status Text" := CopyStr(GetStatusText(TempAllGroups."No. of Skills", TempAllGroups."No. of Active Skills"), 1, MaxStrLen(TempAllGroups."Status Text"));
            TempAllGroups.Insert();
        end;
        if SkillGroup.FindSet() then
            repeat
                if SkillAccess.CanReadGroup(SkillGroup.ID) and (not ManageableOnly or SkillAccess.CanManageGroup(SkillGroup.ID)) then begin
                    TempAllGroups.Init();
                    TempAllGroups.ID := SkillGroup.ID;
                    TempAllGroups.Code := SkillGroup.Code;
                    TempAllGroups.Publisher := CopyStr(SkillUI.GetGroupPublisher(SkillGroup), 1, MaxStrLen(TempAllGroups.Publisher));
                    TempAllGroups.Name := SkillGroup.Name;
                    TempAllGroups.Description := SkillGroup.Description;
                    TempAllGroups.Logo := SkillGroup.Logo;
                    CountSkills(SkillGroup.ID, TempAllGroups."No. of Skills", TempAllGroups."No. of Active Skills");
                    TempAllGroups."Status Text" := CopyStr(GetStatusText(TempAllGroups."No. of Skills", TempAllGroups."No. of Active Skills"), 1, MaxStrLen(TempAllGroups."Status Text"));
                    TempAllGroups.Insert();
                end;
            until SkillGroup.Next() = 0;
    end;

    local procedure CountSkills(GroupId: Integer; var NoOfGroupSkills: Integer; var NoOfActiveSkills: Integer)
    var
        Skill: Record "Business Skill";
        SkillUI: Codeunit "Business Skill UI";
        SkillIds: List of [BigInteger];
        SkillId: BigInteger;
    begin
        NoOfGroupSkills := 0;
        NoOfActiveSkills := 0;
        SkillUI.GetGroupSkillIds(GroupId, SkillIds);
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
        TempSelectedGroup: Record "Bus. Skill Group List Buffer" temporary;
        SkillUI: Codeunit "Business Skill UI";
        GroupIds: List of [Integer];
    begin
        TempSelectedGroup.Copy(Rec, true);
        CurrPage.SetSelectionFilter(TempSelectedGroup);
        if TempSelectedGroup.FindSet() then
            repeat
                GroupIds.Add(TempSelectedGroup.ID);
            until TempSelectedGroup.Next() = 0;
        SkillUI.SetGroupsActive(GroupIds, Active);
        CurrPage.Update(false);
    end;

    local procedure GetSelectedGroupSkills(var Skill: Record "Business Skill")
    var
        TempSelectedGroup: Record "Bus. Skill Group List Buffer" temporary;
        SkillUI: Codeunit "Business Skill UI";
        SkillIds: List of [BigInteger];
        SkillId: BigInteger;
    begin
        TempSelectedGroup.Copy(Rec, true);
        CurrPage.SetSelectionFilter(TempSelectedGroup);
        if TempSelectedGroup.FindSet() then
            repeat
                SkillAccess.VerifyReadGroup(TempSelectedGroup.ID);
                SkillUI.GetGroupSkillIds(TempSelectedGroup.ID, SkillIds);
                foreach SkillId in SkillIds do
                    if Skill.Get(SkillId) and SkillAccess.CanReadSkill(SkillId) then
                        Skill.Mark(true);
            until TempSelectedGroup.Next() = 0;
        Skill.MarkedOnly(true);
    end;

    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        ManageableOnly: Boolean;
        HasGroup: Boolean;
        CanCreate: Boolean;
        CanManage: Boolean;
        CanActivate: Boolean;
        CanDeactivate: Boolean;
        NoSkillsLbl: Label 'No skills';
        OneSkillLbl: Label '1 skill';
        SkillCountLbl: Label '%1 skills', Comment = '%1 = number of skills';
        ActiveLbl: Label 'Active (%1)', Comment = '%1 = number of skills';
        InactiveLbl: Label 'Inactive (%1)', Comment = '%1 = number of skills';
        PartlyActiveLbl: Label 'Partly active (%1 of %2 active)', Comment = '%1 = active count, %2 = number of skills';
        GeneralLbl: Label 'General';
        GeneralDescriptionLbl: Label 'The skills that belong to no group.';
        DeleteGeneralErr: Label 'The General group contains the skills without a group and cannot be deleted.';
}
