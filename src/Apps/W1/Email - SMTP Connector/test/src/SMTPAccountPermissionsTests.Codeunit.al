// ------------------------------------------------------------------------------------------------
// Copyright (c) Microsoft Corporation. All rights reserved.
// Licensed under the MIT License. See License.txt in the project root for license information.
// ------------------------------------------------------------------------------------------------

namespace System.Test.Email;

using System.Email;
using System.TestLibraries.Security.AccessControl;
using System.TestLibraries.Utilities;

codeunit 139779 "SMTP Account Permissions Tests"
{
    // [FEATURE] SMTP account credential permissions

    Subtype = Test;
    TestPermissions = Disabled;
    RequiredTestIsolation = Codeunit;
    Permissions = tabledata "SMTP Account" = rimd;

    var
        Assert: Codeunit "Library Assert";
        PermissionsMock: Codeunit "Permissions Mock";
        ManageCredentialsPermissionErr: Label 'You do not have permission to manage SMTP account credentials.';

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotCreateCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        Replacement: SecretText;
    begin
        // [SCENARIO] Read-only users cannot create SMTP credentials.
        // [GIVEN] A user with edit-only email permissions.
        Replacement := SecretStrSubstNo('replacement');
        SetPermissions('Email - Edit');

        // [WHEN] Each SMTP credential is set on an uninserted account.
        asserterror SMTPAccount.SetPassword(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientId(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientSecret(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);

        // [THEN] No credential storage keys are allocated.
        Assert.IsTrue(IsNullGuid(SMTPAccount."Password Key"), 'A denied write must not allocate a password key.');
        Assert.IsTrue(IsNullGuid(SMTPAccount."Client Id Storage Id"), 'A denied write must not allocate a client ID key.');
        Assert.IsTrue(IsNullGuid(SMTPAccount."Client Secret Storage Id"), 'A denied write must not allocate a client secret key.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotChangeOrClearCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        OriginalSMTPAccount: Record "SMTP Account";
    begin
        // [SCENARIO] Read-only users cannot change or clear existing SMTP credentials.
        // [GIVEN] An SMTP account with stored credentials.
        CreateAccount(SMTPAccount);
        OriginalSMTPAccount := SMTPAccount;
        SetPermissions('Email - Edit');

        // [WHEN] The read-only user attempts to change and clear every credential.
        VerifyCredentialChangesDenied(SMTPAccount);

        // [THEN] The shared credentials remain unchanged.
        VerifyCredentialsUnchanged(SMTPAccount, OriginalSMTPAccount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TemporaryAccountCannotBypassWritePermission()
    var
        SMTPAccount: Record "SMTP Account";
        TempSMTPAccount: Record "SMTP Account" temporary;
        Replacement: SecretText;
    begin
        // [SCENARIO] Temporary SMTP records cannot bypass credential permissions.
        // [GIVEN] A temporary account copied from a configured SMTP account.
        Replacement := SecretStrSubstNo('replacement');
        CreateAccount(SMTPAccount);
        TempSMTPAccount := SMTPAccount;
        SetPermissions('Email - Edit');

        // [WHEN] Credentials are changed on populated and empty temporary records.
        VerifyCredentialChangesDenied(TempSMTPAccount);
        VerifyCredentialsUnchanged(TempSMTPAccount, SMTPAccount);

        Clear(TempSMTPAccount);
        asserterror TempSMTPAccount.SetClientId(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror TempSMTPAccount.SetClientSecret(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror TempSMTPAccount.SetPassword(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);

        // [THEN] No credential key is added to the temporary record.
        Assert.IsTrue(IsNullGuid(TempSMTPAccount."Password Key"), 'A temporary account must not bypass authorization.');
        Assert.IsTrue(IsNullGuid(TempSMTPAccount."Client Id Storage Id"), 'A temporary account must not allocate a client ID key.');
        Assert.IsTrue(IsNullGuid(TempSMTPAccount."Client Secret Storage Id"), 'A temporary account must not allocate a client secret key.');
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DirectWritePermissionCanManageCredentials()
    begin
        // [SCENARIO] Direct table write permission allows SMTP credential management.
        // [GIVEN] The direct SMTP test permission set is assigned.
        // [WHEN] Credentials are created, changed, cleared, and deleted.
        VerifyCredentialManagement('SMTP Test Direct');
        // [THEN] Every credential operation succeeds.
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure IndirectAdminPermissionCanManageCredentials()
    begin
        // [SCENARIO] Indirect administrator permission allows SMTP credential management.
        // [GIVEN] The email administrator permission set is assigned.
        // [WHEN] Credentials are created, changed, cleared, and deleted.
        VerifyCredentialManagement('Email - Admin');
        // [THEN] Every credential operation succeeds.
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure DeletePermissionCanCleanUpCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        OriginalSMTPAccount: Record "SMTP Account";
    begin
        // [SCENARIO] Delete permission cleans up SMTP credentials without granting write access.
        // [GIVEN] An SMTP account with credentials and a delete-only permission set.
        CreateAccount(SMTPAccount);
        OriginalSMTPAccount := SMTPAccount;
        SetPermissions('SMTP Test Delete');
        Assert.IsFalse(SMTPAccount.WritePermission(), 'The test must not grant full configuration write permission.');
        VerifyCredentialChangesDenied(SMTPAccount);

        // [WHEN] The account is deleted.
        SMTPAccount.Delete(true);

        // [THEN] The account and its credentials are removed.
        Assert.IsFalse(SMTPAccount.Get(OriginalSMTPAccount.Id), 'The account must be deleted.');
        VerifyCredentialsDeleted(OriginalSMTPAccount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure ReadPermissionCannotDeleteCredentialsWithAccount()
    var
        SMTPAccount: Record "SMTP Account";
    begin
        // [SCENARIO] Read-only users cannot delete an SMTP account or its credentials.
        // [GIVEN] An SMTP account with stored credentials and edit-only permissions.
        CreateAccount(SMTPAccount);
        SetPermissions('Email - Edit');

        // [WHEN] The account is deleted.
        asserterror SMTPAccount.Delete(true);
        Assert.ExpectedErrorCode('DB:ClientDeleteDenied');

        // [THEN] The account and its credentials remain intact.
        Assert.IsTrue(SMTPAccount.Get(SMTPAccount.Id), 'A denied delete must preserve the account.');
        VerifyCredentialsUnchanged(SMTPAccount, SMTPAccount);
    end;

    [Test]
    [TransactionModel(TransactionModel::AutoCommit)]
    procedure TemporaryDeleteDoesNotCleanUpSharedCredentials()
    var
        SMTPAccount: Record "SMTP Account";
        TempSMTPAccount: Record "SMTP Account" temporary;
    begin
        // [SCENARIO] Deleting a temporary SMTP record does not clean up shared credentials.
        // [GIVEN] A temporary record copied from a configured SMTP account.
        CreateAccount(SMTPAccount);
        TempSMTPAccount := SMTPAccount;
        TempSMTPAccount.Insert();
        SetPermissions('Email - Edit');

        // [WHEN] The temporary record is deleted.
        TempSMTPAccount.Delete(true);

        // [THEN] The shared credentials remain intact.
        VerifyCredentialsUnchanged(SMTPAccount, SMTPAccount);
    end;

    local procedure SetPermissions(RoleId: Code[20])
    var
        SMTPAccount: Record "SMTP Account";
    begin
        if not PermissionsMock.IsStarted() then
            PermissionsMock.Start();
        PermissionsMock.Set(RoleId);
        PermissionsMock.Assign('Media - Read');
        if RoleId in ['Email - Edit', 'SMTP Test Delete'] then
            Assert.IsFalse(SMTPAccount.WritePermission(), 'The test must not retain configuration write permission.');
    end;

    local procedure CreateAccount(var SMTPAccount: Record "SMTP Account")
    begin
        SetPermissions('SMTP Test Direct');
        SMTPAccount.Id := CreateGuid();
        SMTPAccount."Authentication Type" := SMTPAccount."Authentication Type"::Basic;
        SetCredentials(SMTPAccount);
        SMTPAccount.Insert();
        // Expected permission errors must not roll back the fixture inside the isolated test.
        Commit();
    end;

    local procedure SetCredentials(var SMTPAccount: Record "SMTP Account")
    var
        Credential: SecretText;
    begin
        Credential := SecretStrSubstNo('original password');
        SMTPAccount.SetPassword(Credential);
        Credential := SecretStrSubstNo('original client ID');
        SMTPAccount.SetClientId(Credential);
        Credential := SecretStrSubstNo('original client secret');
        SMTPAccount.SetClientSecret(Credential);
    end;

    local procedure VerifyCredentialChangesDenied(var SMTPAccount: Record "SMTP Account")
    var
        Replacement: SecretText;
        EmptyCredential: SecretText;
    begin
        Replacement := SecretStrSubstNo('replacement');
        asserterror SMTPAccount.SetPassword(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetPassword(EmptyCredential);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientId(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientId(EmptyCredential);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientSecret(Replacement);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.SetClientSecret(EmptyCredential);
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.DeleteIsolatedStorageIfExists(SMTPAccount."Password Key");
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.DeleteIsolatedStorageIfExists(SMTPAccount."Client Id Storage Id");
        Assert.ExpectedError(ManageCredentialsPermissionErr);
        asserterror SMTPAccount.DeleteIsolatedStorageIfExists(SMTPAccount."Client Secret Storage Id");
        Assert.ExpectedError(ManageCredentialsPermissionErr);
    end;

    [NonDebuggable]
    local procedure VerifyCredentialsUnchanged(SMTPAccount: Record "SMTP Account"; OriginalSMTPAccount: Record "SMTP Account")
    var
        Secret: SecretText;
    begin
        Assert.AreEqual(OriginalSMTPAccount."Password Key", SMTPAccount."Password Key", 'The password key must not change.');
        Assert.AreEqual(OriginalSMTPAccount."Client Id Storage Id", SMTPAccount."Client Id Storage Id", 'The client ID key must not change.');
        Assert.AreEqual(OriginalSMTPAccount."Client Secret Storage Id", SMTPAccount."Client Secret Storage Id", 'The client secret key must not change.');
        Secret := SMTPAccount.GetPassword(SMTPAccount."Password Key");
        Assert.AreEqual('original password', Secret.Unwrap(), 'The shared password must not change.');
        Secret := SMTPAccount.GetClientId(SMTPAccount."Client Id Storage Id");
        Assert.AreEqual('original client ID', Secret.Unwrap(), 'The shared client ID must not change.');
        Secret := SMTPAccount.GetClientSecret(SMTPAccount."Client Secret Storage Id");
        Assert.AreEqual('original client secret', Secret.Unwrap(), 'The shared client secret must not change.');
    end;

    [NonDebuggable]
    local procedure VerifyCredentialManagement(RoleId: Code[20])
    var
        SMTPAccount: Record "SMTP Account";
        Secret: SecretText;
        Replacement: SecretText;
        EmptyCredential: SecretText;
    begin
        Replacement := SecretStrSubstNo('replacement');
        SetPermissions(RoleId);
        SMTPAccount.Id := CreateGuid();
        SetCredentials(SMTPAccount);
        SMTPAccount.Insert();
        VerifyCredentialsUnchanged(SMTPAccount, SMTPAccount);

        SMTPAccount.SetPassword(Replacement);
        Secret := SMTPAccount.GetPassword(SMTPAccount."Password Key");
        Assert.AreEqual('replacement', Secret.Unwrap(), 'Configuration writers must be able to change the password.');
        SMTPAccount.SetClientId(Replacement);
        Secret := SMTPAccount.GetClientId(SMTPAccount."Client Id Storage Id");
        Assert.AreEqual('replacement', Secret.Unwrap(), 'Configuration writers must be able to change the client ID.');
        SMTPAccount.SetClientSecret(Replacement);
        Secret := SMTPAccount.GetClientSecret(SMTPAccount."Client Secret Storage Id");
        Assert.AreEqual('replacement', Secret.Unwrap(), 'Configuration writers must be able to change the client secret.');

        SMTPAccount.SetPassword(EmptyCredential);
        Secret := SMTPAccount.GetPassword(SMTPAccount."Password Key");
        Assert.IsTrue(Secret.IsEmpty(), 'Configuration writers must be able to clear the password.');
        SMTPAccount.SetClientId(EmptyCredential);
        SMTPAccount.SetClientSecret(EmptyCredential);
        SMTPAccount.DeleteIsolatedStorageIfExists(SMTPAccount."Password Key");
        VerifyCredentialsDeleted(SMTPAccount);
    end;

    [NonDebuggable]
    local procedure VerifyCredentialsDeleted(SMTPAccount: Record "SMTP Account")
    var
        Secret: SecretText;
    begin
        Commit();
        asserterror Secret := SMTPAccount.GetPassword(SMTPAccount."Password Key");
        Assert.ExpectedError('Unable to get SMTP Account password');
        asserterror Secret := SMTPAccount.GetClientId(SMTPAccount."Client Id Storage Id");
        Assert.ExpectedError('Unable to get SMTP Account Client Id');
        asserterror Secret := SMTPAccount.GetClientSecret(SMTPAccount."Client Secret Storage Id");
        Assert.ExpectedError('Unable to get SMTP Account Client Secret');
    end;
}
