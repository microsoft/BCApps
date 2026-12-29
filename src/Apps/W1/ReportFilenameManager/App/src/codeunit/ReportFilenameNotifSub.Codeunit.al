// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Foundation.Reporting.FileNaming;

using Microsoft.RoleCenters;

codeunit 8147 "Report Filename Notif. Sub."
{
    Access = Internal;
    SingleInstance = true;
    InherentEntitlements = X;
    InherentPermissions = X;

    var
        // Retain the sender, including its sent flag, for this user's company session.
        ReportFilenameNotification: Codeunit "Report Filename Notification";

    internal procedure ResetForTesting()
    begin
        // AutoRollback does not restore SingleInstance variables between test runs.
        Clear(ReportFilenameNotification);
    end;

    [EventSubscriber(ObjectType::Codeunit, Codeunit::"Role Center Notification Mgt.", 'OnBeforeShowNotifications', '', false, false)]
    local procedure OnBeforeShowRoleCenterNotifications()
    begin
        ReportFilenameNotification.SendNotification();
    end;
}
