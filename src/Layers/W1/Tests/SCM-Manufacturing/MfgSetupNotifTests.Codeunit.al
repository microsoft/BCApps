#if not CLEAN29
// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Manufacturing.Test;

using System.DataAdministration;
using System.TestLibraries.Environment;

// [FEATURE] [Manufacturing] [Subcontracting] Install Subcontracting app notification
codeunit 137438 "Mfg. Setup Notif. Tests"
{
    Subtype = Test;
    TestPermissions = Restrictive;

    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        LibraryLowerPermissions: Codeunit "Library - Lower Permissions";
        LibraryTestInitialize: Codeunit "Library - Test Initialize";
        InstallSubcontractingAppNotificationIdTok: Label 'a3f6c1e4-9b2d-4f0a-8c5e-6d7b1f2a3c4d', Locked = true;
        ExtensionManagementAdminTok: Label 'Exten. Mgt. - Admin', Locked = true;
        IsInitialized: Boolean;

    [Test]
    procedure InstallSubcontractingAppCheckDoesNotRequireExtensionPermissions()
    var
        ManufacturingSetupNotif: Codeunit "Manufacturing Setup Notif.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 660107] Opening the obsolete Subcontracting Worksheet doesn't require permissions to manage extensions.
        Initialize();

        // [GIVEN] SaaS environment.
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [GIVEN] The user turned off the "Install the Subcontracting app" notification.
        DisableInstallSubcontractingAppNotification();

        // [GIVEN] The user has basic permissions, without permissions to manage extensions.
        LibraryLowerPermissions.SetO365Basic();

        // [WHEN] The Subcontracting Worksheet checks whether to show the notification.
        ManufacturingSetupNotif.ShowInstallSubcontractingAppNotification();

        // [THEN] No permission error is raised.
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    procedure InstallSubcontractingAppCheckForExtensionManager()
    var
        ManufacturingSetupNotif: Codeunit "Manufacturing Setup Notif.";
    begin
        // [FEATURE] [AI test 1.0]
        // [SCENARIO 660107] A user who manages extensions can still open the obsolete Subcontracting Worksheet.
        Initialize();

        // [GIVEN] SaaS environment.
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [GIVEN] The user turned off the "Install the Subcontracting app" notification.
        DisableInstallSubcontractingAppNotification();

        // [GIVEN] The user has permissions to manage extensions.
        LibraryLowerPermissions.SetO365Basic();
        LibraryLowerPermissions.AddPermissionSet(ExtensionManagementAdminTok);

        // [WHEN] The Subcontracting Worksheet checks whether to show the notification.
        ManufacturingSetupNotif.ShowInstallSubcontractingAppNotification();

        // [THEN] No error is raised.
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    local procedure Initialize()
    begin
        LibraryTestInitialize.OnTestInitialize(Codeunit::"Mfg. Setup Notif. Tests");
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        if IsInitialized then
            exit;

        LibraryTestInitialize.OnBeforeTestSuiteInitialize(Codeunit::"Mfg. Setup Notif. Tests");
        IsInitialized := true;
        LibraryTestInitialize.OnAfterTestSuiteInitialize(Codeunit::"Mfg. Setup Notif. Tests");
    end;

    local procedure DisableInstallSubcontractingAppNotification()
    var
        ManufacturingSetupNotif: Codeunit "Manufacturing Setup Notif.";
        Notification: Notification;
    begin
        Notification.Id := InstallSubcontractingAppNotificationIdTok;
        ManufacturingSetupNotif.DisableInstallSubcontractingAppNotification(Notification);
    end;
}
#endif
