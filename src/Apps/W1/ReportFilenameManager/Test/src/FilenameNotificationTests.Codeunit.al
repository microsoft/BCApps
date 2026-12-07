// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace Microsoft.Test.Foundation.Reporting.FileNaming;

using Microsoft.Foundation.Reporting.FileNaming;
using Microsoft.RoleCenters;
using System.Environment.Configuration;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 149552 "Filename Notification Tests"
// [FEATURE] [Report Filename Manager] [Discovery Notifications]
{
    Subtype = Test;
    TestType = UnitTest;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;

    var
        Assert: Codeunit "Library Assert";
        NotificationCount: Integer;
        LastNotificationMessage: Text;
        ContactAdministratorMsg: Label 'Try file name patterns to give report files meaningful names. Ask your administrator to review Report Filename Setup and turn them on for this company.';
        DiscoveryMsg: Label 'Try file name patterns to give report files meaningful names. Open Report Filename Setup to review the settings and turn them on for this company.';
        SetupPermissionMsg: Label 'You do not have permission to change Report Filename Setup. Ask your administrator to review the settings and turn on file name patterns for this company.';

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('RoleCenterNotificationHandler,DiscoveryRecallHandler,SetupHandler')]
    procedure RoleCenterEntryPointRetainsTheSessionSender()
    var
        ReportFilenameSetup: Record "Report Filename Setup";
        MyNotifications: Record "My Notifications";
        FilenameNotification: Codeunit "Report Filename Notification";
        FilenameNotifSub: Codeunit "Report Filename Notif. Sub.";
        DiscoveryNotification: Notification;
    begin
        // [SCENARIO] Role Center discovery respects eligibility and sends only once while its subscriber retains the sender.
        // [GIVEN] A disabled company and a reset subscriber; the test does not create another session.
        Initialize();
        NotificationCount := 0;

        ReportFilenameSetup.Get();
        ReportFilenameSetup.Enabled := true;
        ReportFilenameSetup.Modify();
        // [WHEN] The real Role Center entry point is called for an enabled company.
        ShowRoleCenterNotifications();
        // [THEN] Discovery is excluded.
        Assert.AreEqual(0, NotificationCount, 'The real Role Center entry point must exclude enabled companies.');

        ReportFilenameSetup.Enabled := false;
        ReportFilenameSetup.Modify();
        MyNotifications.InsertDefault(FilenameNotification.GetNotificationId(), '', '', false);
        // [WHEN] The company is disabled but the user opted out.
        ShowRoleCenterNotifications();
        // [THEN] Discovery remains excluded.
        Assert.AreEqual(0, NotificationCount, 'The real Role Center entry point must respect persistent opt-out.');

        Assert.IsTrue(MyNotifications.SetStatus(FilenameNotification.GetNotificationId(), true), 'The discovery preference must exist.');
        // [WHEN] The preference is restored and the Role Center is revisited.
        ShowRoleCenterNotifications();
        // [THEN] The actual subscriber sends discovery once and retains its sender.
        Assert.AreEqual(1, NotificationCount, 'Restoring the preference must allow discovery through the actual subscriber.');
        ShowRoleCenterNotifications();
        Assert.AreEqual(1, NotificationCount, 'Repeated entry must reuse the subscriber-held sender, not send from a new instance.');

        FilenameNotification.OpenSetup(DiscoveryNotification);
        // [WHEN] Setup is closed and the Role Center is visited again.
        ShowRoleCenterNotifications();
        // [THEN] Discovery is not resent and existing company settings remain unchanged.
        Assert.AreEqual(1, NotificationCount, 'Returning to the Role Center after setup must not resend discovery.');
        ReportFilenameSetup.Get();
        Assert.IsFalse(ReportFilenameSetup.Enabled, 'Role Center discovery and setup navigation must not enable patterns.');
        Assert.AreEqual(137, ReportFilenameSetup."Max. File Name Length", 'Role Center discovery must preserve existing settings.');
        FilenameNotifSub.ResetForTesting();
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure AudienceUsesLayoutEditingNotFilenameSetupPermissions()
    var
        FilenameNotification: Codeunit "Report Filename Notification";
        PermissionsMock: Codeunit "Permissions Mock";
        FilenameManagerEligible: Boolean;
        LayoutEditorEligible: Boolean;
        IndirectEditorEligible: Boolean;
        ReadOnlyEligible: Boolean;
        NoPageAccessEligible: Boolean;
        LayoutEditorCanOpenSetup: Boolean;
    begin
        // [SCENARIO] Only users with layout page access and direct or indirect layout modification qualify.
        // [GIVEN] A disabled company without a notification opt-out.
        Initialize();

        // [WHEN] Eligibility is evaluated under setup-only, editing, read-only, and missing-page permission combinations.
        PermissionsMock.Set('Report Filename Mgr.');
        FilenameManagerEligible := FilenameNotification.IsEligible();

        PermissionsMock.Set('Reporting - Edit');
        LayoutEditorEligible := FilenameNotification.IsEligible();
        LayoutEditorCanOpenSetup := FilenameNotification.CanOpenSetup();

        PermissionsMock.Set('Filename Layout Edit');
        IndirectEditorEligible := FilenameNotification.IsEligible();

        PermissionsMock.Set('Filename Layout Read');
        ReadOnlyEligible := FilenameNotification.IsEligible();

        PermissionsMock.SetExactPermissionSet('Reporting - Edit');
        NoPageAccessEligible := FilenameNotification.IsEligible();

        PermissionsMock.Set('SUPER');
        // [THEN] Layout editing qualifies independently of filename setup rights; read-only and missing-page access do not.
        Assert.IsFalse(FilenameManagerEligible, 'Filename setup permission alone must not qualify a user.');
        Assert.IsTrue(LayoutEditorEligible, 'A layout editor without filename setup rights must qualify.');
        Assert.IsFalse(LayoutEditorCanOpenSetup, 'Layout editing must not grant filename setup rights.');
        Assert.IsTrue(IndirectEditorEligible, 'Indirect layout modification through the standard layout page must qualify.');
        Assert.IsFalse(ReadOnlyEligible, 'Being able to view layouts must not qualify a user.');
        Assert.IsFalse(NoPageAccessEligible, 'Layout data permission without layout page access must not qualify.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure EnabledCompaniesAndDisabledPreferencesAreExcluded()
    var
        ReportFilenameSetup: Record "Report Filename Setup";
        MyNotifications: Record "My Notifications";
        FilenameNotification: Codeunit "Report Filename Notification";
        MyNotificationsPage: Page "My Notifications";
    begin
        // [SCENARIO] Enabled companies are excluded and a saved discovery preference remains reversible.
        // [GIVEN] An eligible user in a disabled company.
        Initialize();
        Assert.IsTrue(FilenameNotification.IsEligible(), 'An existing disabled company must be eligible.');

        ReportFilenameSetup.Get();
        ReportFilenameSetup.Enabled := true;
        ReportFilenameSetup.Modify();
        // [WHEN] The company enables filename patterns.
        // [THEN] The user is no longer eligible.
        Assert.IsFalse(FilenameNotification.IsEligible(), 'An enabled company must not be prompted.');

        ReportFilenameSetup.Enabled := false;
        ReportFilenameSetup.Modify();
        MyNotifications.InsertDefault(FilenameNotification.GetNotificationId(), '', '', false);
        // [WHEN] Defaults are registered after a saved opt-out.
        MyNotificationsPage.InitializeNotificationsWithDefaultState();
        // [THEN] Registration preserves the opt-out.
        Assert.IsFalse(FilenameNotification.IsEligible(), 'Default registration must preserve an opt-out.');

        Assert.IsTrue(MyNotifications.SetStatus(FilenameNotification.GetNotificationId(), true), 'The preference must exist.');
        // [WHEN] The user restores the preference.
        // [THEN] Discovery becomes eligible again.
        Assert.IsTrue(FilenameNotification.IsEligible(), 'My Notifications must allow opting back in.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('DiscoveryNotificationHandler,DiscoveryRecallHandler,SetupHandler')]
    procedure DiscoveryIsSentOnceAndSetupDoesNotEnableOrReseed()
    var
        ReportFilenameSetup: Record "Report Filename Setup";
        Pattern: Record "Report Filename Pattern";
        FilenameNotification: Codeunit "Report Filename Notification";
        PermissionsMock: Codeunit "Permissions Mock";
        DiscoveryNotification: Notification;
        PatternCount: Integer;
        PatternEntryNo: Integer;
        Sent: Boolean;
    begin
        // [SCENARIO] An administrator-directed invitation and subsequent setup navigation preserve custom settings and patterns.
        // [GIVEN] A layout editor without setup rights and an existing disabled custom pattern.
        Initialize();
        Pattern.Init();
        Pattern."File Name Pattern" := 'Keep my custom filename';
        Pattern.Enabled := false;
        Pattern.Insert(true);
        PatternEntryNo := Pattern."Entry No.";
        PatternCount := Pattern.Count();
        NotificationCount := 0;

        PermissionsMock.Set('Reporting - Edit');
        // [WHEN] Discovery is requested repeatedly, then setup is opened after acquiring setup rights.
        Sent := FilenameNotification.SendNotification();
        Assert.IsTrue(Sent, 'The first eligible Role Center visit must send the notification.');
        Assert.IsFalse(FilenameNotification.SendNotification(), 'Reopening the Role Center must not send it again, including after closing it with X.');
        PermissionsMock.Set('SUPER');
        FilenameNotification.OpenSetup(DiscoveryNotification);
        // [THEN] Only one administrator-directed invitation is sent; navigation does not enable or reseed anything.
        Assert.IsFalse(FilenameNotification.SendNotification(), 'Returning from setup while still disabled must not send it again.');
        Assert.AreEqual(1, NotificationCount, 'Only one discovery notification may be sent in this company session.');
        Assert.AreEqual(ContactAdministratorMsg, LastNotificationMessage, 'Layout editors without setup rights must be directed to an administrator.');

        ReportFilenameSetup.Get();
        Assert.IsFalse(ReportFilenameSetup.Enabled, 'Discovery and navigation must not enable the feature.');
        Assert.AreEqual(137, ReportFilenameSetup."Max. File Name Length", 'Existing settings must be preserved.');
        Assert.AreEqual(PatternCount, Pattern.Count(), 'Discovery and navigation must not seed patterns.');
        Pattern.Get(PatternEntryNo);
        Assert.AreEqual('Keep my custom filename', Pattern."File Name Pattern", 'Discovery must preserve a custom pattern.');
        Assert.IsFalse(Pattern.Enabled, 'Discovery must preserve a disabled pattern.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('DiscoveryNotificationHandler,DiscoveryRecallHandler,SetupHandler')]
    procedure SetupCapableLayoutEditorCanNavigateWithoutOptingIn()
    var
        MyNotifications: Record "My Notifications";
        FilenameNotification: Codeunit "Report Filename Notification";
        DiscoveryNotification: Notification;
    begin
        // [SCENARIO] Opening setup neither enables patterns nor permanently opts the user out of discovery.
        // [GIVEN] A setup-capable layout editor in a disabled company.
        Initialize();
        NotificationCount := 0;

        Assert.IsTrue(FilenameNotification.SendNotification(), 'An eligible setup-capable user must be notified.');
        Assert.AreEqual(DiscoveryMsg, LastNotificationMessage, 'The notification must explain how to open setup.');
        // [WHEN] The user follows the setup callback.
        FilenameNotification.OpenSetup(DiscoveryNotification);

        // [THEN] The preference remains enabled without another send from this controller.
        Assert.IsTrue(MyNotifications.IsEnabled(FilenameNotification.GetNotificationId()), 'Opening setup must not permanently opt out.');
        Assert.IsFalse(FilenameNotification.SendNotification(), 'Opening setup must not cause another notification in the same session.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('DiscoveryRecallHandler')]
    procedure DontShowAgainCreatesACompanyUserPreferenceOnly()
    var
        ReportFilenameSetup: Record "Report Filename Setup";
        MyNotifications: Record "My Notifications";
        FilenameNotification: Codeunit "Report Filename Notification";
        MyNotificationsPage: Page "My Notifications";
        DiscoveryNotification: Notification;
    begin
        // [SCENARIO] Opting out persists only the current user's discovery preference, not the company feature state.
        // [GIVEN] A disabled company without a stored discovery preference.
        Initialize();

        // [WHEN] The user chooses not to see discovery again and notification defaults are initialized.
        FilenameNotification.DisableNotification(DiscoveryNotification);
        MyNotificationsPage.InitializeNotificationsWithDefaultState();

        // [THEN] The preference remains disabled and the company settings are unchanged.
        MyNotifications.Get(UserId(), FilenameNotification.GetNotificationId());
        Assert.IsFalse(MyNotifications.Enabled, 'The current user must remain opted out after default registration.');
        Assert.IsFalse(FilenameNotification.IsEligible(), 'A user who opted out must not qualify.');
        ReportFilenameSetup.Get();
        Assert.IsFalse(ReportFilenameSetup.Enabled, 'Opting out must not change the company switch.');
        Assert.AreEqual(137, ReportFilenameSetup."Max. File Name Length", 'Opting out must not change company settings.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    [HandlerFunctions('SetupPermissionMessageHandler')]
    procedure SetupCallbackRechecksPermissionsWithoutElevation()
    var
        FilenameNotification: Codeunit "Report Filename Notification";
        PermissionsMock: Codeunit "Permissions Mock";
        DiscoveryNotification: Notification;
    begin
        // [SCENARIO] A stale setup action explains missing permissions instead of granting access.
        // [GIVEN] A layout editor without filename setup rights.
        Initialize();
        PermissionsMock.Set('Reporting - Edit');

        // [WHEN] The previously offered setup callback is invoked.
        // [THEN] The message handler verifies administrator guidance and no setup page is opened.
        FilenameNotification.OpenSetup(DiscoveryNotification);
    end;

    [SendNotificationHandler]
    procedure DiscoveryNotificationHandler(var SentNotification: Notification): Boolean
    var
        FilenameNotification: Codeunit "Report Filename Notification";
    begin
        Assert.AreEqual(FilenameNotification.GetNotificationId(), SentNotification.Id(), 'Discovery must have a stable ID.');
        Assert.AreEqual(NotificationScope::LocalScope, SentNotification.Scope(), 'Discovery must stay in the Role Center context.');
        LastNotificationMessage := SentNotification.Message();
        NotificationCount += 1;
        exit(true);
    end;

    [SendNotificationHandler]
    procedure RoleCenterNotificationHandler(var SentNotification: Notification): Boolean
    var
        FilenameNotification: Codeunit "Report Filename Notification";
    begin
        // Other first-party subscribers may also send their independent Role Center notifications.
        if SentNotification.Id() = FilenameNotification.GetNotificationId() then begin
            Assert.AreEqual(DiscoveryMsg, SentNotification.Message(), 'The real subscriber must offer setup to an authorized layout editor.');
            NotificationCount += 1;
        end;
        exit(true);
    end;

    [RecallNotificationHandler]
    procedure DiscoveryRecallHandler(var RecalledNotification: Notification): Boolean
    var
        FilenameNotification: Codeunit "Report Filename Notification";
    begin
        Assert.AreEqual(FilenameNotification.GetNotificationId(), RecalledNotification.Id(), 'The action must withdraw only the discovery notification.');
        exit(true);
    end;

    [ModalPageHandler]
    procedure SetupHandler(var Setup: TestPage "Report Filename Setup")
    begin
        Setup.Enabled.AssertEquals(false);
        Setup.OK().Invoke();
    end;

    [MessageHandler]
    procedure SetupPermissionMessageHandler(MessageText: Text[1024])
    begin
        Assert.AreEqual(SetupPermissionMsg, MessageText, 'A stale setup action must explain the missing permission.');
    end;

    [CommitBehavior(CommitBehavior::Ignore)]
    local procedure ShowRoleCenterNotifications()
    var
        RoleCenterNotificationMgt: Codeunit "Role Center Notification Mgt.";
    begin
        // Keep the entry point's explicit Commit inside AutoRollback. This does not test commit or session boundaries.
        RoleCenterNotificationMgt.ShowNotifications();
    end;

    local procedure Initialize()
    var
        ReportFilenameSetup: Record "Report Filename Setup";
        MyNotifications: Record "My Notifications";
        FilenameNotification: Codeunit "Report Filename Notification";
        FilenameNotifSub: Codeunit "Report Filename Notif. Sub.";
        FilenameProofGuard: Codeunit "Filename Proof Guard";
    begin
        FilenameProofGuard.AssertSafeEnvironment();
        FilenameNotifSub.ResetForTesting();
        if not ReportFilenameSetup.Get() then begin
            ReportFilenameSetup.Init();
            ReportFilenameSetup.Insert();
        end;
        ReportFilenameSetup.Enabled := false;
        ReportFilenameSetup."Max. File Name Length" := 137;
        ReportFilenameSetup.Modify();
        if MyNotifications.Get(UserId(), FilenameNotification.GetNotificationId()) then
            MyNotifications.Delete();
    end;
}
