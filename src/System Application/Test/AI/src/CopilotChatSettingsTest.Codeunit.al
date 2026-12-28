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
        CopilotChatSettingsReader: Codeunit "Copilot Chat Settings Reader";
        LibraryAssert: Codeunit "Library Assert";
        TestUserSecurityId: Guid;
        TestUserNameTxt: Label 'COPILOTCHATSETTINGSTEST', Locked = true;
        OtherUserNameTxt: Label 'COPILOTCHATSETTINGSTEST2', Locked = true;
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;
        AllowedTok: Label 'allowed', Locked = true;
        DeniedTok: Label 'denied', Locked = true;
        DefaultTok: Label 'default', Locked = true;
        OverrideTok: Label 'override', Locked = true;
        MasterOffTok: Label 'masterOff', Locked = true;
        ReadTok: Label 'read', Locked = true;
        EditTok: Label 'edit', Locked = true;
        BusinessSkillsTok: Label 'businessSkills', Locked = true;
        DeleteRecordsTok: Label 'deleteRecords', Locked = true;
        AskTok: Label 'ask', Locked = true;
        EditDeniedTok: Label 'editDenied', Locked = true;
        SettingMissingErr: Label 'Setting %1 is missing', Locked = true;
        UnexpectedDecisionErr: Label 'Unexpected decision for %1', Locked = true;
        UnexpectedReasonErr: Label 'Unexpected reason for %1', Locked = true;
        UnexpectedPropertiesErr: Label 'Unexpected properties for %1', Locked = true;
        DeleteAsk: Integer;
        DeleteProceed: Integer;
        DeleteBlocked: Integer;
        NotificationMessages: List of [Text];

    [Test]
    procedure AuditIncludesActorTargetsAndPreviousAndNewSettings()
    var
        Dimensions: Dictionary of [Text, Text];
        PreviousSettings: JsonObject;
        NewSettings: JsonObject;
        Value: JsonToken;
        PreviousTarget: Guid;
        Target: Guid;
    begin
        // [SCENARIO] Audit dimensions preserve the actor, override owners and previous and new settings.
        // [GIVEN] A settings change that moves an override to another user and changes each setting.
        PreviousTarget := CreateGuid();
        Target := CreateGuid();

        // [WHEN] The audit dimensions are built.
        Dimensions := CopilotSettingsTestLibrary.GetCopilotChatAuditDimensions(PreviousTarget, Target, true, false, false, true,
            Enum::"Copilot Chat Pause Behavior"::"Always Ask".AsInteger(), Enum::"Copilot Chat Pause Behavior"::Blocked.AsInteger());

        // [THEN] The event identifies the actor and both targets, with the before and after settings.
        LibraryAssert.AreEqual(Format(UserSecurityId(), 0, 9), Dimensions.Get('actorUserSecurityId'), 'Audit must identify the actor.');
        LibraryAssert.AreEqual(Format(PreviousTarget, 0, 9), Dimensions.Get('previousTarget'), 'Audit must preserve the previous override owner.');
        LibraryAssert.AreEqual(Format(Target, 0, 9), Dimensions.Get('target'), 'Audit must identify the new override owner.');
        PreviousSettings.ReadFrom(Dimensions.Get('previousSettings'));
        NewSettings.ReadFrom(Dimensions.Get('newSettings'));
        PreviousSettings.Get('edit', Value);
        LibraryAssert.IsTrue(Value.AsValue().AsBoolean(), 'Audit must preserve the previous Edit value.');
        NewSettings.Get('edit', Value);
        LibraryAssert.IsFalse(Value.AsValue().AsBoolean(), 'Audit must include the new Edit value.');
        PreviousSettings.Get('businessSkills', Value);
        LibraryAssert.IsFalse(Value.AsValue().AsBoolean(), 'Audit must preserve the previous Business Skills value.');
        NewSettings.Get('businessSkills', Value);
        LibraryAssert.IsTrue(Value.AsValue().AsBoolean(), 'Audit must include the new Business Skills value.');
        PreviousSettings.Get('deleteRecords', Value);
        LibraryAssert.AreEqual(Enum::"Copilot Chat Pause Behavior"::"Always Ask".AsInteger(), Value.AsValue().AsInteger(), 'Audit must preserve the previous Delete behavior.');
        NewSettings.Get('deleteRecords', Value);
        LibraryAssert.AreEqual(Enum::"Copilot Chat Pause Behavior"::Blocked.AsInteger(), Value.AsValue().AsInteger(), 'Audit must include the new Delete behavior.');
    end;

    [Test]
    procedure NoUserSettingResolvesToEnvironmentDefault()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] A user without a user setting gets the environment defaults (On)
        // [GIVEN] Copilot is active and no environment or user settings are stored.
        Initialize();

        // [WHEN] The settings are read for a user without a user setting
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] A complete version 1 object is returned and all settings are allowed by default
        LibraryAssert.AreEqual(1, GetVersion(Settings), 'Unexpected version');
        VerifyDecision(Settings, ReadTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, EditTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, DeleteRecordsTok, AskTok, DefaultTok);
    end;

    [Test]
    procedure ReadIsAlwaysAllowedWhenCopilotIsActive()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] Read can't be turned off; it is allowed whenever Copilot is active
        Initialize();

        // [GIVEN] Edit and Business skills are turned off for the environment and for the user
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, false);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, false, false, DeleteBlocked);

        // [WHEN] The user's effective settings are read.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] Read is still allowed
        VerifyDecision(Settings, ReadTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, EditTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, OverrideTok);
    end;

    [Test]
    procedure UserSettingReplacesAllEnvironmentDefaults()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] All values of a user setting apply to the user, in either direction
        Initialize();

        // [GIVEN] Everything is off for the environment, and on for the user
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, false);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteBlocked);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, true, DeleteProceed);

        // [WHEN] The user's effective settings are read.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] The user's permissive overrides win over the environment defaults.
        VerifyDecision(Settings, EditTok, AllowedTok, OverrideTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, OverrideTok);
        VerifyDecision(Settings, DeleteRecordsTok, AllowedTok, OverrideTok);

        // [GIVEN] Everything is on for the environment; the user has Business skills off and always pauses before deleting
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(true, true);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteProceed);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, false, DeleteAsk);

        // [WHEN] The effective settings are read after changing the defaults and overrides.
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] The user's restrictive overrides also win over the environment defaults.
        VerifyDecision(Settings, EditTok, AllowedTok, OverrideTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, DeleteRecordsTok, AskTok, OverrideTok);
    end;

    [Test]
    procedure DeletingUserSettingRestoresEnvironmentDefaults()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] Deleting the user setting makes the user use the environment defaults again
        // [GIVEN] A user override differs from the environment defaults.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(true, false);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, false, true, DeleteBlocked);

        // [WHEN] The user setting is deleted
        CopilotSettingsTestLibrary.DeleteCopilotChatUserSetting(TestUserSecurityId);

        // [THEN] The environment defaults apply
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, EditTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, DefaultTok);
        VerifyDecision(Settings, DeleteRecordsTok, AskTok, DefaultTok);
    end;

    [Test]
    procedure NewUserSettingStartsWithEnvironmentValues()
    var
        Edit: Boolean;
        BusinessSkills: Boolean;
        DeleteRecords: Integer;
    begin
        // [SCENARIO] Adding a user doesn't change their effective settings until a value is changed
        // [GIVEN] The environment allows business skills but not editing or deleting records.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, true);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteBlocked);

        // [WHEN] A new user setting is initialized.
        CopilotSettingsTestLibrary.GetNewCopilotChatUserSettingValues(Edit, BusinessSkills, DeleteRecords);

        // [THEN] All initial values match the environment defaults.
        LibraryAssert.IsFalse(Edit, 'A new user setting should start with the environment value for Edit');
        LibraryAssert.IsTrue(BusinessSkills, 'A new user setting should start with the environment value for Business skills');
        LibraryAssert.AreEqual(DeleteBlocked, DeleteRecords, 'A new user setting should start with the environment value for Delete records');
    end;

    [Test]
    procedure CopilotChatInactiveDeniesAllSettings()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] When Copilot Chat is not active, all settings are denied with reason masterOff
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, true, DeleteProceed);

        // [GIVEN] Copilot Chat is turned off
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Inactive);

        // [WHEN] The user's effective settings are read.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] The master switch denies every setting despite the stored user override.
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, MasterOffTok);
    end;

    [Test]
    procedure DeleteRecordsEnvironmentDefaultApplies()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] The environment default for Delete records applies to a user without a user setting
        Initialize();

        // [GIVEN] Delete records is Blocked for the environment
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteBlocked);

        // [WHEN] The settings are read for a user without an override.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] Deleting records is denied by the environment default.
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, DefaultTok);

        // [GIVEN] Delete records is Proceed without asking for the environment
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteProceed);

        // [WHEN] The user's settings are read after changing the environment default.
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] Deleting records is allowed by the new default.
        VerifyDecision(Settings, DeleteRecordsTok, AllowedTok, DefaultTok);
    end;

    [Test]
    procedure DeleteRecordsIsDeniedWhenEditIsDenied()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] Deleting records requires Edit, so it is denied when Edit is denied, whatever the Delete records setting is
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteProceed);

        // [GIVEN] Edit is turned off for the user, who would otherwise proceed without asking
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, false, true, DeleteProceed);

        // [WHEN] The user's effective settings are read.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] Denying Edit also denies Delete Records.
        VerifyDecision(Settings, EditTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, EditDeniedTok);
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure OverviewListsOnlyUsersWithUserSettings()
    var
        CopilotChatUserSettings: TestPage "Copilot Chat User Settings";
        OtherUserSecurityId: Guid;
    begin
        // [SCENARIO] The overview of user access lists only users with a user setting, with their effective settings
        // [GIVEN] One user has an override and another inherits the environment defaults.
        Initialize();
        OtherUserSecurityId := GetOrCreateUser(OtherUserNameTxt);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, true);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(OtherUserSecurityId, true, false, DeleteProceed);

        // [WHEN] The user-access overview is opened.
        CopilotChatUserSettings.OpenView();

        // [THEN] The preview notification is shown once.
        LibraryAssert.AreEqual(1, NotificationMessages.Count(), 'Expected one preview notification');
        LibraryAssert.AreEqual('One or more settings affect preview features.', NotificationMessages.Get(1), 'Unexpected notification');

        // [THEN] The user without a user setting isn't listed
        LibraryAssert.IsFalse(FindUserLine(CopilotChatUserSettings, TestUserNameTxt), 'A user without a user setting should not be listed');

        // [THEN] The user with a user setting is listed with the values of the user setting
        LibraryAssert.IsTrue(FindUserLine(CopilotChatUserSettings, OtherUserNameTxt), 'A user with a user setting should be listed');
        LibraryAssert.AreEqual(Format(true), CopilotChatUserSettings.EditAndAct.Value(), 'Unexpected Edit setting');
        LibraryAssert.AreEqual(Format(true), CopilotChatUserSettings.HasRead.Value(), 'Unexpected effective Read');
        LibraryAssert.AreEqual(Format(true), CopilotChatUserSettings.HasEdit.Value(), 'Unexpected effective Edit');
        LibraryAssert.AreEqual(Format(false), CopilotChatUserSettings.HasBusinessSkills.Value(), 'Unexpected effective Business skills');
        LibraryAssert.AreEqual(Format(Enum::"Copilot Chat Pause Behavior"::"Proceed Without Asking"), CopilotChatUserSettings.EffectiveDeleteRecords.Value(), 'Unexpected effective Delete records');
        CopilotChatUserSettings.Close();
    end;

    [Test]
    procedure CopilotChatNotRegisteredDeniesAllSettings()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] When the Copilot Chat capability is not registered, all settings are denied with reason masterOff
        // [GIVEN] No Copilot capabilities are registered.
        Initialize();
        CopilotSettingsTestLibrary.DeleteAll();

        // [WHEN] The user's effective settings are read.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] The missing master capability denies access.
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);
    end;

    [Test]
    procedure ValuesArePreservedWhenCopilotChatIsTurnedOffAndOn()
    var
        Settings: JsonObject;
        EnvEdit, EnvBusinessSkills, UserEdit, UserBusinessSkills : Boolean;
        EnvDeleteRecords, UserDeleteRecords : Integer;
    begin
        // [SCENARIO] Turning Copilot Chat off and on doesn't change the stored settings
        // [GIVEN] Stored environment defaults and a different user override.
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(true, false);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteProceed);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, false, true, DeleteBlocked);

        // [WHEN] Copilot Chat is turned off, the settings are read, and Copilot Chat is turned on again
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Inactive);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Active);

        // [THEN] The stored values are unchanged
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(EnvEdit, EnvBusinessSkills, EnvDeleteRecords), 'Environment defaults should exist');
        LibraryAssert.IsTrue(EnvEdit, 'Environment default Edit changed');
        LibraryAssert.IsFalse(EnvBusinessSkills, 'Environment default Business skills changed');
        LibraryAssert.AreEqual(DeleteProceed, EnvDeleteRecords, 'Environment default Delete records changed');
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, UserEdit, UserBusinessSkills, UserDeleteRecords), 'User setting should exist');
        LibraryAssert.IsFalse(UserEdit, 'User Edit changed');
        LibraryAssert.IsTrue(UserBusinessSkills, 'User Business skills changed');
        LibraryAssert.AreEqual(DeleteBlocked, UserDeleteRecords, 'User Delete records changed');

        // [THEN] The previous effective settings apply again
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, ReadTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, EditTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, OverrideTok);
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, EditDeniedTok);
    end;

    [Test]
    procedure EmptyOrUnknownUserRaisesError()
    var
        EmptyGuid: Guid;
    begin
        // [SCENARIO] A genuine failure raises an error instead of returning default settings
        // [GIVEN] A valid test environment and an empty user security ID.
        Initialize();

        // [WHEN] Settings are requested without a user identity.
        asserterror CopilotChatSettingsReader.GetCopilotChatSettings(EmptyGuid);

        // [THEN] The error requires a user security ID.
        LibraryAssert.ExpectedError('A user security ID must be specified.');

        // [WHEN] Settings are requested for a user that does not exist.
        asserterror CopilotChatSettingsReader.GetCopilotChatSettings(CreateGuid());

        // [THEN] The error identifies a missing user rather than returning defaults.
        LibraryAssert.ExpectedError('does not exist');
    end;

    [Test]
    procedure InitializeCreatesMissingDefaults()
    var
        EnvEdit, EnvBusinessSkills : Boolean;
        EnvDeleteRecords: Integer;
    begin
        // [SCENARIO] Initializing the defaults (install/upgrade) creates missing product defaults.
        // [GIVEN] An environment without settings.
        Initialize();

        // [WHEN] The defaults are initialized in an environment without settings
        CopilotSettingsTestLibrary.InitializeCopilotChatSettings();

        // [THEN] Edit and Business skills are On, and Copilot always pauses and asks before deleting records
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(EnvEdit, EnvBusinessSkills, EnvDeleteRecords), 'Environment defaults should be created');
        LibraryAssert.IsTrue(EnvEdit and EnvBusinessSkills, 'Edit and Business skills should be On by default');
        LibraryAssert.AreEqual(DeleteAsk, EnvDeleteRecords, 'Delete records should always pause and ask by default');
    end;

    [Test]
    procedure InitializeDoesNotOverwriteExistingSettings()
    var
        EnvEdit, EnvBusinessSkills, UserEdit, UserBusinessSkills : Boolean;
        EnvDeleteRecords, UserDeleteRecords : Integer;
    begin
        // [SCENARIO] Initializing the defaults (install/upgrade) preserves existing environment and user settings.
        // [GIVEN] Changed environment defaults and a user setting
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, false);
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(DeleteBlocked);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, true, false, DeleteProceed);

        // [WHEN] The defaults are initialized again
        CopilotSettingsTestLibrary.InitializeCopilotChatSettings();

        // [THEN] Nothing is changed
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(EnvEdit, EnvBusinessSkills, EnvDeleteRecords), 'Environment defaults should still exist');
        LibraryAssert.IsFalse(EnvEdit or EnvBusinessSkills, 'Environment defaults should not be changed');
        LibraryAssert.AreEqual(DeleteBlocked, EnvDeleteRecords, 'Environment default Delete records should not be changed');
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, UserEdit, UserBusinessSkills, UserDeleteRecords), 'User setting should still exist');
        LibraryAssert.IsTrue(UserEdit, 'User Edit changed');
        LibraryAssert.IsFalse(UserBusinessSkills, 'User Business skills changed');
        LibraryAssert.AreEqual(DeleteProceed, UserDeleteRecords, 'User Delete records changed');
    end;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure SettingsCanBeOpenedOutsideOnline()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
        CopilotChatUserSettings: TestPage "Copilot Chat User Settings";
    begin
        // [SCENARIO] Both settings pages can be viewed outside online and display the preview notification.
        // [GIVEN] Copilot is active in an environment outside online.
        Initialize();

        // [WHEN] Both settings pages are opened.
        CopilotChatSettings.OpenView();
        CopilotChatSettings.Close();
        CopilotChatUserSettings.OpenView();
        CopilotChatUserSettings.Close();

        // [THEN] Each page displays exactly one preview notification.
        LibraryAssert.AreEqual(2, NotificationMessages.Count(), 'Expected one preview notification per page');
        LibraryAssert.AreEqual('One or more settings affect preview features.', NotificationMessages.Get(1), 'Unexpected settings notification');
        LibraryAssert.AreEqual('One or more settings affect preview features.', NotificationMessages.Get(2), 'Unexpected user settings notification');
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
        CopilotChatSettings.Close();

        // [THEN] The preview notice and the inactive explanation are both displayed.
        LibraryAssert.AreEqual(2, NotificationMessages.Count(), 'Expected preview and inactive notifications');
        LibraryAssert.AreEqual('One or more settings affect preview features.', NotificationMessages.Get(1), 'Unexpected preview notification');
        LibraryAssert.AreEqual('The Copilot pane will not show on this environment because Microsoft Copilot is deactivated in the Copilot & agent capabilities page.',
            NotificationMessages.Get(2), 'Expected the inactive Copilot explanation');
    end;

    [SendNotificationHandler]
    procedure SettingsNotificationHandler(var SettingsNotification: Notification): Boolean
    begin
        NotificationMessages.Add(SettingsNotification.Message);
        exit(true);
    end;

    [Test]
    procedure SettingsCannotBeChangedOutsideOnline()
    begin
        // [SCENARIO] Changing the settings through the protected write path fails when not in Business Central online
        // [GIVEN] The current environment is not online.
        Initialize();

        // [WHEN] A user override is inserted through the protected write path.
        asserterror CopilotSettingsTestLibrary.InsertCopilotChatUserSettingWithTrigger(TestUserSecurityId);

        // [THEN] The error names the current product and explains the online requirement.
        LibraryAssert.ExpectedError(StrSubstNo('Microsoft Copilot settings are only available in %1 online.', ProductName.Short()));
    end;

    [Test]
    procedure ResultDoesNotDependOnCallingUser()
    var
        PrivacyNotice: Codeunit "Privacy Notice";
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
        Settings: JsonObject;
        OtherUserSecurityId: Guid;
    begin
        // [SCENARIO] The master check evaluates the requested user's privacy notice approval, never the calling session user's
        Initialize();
        OtherUserSecurityId := GetOrCreateUser(OtherUserNameTxt);

        // [GIVEN] No organization-level decision on the privacy notices required by Copilot Chat
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftCopilotID(), Enum::"Privacy Notice Approval State"::"Not set");
        PrivacyNotice.SetApprovalState(SystemPrivacyNoticeReg.GetMicrosoftLearnID(), Enum::"Privacy Notice Approval State"::"Not set");

        // [GIVEN] Only the calling (session) user has approved them
        SetUserPrivacyApproval(UserSecurityId(), true);

        // [WHEN] Settings are requested for a user who has not approved the notices.
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] The requested user doesn't get Copilot Chat because of the caller's approval
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);

        // [GIVEN] Only the requested user has approved them
        SetUserPrivacyApproval(UserSecurityId(), false);
        SetUserPrivacyApproval(TestUserSecurityId, true);

        // [WHEN] Settings are requested for the user who has now approved the notices.
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] The requested user gets Copilot Chat although the caller hasn't approved
        VerifyDecision(Settings, ReadTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, EditTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, DefaultTok);

        // [WHEN] Settings are requested for another user without approval.
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(OtherUserSecurityId));

        // [THEN] Another user who hasn't approved still doesn't get Copilot Chat
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);

        SetUserPrivacyApproval(TestUserSecurityId, false);
    end;

    local procedure Initialize()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        PrivacyNotice: Codeunit "Privacy Notice";
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
    begin
        DeleteAsk := Enum::"Copilot Chat Pause Behavior"::"Always Ask".AsInteger();
        DeleteProceed := Enum::"Copilot Chat Pause Behavior"::"Proceed Without Asking".AsInteger();
        DeleteBlocked := Enum::"Copilot Chat Pause Behavior"::Blocked.AsInteger();
        Clear(NotificationMessages);

        // The resolver is tested outside online, where the Copilot Chat master check doesn't depend on the service.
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
            User.Insert();
        end;
        exit(User."User Security ID");
    end;

    local procedure SetUserPrivacyApproval(UserSID: Guid; Approved: Boolean)
    var
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
    begin
        SetUserPrivacyApproval(SystemPrivacyNoticeReg.GetMicrosoftCopilotID(), UserSID, Approved);
        SetUserPrivacyApproval(SystemPrivacyNoticeReg.GetMicrosoftLearnID(), UserSID, Approved);
    end;

    local procedure SetUserPrivacyApproval(PrivacyNoticeId: Code[50]; UserSID: Guid; Approved: Boolean)
    var
        PrivacyNoticeApproval: Record "Privacy Notice Approval";
    begin
        if PrivacyNoticeApproval.Get(PrivacyNoticeId, UserSID) then
            PrivacyNoticeApproval.Delete();
        if not Approved then
            exit;

        PrivacyNoticeApproval.Init();
        PrivacyNoticeApproval.ID := PrivacyNoticeId;
        PrivacyNoticeApproval."User SID" := UserSID;
        PrivacyNoticeApproval.Approved := true;
        PrivacyNoticeApproval.Insert();
    end;

    local procedure FindUserLine(var CopilotChatUserSettings: TestPage "Copilot Chat User Settings"; UserName: Code[50]): Boolean
    begin
        if not CopilotChatUserSettings.First() then
            exit(false);
        repeat
            if CopilotChatUserSettings."User Name".Value() = UserName then
                exit(true);
        until not CopilotChatUserSettings.Next();
        exit(false);
    end;

    local procedure GetVersion(Settings: JsonObject): Integer
    var
        Token: JsonToken;
    begin
        Settings.Get('version', Token);
        exit(Token.AsValue().AsInteger());
    end;

    local procedure VerifyDecision(Settings: JsonObject; SettingName: Text; ExpectedDecision: Text; ExpectedReason: Text)
    var
        SettingToken: JsonToken;
        ValueToken: JsonToken;
    begin
        LibraryAssert.IsTrue(Settings.Get(SettingName, SettingToken), StrSubstNo(SettingMissingErr, SettingName));
        SettingToken.AsObject().Get('decision', ValueToken);
        LibraryAssert.AreEqual(ExpectedDecision, ValueToken.AsValue().AsText(), StrSubstNo(UnexpectedDecisionErr, SettingName));
        SettingToken.AsObject().Get('reason', ValueToken);
        LibraryAssert.AreEqual(ExpectedReason, ValueToken.AsValue().AsText(), StrSubstNo(UnexpectedReasonErr, SettingName));
        LibraryAssert.AreEqual(2, SettingToken.AsObject().Keys().Count(), StrSubstNo(UnexpectedPropertiesErr, SettingName));
    end;
}
