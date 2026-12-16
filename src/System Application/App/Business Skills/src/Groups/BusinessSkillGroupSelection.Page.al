// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

/// <summary>
/// Lets the user choose the groups that a skill belongs to. Lists the readable groups; the groups that the user cannot manage are
/// shown but cannot be changed.
/// </summary>
page 4170 "Business Skill Group Selection"
{
    PageType = StandardDialog;
    Caption = 'Select Skill Groups';
    SourceTable = "Bus. Skill Group List Buffer";
    SourceTableTemporary = true;
    SourceTableView = sorting("Code");
    InsertAllowed = false;
    DeleteAllowed = false;
    Extensible = false;
    ApplicationArea = All;
    InherentEntitlements = X;
    InherentPermissions = X;

    layout
    {
        area(Content)
        {
            repeater(Groups)
            {
                field(Selected; Rec.Selected)
                {
                    Editable = CanManage;
                }
                field("Code"; Rec.Code)
                {
                    Editable = false;
                }
                field(Name; Rec.Name)
                {
                    Editable = false;
                }
                field(Publisher; Rec.Publisher)
                {
                    Editable = false;
                    Visible = false;
                }
                field(Description; Rec.Description)
                {
                    Editable = false;
                }
            }
        }
    }

    trigger OnAfterGetCurrRecord()
    begin
        CanManage := SkillAccess.CanManageGroup(Rec.ID);
    end;

    /// <summary>Loads the readable groups and selects the groups that the skill belongs to.</summary>
    /// <param name="SkillId">The ID of the skill.</param>
    procedure SetSkill(SkillId: BigInteger)
    var
        SkillGroup: Record "Business Skill Group";
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillUI: Codeunit "Business Skill UI";
    begin
        Rec.Reset();
        Rec.DeleteAll();
        if SkillGroup.FindSet() then
            repeat
                if SkillAccess.CanReadGroup(SkillGroup.ID) then begin
                    Rec.Init();
                    Rec.ID := SkillGroup.ID;
                    Rec.Code := SkillGroup.Code;
                    Rec.Name := SkillGroup.Name;
                    Rec.Description := SkillGroup.Description;
                    Rec.Publisher := CopyStr(SkillUI.GetGroupPublisher(SkillGroup), 1, MaxStrLen(Rec.Publisher));
                    Rec.Selected := GroupImpl.HasSkill(SkillGroup.ID, SkillId);
                    Rec.Insert();
                end;
            until SkillGroup.Next() = 0;
        Rec.SetCurrentKey("Code");
        if Rec.FindFirst() then;
    end;

    /// <summary>Gets the groups that are selected on the page.</summary>
    /// <param name="GroupIds">The IDs of the selected groups.</param>
    procedure GetSelectedGroups(var GroupIds: List of [Integer])
    var
        TempGroup: Record "Bus. Skill Group List Buffer" temporary;
    begin
        Clear(GroupIds);
        TempGroup.Copy(Rec, true);
        TempGroup.Reset();
        TempGroup.SetRange(Selected, true);
        if TempGroup.FindSet() then
            repeat
                GroupIds.Add(TempGroup.ID);
            until TempGroup.Next() = 0;
    end;

    var
        SkillAccess: Codeunit "Business Skill Access";
        CanManage: Boolean;
}
