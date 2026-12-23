// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.AI;

using System.Azure.Identity;
using System.Environment;
using System.Reflection;
using System.Security.AccessControl;
using System.Security.User;

/// <summary>
/// Provides the user information shown in the overview of user access to Copilot.
/// </summary>
codeunit 7792 "Copilot Chat User Access"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata User = r,
                  tabledata Company = r,
                  tabledata AllObjWithCaption = r,
                  tabledata "Aggregate Permission Set" = r,
                  tabledata "Expanded Permission" = r;

    var
        TempChatPermissionSet: Record "Aggregate Permission Set" temporary;
        ChatPermissionSetsLoaded: Boolean;

    /// <summary>
    /// Loads all users that can sign in to the environment, excluding external users and Windows groups.
    /// </summary>
    procedure LoadUsers(var TempUser: Record User temporary)
    var
        User: Record User;
        UserSelection: Codeunit "User Selection";
    begin
        TempUser.Reset();
        TempUser.DeleteAll();
        UserSelection.HideExternalUsers(User);
        User.SetFilter("License Type", '<>%1', User."License Type"::"Windows Group");
        if User.FindSet() then
            repeat
                TempUser := User;
                TempUser.Insert();
            until User.Next() = 0;
    end;

    /// <summary>
    /// Checks whether the user has a Business Central license that is eligible for Copilot. Team Member and Device licenses are not eligible.
    /// </summary>
    procedure HasEligibleBusinessCentralLicense(User: Record User): Boolean
    var
        AzureADPlan: Codeunit "Azure AD Plan";
        PlanIds: Codeunit "Plan Ids";
    begin
        if User."License Type" = User."License Type"::"Device Only User" then
            exit(false);

        exit(not (
            AzureADPlan.IsPlanAssignedToUser(PlanIds.GetTeamMemberPlanId(), User."User Security ID") or
            AzureADPlan.IsPlanAssignedToUser(PlanIds.GetTeamMemberISVPlanId(), User."User Security ID") or
            AzureADPlan.IsPlanAssignedToUser(PlanIds.GetDevicePlanId(), User."User Security ID") or
            AzureADPlan.IsPlanAssignedToUser(PlanIds.GetDeviceISVPlanId(), User."User Security ID")));
    end;

    /// <summary>
    /// Checks whether the user is assigned a permission set that grants the Allow Copilot Chat system permission, in any company.
    /// </summary>
    procedure HasCopilotChatPermission(UserSecurityId: Guid): Boolean
    var
        Company: Record Company;
        UserPermissions: Codeunit "User Permissions";
    begin
        if IsNullGuid(UserSecurityId) then
            exit(false);
        if UserPermissions.IsSuper(UserSecurityId) then
            exit(true);

        LoadChatPermissionSets();
        if not TempChatPermissionSet.FindSet() then
            exit(false);

        repeat
            // A blank company checks the assignments that apply to all companies. Security group assignments are included.
            if UserPermissions.HasUserPermissionSetAssigned(UserSecurityId, '', TempChatPermissionSet."Role ID", TempChatPermissionSet.Scope, TempChatPermissionSet."App ID") then
                exit(true);
            if Company.FindSet() then
                repeat
                    if UserPermissions.HasUserPermissionSetAssigned(UserSecurityId, Company.Name, TempChatPermissionSet."Role ID", TempChatPermissionSet.Scope, TempChatPermissionSet."App ID") then
                        exit(true);
                until Company.Next() = 0;
        until TempChatPermissionSet.Next() = 0;

        exit(false);
    end;

    local procedure LoadChatPermissionSets()
    var
        AllObjWithCaption: Record AllObjWithCaption;
        AggregatePermissionSet: Record "Aggregate Permission Set";
        ExpandedPermission: Record "Expanded Permission";
        AllowCopilotChatObjectId: Integer;
    begin
        if ChatPermissionSetsLoaded then
            exit;
        ChatPermissionSetsLoaded := true;

        // The Allow Copilot Chat system permission.
        AllowCopilotChatObjectId := 9690;
        AllObjWithCaption.SetRange("Object Type", AllObjWithCaption."Object Type"::System);
        AllObjWithCaption.SetRange("Object ID", AllowCopilotChatObjectId);
        if AllObjWithCaption.IsEmpty() then
            exit;

        // Object ID 0 is the wildcard that grants all system objects.
        ExpandedPermission.SetRange("Object Type", ExpandedPermission."Object Type"::System);
        ExpandedPermission.SetFilter("Object ID", '%1|%2', 0, AllowCopilotChatObjectId);
        ExpandedPermission.SetRange("Execute Permission", ExpandedPermission."Execute Permission"::Yes);
        if AggregatePermissionSet.FindSet() then
            repeat
                ExpandedPermission.SetRange(Scope, AggregatePermissionSet.Scope);
                ExpandedPermission.SetRange("App ID", AggregatePermissionSet."App ID");
                ExpandedPermission.SetRange("Role ID", AggregatePermissionSet."Role ID");
                if not ExpandedPermission.IsEmpty() then begin
                    TempChatPermissionSet := AggregatePermissionSet;
                    TempChatPermissionSet.Insert();
                end;
            until AggregatePermissionSet.Next() = 0;
    end;
}
