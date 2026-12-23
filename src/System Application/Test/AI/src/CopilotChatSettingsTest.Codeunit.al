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

codeunit 132692 "Copilot Chat Settings Test"
{
    Subtype = Test;
    TestPermissions = Disabled;

    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        CopilotChatSettingsReader: Codeunit "Copilot Chat Settings Reader";
        LibraryAssert: Codeunit "Library Assert";
        UseDefault: Integer;
        SettingOn: Integer;
        SettingOff: Integer;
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
        EnvDeleteProceed: Integer;
        EnvDeleteBlocked: Integer;
        UserDeleteBlocked: Integer;
        UserDeleteAsk: Integer;
        UserDeleteProceed: Integer;

    [Test]
    procedure NoUserSettingResolvesToEnvironmentDefault()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] A user without an override gets the environment defaults (On)
        Initialize();

        // [WHEN] The settings are read for a user without a user setting
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        // [THEN] A complete version 1 object is returned and all settings are allowed by default
        LibraryAssert.AreEqual(1, GetVersion(Settings), 'Unexpected version');
        VerifyDecision(Settings, ReadTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, EditTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, DefaultTok);
    end;

    [Test]
    procedure UserOverrideOffWinsOverEnvironmentDefaultOn()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] An explicit Off override wins over the environment default On
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(true, true, true);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, SettingOff, UseDefault, SettingOff);

        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        VerifyDecision(Settings, ReadTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, EditTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, OverrideTok);
    end;

    [Test]
    procedure UserOverrideOnWinsOverEnvironmentDefaultOff()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] An explicit On override wins over the environment default Off
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, false, false);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, SettingOn, UseDefault, SettingOn);

        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        VerifyDecision(Settings, ReadTok, AllowedTok, OverrideTok);
        VerifyDecision(Settings, EditTok, DeniedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, OverrideTok);
    end;

    [Test]
    procedure CopilotChatInactiveDeniesAllSettings()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] When Copilot Chat is not active, all settings are denied with reason masterOff
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, SettingOn, SettingOn, SettingOn);

        // [GIVEN] Copilot Chat is turned off
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Inactive);

        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, MasterOffTok);
    end;

    [Test]
    procedure DeleteRecordsDefaultsToAlwaysAsk()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] Without any settings, Copilot always pauses and asks before deleting records
        Initialize();

        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        VerifyDecision(Settings, DeleteRecordsTok, AskTok, DefaultTok);
    end;

    [Test]
    procedure DeleteRecordsEnvironmentDefaultApplies()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] The environment default for Delete records applies to a user without an override
        Initialize();

        // [GIVEN] Delete records is Blocked for the environment
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(EnvDeleteBlocked);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, DefaultTok);

        // [GIVEN] Delete records is Proceed without asking for the environment
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(EnvDeleteProceed);
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, DeleteRecordsTok, AllowedTok, DefaultTok);
    end;

    [Test]
    procedure DeleteRecordsUserOverrideWinsOverEnvironmentDefault()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] A user override for Delete records wins over the environment default in either direction
        Initialize();

        // [GIVEN] The environment proceeds without asking, but the user is blocked
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(EnvDeleteProceed);
        CopilotSettingsTestLibrary.SetCopilotChatUserDeleteRecords(TestUserSecurityId, UserDeleteBlocked);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, OverrideTok);

        // [GIVEN] The environment is blocked, but the user proceeds without asking
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(EnvDeleteBlocked);
        CopilotSettingsTestLibrary.SetCopilotChatUserDeleteRecords(TestUserSecurityId, UserDeleteProceed);
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, DeleteRecordsTok, AllowedTok, OverrideTok);

        // [GIVEN] The user always pauses and asks
        CopilotSettingsTestLibrary.SetCopilotChatUserDeleteRecords(TestUserSecurityId, UserDeleteAsk);
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, DeleteRecordsTok, AskTok, OverrideTok);
    end;

    [Test]
    procedure DeleteRecordsIsDeniedWhenEditIsDenied()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] Deleting records requires Edit, so it is denied when Edit is denied, whatever the Delete records setting is
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDeleteRecords(EnvDeleteProceed);
        CopilotSettingsTestLibrary.SetCopilotChatUserDeleteRecords(TestUserSecurityId, UserDeleteProceed);

        // [GIVEN] Edit is turned off for the user
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, UseDefault, SettingOff, UseDefault);

        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        VerifyDecision(Settings, EditTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, DeleteRecordsTok, DeniedTok, EditDeniedTok);
    end;

    [Test]
    procedure OverviewListsAllUsersWithEffectiveSettings()
    var
        CopilotChatUserSettings: TestPage "Copilot Chat User Settings";
    begin
        // [SCENARIO] The overview of user access lists users without individual settings, with the effective settings
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(true, false, true);

        CopilotChatUserSettings.OpenView();

        LibraryAssert.IsTrue(CopilotChatUserSettings.FindFirstField("User Name", TestUserNameTxt), 'The user without individual settings should be listed');
        LibraryAssert.AreEqual(Format(Enum::"Copilot Chat Setting Value"::"Use environment default"), CopilotChatUserSettings.EditAndAct.Value(), 'Unexpected Edit setting');
        LibraryAssert.AreEqual(Format(true), CopilotChatUserSettings.HasRead.Value(), 'Unexpected effective Read');
        LibraryAssert.AreEqual(Format(false), CopilotChatUserSettings.HasEdit.Value(), 'Unexpected effective Edit');
        LibraryAssert.AreEqual(Format(Enum::"Copilot Chat Pause Behavior"::Blocked), CopilotChatUserSettings.EffectiveDeleteRecords.Value(), 'Deleting records should be blocked when Edit is off');
        CopilotChatUserSettings.Close();
    end;

    [Test]
    procedure CopilotChatNotRegisteredDeniesAllSettings()
    var
        Settings: JsonObject;
    begin
        // [SCENARIO] When the Copilot Chat capability is not registered, all settings are denied with reason masterOff
        Initialize();
        CopilotSettingsTestLibrary.DeleteAll();

        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));

        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);
    end;

    [Test]
    procedure ValuesArePreservedWhenCopilotChatIsTurnedOffAndOn()
    var
        Settings: JsonObject;
        EnvRead, EnvEdit, EnvBusinessSkills : Boolean;
        UserRead, UserEdit, UserBusinessSkills : Integer;
    begin
        // [SCENARIO] Turning Copilot Chat off and on doesn't change the stored settings
        Initialize();
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, true, false);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, SettingOn, SettingOff, UseDefault);

        // [WHEN] Copilot Chat is turned off, the settings are read, and Copilot Chat is turned on again
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Inactive);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        CopilotSettingsTestLibrary.SetCopilotChatStatus(Enum::"Copilot Status"::Active);

        // [THEN] The stored values are unchanged
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(EnvRead, EnvEdit, EnvBusinessSkills), 'Environment defaults should exist');
        LibraryAssert.IsFalse(EnvRead, 'Environment default Read changed');
        LibraryAssert.IsTrue(EnvEdit, 'Environment default Edit changed');
        LibraryAssert.IsFalse(EnvBusinessSkills, 'Environment default Business skills changed');
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, UserRead, UserEdit, UserBusinessSkills), 'User setting should exist');
        LibraryAssert.AreEqual(SettingOn, UserRead, 'User Read changed');
        LibraryAssert.AreEqual(SettingOff, UserEdit, 'User Edit changed');
        LibraryAssert.AreEqual(UseDefault, UserBusinessSkills, 'User Business skills changed');

        // [THEN] The previous effective settings apply again
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, ReadTok, AllowedTok, OverrideTok);
        VerifyDecision(Settings, EditTok, DeniedTok, OverrideTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, DefaultTok);
    end;

    [Test]
    procedure EmptyOrUnknownUserRaisesError()
    var
        EmptyGuid: Guid;
    begin
        // [SCENARIO] A genuine failure raises an error instead of returning default settings
        Initialize();

        asserterror CopilotChatSettingsReader.GetCopilotChatSettings(EmptyGuid);
        LibraryAssert.ExpectedError('A user security ID must be specified.');

        asserterror CopilotChatSettingsReader.GetCopilotChatSettings(CreateGuid());
        LibraryAssert.ExpectedError('does not exist');
    end;

    [Test]
    procedure InitializeDoesNotOverwriteExistingSettings()
    var
        EnvRead, EnvEdit, EnvBusinessSkills : Boolean;
        UserRead, UserEdit, UserBusinessSkills : Integer;
    begin
        // [SCENARIO] Initializing the defaults (install/upgrade) creates missing defaults and never changes existing values
        Initialize();

        // [WHEN] The defaults are initialized in an environment without settings
        CopilotSettingsTestLibrary.InitializeCopilotChatSettings();

        // [THEN] All environment defaults are On
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(EnvRead, EnvEdit, EnvBusinessSkills), 'Environment defaults should be created');
        LibraryAssert.IsTrue(EnvRead and EnvEdit and EnvBusinessSkills, 'All environment defaults should be On');

        // [GIVEN] Changed environment defaults and a user override
        CopilotSettingsTestLibrary.SetCopilotChatEnvironmentDefaults(false, false, false);
        CopilotSettingsTestLibrary.SetCopilotChatUserSetting(TestUserSecurityId, SettingOff, SettingOn, UseDefault);

        // [WHEN] The defaults are initialized again
        CopilotSettingsTestLibrary.InitializeCopilotChatSettings();

        // [THEN] Nothing is changed
        CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(EnvRead, EnvEdit, EnvBusinessSkills);
        LibraryAssert.IsFalse(EnvRead or EnvEdit or EnvBusinessSkills, 'Environment defaults should not be changed');
        CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, UserRead, UserEdit, UserBusinessSkills);
        LibraryAssert.AreEqual(SettingOff, UserRead, 'User Read changed');
        LibraryAssert.AreEqual(SettingOn, UserEdit, 'User Edit changed');
        LibraryAssert.AreEqual(UseDefault, UserBusinessSkills, 'User Business skills changed');
    end;

    [Test]
    procedure SettingsCanBeOpenedOutsideOnline()
    var
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        CopilotChatSettings: TestPage "Copilot Chat Settings";
        CopilotChatUserSettings: TestPage "Copilot Chat User Settings";
    begin
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);

        CopilotChatSettings.OpenView();
        CopilotChatSettings.Close();
        CopilotChatUserSettings.OpenView();
        CopilotChatUserSettings.Close();
    end;

    [Test]
    procedure SettingsCannotBeChangedOutsideOnline()
    begin
        // [SCENARIO] Changing the settings through the protected write path fails when not in Business Central online
        Initialize();

        asserterror CopilotSettingsTestLibrary.InsertCopilotChatUserSettingWithTrigger(TestUserSecurityId);
        LibraryAssert.ExpectedError('Microsoft Copilot settings are only available in Business Central online.');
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

        // [THEN] The requested user doesn't get Copilot Chat because of the caller's approval
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, ReadTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, EditTok, DeniedTok, MasterOffTok);
        VerifyDecision(Settings, BusinessSkillsTok, DeniedTok, MasterOffTok);

        // [GIVEN] Only the requested user has approved them
        SetUserPrivacyApproval(UserSecurityId(), false);
        SetUserPrivacyApproval(TestUserSecurityId, true);

        // [THEN] The requested user gets Copilot Chat although the caller hasn't approved
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(TestUserSecurityId));
        VerifyDecision(Settings, ReadTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, EditTok, AllowedTok, DefaultTok);
        VerifyDecision(Settings, BusinessSkillsTok, AllowedTok, DefaultTok);

        // [THEN] Another user who hasn't approved still doesn't get Copilot Chat
        Clear(Settings);
        Settings.ReadFrom(CopilotChatSettingsReader.GetCopilotChatSettings(OtherUserSecurityId));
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
        UseDefault := 0;
        SettingOn := 1;
        SettingOff := 2;
        EnvDeleteProceed := 1;
        EnvDeleteBlocked := 2;
        UserDeleteBlocked := 1;
        UserDeleteAsk := 2;
        UserDeleteProceed := 3;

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
