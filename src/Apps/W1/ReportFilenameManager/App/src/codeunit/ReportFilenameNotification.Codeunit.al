// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Reporting.FileNaming;

using Microsoft.Shared.Report;
using System.Environment.Configuration;
using System.Reflection;
using System.Security.AccessControl;
using System.Security.User;

codeunit 8146 "Report Filename Notification"
{
    Access = Internal;
    InherentEntitlements = X;
    InherentPermissions = X;
    Permissions = tabledata "Report Filename Setup" = r,
                  tabledata "My Notifications" = rim;

    var
        NotificationSent: Boolean;
        DiscoveryMsg: Label 'Try file name patterns to give report files meaningful names. Open Report Filename Setup to review the settings and turn them on for this company.';
        ContactAdministratorMsg: Label 'Try file name patterns to give report files meaningful names. Ask your administrator to review Report Filename Setup and turn them on for this company.';
        OpenSetupLbl: Label 'Open setup';
        DontShowAgainLbl: Label 'Don''t show again';
        NotificationNameLbl: Label 'Try report file name patterns';
        NotificationDescriptionLbl: Label 'Show a Role Center notification about report file name patterns when they are turned off in this company and you can edit report layouts.';
        SetupPermissionMsg: Label 'You do not have permission to change Report Filename Setup. Ask your administrator to review the settings and turn on file name patterns for this company.';

    internal procedure SendNotification(): Boolean
    var
        DiscoveryNotification: Notification;
    begin
        if NotificationSent then
            exit(false);
        if not IsEligible() then
            exit(false);

        DiscoveryNotification.Id(GetNotificationId());
        DiscoveryNotification.Scope(NotificationScope::LocalScope);
        if CanOpenSetup() then begin
            DiscoveryNotification.Message(DiscoveryMsg);
            DiscoveryNotification.AddAction(OpenSetupLbl, Codeunit::"Report Filename Notification", 'OpenSetup');
        end else
            DiscoveryNotification.Message(ContactAdministratorMsg);
        DiscoveryNotification.AddAction(DontShowAgainLbl, Codeunit::"Report Filename Notification", 'DisableNotification');
        DiscoveryNotification.Send();

        // No dismissal event is needed: even closing the banner must not cause another send in this company session.
        NotificationSent := true;
        exit(true);
    end;

    internal procedure IsEligible(): Boolean
    var
        MyNotifications: Record "My Notifications";
    begin
        if not GuiAllowed() then
            exit(false);
        if not CanEditLayouts() then
            exit(false);
        if IsFeatureEnabled() then
            exit(false);
        exit(MyNotifications.IsEnabled(GetNotificationId()));
    end;

    local procedure CanEditLayouts(): Boolean
    var
        TempPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
    begin
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::Page, Page::"Report Layouts");
        if TempPermission."Execute Permission" <> TempPermission."Execute Permission"::Yes then
            exit(false);

        // Report Layouts Impl. supports indirect writes. Checking the effective permission also includes customized sets.
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Tenant Report Layout");
        exit(TempPermission."Modify Permission" <> TempPermission."Modify Permission"::" ");
    end;

    // Layout editors need not have filename setup permissions. Only this read of the company switch is elevated.
    [InherentPermissions(PermissionObjectType::TableData, Database::"Report Filename Setup", 'r')]
    [InherentPermissions(PermissionObjectType::Table, Database::"Report Filename Setup", 'X')]
    local procedure IsFeatureEnabled(): Boolean
    var
        ReportFilenameSetup: Record "Report Filename Setup";
    begin
        if not ReportFilenameSetup.Get() then
            exit(false);
        exit(ReportFilenameSetup.Enabled);
    end;

    internal procedure CanOpenSetup(): Boolean
    var
        ReportFilenameSetup: Record "Report Filename Setup";
        TempPermission: Record "Expanded Permission" temporary;
        UserPermissions: Codeunit "User Permissions";
    begin
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::Page, Page::"Report Filename Setup");
        if TempPermission."Execute Permission" <> TempPermission."Execute Permission"::Yes then
            exit(false);
        TempPermission := UserPermissions.GetEffectivePermission(TempPermission."Object Type"::"Table Data", Database::"Report Filename Setup");
        if (TempPermission."Read Permission" <> TempPermission."Read Permission"::Yes) or
           (TempPermission."Modify Permission" <> TempPermission."Modify Permission"::Yes)
        then
            exit(false);

        // The setup page inserts a missing singleton, but does not grant indirect write permissions.
        if not ReportFilenameSetup.Get() then
            exit(TempPermission."Insert Permission" = TempPermission."Insert Permission"::Yes);
        exit(true);
    end;

    internal procedure OpenSetup(DiscoveryNotification: Notification)
    begin
        if not GuiAllowed() then
            exit;

        // Permissions may have changed since the notification was sent.
        if not CanOpenSetup() then begin
            Message(SetupPermissionMsg);
            exit;
        end;

        DiscoveryNotification.Id(GetNotificationId());
        DiscoveryNotification.Recall();
        Page.RunModal(Page::"Report Filename Setup");
    end;

    internal procedure DisableNotification(DiscoveryNotification: Notification)
    var
        MyNotifications: Record "My Notifications";
    begin
        if not GuiAllowed() then
            exit;

        // Only this user's fixed discovery preference is changed, never the company setup.
        if not MyNotifications.Disable(GetNotificationId()) then
            MyNotifications.InsertDefault(GetNotificationId(), NotificationNameLbl, NotificationDescriptionLbl, false);
        DiscoveryNotification.Id(GetNotificationId());
        DiscoveryNotification.Recall();
    end;

    [EventSubscriber(ObjectType::Page, Page::"My Notifications", 'OnInitializingNotificationWithDefaultState', '', false, false)]
    local procedure RegisterNotification()
    var
        MyNotifications: Record "My Notifications";
    begin
        MyNotifications.InsertDefault(GetNotificationId(), NotificationNameLbl, NotificationDescriptionLbl, true);
    end;

    internal procedure GetNotificationId(): Guid
    begin
        exit('e6a1403c-6e77-4aeb-bb45-7ad3c747e97d');
    end;
}
