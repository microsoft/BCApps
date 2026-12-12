// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Agents;

/// <summary>
/// Lists the skill groups, or the skills, optionally only the skills of one group. The page opens with the groups;
/// selecting a group shows its skills. Skills that belong to no group are in General.
/// The page writes through "Business Skill Impl." and "Business Skill Group Impl.", because the platform table has no table triggers.
/// </summary>
page 4160 "Business Skills"
{
    PageType = List;
    RefreshOnActivate = true;
    Caption = 'Business Skills';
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
    AboutTitle = 'About business skills';
    AboutText = 'Manage existing business skills or create your own custom skills to guide how **Copilot and agents** work in Business Central. The skills are shown by group; open a group to see its skills, or switch to the list of all skills.';

    layout
    {
        area(Content)
        {
            group(GroupHeader)
            {
                ShowCaption = false;
                Visible = GroupFilterSet;

                field(GroupHeaderText; GroupHeaderText)
                {
                    ShowCaption = false;
                    Editable = false;
                    Style = Strong;
                    ToolTip = 'Specifies the skill group whose skills are shown.';
                }
            }
            repeater(Skills)
            {
                Visible = not ShowGroups;

                field(Title; Rec.Name)
                {
                    Caption = 'Name';
                    ToolTip = 'Specifies the name shown when Copilot or an agent uses this skill.';

                    trigger OnDrillDown()
                    begin
                        OpenSkill();
                    end;
                }
                field(Description; Rec.Description)
                {
                    ToolTip = 'Specifies what the skill does.';
                }
                field(Status; Rec."Status Text")
                {
                    Caption = 'Status';
                    ToolTip = 'Specifies whether the skill is active.';
                    StyleExpr = StatusStyle;
                }
                field("Read-Only"; Rec."Read-Only") { }
                field(Version; Rec.Version)
                {
                    Visible = false;
                }
            }
            repeater(Groups)
            {
                Visible = ShowGroups;

                field(GroupName; Rec.Name)
                {
                    Caption = 'Name';
                    ToolTip = 'Specifies the name of the skill group. Select it to see the skills in the group.';

                    trigger OnDrillDown()
                    begin
                        ShowGroupSkills();
                    end;
                }
                field(GroupCode; Rec."Group Code")
                {
                    Caption = 'Code';
                }
                field(GroupDescription; Rec.Description)
                {
                    Caption = 'Description';
                    ToolTip = 'Specifies what the skills in the group are used for.';
                }
                field(GroupStatus; Rec."Status Text")
                {
                    Caption = 'Status';
                    ToolTip = 'Specifies whether the skills in the group are active, and how many skills the group contains.';
                    StyleExpr = StatusStyle;
                }
                field(NoOfSkills; Rec."No. of Skills")
                {
                    Caption = 'No. of Skills';

                    trigger OnDrillDown()
                    begin
                        ShowGroupSkills();
                    end;
                }
                field(AppOwned; Rec."App Owned")
                {
                    Caption = 'App Owned';
                    Visible = false;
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
                ToolTip = 'Create a new manual skill.';
                Image = New;
                Visible = SkillActionsVisible;
                Enabled = CanManage;
                RunObject = page "Business Skill Card";
                RunPageMode = Create;
            }
            action(OpenSkillCard)
            {
                Caption = 'Open';
                ToolTip = 'Open the card of the selected skill.';
                Image = Edit;
                Visible = SkillActionsVisible;
                Enabled = IsSkillRow;
                ShortcutKey = 'Return';

                trigger OnAction()
                begin
                    OpenSkill();
                end;
            }
            action(Activate)
            {
                Caption = 'Activate';
                ToolTip = 'Set the selected skills, or all skills in the selected groups, to Active, making them visible to the Business Skill Service.';
                Image = Approve;
                Visible = CanActivate;
                Enabled = CanManage;

                trigger OnAction()
                begin
                    SetSelectedSkillsActive(true);
                end;
            }
            action(Deactivate)
            {
                Caption = 'Deactivate';
                ToolTip = 'Stop including the selected skills, or all skills in the selected groups, in discovery without deleting their content.';
                Image = Cancel;
                Visible = CanDeactivate;
                Enabled = CanManage;

                trigger OnAction()
                begin
                    SetSelectedSkillsActive(false);
                end;
            }
            fileuploadaction(Import)
            {
                Caption = 'Import';
                ToolTip = 'Import skills from SKILL.md files, zip files with skill folders, or XML files. You can review the files before they are imported. Imported skills are inactive manual skills with new skill IDs. The plugin folders of a zip file become skill groups.';
                Image = Import;
                Enabled = CanManage;
                AllowMultipleFiles = true;
                AllowedFileExtensions = '.zip', '.md', '.xml';

                trigger OnAction(Files: List of [FileUpload])
                var
                    BusinessSkillPort: Codeunit "Business Skill Port";
                begin
                    BusinessSkillPort.ImportSkills(Files);
                    CurrPage.Update(false);
                end;
            }
            action(Export)
            {
                Caption = 'Export';
                ToolTip = 'Export the selected manual skills, or the manual skills of the selected groups, to a zip file with a folder for each skill group, either with a <name>/SKILL.md folder or a flat <name>.md file for each skill.';
                Image = Export;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                    BusinessSkillPort: Codeunit "Business Skill Port";
                begin
                    GetSelectedSkills(Skill);
                    BusinessSkillPort.ExportSkillsToZip(Skill);
                end;
            }
            action(CopyToEdit)
            {
                Caption = 'Copy';
                ToolTip = 'Create an editable manual copy with a new skill ID and the current content, starting at version v1.0. The copy is added to the groups of the skill.';
                Image = Copy;
                Visible = SkillActionsVisible;
                Enabled = IsSkillRow and CanManage;

                trigger OnAction()
                var
                    Skill: Record "Business Skill";
                begin
                    Skill.Get(BusinessSkillImpl.CopySkill(Rec."Skill ID"));
                    Commit();
                    Page.Run(Page::"Business Skill Card", Skill);
                end;
            }
            action(AddToGroup)
            {
                Caption = 'Add to Group';
                ToolTip = 'Add the selected skills to a skill group.';
                Image = Add;
                Visible = SkillActionsVisible;
                Enabled = IsSkillRow and CanManage;

                trigger OnAction()
                var
                    SkillGroup: Record "Business Skill Group";
                    SelectedSkill: Record "Business Skill";
                begin
                    if Page.RunModal(Page::"Business Skill Group List", SkillGroup) <> Action::LookupOK then
                        exit;
                    GetSelectedSkills(SelectedSkill);
                    if SelectedSkill.FindSet() then
                        repeat
                            BusinessSkillGroupImpl.AddSkill(SkillGroup.Code, SelectedSkill.ID, BusinessSkillGroupImpl.GetModuleId());
                        until SelectedSkill.Next() = 0;
                    CurrPage.Update(false);
                end;
            }
            action(RemoveFromGroup)
            {
                Caption = 'Remove from Group';
                ToolTip = 'Remove the selected skills from the group that is shown. The skills are not deleted.';
                Image = Delete;
                Visible = RemoveFromGroupVisible;
                Enabled = IsSkillRow and CanManage;

                trigger OnAction()
                var
                    SelectedSkill: Record "Business Skill";
                begin
                    GetSelectedSkills(SelectedSkill);
                    if SelectedSkill.FindSet() then
                        repeat
                            BusinessSkillGroupImpl.RemoveSkill(FilterGroupCode, SelectedSkill.ID, BusinessSkillGroupImpl.GetModuleId());
                        until SelectedSkill.Next() = 0;
                    CurrPage.Update(false);
                end;
            }
            action(NewGroup)
            {
                Caption = 'New Group';
                ToolTip = 'Create a new skill group.';
                Image = New;
                Visible = GroupActionsVisible;
                Enabled = CanManage;
                RunObject = page "Business Skill Group Card";
                RunPageMode = Create;
            }
            action(EditGroup)
            {
                Caption = 'Edit Group';
                ToolTip = 'Change the name and description of the selected skill group.';
                Image = Edit;
                Visible = GroupActionsVisible;
                Enabled = IsNamedGroupRow;

                trigger OnAction()
                var
                    SkillGroup: Record "Business Skill Group";
                begin
                    SkillGroup.Get(Rec."Group Code");
                    Page.Run(Page::"Business Skill Group Card", SkillGroup);
                end;
            }
            action(ShowSkillsInGroup)
            {
                Caption = 'Show Skills';
                ToolTip = 'Show the skills in the selected group.';
                Image = ShowList;
                Visible = GroupActionsVisible;
                Enabled = IsGroupRow;

                trigger OnAction()
                begin
                    ShowGroupSkills();
                end;
            }
        }
        area(Navigation)
        {
            action(ViewGroups)
            {
                Caption = 'View Groups';
                ToolTip = 'Show the skill groups instead of the skills.';
                Image = Group;
                Visible = not ShowGroups;

                trigger OnAction()
                begin
                    SetMode(true, false, '');
                end;
            }
            action(ViewAllSkills)
            {
                Caption = 'View All Skills';
                ToolTip = 'Show all skills instead of the skill groups or the skills of one group.';
                Image = AllLines;
                Visible = ShowGroups or GroupFilterSet;

                trigger OnAction()
                begin
                    SetMode(false, false, '');
                end;
            }
        }
        area(Promoted)
        {
            actionref(ViewGroupsRef; ViewGroups) { }
            actionref(ViewAllSkillsRef; ViewAllSkills) { }
            actionref(NewSkillRef; NewSkill) { }
            actionref(NewGroupRef; NewGroup) { }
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
            group(Grouping)
            {
                Caption = 'Groups';

                actionref(AddToGroupRef; AddToGroup) { }
                actionref(RemoveFromGroupRef; RemoveFromGroup) { }
                actionref(EditGroupRef; EditGroup) { }
                actionref(ShowSkillsInGroupRef; ShowSkillsInGroup) { }
            }
        }
    }

    trigger OnOpenPage()
    var
        AgentUtilities: Codeunit "Agent Utilities";
    begin
        CanManage := AgentUtilities.CanCurrentUserManageBusinessSkills();
        if not ModeSet then
            ShowGroups := true;
        Rec.SetCurrentKey(Name);
        Rec.SetRange("Is Group", ShowGroups);
        LoadRows();
        UpdateActionState();
    end;

    trigger OnFindRecord(Which: Text): Boolean
    begin
        LoadRows();
        exit(Rec.Find(Which));
    end;

    trigger OnAfterGetRecord()
    begin
        StatusStyle := GetStatusStyle();
    end;

    trigger OnAfterGetCurrRecord()
    begin
        UpdateActionState();
    end;

    trigger OnDeleteRecord(): Boolean
    begin
        if Rec."Is Group" then begin
            if Rec."Group Code" = '' then
                Error(DeleteGeneralErr);
            BusinessSkillGroupImpl.DeleteGroup(Rec."Group Code", BusinessSkillGroupImpl.GetModuleId());
        end else
            BusinessSkillImpl.DeleteSkill(Rec."Skill ID");
        exit(true);
    end;

    /// <summary>
    /// Switches between the skills and the groups, optionally showing only the skills of one group, where a blank group code means
    /// the skills in General.
    /// </summary>
    internal procedure SetMode(NewShowGroups: Boolean; NewGroupFilterSet: Boolean; NewFilterGroupCode: Code[20])
    var
        ShownGroupName: Text;
    begin
        ModeSet := true;
        ShowGroups := NewShowGroups;
        GroupFilterSet := NewGroupFilterSet and not NewShowGroups;
        FilterGroupCode := NewFilterGroupCode;
        Rec.Reset();
        Rec.SetCurrentKey(Name);
        Rec.SetRange("Is Group", ShowGroups);
        GroupHeaderText := '';
        if not GroupFilterSet then
            CurrPage.Caption := PageCaptionLbl
        else begin
            if FilterGroupCode = '' then
                ShownGroupName := GeneralGroupLbl
            else
                ShownGroupName := GetGroupName(FilterGroupCode);
            CurrPage.Caption := StrSubstNo(GroupPageCaptionLbl, ShownGroupName);
            GroupHeaderText := StrSubstNo(GroupHeaderLbl, ShownGroupName);
        end;
        LoadRows();
        if Rec.FindFirst() then;
        UpdateActionState();
        CurrPage.Update(false);
    end;

    local procedure UpdateActionState()
    begin
        SkillActionsVisible := not ShowGroups;
        GroupActionsVisible := ShowGroups;
        RemoveFromGroupVisible := SkillActionsVisible and GroupFilterSet and (FilterGroupCode <> '');
        IsGroupRow := Rec."Is Group";
        IsNamedGroupRow := IsGroupRow and (Rec."Group Code" <> '');
        IsSkillRow := (not Rec."Is Group") and (Rec."Skill ID" <> 0);
        if IsGroupRow then begin
            CanActivate := Rec."No. of Active Skills" < Rec."No. of Skills";
            CanDeactivate := Rec."No. of Active Skills" > 0;
        end else begin
            CanActivate := IsSkillRow and (Rec.Status = Rec.Status::Inactive);
            CanDeactivate := IsSkillRow and (Rec.Status = Rec.Status::Active);
        end;
    end;

    local procedure GetStatusStyle(): Text
    begin
        if not Rec."Is Group" then begin
            if Rec.Status = Rec.Status::Inactive then
                exit('Unfavorable');
            exit('Standard');
        end;
        if (Rec."No. of Skills" = 0) or (Rec."No. of Active Skills" = Rec."No. of Skills") then
            exit('Standard');
        if Rec."No. of Active Skills" = 0 then
            exit('Unfavorable');
        exit('Ambiguous');
    end;

    local procedure ShowGroupSkills()
    begin
        if not Rec."Is Group" then
            exit;
        SetMode(false, true, Rec."Group Code");
    end;

    local procedure OpenSkill()
    var
        Skill: Record "Business Skill";
    begin
        if Rec."Skill ID" = 0 then
            exit;
        Skill.Get(Rec."Skill ID");
        Page.Run(Page::"Business Skill Card", Skill);
    end;

    /// <summary>
    /// Activates or deactivates the selected skills, or every skill in the selected groups. Skills that already have the
    /// requested status are left unchanged.
    /// </summary>
    local procedure SetSelectedSkillsActive(Active: Boolean)
    var
        SelectedSkill: Record "Business Skill";
    begin
        GetSelectedSkills(SelectedSkill);
        if SelectedSkill.FindSet() then
            repeat
                if Active and (SelectedSkill.Status <> SelectedSkill.Status::Active) then
                    BusinessSkillImpl.ActivateSkill(SelectedSkill.ID);
                if (not Active) and (SelectedSkill.Status <> SelectedSkill.Status::Inactive) then
                    BusinessSkillImpl.DeactivateSkill(SelectedSkill.ID);
            until SelectedSkill.Next() = 0;
        CurrPage.Update(false);
    end;

    local procedure LoadRows()
    var
        TempRow: Record "Business Skill List Buffer" temporary;
    begin
        TempRow.Copy(Rec, true);
        TempRow.Reset();
        TempRow.DeleteAll();
        if ShowGroups then
            LoadGroups(TempRow)
        else
            LoadSkills(TempRow);
    end;

    local procedure LoadSkills(var TempRow: Record "Business Skill List Buffer" temporary)
    var
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
    begin
        if GroupFilterSet and (FilterGroupCode <> '') then begin
            Member.SetRange("Group Code", FilterGroupCode);
            if Member.FindSet() then
                repeat
                    if Skill.Get(Member."Skill ID") then
                        AddSkillRow(TempRow, Skill);
                until Member.Next() = 0;
            exit;
        end;
        if Skill.FindSet() then
            repeat
                if not GroupFilterSet or BusinessSkillGroupImpl.IsInGeneral(Skill.ID) then
                    AddSkillRow(TempRow, Skill);
            until Skill.Next() = 0;
    end;

    local procedure AddSkillRow(var TempRow: Record "Business Skill List Buffer" temporary; Skill: Record "Business Skill")
    begin
        TempRow.Init();
        TempRow."Is Group" := false;
        TempRow."Group Code" := '';
        TempRow."Skill ID" := Skill.ID;
        TempRow.Name := Skill.Title;
        TempRow.Description := Skill.Description;
        TempRow.Status := Skill.Status;
        TempRow."Status Text" := Format(Skill.Status);
        TempRow."Read-Only" := Skill."Read-Only";
        TempRow.Version := Skill.Version;
        TempRow.Insert();
    end;

    local procedure LoadGroups(var TempRow: Record "Business Skill List Buffer" temporary)
    var
        SkillGroup: Record "Business Skill Group";
        Skill: Record "Business Skill";
        Member: Record "Business Skill Group Member";
        SkillCount: Integer;
        ActiveCount: Integer;
    begin
        if Skill.FindSet() then
            repeat
                if BusinessSkillGroupImpl.IsInGeneral(Skill.ID) then
                    CountSkill(Skill, SkillCount, ActiveCount);
            until Skill.Next() = 0;
        TempRow.Init();
        TempRow."Is Group" := true;
        TempRow."Group Code" := '';
        TempRow.Name := GeneralGroupLbl;
        TempRow.Description := GeneralGroupDescriptionLbl;
        SetGroupStatus(TempRow, SkillCount, ActiveCount);
        TempRow.Insert();
        if SkillGroup.FindSet() then
            repeat
                SkillCount := 0;
                ActiveCount := 0;
                Member.SetRange("Group Code", SkillGroup.Code);
                if Member.FindSet() then
                    repeat
                        if Skill.Get(Member."Skill ID") then
                            CountSkill(Skill, SkillCount, ActiveCount);
                    until Member.Next() = 0;
                TempRow.Init();
                TempRow."Is Group" := true;
                TempRow."Group Code" := SkillGroup.Code;
                TempRow."Skill ID" := 0;
                TempRow.Name := SkillGroup.Name;
                if TempRow.Name = '' then
                    TempRow.Name := SkillGroup.Code;
                TempRow.Description := SkillGroup.Description;
                TempRow."App Owned" := BusinessSkillGroupImpl.IsAppOwned(SkillGroup);
                SetGroupStatus(TempRow, SkillCount, ActiveCount);
                TempRow.Insert();
            until SkillGroup.Next() = 0;
    end;

    local procedure CountSkill(Skill: Record "Business Skill"; var SkillCount: Integer; var ActiveCount: Integer)
    begin
        SkillCount += 1;
        if Skill.Status = Skill.Status::Active then
            ActiveCount += 1;
    end;

    /// <summary>
    /// Sets the skill counts and the status of a group: active when all its skills are active, inactive when none are,
    /// and partly active otherwise, with the number of skills.
    /// </summary>
    local procedure SetGroupStatus(var TempRow: Record "Business Skill List Buffer" temporary; SkillCount: Integer; ActiveCount: Integer)
    var
        SkillCountText: Text;
    begin
        TempRow."No. of Skills" := SkillCount;
        TempRow."No. of Active Skills" := ActiveCount;
        if SkillCount = 1 then
            SkillCountText := OneSkillLbl
        else
            SkillCountText := StrSubstNo(SkillCountLbl, SkillCount);
        case true of
            SkillCount = 0:
                TempRow."Status Text" := NoSkillsLbl;
            ActiveCount = SkillCount:
                TempRow."Status Text" := CopyStr(StrSubstNo(GroupActiveLbl, SkillCountText), 1, MaxStrLen(TempRow."Status Text"));
            ActiveCount = 0:
                TempRow."Status Text" := CopyStr(StrSubstNo(GroupInactiveLbl, SkillCountText), 1, MaxStrLen(TempRow."Status Text"));
            else
                TempRow."Status Text" := CopyStr(StrSubstNo(GroupPartlyActiveLbl, ActiveCount, SkillCountText), 1, MaxStrLen(TempRow."Status Text"));
        end;
    end;

    /// <summary>
    /// Gets the selected skills, or the skills of the selected groups in the group view, as marked Business Skill records.
    /// </summary>
    local procedure GetSelectedSkills(var Skill: Record "Business Skill")
    var
        TempSelected: Record "Business Skill List Buffer" temporary;
        Member: Record "Business Skill Group Member";
        AllSkills: Record "Business Skill";
    begin
        TempSelected.Copy(Rec, true);
        CurrPage.SetSelectionFilter(TempSelected);
        if TempSelected.FindSet() then
            repeat
                if not TempSelected."Is Group" then
                    MarkSkill(Skill, TempSelected."Skill ID")
                else
                    if TempSelected."Group Code" <> '' then begin
                        Member.SetRange("Group Code", TempSelected."Group Code");
                        if Member.FindSet() then
                            repeat
                                MarkSkill(Skill, Member."Skill ID");
                            until Member.Next() = 0;
                    end else
                        if AllSkills.FindSet() then
                            repeat
                                if BusinessSkillGroupImpl.IsInGeneral(AllSkills.ID) then
                                    MarkSkill(Skill, AllSkills.ID);
                            until AllSkills.Next() = 0;
            until TempSelected.Next() = 0;
        Skill.MarkedOnly(true);
    end;

    local procedure MarkSkill(var Skill: Record "Business Skill"; SkillId: BigInteger)
    begin
        if Skill.Get(SkillId) then
            Skill.Mark(true);
    end;

    local procedure GetGroupName(SkillGroupCode: Code[20]): Text
    var
        SkillGroup: Record "Business Skill Group";
    begin
        if SkillGroup.Get(SkillGroupCode) and (SkillGroup.Name <> '') then
            exit(SkillGroup.Name);
        exit(SkillGroupCode);
    end;

    var
        BusinessSkillImpl: Codeunit "Business Skill Impl.";
        BusinessSkillGroupImpl: Codeunit "Business Skill Group Impl.";
        ShowGroups: Boolean;
        ModeSet: Boolean;
        GroupFilterSet: Boolean;
        FilterGroupCode: Code[20];
        GroupHeaderText: Text;
        StatusStyle: Text;
        CanManage: Boolean;
        SkillActionsVisible: Boolean;
        GroupActionsVisible: Boolean;
        RemoveFromGroupVisible: Boolean;
        IsSkillRow: Boolean;
        IsGroupRow: Boolean;
        IsNamedGroupRow: Boolean;
        CanActivate: Boolean;
        CanDeactivate: Boolean;
        PageCaptionLbl: Label 'Business Skills';
        GroupPageCaptionLbl: Label 'Business Skills - %1', Comment = '%1 = name of the skill group';
        GroupHeaderLbl: Label 'Skills in the group %1', Comment = '%1 = name of the skill group';
        GeneralGroupLbl: Label 'General';
        GeneralGroupDescriptionLbl: Label 'Skills that belong to no group.';
        DeleteGeneralErr: Label 'The General group contains the skills that belong to no group and cannot be deleted.';
        NoSkillsLbl: Label 'No skills';
        OneSkillLbl: Label '1 skill';
        SkillCountLbl: Label '%1 skills', Comment = '%1 = number of skills';
        GroupActiveLbl: Label 'Active (%1)', Comment = '%1 = number of skills in the group, such as 3 skills';
        GroupInactiveLbl: Label 'Inactive (%1)', Comment = '%1 = number of skills in the group, such as 3 skills';
        GroupPartlyActiveLbl: Label 'Partly active (%1 of %2 active)', Comment = '%1 = number of active skills, %2 = number of skills in the group, such as 3 skills';
}
