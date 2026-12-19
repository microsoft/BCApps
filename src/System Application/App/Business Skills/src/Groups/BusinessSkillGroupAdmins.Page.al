// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.AI.BusinessSkills;

using System.Security.AccessControl;
using System.Security.User;

/// <summary>
/// Lists the users that can administer the skills within a skill group. When a group has no administrators, every user with the
/// permission to manage business skills can manage it; when it has administrators, only the listed users can.
/// </summary>
page 4169 "Business Skill Group Admins"
{
    PageType = ListPart;
    Caption = 'Administration';
    SourceTable = "Business Skill Group Admin";
    DelayedInsert = true;
    Extensible = false;
    ApplicationArea = All;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata User = r;

    layout
    {
        area(Content)
        {
            repeater(Admins)
            {
                field(UserName; UserName)
                {
                    Caption = 'User Name';
                    ToolTip = 'Specifies a user that can administer the skills in the group. When the group has no administrators, every user with the permission to manage business skills can manage it.';
                    Editable = CanManage and IsNewLine;

                    trigger OnLookup(var Text: Text): Boolean
                    var
                        User: Record User;
                        UserSelection: Codeunit "User Selection";
                    begin
                        if not UserSelection.Open(User) then
                            exit(false);
                        if not User.FindFirst() then
                            exit(false);
                        Text := User."User Name";
                        exit(true);
                    end;

                    trigger OnValidate()
                    var
                        User: Record User;
                    begin
                        User.SetRange("User Name", UserName);
                        if not User.FindFirst() then
                            Error(UserNotFoundErr, UserName);
                        Rec."User Security ID" := User."User Security ID";
                    end;
                }
            }
        }
    }

    trigger OnOpenPage()
    begin
        if not HasGroupContext then
            ApplyGroupFilter(-1);
    end;

    trigger OnAfterGetRecord()
    begin
        Rec.CalcFields("User Name");
        UserName := Rec."User Name";
    end;

    trigger OnAfterGetCurrRecord()
    var
        GroupAdmin: Record "Business Skill Group Admin";
    begin
        IsNewLine := not GroupAdmin.Get(Rec."Group ID", Rec."User Security ID");
        if IsNullGuid(Rec."User Security ID") then
            Clear(UserName);
        CanManage := HasGroupContext and SkillAccess.CanManageGroup(GroupId);
    end;

    trigger OnNewRecord(BelowxRec: Boolean)
    begin
        Rec."Group ID" := GroupId;
        Clear(UserName);
        IsNewLine := true;
    end;

    trigger OnInsertRecord(BelowxRec: Boolean): Boolean
    begin
        VerifyCanManage();
        Rec."Group ID" := GroupId;
        if IsNullGuid(Rec."User Security ID") then
            Error(UserRequiredErr);
        if not GroupImpl.HasAdmins(GroupId) and (Rec."User Security ID" <> UserSecurityId()) then
            if not Confirm(NotInAdminsQst, false) then
                Error('');
        exit(true);
    end;

    trigger OnModifyRecord(): Boolean
    begin
        VerifyCanManage();
        exit(true);
    end;

    trigger OnDeleteRecord(): Boolean
    var
        GroupAdmin: Record "Business Skill Group Admin";
    begin
        VerifyCanManage();
        if Rec."User Security ID" = UserSecurityId() then begin
            GroupAdmin.SetRange("Group ID", Rec."Group ID");
            GroupAdmin.SetFilter("User Security ID", '<>%1', Rec."User Security ID");
            if not GroupAdmin.IsEmpty() then
                if not Confirm(RemoveSelfQst, false) then
                    Error('');
        end;
        exit(true);
    end;

    /// <summary>Shows the administrators of a group. The ID 0 is the General group.</summary>
    /// <param name="NewGroupId">The ID of the group, or 0 for General.</param>
    procedure SetGroup(NewGroupId: Integer)
    begin
        if HasGroupContext and (GroupId = NewGroupId) then
            exit;
        HasGroupContext := true;
        GroupId := NewGroupId;
        ApplyGroupFilter(GroupId);
        CanManage := SkillAccess.CanManageGroup(GroupId);
        CurrPage.Update(false);
    end;

    local procedure ApplyGroupFilter(FilterGroupId: Integer)
    begin
        Rec.FilterGroup(2);
        Rec.SetRange("Group ID", FilterGroupId);
        Rec.FilterGroup(0);
    end;

    local procedure VerifyCanManage()
    begin
        if not HasGroupContext or not SkillAccess.CanManageGroup(GroupId) then
            Error(ManageAdminsDeniedErr);
    end;

    var
        GroupImpl: Codeunit "Business Skill Group Impl.";
        SkillAccess: Codeunit "Business Skill Access";
        GroupId: Integer;
        HasGroupContext: Boolean;
        CanManage: Boolean;
        IsNewLine: Boolean;
        UserName: Code[50];
        UserNotFoundErr: Label 'The user %1 does not exist.', Comment = '%1 = user name';
        UserRequiredErr: Label 'Specify the user name of the administrator.';
        ManageAdminsDeniedErr: Label 'You do not have permission to change the administrators of this business skill group.';
        NotInAdminsQst: Label 'You are not in the list of administrators. When a group has administrators, only they can manage it, so you will no longer be able to manage this group. Do you want to continue?';
        RemoveSelfQst: Label 'You are removing yourself from the administrators of this group, so you will no longer be able to manage it. Do you want to continue?';
}
