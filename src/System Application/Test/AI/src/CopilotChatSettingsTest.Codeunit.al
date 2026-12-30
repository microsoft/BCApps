// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------
namespace System.Test.AI;

using System.AI;
using System.Privacy;
using System.Security.AccessControl;
using System.TestLibraries.AI;
using System.TestLibraries.Environment;
using System.TestLibraries.Utilities;

codeunit 132694 "Copilot Chat Settings Test"
{
    // [FEATURE] [Copilot Chat Settings]
    Subtype = Test;
    TestPermissions = Disabled;

    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        LibraryAssert: Codeunit "Library Assert";
        TestUserSecurityId: Guid;
        TestUserNameTxt: Label 'COPILOTCHATSETTINGSTEST', Locked = true;
        OtherUserNameTxt: Label 'COPILOTCHATSETTINGSTEST2', Locked = true;
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;
        PreviewNotificationTxt: Label 'One or more settings affect preview features.', Locked = true;
        InactiveNotificationTxt: Label 'Copilot can''t work with this environment until an administrator activates Microsoft Copilot and agrees to its privacy notice on the Copilot & agent capabilities page.', Locked = true;
        DisabledNotificationTxt: Label 'Copilot can''t work with this environment because the Microsoft Copilot settings are turned off on the server. Contact your administrator.', Locked = true;
        NotificationMessages: List of [Text];

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure OpeningSettingsCreatesProductDefaults()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
        Edit: Boolean;
        BusinessSkills: Boolean;
        DeleteRecords: Enum "Copilot Delete Rec. Behavior";
    begin
        // [SCENARIO] Opening the settings page stores the product defaults when no settings are stored.
        // [GIVEN] An environment without settings.
        Initialize();

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenView();
        CopilotChatSettings.Close();

        // [THEN] Edit and Business skills are On, and Copilot always pauses and asks before deleting records.
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(Edit, BusinessSkills, DeleteRecords), 'Environment settings should be created');
        LibraryAssert.IsTrue(Edit and BusinessSkills, 'Edit and Business skills should be On by default');
        LibraryAssert.AreEqual(Enum::"Copilot Delete Rec. Behavior"::"Always Ask", DeleteRecords, 'Delete records should always pause and ask by default');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure OpeningSettingsDoesNotOverwriteExistingSettings()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
        Edit: Boolean;
        BusinessSkills: Boolean;
        DeleteRecords: Enum "Copilot Delete Rec. Behavior";
    begin
        // [SCENARIO] Opening the settings page preserves the stored environment and user settings.
        // [GIVEN] Changed environment settings and settings for a user.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, false);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(Enum::"Copilot Delete Rec. Behavior"::Blocked);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, false, Enum::"Copilot Delete Rec. Behavior"::"Proceed Without Asking");

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenView();

        // [THEN] The page shows the stored environment settings.
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.EditAndAct.Value(), 'Unexpected Edit setting');
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.UseBusinessSkills.Value(), 'Unexpected Business skills setting');
        LibraryAssert.AreEqual(Format(Enum::"Copilot Delete Rec. Behavior"::Blocked), CopilotChatSettings.DeleteRecordBehavior.Value(), 'Unexpected Delete records setting');
        CopilotChatSettings.Close();

        // [THEN] Nothing is changed.
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(Edit, BusinessSkills, DeleteRecords), 'Environment settings should still exist');
        LibraryAssert.IsFalse(Edit or BusinessSkills, 'Environment settings should not be changed');
        LibraryAssert.AreEqual(Enum::"Copilot Delete Rec. Behavior"::Blocked, DeleteRecords, 'Environment Delete records should not be changed');
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, Edit, BusinessSkills, DeleteRecords), 'User settings should still exist');
        LibraryAssert.IsTrue(Edit, 'User Edit changed');
        LibraryAssert.IsFalse(BusinessSkills, 'User Business skills changed');
        LibraryAssert.AreEqual(Enum::"Copilot Delete Rec. Behavior"::"Proceed Without Asking", DeleteRecords, 'User Delete records changed');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsCanBeOpenedOutsideOnline()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] The settings page can be viewed outside online and displays the preview notification.
        // [GIVEN] Copilot is active in an environment outside online.
        Initialize();

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenView();

        // [THEN] Read is on and can't be changed, because it follows whether Microsoft Copilot is activated.
        LibraryAssert.AreEqual(Format(true), CopilotChatSettings.Read.Value(), 'Read should be on while Copilot is active');
        LibraryAssert.IsFalse(CopilotChatSettings.Read.Editable(), 'Read should not be editable');
        CopilotChatSettings.Close();

        // [THEN] The page displays exactly one preview notification.
        LibraryAssert.AreEqual(1, NotificationMessages.Count(), 'Expected one preview notification');
        LibraryAssert.AreEqual(PreviewNotificationTxt, NotificationMessages.Get(1), 'Unexpected settings notification');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure InactiveCopilotShowsExplanation()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] The settings page explains why Copilot is unavailable.
        // [GIVEN] Copilot is inactive.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Inactive);

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenView();

        // [THEN] Read is off.
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.Read.Value(), 'Read should be off while Copilot is inactive');
        CopilotChatSettings.Close();

        // [THEN] The preview notice and the inactive explanation are both displayed.
        LibraryAssert.AreEqual(2, NotificationMessages.Count(), 'Expected preview and inactive notifications');
        LibraryAssert.AreEqual(PreviewNotificationTxt, NotificationMessages.Get(1), 'Unexpected preview notification');
        LibraryAssert.AreEqual(InactiveNotificationTxt, NotificationMessages.Get(2), 'Expected the inactive Copilot explanation');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsCanBeChangedOutsideOnline()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
        Edit: Boolean;
        BusinessSkills: Boolean;
        DeleteRecords: Enum "Copilot Delete Rec. Behavior";
    begin
        // [SCENARIO] An administrator can change the settings for the environment and for a user outside online when Copilot is active.
        // [GIVEN] Copilot is active in an environment outside online, and no settings are stored.
        Initialize();

        // [WHEN] The administrator turns off Edit for the environment and adds settings for a user with Business skills turned off.
        CopilotChatSettings.OpenEdit();
        LibraryAssert.IsTrue(CopilotChatSettings.EditAndAct.Editable(), 'Settings should be editable outside online');
        CopilotChatSettings.EditAndAct.SetValue(false);
        CopilotChatSettings.UserSettings.New();
        CopilotChatSettings.UserSettings."User Name".SetValue(TestUserNameTxt);
        CopilotChatSettings.UserSettings.UseBusinessSkills.SetValue(false);
        CopilotChatSettings.Close();

        // [THEN] The environment settings are saved.
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(Edit, BusinessSkills, DeleteRecords), 'Environment settings should exist');
        LibraryAssert.IsFalse(Edit, 'The environment setting should be saved outside online');

        // [THEN] The user settings are saved, starting from the environment settings.
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, Edit, BusinessSkills, DeleteRecords), 'User settings should be saved outside online');
        LibraryAssert.IsFalse(Edit, 'User Edit should start with the environment setting');
        LibraryAssert.IsFalse(BusinessSkills, 'User Business skills should be saved');
        LibraryAssert.AreEqual(Enum::"Copilot Delete Rec. Behavior"::"Always Ask", DeleteRecords, 'User Delete records should start with the environment setting');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsNavigationVisibleOutsideOnline()
    var
        CopilotAICapabilities: TestPage "Copilot AI Capabilities";
    begin
        // [SCENARIO] An administrator can find the settings action outside online.
        // [GIVEN] Copilot is active in an environment outside online.
        Initialize();

        // [WHEN] The administrator opens the Copilot & AI capabilities page.
        CopilotAICapabilities.OpenView();

        // [THEN] The Microsoft Copilot settings action is visible.
        LibraryAssert.IsTrue(CopilotAICapabilities.CopilotChatSettings.Visible(), 'The settings action should be visible outside online');
        CopilotAICapabilities.Close();
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsCannotBeChangedWhenCopilotInactive()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] The global Copilot switch still protects the settings outside online.
        // [GIVEN] Copilot is inactive.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Inactive);

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenEdit();

        // [THEN] Neither the environment settings nor the settings for individual users can be changed.
        LibraryAssert.IsFalse(CopilotChatSettings.EditAndAct.Editable(), 'Environment settings should not be editable while Copilot is inactive');
        LibraryAssert.IsFalse(CopilotChatSettings.UserSettings.EditAndAct.Editable(), 'User settings should not be editable while Copilot is inactive');
        CopilotChatSettings.Close();
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsCannotBeChangedWhenNotApprovedByAdministrator()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] Copilot Chat needs an administrator to agree to the Microsoft Copilot privacy notice for the organization.
        // [GIVEN] Copilot is active, but the organization doesn't agree to the Microsoft Copilot privacy notice.
        Initialize();
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftCopilotID(), Enum::"Privacy Notice Approval State"::Disagreed);

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenEdit();

        // [THEN] Read is off and the settings can't be changed.
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.Read.Value(), 'Read should be off until an administrator approves');
        LibraryAssert.IsFalse(CopilotChatSettings.EditAndAct.Editable(), 'Environment settings should not be editable until an administrator approves');
        CopilotChatSettings.Close();

        // [THEN] The page explains that an administrator needs to approve.
        LibraryAssert.AreEqual(2, NotificationMessages.Count(), 'Expected preview and inactive notifications');
        LibraryAssert.AreEqual(InactiveNotificationTxt, NotificationMessages.Get(2), 'Expected the administrator approval explanation');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsTurnedOffOnServerMakePageReadOnly()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] While the settings are turned off on the server, Copilot Chat is blocked and the page is read-only.
        // [GIVEN] Copilot is active, but the settings are turned off on the server.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatSettingsEnabled(false);

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenEdit();

        // [THEN] Read is off and neither the environment settings nor the settings for individual users can be changed.
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.Read.Value(), 'Read should be off while the settings are turned off');
        LibraryAssert.IsFalse(CopilotChatSettings.EditAndAct.Editable(), 'Environment settings should not be editable while the settings are turned off');
        LibraryAssert.IsFalse(CopilotChatSettings.UserSettings.EditAndAct.Editable(), 'User settings should not be editable while the settings are turned off');
        CopilotChatSettings.Close();

        // [THEN] The page explains that the settings are turned off on the server.
        LibraryAssert.AreEqual(2, NotificationMessages.Count(), 'Expected preview and disabled notifications');
        LibraryAssert.AreEqual(PreviewNotificationTxt, NotificationMessages.Get(1), 'Unexpected preview notification');
        LibraryAssert.AreEqual(DisabledNotificationTxt, NotificationMessages.Get(2), 'Expected the disabled settings explanation');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure UserListShowsOnlyUsersWithUserSettings()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] The settings for individual users list only users with their own settings, with those settings.
        // [GIVEN] One user has settings and another uses the environment settings.
        Initialize();
        GetOrCreateUser(OtherUserNameTxt);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, true);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, false, Enum::"Copilot Delete Rec. Behavior"::"Proceed Without Asking");

        // [WHEN] The settings page is opened.
        CopilotChatSettings.OpenView();

        // [THEN] The user without settings isn't listed.
        LibraryAssert.IsFalse(FindUserLine(CopilotChatSettings, OtherUserNameTxt), 'A user without settings should not be listed');

        // [THEN] The user with settings is listed with those settings.
        LibraryAssert.IsTrue(FindUserLine(CopilotChatSettings, TestUserNameTxt), 'A user with settings should be listed');
        LibraryAssert.AreEqual(Format(true), CopilotChatSettings.UserSettings.EditAndAct.Value(), 'Unexpected Edit setting');
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.UserSettings.UseBusinessSkills.Value(), 'Unexpected Business skills setting');
        LibraryAssert.AreEqual(Format(Enum::"Copilot Delete Rec. Behavior"::"Proceed Without Asking"), CopilotChatSettings.UserSettings.DeleteRecordBehavior.Value(), 'Unexpected Delete records setting');
        CopilotChatSettings.Close();
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure NewUserLineStartsWithEnvironmentValues()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] Adding a user doesn't change their effective settings until a value is changed.
        // [GIVEN] The environment allows business skills but not editing or deleting records.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, true);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(Enum::"Copilot Delete Rec. Behavior"::Blocked);

        // [WHEN] A user is added.
        CopilotChatSettings.OpenEdit();
        CopilotChatSettings.UserSettings.New();
        CopilotChatSettings.UserSettings."User Name".SetValue(TestUserNameTxt);

        // [THEN] All initial values match the environment settings.
        LibraryAssert.AreEqual(Format(false), CopilotChatSettings.UserSettings.EditAndAct.Value(), 'A new user line should start with the environment value for Edit');
        LibraryAssert.AreEqual(Format(true), CopilotChatSettings.UserSettings.UseBusinessSkills.Value(), 'A new user line should start with the environment value for Business skills');
        LibraryAssert.AreEqual(Format(Enum::"Copilot Delete Rec. Behavior"::Blocked), CopilotChatSettings.UserSettings.DeleteRecordBehavior.Value(), 'A new user line should start with the environment value for Delete records');
        CopilotChatSettings.Close();
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure UserWithSettingsCannotBeAddedAgain()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] A user can have only one line of settings.
        // [GIVEN] A user with settings.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, true, Enum::"Copilot Delete Rec. Behavior"::"Always Ask");

        // [WHEN] The same user is added again.
        CopilotChatSettings.OpenEdit();
        CopilotChatSettings.UserSettings.New();
        asserterror CopilotChatSettings.UserSettings."User Name".SetValue(TestUserNameTxt);

        // [THEN] An error explains that the existing line must be changed instead.
        LibraryAssert.ExpectedError('already has settings');
    end;

    [SendNotificationHandler]
    procedure SettingsNotificationHandler(var SettingsNotification: Notification): Boolean
    begin
        NotificationMessages.Add(SettingsNotification.Message);
        exit(true);
    end;

    local procedure Initialize()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        PrivacyNotice: Codeunit "Privacy Notice";
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
    begin
        Clear(NotificationMessages);

        // The EnableCopilotChatSettingsEnforcement server setting is off by default, so the tests turn the settings on.
        if UnbindSubscription(CopilotSettingsTestLibrary) then;
        CopilotSettingsTestLibrary.SetCopilotChatSettingsEnabled(true);
        BindSubscription(CopilotSettingsTestLibrary);

        // The settings are tested outside online, where the Copilot Chat master check doesn't depend on the service.
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        CopilotSettingsTestLibrary.DeleteAll();
        CopilotSettingsTestLibrary.DeleteCopilotChatSettings();
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Active);
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftCopilotID(), Enum::"Privacy Notice Approval State"::Agreed);
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftLearnID(), Enum::"Privacy Notice Approval State"::Agreed);
        PrivacyNotice.SetApprovalState(AzureOpenAITxt, Enum::"Privacy Notice Approval State"::Agreed);

        TestUserSecurityId := GetOrCreateUser(TestUserNameTxt);
    end;

    local procedure GetOrCreateUser(UserName: Code[50]): Guid
    var
        User: Record User;
    begin
        User.SetRange("User Name", UserName);
        if not User.FindFirst() then begin
            User.Init();
            User."User Security ID" := CreateGuid();
            User."User Name" := UserName;
            User.Insert(true);
        end;
        exit(User."User Security ID");
    end;

    local procedure FindUserLine(var CopilotChatSettings: TestPage "Copilot Chat Settings"; UserName: Code[50]): Boolean
    begin
        if not CopilotChatSettings.UserSettings.First() then
            exit(false);
        repeat
            if CopilotChatSettings.UserSettings."User Name".Value() = UserName then
                exit(true);
        until not CopilotChatSettings.UserSettings.Next();
        exit(false);
    end;
}