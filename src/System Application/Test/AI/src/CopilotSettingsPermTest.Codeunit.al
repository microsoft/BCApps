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
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 132695 "Copilot Settings Perm. Test"
{
    // [FEATURE] [Copilot Chat Settings] [Permissions]
    Subtype = Test;
    TestPermissions = NonRestrictive;

    var
        CopilotSettingsTestLibrary: Codeunit "Copilot Settings Test Library";
        LibraryAssert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        TestUserSecurityId: Guid;
        TestUserNameTxt: Label 'COPILOTSETTINGSPERMTEST', Locked = true;
        AzureOpenAITxt: Label 'Azure OpenAI', Locked = true;
        BasicPermissionSetTxt: Label 'System App - Basic', Locked = true;
        AdminPermissionSetTxt: Label 'Copilot - Admin', Locked = true;
        NoPermissionErr: Label 'You do not have permission to manage Microsoft Copilot settings. Ask your administrator to grant you access.', Locked = true;

    [Test]
    [HandlerFunctions('SettingsNotificationHandler')]
    procedure AdminCanChangeSettingsThroughPage()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
        Edit: Boolean;
        BusinessSkills: Boolean;
        DeleteRecords: Enum "Copilot Delete Rec. Behavior";
    begin
        // [SCENARIO] A user with the Copilot - Admin permission set can change the settings for the environment and for individual users.
        Initialize();

        // [GIVEN] A user with basic permissions and the Copilot - Admin permission set.
        PermissionsMock.Set(BasicPermissionSetTxt);
        PermissionsMock.Assign(AdminPermissionSetTxt);

        // [WHEN] The user turns off Edit for the environment and adds settings for a user with Business skills turned off.
        CopilotChatSettings.OpenEdit();
        LibraryAssert.IsTrue(CopilotChatSettings.EditAndAct.Editable(), 'The environment settings should be editable for an administrator');
        LibraryAssert.IsTrue(CopilotChatSettings.UserSettings.EditAndAct.Editable(), 'The settings for individual users should be editable for an administrator');
        CopilotChatSettings.EditAndAct.SetValue(false);
        CopilotChatSettings.UserSettings.New();
        CopilotChatSettings.UserSettings."User Name".SetValue(TestUserNameTxt);
        CopilotChatSettings.UserSettings.UseBusinessSkills.SetValue(false);
        CopilotChatSettings.Close();

        // [THEN] The settings are saved.
        PermissionsMock.ClearAssignments();
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatEnvironmentDefaults(Edit, BusinessSkills, DeleteRecords), 'Environment settings should exist');
        LibraryAssert.IsFalse(Edit, 'The environment setting should be saved');
        LibraryAssert.IsTrue(CopilotSettingsTestLibrary.GetCopilotChatUserSetting(TestUserSecurityId, Edit, BusinessSkills, DeleteRecords), 'User settings should be saved');
        LibraryAssert.IsFalse(BusinessSkills, 'User Business skills should be saved');
    end;

    [Test]
    procedure UserWithoutWritePermissionCannotOpenSettings()
    var
        CopilotChatSettings: TestPage "Copilot Chat Settings";
    begin
        // [SCENARIO] A user without permission to change the settings can't open the settings page.
        Initialize();

        // [GIVEN] A user with basic permissions only.
        PermissionsMock.Set(BasicPermissionSetTxt);

        // [WHEN] The user opens the settings page.
        asserterror CopilotChatSettings.OpenEdit();

        // [THEN] An error explains that the user doesn't have permission.
        LibraryAssert.ExpectedError(NoPermissionErr);
        PermissionsMock.ClearAssignments();
    end;

    [SendNotificationHandler]
    procedure SettingsNotificationHandler(var SettingsNotification: Notification): Boolean
    begin
        exit(true);
    end;

    local procedure Initialize()
    var
        User: Record User;
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        PrivacyNotice: Codeunit "Privacy Notice";
        SystemPrivacyNoticeReg: Codeunit "System Privacy Notice Reg.";
    begin
        PermissionsMock.ClearAssignments();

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

        User.SetRange("User Name", TestUserNameTxt);
        if not User.FindFirst() then begin
            User.Init();
            User."User Security ID" := CreateGuid();
            User."User Name" := TestUserNameTxt;
            User.Insert(true);
        end;
        TestUserSecurityId := User."User Security ID";
    end;
}