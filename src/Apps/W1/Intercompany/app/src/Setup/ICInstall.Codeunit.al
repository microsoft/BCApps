// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Intercompany.Setup;

using Microsoft.Intercompany.Reports;
using System.Environment.Configuration;
using System.Reflection;

codeunit 8508 "IC Install"
{
    Access = Internal;
    Subtype = Install;
    Permissions = tabledata "Tenant Report Layout Selection" = rm;

    trigger OnInstallAppPerDatabase()
    begin
        MoveReportLayoutSelections();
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
