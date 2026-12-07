// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Security.AccessControl;

using System.Security.AccessControl;
using System.Security.User;
using System.Test;
using System.TestLibraries.Environment;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 139146 "User Permissions Test"
// [FEATURE] [User Permissions] [Permissions Mock]
{
    Subtype = Test;

    var
        Assert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        EnvironmentInfoTestLibrary: Codeunit "Environment Info Test Library";
        SUPERTok: Label 'SUPER', Locked = true;
        NotSUPERTok: Label 'NOTSUPER', Locked = true;
        SUPERPermissionErr: Label 'There should be at least one enabled ''SUPER'' user.', Locked = true;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure IsSuperWhenUserIsSuperTest()
    var
        UserPermissions: Codeunit "User Permissions";
        TestUserPermissionsSubs: Codeunit "Test User Permissions Subs.";
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
        IsUserSuper: Boolean;
    begin
        // [Given] two users - one SUPER and the other - non-SUPER
        BindSubscription(TestUserPermissionsSubs);
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, true);

        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, NotSUPERTok, '');
        PermissionsMock.Set('User Permission View');

        // [When] checking if the first super user is SUPER
        IsUserSuper := UserPermissions.IsSuper(FirstUserId);

        // [Then] the correct value is returned
        Assert.IsTrue(IsUserSuper, 'The first user should be SUPER.');

        // [When] checking if the second super user is SUPER
        IsUserSuper := UserPermissions.IsSuper(SecondUserId);

        // [Then] the correct value is returned
        Assert.IsFalse(IsUserSuper, 'The second user should not be SUPER.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure IsSuperWhenUserIsNotSuperTest()
    var
        UserPermissions: Codeunit "User Permissions";
        TestUserPermissionsSubs: Codeunit "Test User Permissions Subs.";
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
        IsUserSuper: Boolean;
    begin
        // [Given] two users - one SUPER and the other - non-SUPER
        BindSubscription(TestUserPermissionsSubs);
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, true);

        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, NotSUPERTok, '');

        PermissionsMock.Set('User Permission View');

        // [When] checking if the non-super user is SUPER
        IsUserSuper := UserPermissions.IsSuper(SecondUserId);

        // [Then] the correct value is returned
        Assert.IsFalse(IsUserSuper, 'User should not be SUPER.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure IsSuperWhenUserIsSuperForSpecificCompanyTest()
    var
        UserPermissions: Codeunit "User Permissions";
        TestUserPermissionsSubs: Codeunit "Test User Permissions Subs.";
        Any: Codeunit Any;
        UserId: Guid;
        IsUserSuper: Boolean;
        RandomCompanyName: Text[30];
    begin
        // [Given] a user who is SUPER for a specific company
        BindSubscription(TestUserPermissionsSubs);
        DeleteAllUsersAndPermissions();
        RandomCompanyName := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(RandomCompanyName));
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, SUPERTok, RandomCompanyName);

        PermissionsMock.Set('User Permission View');

        // [When] checking if the user is SUPER for all companies
        IsUserSuper := UserPermissions.IsSuper(UserId);

        // [Then] the correct value is returned
        Assert.IsFalse(IsUserSuper, 'User should not be SUPER for all companies if they are SUPER only for a specific company.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure IsSuperWhenUserIsNotSuperForSpecificCompanyTest()
    var
        UserPermissions: Codeunit "User Permissions";
        Any: Codeunit Any;
        UserId: Guid;
        IsUserSuper: Boolean;
        RandomCompanyName: Text[30];
    begin
        // [Given] a user who is not SUPER for a specific company
        DeleteAllUsersAndPermissions();
        RandomCompanyName := CopyStr(Any.AlphabeticText(10), 1, MaxStrLen(RandomCompanyName));
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, NotSUPERTok, RandomCompanyName);

        PermissionsMock.Set('User Permission View');

        // [When] checking if the user is SUPER for all companies
        IsUserSuper := UserPermissions.IsSuper(UserId);

        // [Then] the correct value is returned
        Assert.IsFalse(IsUserSuper, 'User should not be SUPER for all companies.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RemoveSuperPermissionsFromOnlySuperUserTest()
    var
        UserPermissions: Codeunit "User Permissions";
        Any: Codeunit Any;
        UserId: Guid;
        IsUserSuper: Boolean;
    begin
        // [Given] a SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);

        AddPermissions(UserId, SUPERTok, '');

        PermissionsMock.Set('User Permission View');

        // [When] checking if the user is SUPER
        IsUserSuper := UserPermissions.IsSuper(UserId);

        // [Then] the user is SUPER (the only one)
        Assert.IsTrue(IsUserSuper, 'User should be super.');

        // [When] remove the SUPER permissions from the user
        UserPermissions.RemoveSuperPermissions(UserId);

        // [Then] the user is still SUPER
        Assert.IsTrue(UserPermissions.IsSuper(UserId), 'The user should still be SUPER as no one else is SUPER.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure RemoveSuperPermissionsFromSuperUserTest()
    var
        UserPermissions: Codeunit "User Permissions";
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
    begin
        // [Given] two SUPER users
        PermissionsMock.Stop();
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, false);

        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, SUPERTok, '');

        // The first user is SUPER
        Assert.IsTrue(UserPermissions.IsSuper(FirstUserId), 'The first user should be SUPER.');

        // [When] remove the SUPER permissions from the first user
        UserPermissions.RemoveSuperPermissions(FirstUserId);

        // [Then] the first user is not SUPER anymore
        Assert.IsFalse(UserPermissions.IsSuper(FirstUserId), 'The first user should not be SUPER anymore.');

        // [Then] the second user is still SUPER
        Assert.IsTrue(UserPermissions.IsSuper(SecondUserId), 'The second user should be SUPER.');

        // [When] add SUPER permissions to the first user
        AddPermissions(FirstUserId, SUPERTok, '');

        // [Then] the first user is SUPER again
        Assert.IsTrue(UserPermissions.IsSuper(FirstUserId), 'The first user should be super again.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteAccessControlSuperUserTest()
    var
        AccessControl: Record "Access Control";
        UserPermissions: Codeunit "User Permissions";
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, SUPERTok, '');

        PermissionsMock.Set('User Permission View');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        AccessControl.SetRange("User Security ID", UserId);

        // [When] try to delete the Access Control record
        asserterror AccessControl.DeleteAll(true);

        // [Then] an error occurs
        Assert.ExpectedError(SUPERPermissionErr);

        // [Then] the user is still SUPER
        Assert.IsTrue(UserPermissions.IsSuper(UserId), 'The user should still be SUPER.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteNonSuperAccessControlTest()
    var
        AccessControl: Record "Access Control";
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a SUPER user that has also a non-SUPER role
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, SUPERTok, '');
        AddPermissions(UserId, NotSUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        AccessControl.SetRange("User Security ID", UserId);
        AccessControl.SetRange("Role ID", NotSUPERTok);

        // [When] trying to delete the non-SUPER Access Control record
        AccessControl.DeleteAll(true);

        // [Then] no error occurs
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to delete non-SUPER permissions from a SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteAccessControlNotSaasTest()
    var
        AccessControl: Record "Access Control";
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, SUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
        AccessControl.SetRange("User Security ID", UserId);

        // [When] try to delete the Access Control record when not on SaaS
        AccessControl.DeleteAll(true);

        // [Then] no error occurs
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to delete permissions when not on SaaS.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteAccessControlFromNonSuperUserTest()
    var
        AccessControl: Record "Access Control";
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a non-SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, NotSUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);
        AccessControl.SetRange("User Security ID", UserId);

        // [When] trying to delete the Access Control record
        AccessControl.DeleteAll(true);

        // [Then] no error occurs
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to delete permissions from non-SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DisableNonSuperUserTest()
    var
        User: Record User;
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a non-SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, NotSUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        User.Get(UserId);

        // [When] try to delete the Access Control record
        User.Validate(State, User.State::Disabled);
        User.Modify(true);

        // [Then] no error occurs
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to disable a non-SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DisableSuperUserWhenAnotherIsSuperTest()
    var
        User: Record User;
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
    begin
        // [Given] two SUPER users
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, false);

        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, SUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        User.Get(FirstUserId);

        // [When] try to disable the first user
        User.Validate(State, User.State::Disabled);
        User.Modify(true);

        // [Then] no error occurs
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to disable a SUPER user when there is another SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DisableSuperUserWhenAnotherNonSuperUserTest()
    var
        User: Record User;
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
    begin
        // [Given] a SUPER user and a non-SUPER user
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, false);

        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, NotSUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        User.Get(FirstUserId);

        // [When] try to disable the SUPER user
        User.Validate(State, User.State::Disabled);
        asserterror User.Modify(true);

        // [Then] an error occurs
        Assert.AreEqual(SUPERPermissionErr, GetLastErrorText(), 'It should not be possible to disable the only SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure EnableSuperUserTest()
    var
        User: Record User;
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a disabled SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), false, false);

        AddPermissions(UserId, SUPERTok, '');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        User.Get(UserId);

        // [When] try to enable the first user
        User.Validate(State, User.State::Enabled);
        User.Modify(true);

        // [Then] no error occurs
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to enable a SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DisableSuperUserFailsTest()
    var
        User: Record User;
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] an enabled SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, SUPERTok, '');

        User.Get(UserId);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        Assert.AreEqual(User.State::Enabled, User.State, 'User should be enabled.');

        // [When] try to disable the user
        User.State := User.State::Disabled;

        // [Then] an error occurs
        asserterror User.Modify(true);
        Assert.AreEqual(SUPERPermissionErr, GetLastErrorText(), 'It should not be possible to disable the only SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteNonSuperUserTest()
    var
        User: Record User;
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a non-SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(UserId, NotSUPERTok, '');

        User.Get(UserId);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [When] try to delete the user
        User.Delete(true);

        // [Then] no error occurs 
        Assert.AreEqual('', GetLastErrorText(), 'It should be possible to delete a non-SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteSuperUserFailsTest()
    var
        User: Record User;
        Any: Codeunit Any;
        UserId: Guid;
    begin
        // [Given] a SUPER user
        DeleteAllUsersAndPermissions();
        UserId := AddUser(Any.AlphabeticText(10), true, false);

        AddPermissions(UserId, SUPERTok, '');
        User.Get(UserId);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [When] try to delete the only SUPER user
        asserterror User.Delete(true);

        // [Then] an error occurs 
        Assert.AreEqual(SUPERPermissionErr, GetLastErrorText(), 'It should not be possible to delete the only SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteSuperUserWhenAnotherUserIsSuperTest()
    var
        User: Record User;
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
    begin
        // [Given] two SUPER users
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, false);

        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, SUPERTok, '');

        User.Get(FirstUserId);

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [When] try to delete the first user
        User.Delete(true);

        // [Then] no error occurs 
        Assert.AreEqual('', GetLastErrorText(), 'It should not be possible to delete a SUPER user when there is another SUPER user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoRollback)]
    procedure DeleteSuperUserWhenAnotherUserIsSuperGroupTest()
    var
        User: Record User;
        Any: Codeunit Any;
        FirstUserId: Guid;
        SecondUserId: Guid;
    begin
        // [Scenario] Where there is one SUPER user and one SUPER security group, delete the SUPER user is not allowed because there must be at least one SUPER user enabled. Super security groups are not considered as SUPER users.

        // [Given] Create one SUPER user and one SUPER security group
        DeleteAllUsersAndPermissions();
        FirstUserId := AddUser(Any.AlphabeticText(10), true, false);
        SecondUserId := AddUser(Any.AlphabeticText(10), true, false);
        AddPermissions(FirstUserId, SUPERTok, '');
        AddPermissions(SecondUserId, SUPERTok, '');
        User.Get(FirstUserId);
        User."License Type" := User."License Type"::"AAD Group";
        User.Modify();

        // [When] try to delete the second user
        User.Get(SecondUserId);
        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(true);

        // [Then] an error occurs
        asserterror User.Delete(true);
        Assert.ExpectedError('There should be at least one enabled ''SUPER'' user.');

        EnvironmentInfoTestLibrary.SetTestabilitySoftwareAsAService(false);
    end;

    [Test]
    procedure PermissionsMockStartsAutomatically()
    begin
        // [SCENARIO] A test can use Permissions Mock without starting it explicitly.
        // [GIVEN] The native lifecycle has initialized the test procedure.
        // [THEN] Permission mocking is already active.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permissions Mock must be initialized before a test method.');
        // [WHEN] The test clears assignments without an explicit Start.
        // [THEN] The initialized helper accepts the operation without an error.
        PermissionsMock.ClearAssignments();
    end;

    [Test]
    [TestPermissions(TestPermissions::NonRestrictive)]
    procedure PermissionsMockStartsForNonRestrictiveTests()
    begin
        // [SCENARIO] Nonrestrictive tests can still use the automatically initialized permission helper.
        // [GIVEN] The procedure uses nonrestrictive test permissions.
        // [THEN] Permission mocking is already active.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Nonrestrictive tests must also initialize Permissions Mock.');
        // [WHEN] The procedure clears assignments.
        // [THEN] The initialized helper accepts the operation without an error.
        PermissionsMock.ClearAssignments();
    end;

    [Test]
    [TestPermissions(TestPermissions::Disabled)]
    procedure PermissionsMockStartsForDisabledTests()
    begin
        // [SCENARIO] Disabling test permission checks does not prevent explicit use of the permission helper.
        // [GIVEN] The procedure has disabled test permission checks.
        // [THEN] Permission mocking is already active.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Tests with disabled permission checks must also initialize Permissions Mock.');
        // [WHEN] The procedure clears assignments.
        // [THEN] The initialized helper accepts the operation without an error.
        PermissionsMock.ClearAssignments();
    end;

    [Test]
    procedure PermissionsMockDoesNotIgnoreInvalidAssignments()
    begin
        // [SCENARIO] An invalid permission assignment raises an error instead of being silently ignored.
        // [GIVEN] The native lifecycle has started Permissions Mock.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permission assignments must not silently skip an uninitialized helper.');
        // [WHEN] The test assigns a nonexistent permission set.
        asserterror PermissionsMock.Assign('No Such Mock Role');
        // [THEN] The missing permission set error is reported.
        Assert.ExpectedError('Permission Set does not exist');
    end;

    [Test]
    procedure PermissionsMockCanBeStoppedExplicitly()
    begin
        // [SCENARIO] A test can explicitly stop automatically started permission mocking.
        // [GIVEN] The native lifecycle has started Permissions Mock.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permissions Mock must be initialized before a test method.');
        // [WHEN] The test stops mocking.
        PermissionsMock.Stop();
        // [THEN] Mocking remains stopped within the procedure.
        Assert.IsFalse(PermissionsMock.IsStarted(), 'An explicit stop must leave Permissions Mock stopped.');
    end;

    [Test]
    procedure PermissionsMockCanBeRestartedExplicitly()
    begin
        // [SCENARIO] Explicit callers can restart, use, and stop the permission helper.
        // [GIVEN] The automatically initialized mock is stopped.
        PermissionsMock.Stop();
        // [WHEN] The caller starts its own helper.
        PermissionsMock.Start();
        // [THEN] The helper is active and accepts permission operations.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Explicit callers must retain control of the helper lifecycle.');
        PermissionsMock.ClearAssignments();
        // [WHEN] The caller stops its helper.
        PermissionsMock.Stop();
        // [THEN] Mocking remains stopped.
        Assert.IsFalse(PermissionsMock.IsStarted(), 'An explicit stop must leave Permissions Mock stopped.');
    end;

    [TestDataSource(Codeunit::"Permissions Mock Test Cases", 'PermissionsMock')]
    procedure PermissionsMockStartsForEachCase(Context: Interface ITestContext)
    begin
        // [SCENARIO] Each data-driven case receives an initialized helper even when another case stops it.
        // [GIVEN] The native lifecycle has initialized the current case.
        // [THEN] The helper is active and usable.
        Assert.IsTrue(PermissionsMock.IsStarted(), 'Permissions Mock must be initialized before each test case.');
        PermissionsMock.ClearAssignments();
        // [WHEN] The case explicitly stops its helper.
        PermissionsMock.Stop();
        // [THEN] Mocking stays stopped until the next lifecycle boundary.
        Assert.IsFalse(PermissionsMock.IsStarted(), 'An explicit stop must leave Permissions Mock stopped.');
    end;

    local procedure DeleteAllUsersAndPermissions()
    var
        AccessControl: Record "Access Control";
        User: Record User;
    begin
        AccessControl.DeleteAll();
        User.DeleteAll();
    end;

    local procedure AddUser(UserName: Text; Enabled: Boolean; isExternalUser: Boolean): Guid
    var
        User: Record User;
    begin
        User.Init();

        User."User Security ID" := System.CreateGuid();
        User."User Name" := CopyStr(UserName, 1, MaxStrLen(User."User Name"));

        if (Enabled) then
            User.State := User.State::Enabled
        else
            User.State := User.State::Disabled;

        if (isExternalUser) then
            User."License Type" := User."License Type"::"External User"
        else
            User."License Type" := User."License Type"::"Full User";

        User.Insert();

        exit(User."User Security ID");
    end;

    local procedure AddPermissions(UserId: Guid; Role: Code[20]; CompanyName: Text[30])
    var
        AccessControl: Record "Access Control";
    begin
        AccessControl.Init();
        AccessControl."User Security ID" := UserId;
        AccessControl."Role ID" := Role;
        AccessControl."Company Name" := CompanyName;
        AccessControl.Insert();
    end;
}
