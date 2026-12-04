// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Intercompany.Setup;

using Microsoft.Foundation.Company;
using Microsoft.Intercompany.Reports;
using Microsoft.Upgrade;
using System.Azure.Identity;
using System.Environment.Configuration;
using System.Reflection;
using System.Security.AccessControl;

codeunit 8508 "IC Install"
{
    Access = Internal;
    Subtype = Install;
    Permissions = tabledata "Access Control" = rmd,
                  tabledata "Tenant Permission Set Rel." = rmd,
                  tabledata "Tenant Report Layout Selection" = rm;

    trigger OnInstallAppPerDatabase()
    begin
        MoveReportLayoutSelections();
        MovePermissionSetAssignments();
    end;

    trigger OnInstallAppPerCompany()
    var
        ICCompanyInitialize: Codeunit "IC Company Initialize";
        ICUpgradeBaseApp: Codeunit "IC Upgrade - BaseApp";
    begin
        ICCompanyInitialize.Initialize();
        ICUpgradeBaseApp.UpgradePerCompany();
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Company-Initialize", 'OnCompanyInitialize', '', false, false)]
    local procedure OnCompanyInitialize()
    var
        ICCompanyInitialize: Codeunit "IC Company Initialize";
    begin
        ICCompanyInitialize.Initialize();
    end;

    internal procedure MovePermissionSetAssignments()
    var
        AppInfo: ModuleInfo;
        PermissionSetIds: List of [Code[20]];
        PermissionSetId: Code[20];
        BaseApplicationId: Guid;
    begin
        BaseApplicationId := '437dbf0e-84ff-417a-965d-ed2bb9650972';
        NavApp.GetCurrentModuleInfo(AppInfo);
        PermissionSetIds.Add('D365 IC, EDIT');
        PermissionSetIds.Add('D365 IC, SETUP');
        PermissionSetIds.Add('D365 IC, VIEW');
        PermissionSetIds.Add('D365 IC Partner Edit');
        PermissionSetIds.Add('Intercompany - Edit');

        foreach PermissionSetId in PermissionSetIds do begin
            MoveAccessControl(PermissionSetId, BaseApplicationId, AppInfo.Id);
            MovePermissionSetRelations(PermissionSetId, BaseApplicationId, AppInfo.Id);
        end;
        MovePlanPermissionSets(PermissionSetIds, BaseApplicationId, AppInfo.Id);
    end;

    local procedure MoveAccessControl(PermissionSetId: Code[20]; OldAppId: Guid; NewAppId: Guid)
    var
        AccessControl: Record "Access Control";
        CurrentAccessControl: Record "Access Control";
        NewAccessControl: Record "Access Control";
    begin
        AccessControl.SetRange("Role ID", PermissionSetId);
        AccessControl.SetRange("App ID", OldAppId);
        AccessControl.SetRange(Scope, AccessControl.Scope::System);
        if AccessControl.FindSet(true) then
            repeat
                CurrentAccessControl.Get(AccessControl.RecordId());
                if NewAccessControl.Get(AccessControl."User Security ID", AccessControl."Role ID", AccessControl."Company Name", AccessControl.Scope, NewAppId) then
                    CurrentAccessControl.Delete()
                else
                    CurrentAccessControl.Rename(AccessControl."User Security ID", AccessControl."Role ID", AccessControl."Company Name", AccessControl.Scope, NewAppId);
            until AccessControl.Next() = 0;
    end;

    local procedure MovePermissionSetRelations(PermissionSetId: Code[20]; OldAppId: Guid; NewAppId: Guid)
    var
        TenantPermissionSetRel: Record "Tenant Permission Set Rel.";
        CurrentTenantPermissionSetRel: Record "Tenant Permission Set Rel.";
        NewTenantPermissionSetRel: Record "Tenant Permission Set Rel.";
    begin
        TenantPermissionSetRel.SetRange("Related Role ID", PermissionSetId);
        TenantPermissionSetRel.SetRange("Related App ID", OldAppId);
        TenantPermissionSetRel.SetRange("Related Scope", TenantPermissionSetRel."Related Scope"::System);
        if TenantPermissionSetRel.FindSet(true) then
            repeat
                CurrentTenantPermissionSetRel.Get(TenantPermissionSetRel.RecordId());
                if NewTenantPermissionSetRel.Get(TenantPermissionSetRel."App ID", TenantPermissionSetRel."Role ID", NewAppId, TenantPermissionSetRel."Related Role ID") then begin
                    // A duplicate include must not override an existing or migrated exclusion.
                    if TenantPermissionSetRel.Type = TenantPermissionSetRel.Type::Exclude then begin
                        NewTenantPermissionSetRel.Type := TenantPermissionSetRel.Type;
                        NewTenantPermissionSetRel.Modify();
                    end;
                    CurrentTenantPermissionSetRel.Delete();
                end else
                    CurrentTenantPermissionSetRel.Rename(TenantPermissionSetRel."App ID", TenantPermissionSetRel."Role ID", NewAppId, TenantPermissionSetRel."Related Role ID");
            until TenantPermissionSetRel.Next() = 0;
    end;

    local procedure MovePlanPermissionSets(PermissionSetIds: List of [Code[20]]; OldAppId: Guid; NewAppId: Guid)
    var
        PermissionSetInPlanBuffer: Record "Permission Set In Plan Buffer";
        PlanConfiguration: Codeunit "Plan Configuration";
        PermissionSetId: Code[20];
    begin
        PlanConfiguration.GetCustomPermissions(PermissionSetInPlanBuffer);
        PermissionSetInPlanBuffer.SetRange("App ID", OldAppId);
        PermissionSetInPlanBuffer.SetRange(Scope, PermissionSetInPlanBuffer.Scope::System);
        foreach PermissionSetId in PermissionSetIds do begin
            PermissionSetInPlanBuffer.SetRange("Role ID", PermissionSetId);
            if PermissionSetInPlanBuffer.FindSet() then
                repeat
                    PlanConfiguration.AddCustomPermissionSetToPlan(
                        PermissionSetInPlanBuffer."Plan ID", PermissionSetInPlanBuffer."Role ID", NewAppId,
                        PermissionSetInPlanBuffer.Scope, PermissionSetInPlanBuffer."Company Name");
                    PlanConfiguration.RemoveCustomPermissionSetFromPlan(
                        PermissionSetInPlanBuffer."Plan ID", PermissionSetInPlanBuffer."Role ID", OldAppId,
                        PermissionSetInPlanBuffer.Scope, PermissionSetInPlanBuffer."Company Name");
                until PermissionSetInPlanBuffer.Next() = 0;
        end;
    end;

    internal procedure MoveReportLayoutSelections()
    var
        TenantReportLayoutSelection: Record "Tenant Report Layout Selection";
        ReportMetadata: Record "Report Metadata";
        AppInfo: ModuleInfo;
        BaseApplicationId: Guid;
    begin
        BaseApplicationId := '437dbf0e-84ff-417a-965d-ed2bb9650972';
        NavApp.GetCurrentModuleInfo(AppInfo);
        ReportMetadata.Get(Report::"IC Transactions");

        // Customer-created layouts use an empty App ID; only move Base Application's built-in selection.
        TenantReportLayoutSelection.SetRange("Report ID", Report::"IC Transactions");
        TenantReportLayoutSelection.SetRange("App ID", BaseApplicationId);
        if TenantReportLayoutSelection.FindSet(true) then
            repeat
                TenantReportLayoutSelection."App ID" := AppInfo.Id;
                TenantReportLayoutSelection."Layout Name" := ReportMetadata.DefaultLayoutName;
                TenantReportLayoutSelection.Modify(true);
            until TenantReportLayoutSelection.Next() = 0;
    end;
}
